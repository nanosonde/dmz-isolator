#!/usr/bin/env bash
# Render, copy to the router, install with automatic rollback, verify, and
# ask whether to keep the result. Runs on your workstation.
# Usage: ./deploy.sh [config.env]
set -euo pipefail
cd "$(dirname "$0")"
CONF="${1:-config.env}"
./render.sh "$CONF" >/dev/null
# shellcheck disable=SC1090
case "$CONF" in /*) . "$CONF" ;; *) . "./$CONF" ;; esac

SSH=(ssh -o ConnectTimeout=10 -o ServerAliveInterval=5 "$ROUTER_SSH")
REMOTE=/tmp/dmz-isolation-new

echo "==> copying rendered files to $ROUTER_SSH:$REMOTE"
tar -C out/router -cf - . | "${SSH[@]}" "rm -rf $REMOTE && mkdir -p $REMOTE && tar -xf - -C $REMOTE"

echo "==> installing (backup + ${ROLLBACK_SECS:-300}s automatic rollback)"
"${SSH[@]}" "ROLLBACK_SECS=${ROLLBACK_SECS:-300} sh $REMOTE/apply.sh"

echo
echo "==> verifying"
sleep 3
if "${SSH[@]}" "sh /etc/dmz-isolation/check.sh"; then verdict="all checks passed"; else verdict="SOME CHECKS FAILED"; fi

echo
echo "Result: $verdict."
read -r -p "Keep the new configuration? Type 'keep' to keep it, anything else rolls back now: " answer
if [ "$answer" = keep ]; then
  "${SSH[@]}" "sh /etc/dmz-isolation/apply.sh keep"
else
  "${SSH[@]}" "sh /etc/dmz-isolation/apply.sh keep >/dev/null; sh /etc/dmz-isolation/apply.sh rollback"
fi
