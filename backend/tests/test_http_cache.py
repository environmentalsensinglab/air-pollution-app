"""ETag and 304 for the lists the app asks for every minute."""

from fastapi import FastAPI, Request
from fastapi.testclient import TestClient

from app.core.http_cache import encode, etag_of, json_response

app = FastAPI()
BODY = {"value": 1}


@app.get("/x")
async def x(request: Request):
    return json_response(request, encode(BODY))


client = TestClient(app)


def test_a_fresh_request_gets_the_body_and_a_weak_etag():
    r = client.get("/x")
    assert r.status_code == 200
    assert r.json() == BODY
    assert r.headers["etag"].startswith('W/"')
    assert r.headers["cache-control"] == "no-cache"


def test_the_same_version_is_a_304_without_a_body():
    tag = client.get("/x").headers["etag"]
    r = client.get("/x", headers={"If-None-Match": tag})
    assert r.status_code == 304
    assert r.content == b""
    assert r.headers["etag"] == tag


def test_another_version_gets_the_body():
    r = client.get("/x", headers={"If-None-Match": 'W/"old", W/"older"'})
    assert r.status_code == 200


def test_the_etag_follows_the_content():
    assert etag_of(encode({"a": 1})) != etag_of(encode({"a": 2}))
    assert etag_of(encode({"a": 1})) == etag_of(encode({"a": 1}))
