#!/usr/bin/env python3
"""Producer -> catalog -> consumer demo for the cross-account-producer-consumer example.

What it does (each step is skipped if it is already done, so you can rerun it):

  Producer project (child account B)
    1. Load "source system" rows into two raw Iceberg tables (Athena SQL, fake data)
    2. Build a modeled `customer` Iceberg table from them
    3. Run the project's Glue data source, then publish the `customer` asset

  Consumer project (child account C)
    4. Find the `customer` listing and ask to subscribe
    5. (Producer) accept the request; DataZone grants access across accounts
    6. Query the shared table from the consumer project

It runs as ONE identity: a member (owner) of both projects in the domain account (A).
For the data steps it asks DataZone for short-lived credentials of each project's own
role (get_environment_credentials), so no new IAM roles or role trust changes are needed.

Usage:
  python data_share_demo.py --profile <domain-account-profile> --region us-east-1 \
      --domain-id dzd-xxxx --producer-project xxxx --consumer-project xxxx [--dry-run]

--dry-run only reads: it finds the projects, environments, databases and workgroups and
prints what it would do.
"""

from __future__ import annotations

import argparse
import sys
import time

import boto3
from botocore.exceptions import ClientError

ASSET_TABLE = "customer"
RAW_CRM = "raw_crm_customer"
RAW_BILLING = "raw_billing_account"

# Fake "source system" data. Not real people. Emails use example.com.
CRM_ROWS = [
    ("C001", "Aroha Ngata", "Aroha.Ngata@Example.com", "Auckland", "2024-02-11 09:15:00"),
    ("C002", "Lachlan Reid", "lachlan.reid@example.com", "Wellington", "2024-03-02 14:02:00"),
    ("C003", "Harriet Moss", "HARRIET.MOSS@example.com", "Christchurch", "2024-04-19 11:40:00"),
    ("C004", "Rory Tane", "rory.tane@example.com", "Hamilton", "2024-05-07 16:25:00"),
    ("C005", "Mei Chen", "mei.chen@example.com", "Auckland", "2024-06-23 08:05:00"),
    ("C006", "Sione Fifita", "Sione.Fifita@example.com", "Tauranga", "2024-07-30 13:50:00"),
    ("C007", "Priya Nair", "priya.nair@example.com", "Dunedin", "2024-08-14 10:10:00"),
    ("C008", "Tom Walker", "tom.walker@example.com", "Wellington", "2024-09-01 17:45:00"),
]
BILLING_ROWS = [
    ("A100", "C001", "mobile", "65.00", "active"),
    ("A101", "C001", "broadband", "89.00", "active"),
    ("A102", "C002", "mobile", "45.00", "active"),
    ("A103", "C003", "broadband", "79.00", "closed"),
    ("A104", "C003", "mobile", "55.00", "active"),
    ("A105", "C004", "mobile", "35.00", "active"),
    ("A106", "C005", "broadband", "99.00", "active"),
    ("A107", "C005", "mobile", "65.00", "active"),
    ("A108", "C005", "tv", "29.00", "active"),
    ("A109", "C006", "mobile", "45.00", "closed"),
    ("A110", "C007", "broadband", "89.00", "active"),
]


def log(msg: str) -> None:
    print(msg, flush=True)


def wait_for(what: str, check, timeout_s: int = 900, every_s: int = 10):
    """Call check() until it returns something truthy, or fail after timeout_s."""
    start = time.time()
    while True:
        result = check()
        if result:
            return result
        if time.time() - start > timeout_s:
            raise TimeoutError(f"Timed out after {timeout_s}s waiting for: {what}")
        time.sleep(every_s)


