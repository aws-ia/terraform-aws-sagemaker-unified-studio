# Data sharing demo

`data_share_demo.py` shows data moving from the producer account to the consumer account through the domain, after `examples/cross-account-producer-consumer` has been applied.

## What it does

| Step | Project | What happens |
|---|---|---|
| 1 | Producer (Account B) | Loads fake "source system" rows into two raw Iceberg tables, using Athena |
| 2 | Producer (Account B) | Builds a modeled `customer` Iceberg table from them |
| 3 | Producer (Account B) | Runs the project's Glue data source, then publishes the `customer` asset to the catalog |
| 4 | Consumer (Account C) | Finds the `customer` listing and asks to subscribe |
| 5 | Producer (Account B) | Accepts the request, unless DataZone already approved it. DataZone then grants access across accounts |
| 6 | Consumer (Account C) | Queries the shared `customer` table from its own project |

Each step checks whether it is already done, so you can run the script again safely.

## Who it runs as

It runs as **one identity**: an owner of both projects, in the domain account (Account A). The role that ran `terraform apply` is one.

For the data steps, it asks DataZone for short-lived credentials for each project's own role (`get_environment_credentials`). No new IAM roles are needed, and no role trust is changed.

## Run it

Needs Python 3.9 or later and a recent `boto3` (it uses `get_environment_credentials`).

```bash
pip install --upgrade boto3

# The IDs come from the example's outputs
DOMAIN_ID=$(terraform -chdir=.. output -raw domain_id)
PRODUCER=$(terraform -chdir=.. output -raw producer_project_id)
CONSUMER=$(terraform -chdir=.. output -raw consumer_project_id)

# Read-only check first
python data_share_demo.py --profile <domain-account-profile> --region us-east-1 \
  --domain-id "$DOMAIN_ID" --producer-project "$PRODUCER" --consumer-project "$CONSUMER" --dry-run

# Then the real run
python data_share_demo.py --profile <domain-account-profile> --region us-east-1 \
  --domain-id "$DOMAIN_ID" --producer-project "$PRODUCER" --consumer-project "$CONSUMER"
```

The data is made up and uses `example.com` email addresses. It creates 3 small tables in the producer project's Glue database, one catalog listing and one subscription. Athena and S3 costs are a few cents.

## Before you destroy the example

Revoke the consumer's subscription first (`aws datazone revoke-subscription`). While a subscription grant exists, DataZone can fail to delete the consumer's DataLake environment with `Unable to modify ... while there are Subscription Grants`.
