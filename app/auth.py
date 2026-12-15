"""Sign-in.

Two modes, picked with the AUTH_MODE environment variable:

- "dev":     a fake sign-in form where you type any name. For docker compose
             and the local kind cluster only. Never use it on AWS.
- "cognito": real sign-in with Amazon Cognito, using OpenID Connect (OIDC).
             Cognito shows its own login page, then redirects back to
             /callback with a code that we swap for a signed ID token.

Either way the signed-in user ends up in the session cookie as
{"sub": "<stable user id>", "email": "..."}. The cookie is signed with
SESSION_SECRET, so every pod can read it: no sticky sessions needed.
"""

import os
from urllib.parse import urlencode

from authlib.integrations.starlette_client import OAuth
from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, RedirectResponse

AUTH_MODE = os.getenv("AUTH_MODE", "dev")

router = APIRouter()
oauth = OAuth()

if AUTH_MODE == "cognito":
    region = os.environ["COGNITO_REGION"]
    pool_id = os.environ["COGNITO_USER_POOL_ID"]
    oauth.register(
        name="cognito",
        client_id=os.environ["COGNITO_CLIENT_ID"],
        client_secret=os.environ["COGNITO_CLIENT_SECRET"],
        # OIDC discovery: Cognito publishes its endpoints and signing keys here.
        server_metadata_url=f"https://cognito-idp.{region}.amazonaws.com/{pool_id}/.well-known/openid-configuration",
        client_kwargs={"scope": "openid email"},
    )


def current_user(request: Request) -> dict | None:
    return request.session.get("user")


def _public_url(request: Request, path: str) -> str:
    base = os.getenv("PUBLIC_URL")  # e.g. https://d1abc.cloudfront.net
    return f"{base.rstrip('/')}{path}" if base else str(request.url_for(path.strip("/")))


DEV_LOGIN_PAGE = """<!doctype html><html><head><meta charset="utf-8"><title>Dev sign-in</title>
<style>body{font-family:system-ui;max-width:420px;margin:80px auto;padding:0 16px}
input,button{font-size:16px;padding:8px;margin-top:8px;width:100%}</style></head><body>
<h2>Dev sign-in</h2><p>Local development only: type any name. Each name gets its own counter.</p>
<form action="/dev-login" method="get"><input name="name" placeholder="alice" required autofocus>
<button>Sign in</button></form></body></html>"""


@router.get("/login")
async def login(request: Request):
    if AUTH_MODE == "dev":
        return HTMLResponse(DEV_LOGIN_PAGE)
    return await oauth.cognito.authorize_redirect(request, _public_url(request, "/callback"))


@router.get("/dev-login")
async def dev_login(request: Request, name: str):
    if AUTH_MODE != "dev":
        return RedirectResponse("/login")
    name = name.strip()[:40] or "anonymous"
    request.session["user"] = {"sub": f"dev:{name.lower()}", "email": f"{name}@dev.local"}
    return RedirectResponse("/", status_code=303)


@router.get("/callback")
async def callback(request: Request):
    # Authlib checks the "state" value, swaps the code for tokens, and verifies
    # the ID token's signature against Cognito's published keys.
    token = await oauth.cognito.authorize_access_token(request)
    claims = token["userinfo"]
    request.session["user"] = {"sub": claims["sub"], "email": claims.get("email", "")}
    return RedirectResponse("/", status_code=303)


@router.get("/logout")
async def logout(request: Request):
    request.session.clear()
    if AUTH_MODE == "dev":
        return RedirectResponse("/", status_code=303)
    # Also end the session on Cognito's side, then come back to our home page.
    query = urlencode({"client_id": os.environ["COGNITO_CLIENT_ID"], "logout_uri": _public_url(request, "/")})
    return RedirectResponse(f"{os.environ['COGNITO_DOMAIN'].rstrip('/')}/logout?{query}", status_code=303)
