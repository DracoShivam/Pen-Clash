# Pen Fight dedicated server, one match server per container. Built and run locally on
# 127.0.0.1 only; never published. Build context is the repository root:
#   tools/export.sh "Linux Server" release           -> build/server/        (x86_64)
#   tools/export.sh "Linux Server (arm64)" release   -> build/server-arm64/  (Apple Silicon)
#   docker build -f server/Dockerfile --build-arg EXPORT_DIR=build/server-arm64 -t penfight-server:local .
#   docker run --rm -p 127.0.0.1:7777:7777/udp penfight-server:local
# For x86_64 leave EXPORT_DIR out and add --platform linux/amd64 to build and run.
# One match for a backend (the secret comes from your secret store, never the image):
#   docker run --rm -p 127.0.0.1:7801:7777/udp -e PENFIGHT_SERVER_SECRET penfight-server:local \
#     --match-id=abc123 --backend-url=http://backend:8000
FROM debian:bookworm-slim
ARG EXPORT_DIR=build/server
RUN apt-get update \
	&& apt-get install -y --no-install-recommends ca-certificates libfontconfig1 \
	&& rm -rf /var/lib/apt/lists/* \
	&& useradd --system --create-home penfight
WORKDIR /srv/pen-fight
COPY --chown=penfight:penfight ${EXPORT_DIR}/ server/serve.sh ./
# The binary is named after its architecture; give it one name for the entry point.
# Godot looks for <binary name>.pck next to it.
RUN mv penfight_server.x86_64 penfight_server 2>/dev/null || mv penfight_server.arm64 penfight_server
USER penfight
EXPOSE 7777/udp
# Release builds buffer stdout, which would hide the log from "docker logs"; stdbuf writes
# every line at once.
ENTRYPOINT ["./serve.sh", "stdbuf", "-oL", "./penfight_server", "--headless", "--", "--server"]
