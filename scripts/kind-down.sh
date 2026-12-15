#!/usr/bin/env bash
# Delete the local cluster and everything in it.
set -euo pipefail
kind delete cluster --name counter
