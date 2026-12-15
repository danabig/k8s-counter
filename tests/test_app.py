import os

os.environ.setdefault("AUTH_MODE", "dev")
os.environ.setdefault("AWS_ACCESS_KEY_ID", "test")
os.environ.setdefault("AWS_SECRET_ACCESS_KEY", "test")
os.environ.setdefault("AWS_REGION", "us-east-1")

import pytest
from fastapi.testclient import TestClient
from moto import mock_aws

from app.main import create_app
from app.store import CounterStore


@pytest.fixture
def client():
    with mock_aws():
        store = CounterStore("counter-test")
        store.create_table_if_missing()
        yield TestClient(create_app(store))


def sign_in(client, name):
    client.get("/dev-login", params={"name": name}, follow_redirects=False)


def test_home_page_loads(client):
    res = client.get("/")
    assert res.status_code == 200
    assert "Kubernetes counter" in res.text


def test_increment_requires_sign_in(client):
    assert client.post("/api/increment").status_code == 401


def test_counter_is_per_user(client):
    sign_in(client, "alice")
    assert client.post("/api/increment").json()["count"] == 1
    assert client.post("/api/increment").json()["count"] == 2
    assert client.get("/api/me").json()["count"] == 2

    client.cookies.clear()
    sign_in(client, "bob")
    assert client.get("/api/me").json()["count"] == 0
    assert client.post("/api/increment").json()["count"] == 1


def test_responses_say_which_pod_served_them(client, monkeypatch):
    monkeypatch.setenv("POD_NAME", "counter-abc12")
    monkeypatch.setenv("NODE_NAME", "node-1")
    res = client.get("/api/whoami")
    body = res.json()
    assert body["served_by"]["pod"] == "counter-abc12"
    assert body["served_by"]["node"] == "node-1"
    assert res.headers["X-Served-By"] == "counter-abc12"
    assert res.headers["X-Request-ID"] == body["request_id"]


def test_probes(client, monkeypatch):
    assert client.get("/healthz").status_code == 200
    assert client.get("/readyz").status_code == 200
    monkeypatch.setenv("FORCE_NOT_READY", "true")
    assert client.get("/readyz").status_code == 503


def test_logout_clears_session(client):
    sign_in(client, "alice")
    assert client.get("/api/me").json()["user"]["email"] == "alice@dev.local"
    client.get("/logout", follow_redirects=False)
    assert client.get("/api/me").json()["user"] is None
