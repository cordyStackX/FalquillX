#!/usr/bin/env sh
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
OUTPUT_FILE="$ROOT_DIR/docker-compose.nextjs.yml"
FORCE=0
ACTION=generate

usage() {
  cat <<'USAGE'
Usage: ./create-nextjs-override.sh [dev|build|start|stop|logs|generate] [--output FILE] [--force]

Creates a Docker Compose override for the Next.js app in ./nextjs-app.
With no action, it writes ./docker-compose.nextjs.yml without replacing an existing file.

Run the app directly through this helper:
  ./create-nextjs-override.sh dev     # pnpm run dev, available at localhost:3001
  ./create-nextjs-override.sh build   # pnpm run build
  ./create-nextjs-override.sh start   # pnpm run start
  ./create-nextjs-override.sh stop
  ./create-nextjs-override.sh logs

Set NEXTJS_PORT to change the host port. Use --force to regenerate the Compose file.

USAGE
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    dev|build|start|stop|logs|generate)
      ACTION=$1
      shift
      ;;
    -o|--output)
      if [ "$#" -lt 2 ]; then
        echo "Missing path after $1" >&2
        exit 2
      fi
      OUTPUT_FILE=$2
      case "$OUTPUT_FILE" in
        /*) ;;
        *) OUTPUT_FILE="$ROOT_DIR/$OUTPUT_FILE" ;;
      esac
      shift 2
      ;;
    --force)
      FORCE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ ! -f "$ROOT_DIR/nextjs-app/package.json" ]; then
  echo "Could not find nextjs-app/package.json next to this script." >&2
  exit 1
fi

if [ "$ACTION" = generate ] || [ "$FORCE" -eq 1 ] || [ ! -e "$OUTPUT_FILE" ]; then
  if [ -e "$OUTPUT_FILE" ] && [ "$FORCE" -ne 1 ]; then
    echo "Refusing to replace existing file: $OUTPUT_FILE" >&2
    echo "Pass --force to overwrite it." >&2
    exit 1
  fi

  cat > "$OUTPUT_FILE" <<'COMPOSE'
services:
  nextjs-app:
    image: node:22-alpine
    container_name: falquill-nextjs
    working_dir: /app
    command: >-
      sh -c "corepack enable && pnpm install --frozen-lockfile && if [ \"${NEXTJS_SCRIPT:-dev}\" = dev ]; then pnpm run dev --hostname 0.0.0.0; else pnpm run ${NEXTJS_SCRIPT:-dev}; fi"
    ports:
      - "${NEXTJS_PORT:-3001}:3000"
    environment:
      NEXT_TELEMETRY_DISABLED: "1"
      HOSTNAME: "0.0.0.0"
    volumes:
      - ./nextjs-app:/app
      - nextjs_node_modules:/app/node_modules
      - nextjs_build:/app/.next

volumes:
  nextjs_node_modules:
  nextjs_build:
COMPOSE

  echo "Created $OUTPUT_FILE"
fi

if [ "$ACTION" = generate ]; then
  exit 0
fi

case "$ACTION" in
  dev|start)
    NEXTJS_SCRIPT=$ACTION docker compose -f "$ROOT_DIR/docker-compose.yml" -f "$OUTPUT_FILE" up -d nextjs-app
    ;;
  build)
    NEXTJS_SCRIPT=build docker compose -f "$ROOT_DIR/docker-compose.yml" -f "$OUTPUT_FILE" run --rm nextjs-app
    ;;
  stop)
    docker compose -f "$ROOT_DIR/docker-compose.yml" -f "$OUTPUT_FILE" stop nextjs-app
    ;;
  logs)
    docker compose -f "$ROOT_DIR/docker-compose.yml" -f "$OUTPUT_FILE" logs -f nextjs-app
    ;;
esac