class Project:
    """A DataZone project with a Tooling and a DataLake environment."""

    def __init__(self, dz, domain_id: str, project_id: str, label: str):
        self.dz, self.domain_id, self.id, self.label = dz, domain_id, project_id, label
        self.tooling_env = self.datalake_env = None
        self.res: dict[str, str] = {}
        for env in dz.list_environments(domainIdentifier=domain_id, projectIdentifier=project_id)["items"]:
            full = dz.get_environment(domainIdentifier=domain_id, identifier=env["id"])
            res = {r["name"]: r["value"] for r in full.get("provisionedResources", [])}
            if res.get("isDefaultToolingEnvironment") == "true":
                self.tooling_env = env["id"]
                self.res.update(res)
            if "glueDBName" in res:
                self.datalake_env = env["id"]
                self.res["glueDBName"] = res["glueDBName"]
                self.res["glueOutputUri"] = res.get("glueOutputUri", "")
        missing = [k for k in ("athenaWorkGroupName", "glueDBName") if k not in self.res]
        if not self.tooling_env or not self.datalake_env or missing:
            raise SystemExit(f"{label} project {project_id}: environments not ready (missing {missing or 'environments'})")
        self.db = self.res["glueDBName"]
        self.workgroup = self.res["athenaWorkGroupName"]
        self.data_uri = (self.res.get("glueOutputUri") or self.res["s3BucketPath"] + "/data/catalog").rstrip("/")

    def session(self, region: str) -> boto3.Session:
        """Short-lived credentials for this project's own role, from DataZone."""
        c = self.dz.get_environment_credentials(domainIdentifier=self.domain_id, environmentIdentifier=self.datalake_env)
        return boto3.Session(
            aws_access_key_id=c["accessKeyId"],
            aws_secret_access_key=c["secretAccessKey"],
            aws_session_token=c["sessionToken"],
            region_name=region,
        )

    def describe(self, region: str) -> None:
        arn = self.session(region).client("sts").get_caller_identity()["Arn"]
        log(f"  {self.label}: project={self.id} db={self.db} workgroup={self.workgroup}")
        log(f"  {self.label}: acts as {arn.split('/')[1]} in account {arn.split(':')[4]}")


class Athena:
    def __init__(self, session: boto3.Session, project: Project):
        self.athena = session.client("athena")
        self.glue = session.client("glue")
        self.p = project

    def run(self, sql: str, timeout_s: int = 600) -> list[list[str]]:
        qid = self.athena.start_query_execution(
            QueryString=sql,
            WorkGroup=self.p.workgroup,
            QueryExecutionContext={"Catalog": "AwsDataCatalog", "Database": self.p.db},
        )["QueryExecutionId"]

        def done():
            st = self.athena.get_query_execution(QueryExecutionId=qid)["QueryExecution"]["Status"]
            return st if st["State"] in ("SUCCEEDED", "FAILED", "CANCELLED") else None

        st = wait_for(f"Athena query {qid}", done, timeout_s, 2)
        if st["State"] != "SUCCEEDED":
            raise RuntimeError(f"Athena query failed: {st.get('StateChangeReason')}\nSQL: {sql[:300]}")
        rows = self.athena.get_query_results(QueryExecutionId=qid).get("ResultSet", {}).get("Rows", [])
        return [[c.get("VarCharValue", "") for c in r["Data"]] for r in rows]

    def table_exists(self, name: str, db: str | None = None) -> bool:
        try:
            self.glue.get_table(DatabaseName=db or self.p.db, Name=name)
            return True
        except ClientError as e:
            if e.response["Error"]["Code"] == "EntityNotFoundException":
                return False
            raise


def values_sql(rows, casts) -> str:
    out = []
    for r in rows:
        cells = [f"{cast}'{v}'" if cast else f"'{v}'" for v, cast in zip(r, casts)]
        out.append("(" + ", ".join(cells) + ")")
    return ",\n  ".join(out)


