"""Lambda handler: GET /{code} — redirect to the original URL."""

from __future__ import annotations

import json
import os
from typing import Any

import boto3

TABLE_NAME: str = os.environ["TABLE_NAME"]

dynamodb = boto3.resource("dynamodb", region_name="ap-south-1")
table = dynamodb.Table(TABLE_NAME)


# ── helpers ──────────────────────────────────────────────────────────

def _json_response(status: int, body: dict[str, Any]) -> dict[str, Any]:
    return {
        "statusCode": status,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body),
    }


# ── handler ──────────────────────────────────────────────────────────

def handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    # 1. Extract code from path parameters
    path_params: dict[str, str] | None = event.get("pathParameters")
    code: str | None = (path_params or {}).get("code")

    if not code or not code.strip():
        return _json_response(400, {"error": "Missing or blank 'code' path parameter"})

    # 2. Look up the item in DynamoDB
    result = table.get_item(Key={"code": code})
    item: dict[str, Any] | None = result.get("Item")

    if not item or "long_url" not in item:
        return _json_response(404, {"error": f"No URL found for code '{code}'"})

    # 3. 302 redirect
    return {
        "statusCode": 302,
        "headers": {
            "Location": item["long_url"],
            "Cache-Control": "no-store",
        },
        "body": "",
    }
