# Pen Fight dedicated server. UNTESTED: written without access to Docker or a Linux
# export; check every step before relying on it.
#
# 1. In the Godot editor add a "Linux Server" export preset (Linux, x86_64, "Export as
#    dedicated server") writing to server/build/pen-fight-server.x86_64, then:
#      tools/gd.sh --headless --export-release "Linux Server" server/build/pen-fight-server.x86_64
# 2. docker build -t pen-fight-server server/
# 3. docker run --rm -p 7777:7777/udp pen-fight-server
#    One match for a backend (the secret comes from your secret store, never the image):
#      docker run --rm -p 7801:7777/udp -e PENFIGHT_SERVER_SECRET pen-fight-server \
#        --match-id=abc123 --backend-url=http://backend:8000
FROM debian:bookworm-slim
RUN apt-get update \
	&& apt-get install -y --no-install-recommends ca-certificates libfontconfig1 \
	&& rm -rf /var/lib/apt/lists/* \
	&& useradd --system --create-home penfight
WORKDIR /srv/pen-fight
COPY --chown=penfight:penfight build/ serve.sh ./
USER penfight
EXPOSE 7777/udp
ENTRYPOINT ["./serve.sh", "./pen-fight-server.x86_64", "--headless", "--", "--server"]