def step_build_tables(a: Athena) -> None:
    p = a.p
    if not a.table_exists(RAW_CRM):
        log(f"  creating {RAW_CRM}")
        a.run(f"""CREATE TABLE {RAW_CRM} (
  customer_id string, full_name string, email string, city string, created_at timestamp)
LOCATION '{p.data_uri}/demo/{RAW_CRM}/'
TBLPROPERTIES ('table_type'='ICEBERG')""")
        a.run(f"INSERT INTO {RAW_CRM} VALUES\n  " + values_sql(CRM_ROWS, ["", "", "", "", "TIMESTAMP "]))
    else:
        log(f"  {RAW_CRM} already there")

    if not a.table_exists(RAW_BILLING):
        log(f"  creating {RAW_BILLING}")
        a.run(f"""CREATE TABLE {RAW_BILLING} (
  account_id string, customer_id string, product string, monthly_charge decimal(10,2), status string)
LOCATION '{p.data_uri}/demo/{RAW_BILLING}/'
TBLPROPERTIES ('table_type'='ICEBERG')""")
        a.run(f"INSERT INTO {RAW_BILLING} VALUES\n  " + values_sql(BILLING_ROWS, ["", "", "", "DECIMAL ", ""]))
    else:
        log(f"  {RAW_BILLING} already there")

    if not a.table_exists(ASSET_TABLE):
        log(f"  building modeled table {ASSET_TABLE}")
        a.run(f"""CREATE TABLE {ASSET_TABLE}
WITH (table_type = 'ICEBERG', is_external = false, location = '{p.data_uri}/demo/{ASSET_TABLE}/')
AS SELECT
  c.customer_id,
  c.full_name,
  lower(c.email)                                                       AS email,
  c.city,
  CAST(c.created_at AS date)                                           AS customer_since,
  count_if(b.status = 'active')                                        AS active_products,
  coalesce(sum(CASE WHEN b.status = 'active' THEN b.monthly_charge END), 0) AS monthly_spend
FROM {RAW_CRM} c
LEFT JOIN {RAW_BILLING} b ON b.customer_id = c.customer_id
GROUP BY c.customer_id, c.full_name, c.email, c.city, c.created_at""")
    else:
        log(f"  {ASSET_TABLE} already there")
    n = a.run(f"SELECT count(*) FROM {ASSET_TABLE}")[1][0]
    log(f"  {ASSET_TABLE} has {n} rows")


def find_glue_data_source(dz, domain_id: str, project: Project) -> str:
    for d in dz.list_data_sources(domainIdentifier=domain_id, projectIdentifier=project.id)["items"]:
        if d["type"] == "GLUE" and project.db in d["name"]:
            return d["dataSourceId"]
    raise SystemExit(f"No Glue data source for {project.db} in the producer project")


def find_asset(dz, domain_id: str, project: Project):
    r = dz.search(
        domainIdentifier=domain_id,
        owningProjectIdentifier=project.id,
        searchScope="ASSET",
        searchText=ASSET_TABLE,
        maxResults=50,
    )
    for item in r.get("items", []):
        a = item.get("assetItem")
        if a and a.get("name") == ASSET_TABLE:
            return a
    return None


def step_publish(dz, domain_id: str, producer: Project) -> str:
    asset = find_asset(dz, domain_id, producer)
    if not asset:
        ds = find_glue_data_source(dz, domain_id, producer)
        log(f"  running data source {ds}")
        run_id = dz.start_data_source_run(domainIdentifier=domain_id, dataSourceIdentifier=ds)["id"]

        def run_done():
            st = dz.get_data_source_run(domainIdentifier=domain_id, identifier=run_id)["status"]
            return st if st in ("SUCCESS", "PARTIALLY_SUCCEEDED", "FAILED") else None

        st = wait_for("data source run", run_done)
        log(f"  data source run: {st}")
        asset = wait_for("customer asset in inventory", lambda: find_asset(dz, domain_id, producer), 300)
    asset_id = asset["identifier"]
    log(f"  asset {asset_id}")

    def listing_id():
        a = dz.get_asset(domainIdentifier=domain_id, identifier=asset_id)
        lst = a.get("listing") or {}
        return lst.get("listingId") if lst.get("listingStatus") == "ACTIVE" else None

    lid = listing_id()
    if not lid:
        log("  publishing asset")
        dz.create_listing_change_set(domainIdentifier=domain_id, entityIdentifier=asset_id, entityType="ASSET", action="PUBLISH")
        lid = wait_for("listing to become ACTIVE", listing_id, 300)
    log(f"  listing {lid} is published")
    return lid


