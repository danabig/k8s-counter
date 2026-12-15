"""The counter app: one button, one counter per signed-in user, and a card
showing which pod answered.

Run locally:  uvicorn --factory app.main:create_app --reload
"""

import logging
import os
import time
import uuid
from pathlib import Path

from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import FileResponse, JSONResponse
from starlette.middleware.sessions import SessionMiddleware

from . import auth
from .logs import log, setup_logging
from .podinfo import pod_info
from .store import CounterStore, store_from_env

STATIC = Path(__file__).parent / "static"


def create_app(store: CounterStore | None = None) -> FastAPI:
    logger = setup_logging()
    store = store or store_from_env()
    if os.getenv("CREATE_TABLE") == "true":  # local development only
        store.create_table_if_missing()

    app = FastAPI(title="k8s-counter", docs_url=None, redoc_url=None)

    @app.middleware("http")
    async def request_log(request: Request, call_next):
        # Every request gets an id. The page shows it, so you can find the
        # exact log line for any click in `kubectl logs` or CloudWatch.
        request_id = uuid.uuid4().hex[:12]
        request.state.request_id = request_id
        start = time.perf_counter()
        response = await call_next(request)
        response.headers["X-Request-ID"] = request_id
        response.headers["X-Served-By"] = pod_info()["pod"]
        if os.getenv("CLOSE_CONNECTIONS") == "true":  # see k8s/overlays/local/config.yaml
            response.headers["Connection"] = "close"
        if request.url.path not in ("/healthz", "/readyz"):  # probes are too noisy to log
            user = request.session.get("user") if "session" in request.scope else None
            log(
                logger,
                "request",
                request_id=request_id,
                method=request.method,
                path=request.url.path,
                status=response.status_code,
                duration_ms=round((time.perf_counter() - start) * 1000, 1),
                user_id=user["sub"] if user else None,
            )
        return response

    # Added after the logging middleware, so it runs first and the session
    # is already decoded when request_log reads it.
    app.add_middleware(
        SessionMiddleware,
        secret_key=os.getenv("SESSION_SECRET", "dev-only-not-secret"),
        session_cookie="counter_session",
        same_site="lax",
        https_only=os.getenv("COOKIE_SECURE", "false") == "true",
        max_age=8 * 3600,
    )
    app.include_router(auth.router)

    def require_user(request: Request) -> dict:
        user = auth.current_user(request)
        if not user:
            raise HTTPException(status_code=401, detail="Sign in first")
        return user

    @app.get("/")
    async def index():
        return FileResponse(STATIC / "index.html")

    @app.get("/api/whoami")
    async def whoami(request: Request):
        return {"served_by": pod_info(), "request_id": request.state.request_id}

    @app.get("/api/me")
    async def me(request: Request):
        user = auth.current_user(request)
        return {
            "user": user,
            "count": store.get(user["sub"]) if user else None,
            "auth_mode": auth.AUTH_MODE,
            "served_by": pod_info(),
            "request_id": request.state.request_id,
        }

    @app.post("/api/increment")
    async def increment(request: Request):
        user = require_user(request)
        count = store.increment(user["sub"])
        log(logger, "counter incremented", request_id=request.state.request_id, user_id=user["sub"], count=count)
        return {"count": count, "served_by": pod_info(), "request_id": request.state.request_id}

    # Liveness: "is this process alive?" If it fails, Kubernetes restarts the container.
    @app.get("/healthz")
    async def healthz():
        return {"ok": True}

    # Readiness: "should this pod get traffic?" If it fails, the pod is taken
    # out of the Service until it passes again, but is NOT restarted.
    @app.get("/readyz")
    async def readyz():
        if os.getenv("FORCE_NOT_READY") == "true":  # for the "break readiness" experiment
            return JSONResponse({"ready": False, "reason": "FORCE_NOT_READY"}, status_code=503)
        try:
            store.ping()
        except Exception as exc:
            log(logger, "readiness check failed", level=logging.WARNING, error=str(exc))
            return JSONResponse({"ready": False, "reason": "database unreachable"}, status_code=503)
        return {"ready": True}

    log(logger, "starting", auth_mode=auth.AUTH_MODE, table=store.table.name)
    return app
