"""Lambda handler: POST /shorten — create a shortened URL."""

from __future__ import annotations

import base64
import json
import os
import secrets
import string
from datetime import datetime, timezone
from typing import Any
from urllib.parse import urlparse

import boto3
from botocore.exceptions import ClientError

TABLE_NAME: str = os.environ["TABLE_NAME"]
BASE_DOMAIN: str = os.environ.get("BASE_DOMAIN", "short.jeevanandan.me")

ALPHABET: str = string.ascii_letters + string.digits
CODE_LENGTH: int = 7
MAX_RETRIES: int = 5

dynamodb = boto3.resource("dynamodb", region_name="ap-south-1")
table = dynamodb.Table(TABLE_NAME)


# ── helpers ──────────────────────────────────────────────────────────

def _cors_headers() -> dict[str, str]:
    return {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "POST, OPTIONS",
        "Access-Control-Allow-Headers": "Content-Type",
    }


def _response(status: int, body: dict[str, Any]) -> dict[str, Any]:
    return {
        "statusCode": status,
        "headers": {**_cors_headers(), "Content-Type": "application/json"},
        "body": json.dumps(body),
    }


def _parse_body(event: dict[str, Any]) -> dict[str, Any]:
    """Decode and parse the JSON request body (handles base64 encoding)."""
    raw: str | None = event.get("body")
    if not raw:
        raise ValueError("Missing request body")

    if event.get("isBase64Encoded"):
        raw = base64.b64decode(raw).decode()

    return json.loads(raw)


def _validate_url(url: str) -> None:
    """Ensure *url* is an absolute HTTP(S) URL with a network location."""
    parsed = urlparse(url)
    if parsed.scheme not in ("http", "https"):
        raise ValueError("URL scheme must be http or https")
    if not parsed.netloc:
        raise ValueError("URL must contain a valid host")


def _generate_code() -> str:
    return "".join(secrets.choice(ALPHABET) for _ in range(CODE_LENGTH))


# ── handler ──────────────────────────────────────────────────────────

def handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    # 1. Parse body
    try:
        body = _parse_body(event)
    except (ValueError, json.JSONDecodeError) as exc:
        return _response(400, {"error": f"Invalid request body: {exc}"})

    # 2. Validate URL
    url: str | None = body.get("url")
    if not url or not isinstance(url, str):
        return _response(400, {"error": "'url' must be a non-empty string"})

    try:
        _validate_url(url)
    except ValueError as exc:
        return _response(400, {"error": str(exc)})

    # 3. Generate code & persist (retry on collision)
    for _ in range(MAX_RETRIES):
        code = _generate_code()
        try:
            table.put_item(
                Item={
                    "code": code,
                    "long_url": url,
                    "created_at": datetime.now(timezone.utc).isoformat(),
                },
                ConditionExpression="attribute_not_exists(code)",
            )
            return _response(201, {
                "code": code,
                "short_url": f"https://{BASE_DOMAIN}/{code}",
                "long_url": url,
            })
        except ClientError as exc:
            if exc.response["Error"]["Code"] == "ConditionalCheckFailedException":
                continue  # collision — try another code
            raise  # unexpected DynamoDB error

    return _response(500, {"error": "Failed to generate a unique code; try again"})
