"""Per-user counters stored in Amazon DynamoDB.

One item per user: {"user_id": "<cognito sub>", "count": 7}.
The increment uses DynamoDB's atomic ADD, so two pods handling clicks from
the same user at the same moment can never lose a count.
"""

import os

import boto3


class CounterStore:
    def __init__(self, table_name: str, endpoint_url: str | None = None, region: str | None = None):
        resource = boto3.resource(
            "dynamodb",
            endpoint_url=endpoint_url,  # set only for DynamoDB Local
            region_name=region or os.getenv("AWS_REGION", "us-east-1"),
        )
        self.table = resource.Table(table_name)

    def get(self, user_id: str) -> int:
        item = self.table.get_item(Key={"user_id": user_id}).get("Item")
        return int(item["count"]) if item else 0

    def increment(self, user_id: str) -> int:
        result = self.table.update_item(
            Key={"user_id": user_id},
            UpdateExpression="ADD #c :one",
            ExpressionAttributeNames={"#c": "count"},
            ExpressionAttributeValues={":one": 1},
            ReturnValues="UPDATED_NEW",
        )
        return int(result["Attributes"]["count"])

    def ping(self) -> None:
        """Raises if the table cannot be reached. Used by the readiness probe."""
        self.table.load()

    def create_table_if_missing(self) -> None:
        """Local development only. On AWS, Terraform creates the table."""
        client = self.table.meta.client
        if self.table.name in client.list_tables()["TableNames"]:
            return
        try:
            client.create_table(
                TableName=self.table.name,
                KeySchema=[{"AttributeName": "user_id", "KeyType": "HASH"}],
                AttributeDefinitions=[{"AttributeName": "user_id", "AttributeType": "S"}],
                BillingMode="PAY_PER_REQUEST",
            )
        except client.exceptions.ResourceInUseException:
            pass  # another replica created it at the same moment
        client.get_waiter("table_exists").wait(TableName=self.table.name)


def store_from_env() -> CounterStore:
    return CounterStore(
        table_name=os.getenv("DYNAMODB_TABLE", "counter-local"),
        endpoint_url=os.getenv("DYNAMODB_ENDPOINT") or None,
    )
