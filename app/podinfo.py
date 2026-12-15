"""Who am I? Facts about the pod that is answering this request.

Kubernetes injects these values as environment variables through the
"Downward API" (see k8s/base/deployment.yaml). Outside Kubernetes, for
example under docker compose, we fall back to sensible defaults.
"""

import os
import socket
import time

STARTED_AT = time.time()


def pod_info() -> dict:
    return {
        "pod": os.getenv("POD_NAME", socket.gethostname()),
        "pod_ip": os.getenv("POD_IP", "unknown"),
        "node": os.getenv("NODE_NAME", "not-in-kubernetes"),
        "namespace": os.getenv("POD_NAMESPACE", "none"),
        "environment": os.getenv("APP_ENV", "local"),
        "version": os.getenv("APP_VERSION", "dev"),
        "uptime_seconds": int(time.time() - STARTED_AT),
    }
