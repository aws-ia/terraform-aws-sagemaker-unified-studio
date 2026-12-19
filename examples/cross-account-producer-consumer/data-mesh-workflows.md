# Multi-Account Data Mesh: How Data Flows Between Teams

## Overview

This document explains how data is created, published, and shared across teams using a multi-account data mesh deployed with Amazon SageMaker Unified Studio. It covers the three core workflows a data team will encounter:

1. A developer creates a data table in their project
2. The team publishes that table so others can find it
3. Another team subscribes to the table and gets access

Each section explains the workflow at a logical level. For detailed technical breakdowns (IAM roles, API calls, CloudTrail evidence), see the appendices.

---

## Glossary

| Term | Meaning |
|------|---------|
| Domain | The central governance layer that manages all projects, users, and data catalog entries. Think of it as the "headquarters" that coordinates everything. |
| Project | A workspace where a team does their work. Each project has its own compute resources, databases, and permissions. |
| Account | An AWS account — an isolated billing and security boundary. Different teams often use different accounts. |
| Catalog | A searchable directory of all published data assets. Like a library catalog, it lets people find data without needing to know where it physically lives. |
| Blueprint | A template that defines what tools and resources a project gets (e.g., a SQL query engine, a data lake database). |
| Subscription | A formal request to access someone else's published data. Once approved, the system automatically sets up the permissions needed. |
| Listing | A published entry in the catalog that describes a data asset and makes it discoverable. |
| RAM | Resource Access Manager — an AWS service that shares resources across accounts without copying them. |
| Lake Formation | An AWS service that manages fine-grained access control for data lakes (who can read which tables/columns). |
| Glue Data Catalog | A metadata store that keeps track of where data lives, what format it's in, and what columns it has. |
| Iceberg | An open table format for large datasets that supports features like time travel, schema evolution, and efficient queries. |
| IAM Role | An identity that services or users can temporarily "become" to get specific permissions. |

---

## Deployment Structure

Our deployment spans three AWS accounts, each with a distinct responsibility:

```
┌─────────────────────────────────────────────────────────────────────┐
│                    Account A — Domain (Governance)                   │
│                                                                     │
│  • The SageMaker Unified Studio domain lives here                   │
│  • All catalog entries, listings, and subscription records          │
│  • User authentication and project metadata                         │
│  • No actual data processing happens here                           │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
         │ RAM share                              │ RAM share
         ▼                                        ▼
┌──────────────────────────────┐    ┌──────────────────────────────┐
│  Account B — Producer        │    │  Account C — Consumer        │
│                              │    │                              │
│  • Data engineering team     │    │  • Analytics / ML team       │
│  • Creates and owns tables   │    │  • Subscribes to data        │
│  • Publishes data products   │    │  • Queries shared tables     │
│  • Glue database + Athena    │    │  • Glue database + Athena    │
│  • S3 storage for data       │    │  • S3 storage for data       │
│                              │    │                              │
└──────────────────────────────┘    └──────────────────────────────┘
```

**How they connect:** The domain in Account A is shared with Accounts B and C using RAM. This means projects in B and C can interact with the central catalog without the domain needing to be in their account. Each account has its own VPC, storage, and compute — data stays where it's created.

---

## Workflow 1: Creating Data

**What happens:** A developer in the producer project creates a table and inserts data.

**The user experience:** The developer opens their project in SageMaker Unified Studio, launches a SQL editor (Athena), and runs a CREATE TABLE statement followed by INSERT statements. This is no different from working with any SQL database.

**What happens behind the scenes:**

1. The developer's browser connects to the domain (Account A), which authenticates them and identifies their project.

2. The domain issues temporary credentials for the project's compute environment in Account B. The developer's SQL queries run in Account B using Account B's Athena workgroup.

3. The CREATE TABLE statement creates an Iceberg table in the project's Glue database (Account B). The table metadata is stored in the Glue Data Catalog, and the actual data files are written to S3 in Account B.

4. The domain's automatic data source detects the new table and registers it as a draft asset in the catalog. This happens without the developer doing anything — the system periodically scans for new tables.

**Key point:** The data never leaves Account B. The domain in Account A only knows about the table's metadata (name, columns, location) — not the actual data.

