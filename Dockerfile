# Ladybug extension image: digest is the one upstream's v1.6.12 Dockerfile pins (unchanged since v1.6.8; read from the v1.6.12 tag, 2026-12-09); it carries the v0.22.0 JSON extension that ladybug 0.22.3 requests.
FROM ghcr.io/ladybugdb/extension-repo@sha256:2ab4c9473d4152ccd40effcc185cab699ab4c2716065854a9823ce3d61afc582 AS ladybug-extensions
RUN mkdir -p /bundle && cd /usr/share/nginx/html && \
    for f in v*/linux_*/json/libjson.lbug_extension; do \
        d="/bundle/${f%/json/libjson.lbug_extension}"; \
        mkdir -p "$d" && cp "$f" "$d/libjson.lbug_extension"; \
    done

FROM ghcr.io/astral-sh/uv:0.12.22@sha256:f513a91fc62fe7c17567eee97230dd198e43edb8a9fbecca843714a4358fe1bc AS uvbin

FROM docker.io/cloudron/base:6.0.2@sha256:3b2c72e405f6e04abd52d22fc285e08710df9e6bdaef3c1850b0c27f00d5bc7b AS src
WORKDIR /src
RUN git init && git remote add origin https://github.com/topoteretes/cognee.git && git fetch --depth 1 origin ceca6179974e606842d07c1c8f3d09a676303f78 && git checkout FETCH_HEAD \
    # Upstream's offline benchmark reference results (about 6 MB, 58 files) are not used by the running server and are left out
    # of the image: one of them contains incidental text that the release secret scan flags. The test makes this loud if upstream moves them.
 && rm -rf cognee/eval_framework/*/report_artifacts \
 && test -z "$(find . -path '*report_artifacts*' -type f | head -1)"

# Official Node.js 22.24.0 (security release 2026-12-07) from nodejs.org, checked against the release's SHASUMS256.txt,
# whose signature was verified with the Node release keys (estate evidence). Same paths as the official Docker image.
FROM docker.io/cloudron/base:6.0.2@sha256:3b2c72e405f6e04abd52d22fc285e08710df9e6bdaef3c1850b0c27f00d5bc7b AS ui
ARG NODE_VERSION=22.24.0
ARG NODE_SHA256=d97f6cf3dcda8aac8401ffc168b0e6b6debb387a10816752e40e4bc88de33fa2
RUN set -eux; curl -fsSL -o /tmp/node.tar.xz "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz"; \
    echo "${NODE_SHA256}  /tmp/node.tar.xz" | sha256sum -c -; \
    tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 --no-same-owner; rm /tmp/node.tar.xz; \
    /usr/local/bin/node --version
COPY --from=src /src/cognee-frontend /ui
WORKDIR /ui
ENV NEXT_PUBLIC_IS_CLOUD_ENVIRONMENT=false NEXT_TELEMETRY_DISABLED=1
RUN npm ci && npm run build

FROM docker.io/cloudron/base:6.0.2@sha256:3b2c72e405f6e04abd52d22fc285e08710df9e6bdaef3c1850b0c27f00d5bc7b AS py
RUN apt-get update && apt-get install -y build-essential gcc clang cmake libpq-dev && rm -rf /var/lib/apt/lists/*
COPY --from=uvbin /uv /uvx /usr/local/bin/.
ENV UV_PYTHON_INSTALL_DIR=/app/code/python UV_PROJECT_ENVIRONMENT=/app/code/.venv UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy
WORKDIR /app/code
RUN uv python install 3.12
COPY --from=src /src/README.md /src/pyproject.toml /src/uv.lock /app/code/
RUN uv sync --python 3.12 --extra debug --extra aws --extra api --extra postgres --extra neo4j --extra llama-index --extra dlt --extra ollama --extra mistral --extra groq --extra anthropic --extra tracing --frozen --no-install-project --no-dev --no-editable
COPY --from=src /src/cognee /app/code/cognee
COPY --from=src /src/cognee_db_workers /app/code/cognee_db_workers
COPY --from=src /src/kuzu /app/code/kuzu
COPY --from=ladybug-extensions /bundle/ /app/code/cognee_db_workers/ladybug_extensions/
RUN uv sync --python 3.12 --extra debug --extra aws --extra api --extra postgres --extra neo4j --extra llama-index --extra dlt --extra ollama --extra mistral --extra groq --extra anthropic --extra tracing --frozen --no-dev --no-editable
RUN /app/code/.venv/bin/python -m cognee.tasks.graph.gliner_demo.install
# Upstream's test suite and its fixtures are not needed at runtime (11 MB).
RUN rm -rf /app/code/cognee/tests

FROM docker.io/cloudron/base:6.0.2@sha256:3b2c72e405f6e04abd52d22fc285e08710df9e6bdaef3c1850b0c27f00d5bc7b
COPY --from=py /app/code /app/code
COPY --from=ui /ui/.next/standalone /app/code/ui
COPY --from=ui /ui/.next/static /app/code/ui/.next/static
COPY --from=ui /ui/public /app/code/ui/public
COPY --from=ui /usr/local/bin/node /app/code/node/bin/node
RUN rm -rf /app/code/ui/.next/cache && ln -s /run/ui-cache /app/code/ui/.next/cache
COPY nginx.conf supervisord.conf start.sh run-backend.sh run-ui.sh set-admin-email.sh /app/code/
COPY bin/lancedb-maintain.py bin/embedding-default.py /app/code/bin/
RUN chmod 755 /app/code/start.sh /app/code/run-backend.sh /app/code/run-ui.sh /app/code/set-admin-email.sh /app/code/bin/lancedb-maintain.py /app/code/bin/embedding-default.py
ENV PYTHONPATH=/app/code UV_PYTHON_DOWNLOADS=never
CMD ["/app/code/start.sh"]
