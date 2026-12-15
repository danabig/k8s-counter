"""JSON logs to standard output.

Containers should log to stdout: Kubernetes keeps those lines on the node
(`kubectl logs`), and on AWS Fluent Bit ships them to CloudWatch. One JSON
object per line makes them easy to search ("all errors from pod X").
"""

import json
import logging
import sys
import time

from .podinfo import pod_info


class JsonFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        info = pod_info()
        line = {
            "time": time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(record.created))
            + f".{int(record.msecs):03d}Z",
            "level": record.levelname.lower(),
            "msg": record.getMessage(),
            "pod": info["pod"],
            "node": info["node"],
            "namespace": info["namespace"],
            "version": info["version"],
        }
        line.update(getattr(record, "fields", {}))
        if record.exc_info:
            line["error"] = self.formatException(record.exc_info)
        return json.dumps(line)


def setup_logging() -> logging.Logger:
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JsonFormatter())
    logger = logging.getLogger("counter")
    logger.handlers = [handler]
    logger.setLevel(logging.INFO)
    logger.propagate = False
    return logger


def log(logger: logging.Logger, msg: str, level: int = logging.INFO, **fields) -> None:
    logger.log(level, msg, extra={"fields": fields})