→ *For technical details on roles and API calls, see [Appendix A](#appendix-a-create-workflow-technical-detail).*

---

## Workflow 2: Publishing Data

**What happens:** The data owner publishes their table to the catalog so other teams can discover and request access to it.

**The user experience:** The developer navigates to their table in the project, clicks "Publish to Catalog," optionally reviews AI-generated descriptions for each column, and confirms. The table now appears in the domain-wide catalog.

**What happens behind the scenes:**

1. The developer clicks publish in the UI. The browser sends a request to the domain (Account A) saying "make this asset discoverable."

2. Before publishing, the domain verifies the table still exists and the project has the right permissions. It does this by reaching into Account B and reading the table metadata from the Glue Data Catalog.

3. The domain creates a "listing" — a catalog entry that other projects can search for and subscribe to. This listing lives entirely in Account A's domain. It contains metadata about the table (name, columns, descriptions) but not the data itself.

4. The domain creates lineage records tracking where this data came from and when it was published.

**Key point:** Publishing is purely a metadata operation. No data is copied or moved. The domain just creates a pointer that says "this table exists in Account B and is available for subscription." Account B sees only read operations during this process — the domain reads the table metadata to verify it, but doesn't write anything to Account B.

→ *For technical details on roles and API calls, see [Appendix B](#appendix-b-publish-workflow-technical-detail).*

---

## Workflow 3: Subscribing to Data

**What happens:** A team in the consumer project finds the published table in the catalog and requests access. Once approved, they can query the table directly from their own project.

**The user experience:** A user in the consumer project searches the catalog, finds the "customers" table, and clicks "Subscribe." If auto-approval is configured, access is granted immediately. The table then appears in their project's data browser and they can query it with SQL.

**What happens behind the scenes:**

This is the most complex workflow because it involves all three accounts and sets up cross-account data access automatically.

1. **Request (Account A):** The consumer submits a subscription request through the domain. The domain records the request and determines whether it can be auto-approved.

2. **Fulfillment (Account B):** The domain assumes a special role in the producer's account (the "Manage Access" role) and performs three actions:

   - **Grants Lake Formation permissions:** Gives the consumer account `SELECT` access to the specific table. This is fine-grained — it's not blanket access to everything, just this one table.
   
   - **Creates a RAM resource share:** Shares the Glue catalog entry (the table's metadata) with the consumer account. This makes the table visible in the consumer's Glue Data Catalog without copying it.
   
   - **Updates Glue resource policies:** Adds policy statements that allow the consumer account to read the table metadata through the Glue API.

3. **Access (Account C):** The consumer project can now see the shared table. When they query it, their Athena workgroup reads the table metadata from the RAM-shared Glue catalog and accesses the underlying data files in Account B's S3 bucket (authorized by the Lake Formation grant).

**Key point:** The data still lives in Account B. The consumer doesn't get a copy — they get a live view. If the producer updates the table, the consumer sees the updates immediately. Access can be revoked at any time by the data owner, which removes the Lake Formation grant and RAM share.

→ *For technical details on roles and API calls, see [Appendix C](#appendix-c-subscribe-workflow-technical-detail).*

---

## Summary of Cross-Account Interactions

| Action | Who initiates | Where it runs | What changes |
|--------|--------------|---------------|--------------|
| Create table | Developer | Account B (compute) | New table in B's Glue catalog + data in B's S3 |
| Publish | Developer (via domain UI) | Account A (domain) | New listing in A's catalog. Reads from B to verify. |
| Subscribe | Consumer (via domain UI) | Account A (domain) orchestrates, Account B (fulfillment) | LF grants + RAM share + Glue policies created in B, pointing to C |
| Query subscribed data | Consumer | Account C (compute) | Reads metadata from B's shared Glue catalog, reads data from B's S3 |

---

## Appendix A: Create Workflow Technical Detail

### Roles Involved

| Role | Account | Purpose |
|------|---------|---------|
| `AmazonSageMakerDomainExecution` | A | Authenticates the user and issues credentials for their project |
| `datazone_usr_role_<projectId>_<envId>` | B | The project's user role — used to run queries and access the Glue database |

### Sequence of Events (from CloudTrail)

1. User authenticates to domain → Domain assumes `AmazonSageMakerDomainExecution` role in Account A
2. User requests compute access → Domain calls `GetEnvironmentCredentials` to get temporary credentials for Account B
3. Domain assumes the project user role in Account B via STS `AssumeRole` with session name `<userId>@<envId>`
4. User runs CREATE TABLE → Athena `StartQueryExecution` in Account B using the project's workgroup
5. Athena creates the Iceberg table in Glue Data Catalog (Account B)
6. Data source auto-crawl detects the new table → DataZone service calls `CreateAsset` (service event, no user involved)
7. DataZone creates an asset revision with metadata → `CreateAssetRevision`

### CloudTrail Event Sources

- **Account A:** `datazone.amazonaws.com` (GetEnvironmentCredentials)
- **Account B:** `athena.amazonaws.com` (StartQueryExecution, GetQueryExecution, GetQueryResults), `sts.amazonaws.com` (AssumeRole), `glue.amazonaws.com` (GetDatabase, GetTables — from data source crawl)

---

## Appendix B: Publish Workflow Technical Detail

### Roles Involved

| Role | Account | Purpose |
|------|---------|---------|
| `AmazonSageMakerDomainExecution` | A | Executes the publish on behalf of the user |
| `datazone_usr_role_<projectId>_<envId>` | B | Used with session `AWSDataZone-Subscriptions` to read table metadata |
| `AmazonSageMakerManageAccess` | B | Used with session `GLUE_FETCH_DATA_QUALITY_SESSION` to check data quality |

### Sequence of Events (from CloudTrail)

| Time | Account | Service | Event | Role/Session |
|------|---------|---------|-------|--------------|
| T+0s | A | DataZone | `AcceptPredictions` | DomainExecution (user session) |
| T+1s | A | DataZone | `GetSubscriptionEligibility` | DomainExecution (user session) |
| T+1s | B | STS | `AssumeRole` | → project user role, session: `AWSDataZone-Subscriptions` |
| T+1s | B | Glue | `GetTable` (customers) | AWSDataZone-Subscriptions |
| T+1s | B | LakeFormation | `ListPermissions` | AWSDataZone-Subscriptions |
| T+3s | A | DataZone | `CreateListingChangeSet` (action: PUBLISH) | DomainExecution (user session) |
| T+5s | A | DataZone | `GetListing` | DomainExecution (user session) |
| T+5s | A | DataZone | `CreateLineageNode`, `CreateLineageNodeVersion` | DataZone internal |
| T+6s | A | DataZone | `SearchListings` | DomainExecution (user session) |

### Key Observations

- The actual publish API call is `CreateListingChangeSet` with `action: "PUBLISH"` and `entityType: "ASSET"`
- All DataZone API calls go to Account A — the domain account
- Account B only sees read operations (GetTable, ListPermissions) for validation
- No data is copied; only a catalog listing is created in Account A

---

## Appendix C: Subscribe Workflow Technical Detail

### Roles Involved

| Role | Account | Purpose |
|------|---------|---------|
| `AmazonSageMakerDomainExecution` | A | Processes the subscription request |
| `AmazonSageMakerManageAccess-<region>-<domainId>` | B | The fulfillment role — creates cross-account grants and shares |
| `datazone_usr_role_<projectId>_<envId>` | C | Consumer project role — used to verify access after fulfillment |

### Sequence of Events (from CloudTrail)

| Time | Account | Service | Event | Details |
|------|---------|---------|-------|---------|
| T+0s | A | DataZone | `CreateSubscriptionRequest` | User submits subscription from consumer project |
| T+~60s | B | LakeFormation | `BatchGrantPermissions` | Grants SELECT on `customers` table to Account C (`<consumer-account-id>:IAMPrincipals`). Uses cross-account version 5 with DataZone context condition. |
| T+~60s | B | RAM | `CreateResourceShare` | Creates share `LakeFormation-V5-NJUXFHLIQB` containing Glue catalog, database/*, table/*/* with Account C as principal. Permissions: `AWSRAMLFEnabledGlueTableReadWrite` |
| T+~61s | B | Glue | `PutResourcePolicy` (×6) | Updates resource policies on catalog, database, and table levels to allow Account C cross-account Glue API access |
| T+~80s | C | Glue | `GetTable`, `GetDatabases` | Consumer project verifies the shared table is now visible |
| T+~80s | C | RAM | `ListResources` | Consumer checks RAM-shared resources |
| T+~80s | C | S3 | `ListCallerAccessGrants` | Consumer checks S3 access grant availability |

### What Gets Created in Account B (Producer)

1. **Lake Formation Grant:**
   - Principal: `<consumer-account-id>:IAMPrincipals` (all IAM principals in consumer account)
   - Resource: `glue_db_6u7q4g3gqp5gyv.customers` (specific table)
   - Permissions: `SELECT`
   - Condition: Must have DataZone context (prevents direct access outside of SMUS)

2. **RAM Resource Share:**
   - Name: `LakeFormation-V5-NJUXFHLIQB`
   - Shared resources: Glue catalog ARN, database wildcard, table wildcard
   - Principal: Account C (`<consumer-account-id>`)
   - Permissions: `AWSRAMLFEnabledGlueTableReadWrite`, `AWSRAMPermissionGlueTableReadWriteForDatabase`, `AWSRAMPermissionGlueTableReadWriteForCatalog`

3. **Glue Resource Policies (×6):**
   - Allow Account C to call Glue table, database, and catalog APIs
   - Each policy targets a different resource level (catalog, database, table)
   - Actions include: GetTable, UpdateTable, DeleteTable, BatchDeleteTable, GetTableVersion, GetTableVersions, GetPartition, GetPartitions, etc.

### Key Observations

- The fulfillment is performed by the DataZone service (`invokedBy: datazone.amazonaws.com`) assuming the `AmazonSageMakerManageAccess` role in Account B
- The consumer account (C) sees no write operations — it only reads to verify access
- The domain account (A) orchestrates but the actual permission changes happen in Account B
- The Lake Formation grant includes a condition requiring DataZone context, meaning the permissions only work when accessed through SMUS — not via direct IAM access
- No data is copied to Account C. Queries from C read data directly from Account B's S3 bucket, authorized by the Lake Formation grant

---

## Appendix D: IAM Role Reference

| Role Name | Account | Assumed By | Purpose |
|-----------|---------|-----------|---------|
| `AmazonSageMakerDomainExecution<suffix>` | A (domain) | DataZone service, user sessions | Executes domain-level API calls on behalf of users |
| `AmazonSageMakerDomainService<suffix>` | A (domain) | DataZone service | Manages domain-level operations (SSM parameters, blueprint configs) |
| `AmazonSageMakerProvisioning-<accountId>-<domainId>` | B, C | DataZone service | Provisions and deprovisions environments (creates CloudFormation stacks, IAM roles, Athena workgroups) |
| `AmazonSageMakerManageAccess-<region>-<domainId>` | B, C | DataZone service | Manages data access grants — creates Lake Formation permissions, RAM shares, and Glue policies during subscription fulfillment |
| `datazone_usr_role_<projectId>_<envId>` | B, C | DataZone service (for users) | The project's user role — what developers "become" when working in a project. Has Lake Formation permissions on the project's Glue database. |

### Trust Relationships

All roles in Accounts B and C trust the DataZone service principal (`datazone.amazonaws.com`) with a condition restricting to the specific domain ARN in Account A. This means:

- Only the DataZone service can assume these roles
- Only the specific domain (not any domain) can trigger the assumption
- The domain account ID is embedded in the trust condition

---

## Appendix E: Data Flow Diagram

```
SUBSCRIBE FULFILLMENT FLOW:

  Consumer (Account C)                Domain (Account A)              Producer (Account B)
  ─────────────────────              ──────────────────              ─────────────────────
         │                                  │                                │
         │  1. CreateSubscriptionRequest    │                                │
         │─────────────────────────────────>│                                │
         │                                  │                                │
         │                                  │  2. AssumeRole                 │
         │                                  │  (ManageAccess role)           │
         │                                  │───────────────────────────────>│
         │                                  │                                │
         │                                  │  3. BatchGrantPermissions      │
         │                                  │  (LF: SELECT on table → C)    │
         │                                  │───────────────────────────────>│
         │                                  │                                │
         │                                  │  4. CreateResourceShare        │
         │                                  │  (RAM: share Glue catalog → C) │
         │                                  │───────────────────────────────>│
         │                                  │                                │
         │                                  │  5. PutResourcePolicy (×6)    │
         │                                  │  (Glue: allow C to read)      │
         │                                  │───────────────────────────────>│
         │                                  │                                │
         │  6. GetTable (via RAM share)     │                                │
         │──────────────────────────────────────────────────────────────────>│
         │                                  │                                │
         │  7. Query data (via LF grant)    │                                │
         │──────────────────────────────────────────────────────────────────>│
         │                                  │                                │
```
