#!/usr/bin/env sh
# Portal entry point for the asset_manager managed service.
#
# Rebuilds the Vite app (src-lilak/ -> dist/) on every start, then runs the
# FastAPI backend (backend/main.py: shared per-project storage + static dist),
# so a portal "stop & start" picks up source changes without a manual build.
# The build is NON-FATAL (a failed build serves the existing dist/), but a
# missing python stops the start with a message in service.log — never a static
# server that answers health with 200 and has no /api.
#
# Invoked by data/asset_manager/service.json as: sh portal-serve.sh {port}
# The portal also injects PORTAL_PROJECT / PORTAL_PROJECT_DATA into the env.
set -u

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PORT="${1:-${PORT:-8040}}"
# A sandbox portal (its data root is not this stack's data/) builds into its own
# folder and leaves dist/ alone: dist/ is what the live portal serves.
DIST="$ROOT_DIR/dist"
_stack="${STACK:-$(cd -P "$ROOT_DIR/.." && pwd)}"
if [ -n "${PORTAL_DATA_ROOT:-}" ] && [ "$(cd -P "$PORTAL_DATA_ROOT" 2>/dev/null && pwd)" != "$(cd -P "$_stack/data" 2>/dev/null && pwd)" ]; then
  DIST="$PORTAL_DATA_ROOT/_dist/$(basename "$ROOT_DIR")"
fi

if command -v npm >/dev/null 2>&1; then
  LILAK_UI_PATH="${LILAK_UI_PATH:-$ROOT_DIR/../lilak_ui}" \
    npm --prefix "$ROOT_DIR" run build -- --outDir "$DIST" --emptyOutDir \
    || echo "[portal-serve] build failed; serving existing dist/" >&2
else
  echo "[portal-serve] npm not on PATH; serving existing dist/" >&2
fi
[ -f "$DIST/index.html" ] || DIST="$ROOT_DIR/dist"   # no build of its own yet: serve the live one

# The shared portal venv has fastapi/uvicorn + lilak_portal_auth.
VENV_PY="${ASSET_PYTHON:-${PORTAL_PYTHON:-$ROOT_DIR/../service_manager/.venv/bin/python}}"   # PORTAL_PYTHON: the portal's own python (a native portal, atomx, runs its own venv)
if [ -x "$VENV_PY" ] && [ -f "$ROOT_DIR/backend/main.py" ]; then
  cd "$ROOT_DIR/backend"
  ASSET_DATA_DIR="${PORTAL_PROJECT_DATA:-$ROOT_DIR/data}" \
  ASSET_DIST_DIR="$DIST" \
    exec "$VENV_PY" -m uvicorn main:app --host 127.0.0.1 --port "$PORT"
fi

echo "[portal-serve] no backend python at $VENV_PY (set PORTAL_PYTHON) or no backend/main.py; not starting" >&2
exit 1