def step_subscribe(dz, domain_id: str, listing_id: str, consumer: Project) -> str:
    def find_request(status: str):
        r = dz.list_subscription_requests(domainIdentifier=domain_id, status=status, subscribedListingId=listing_id)
        for item in r.get("items", []):
            for pr in item.get("subscribedPrincipals", []):
                if pr.get("project", {}).get("id") == consumer.id:
                    return item["id"]
        return None

    if find_request("ACCEPTED"):
        log("  subscription already accepted")
        return find_request("ACCEPTED")
    req = find_request("PENDING")
    if not req:
        log("  consumer asks to subscribe")
        req = dz.create_subscription_request(
            domainIdentifier=domain_id,
            requestReason="Demo: consumer analytics needs the modeled customer table",
            subscribedListings=[{"identifier": listing_id}],
            subscribedPrincipals=[{"project": {"identifier": consumer.id}}],
        )["id"]
    # The request can be approved automatically (for example when the listing does not
    # need approval), so check its status before accepting.
    status = dz.get_subscription_request_details(domainIdentifier=domain_id, identifier=req)["status"]
    if status == "ACCEPTED":
        log(f"  request {req} was approved automatically")
        return req
    log(f"  producer accepts request {req}")
    dz.accept_subscription_request(domainIdentifier=domain_id, identifier=req, decisionComment="Approved for the demo")
    return req


def step_wait_for_grant(dz, domain_id: str, listing_id: str) -> None:
    def granted():
        items = dz.list_subscription_grants(domainIdentifier=domain_id, subscribedListingId=listing_id).get("items", [])
        sts = {i.get("status") for i in items}
        if sts & {"GRANT_FAILED", "COMPLETED_WITH_FAILURES"}:
            raise RuntimeError(f"Subscription grant failed: {items}")
        return "COMPLETED" in sts

    wait_for("subscription grant to complete", granted, 900, 15)
    log("  access granted")


def step_consumer_query(a: Athena) -> None:
    def shared_table():
        for page in a.glue.get_paginator("get_tables").paginate(DatabaseName=a.p.db):
            for t in page["TableList"]:
                if t["Name"] == ASSET_TABLE or t["Name"].startswith(ASSET_TABLE):
                    return t["Name"]
        return None

    name = wait_for("shared table in the consumer database", shared_table, 300)
    log(f"  consumer sees table {a.p.db}.{name}")
    rows = a.run(f'SELECT customer_id, full_name, city, active_products, monthly_spend FROM "{name}" ORDER BY customer_id LIMIT 5')
    for r in rows:
        log("    " + " | ".join(r))


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--profile", required=True, help="AWS profile for the domain account (a member of both projects)")
    ap.add_argument("--region", required=True)
    ap.add_argument("--domain-id", required=True)
    ap.add_argument("--producer-project", required=True)
    ap.add_argument("--consumer-project", required=True)
    ap.add_argument("--dry-run", action="store_true", help="Only read and print what would happen")
    args = ap.parse_args()

    dz = boto3.Session(profile_name=args.profile, region_name=args.region).client("datazone")

    log("== Finding projects")
    producer = Project(dz, args.domain_id, args.producer_project, "producer")
    consumer = Project(dz, args.domain_id, args.consumer_project, "consumer")
    producer.describe(args.region)
    consumer.describe(args.region)

    if args.dry_run:
        pa = Athena(producer.session(args.region), producer)
        log("== Dry run: would do these steps")
        for t in (RAW_CRM, RAW_BILLING, ASSET_TABLE):
            log(f"  producer table {t}: {'already there' if pa.table_exists(t) else 'would create'}")
        log(f"  producer data source: {find_glue_data_source(dz, args.domain_id, producer)}")
        asset = find_asset(dz, args.domain_id, producer)
        log(f"  {ASSET_TABLE} asset: {asset['identifier'] if asset else 'would be created by the data source run'}")
        log("  then: publish, subscribe, accept, wait for grant, query from consumer")
        return 0

    log("== 1-2. Producer: raw tables and modeled customer table")
    step_build_tables(Athena(producer.session(args.region), producer))
    log("== 3. Producer: add to catalog and publish")
    listing = step_publish(dz, args.domain_id, producer)
    log("== 4-5. Consumer subscribes, producer accepts")
    step_subscribe(dz, args.domain_id, listing, consumer)
    step_wait_for_grant(dz, args.domain_id, listing)
    log("== 6. Consumer: query the shared table")
    step_consumer_query(Athena(consumer.session(args.region), consumer))
    log("== Done")
    return 0


if __name__ == "__main__":
    sys.exit(main())
