"""Stand-in for the backend in net_selftest.sh: accepts one signed match result on
127.0.0.1, checks its signature, prints it and exits. The first request is answered with
503 on purpose, to prove the game server retries. Modes: ok (default), slow (answers after
3 s, no 503), refuse (always 409).
Usage: PENFIGHT_SERVER_SECRET=... python3 backend_stub.py <port> [mode]
       PENFIGHT_SERVER_SECRET=... python3 backend_stub.py ticket <match_id> <player_id> <seat>
"""
import hashlib
import hmac
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

SECRET = os.environ["PENFIGHT_SERVER_SECRET"].encode()
TICKET_LIFETIME_S = 600
SLOW_ANSWER_S = 3
MODE = sys.argv[2] if len(sys.argv) == 3 else "ok"


def sign(data: bytes) -> str:
    return hmac.new(SECRET, data, hashlib.sha256).hexdigest()


class Handler(BaseHTTPRequestHandler):
    requests_seen = 0
    accepted = False

    def do_POST(self) -> None:
        Handler.requests_seen += 1
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if MODE == "slow":
            time.sleep(SLOW_ANSWER_S)
        if MODE == "refuse":
            status = 409
        elif Handler.requests_seen == 1 and MODE == "ok":
            status = 503
        elif hmac.compare_digest(sign(body), self.headers.get("X-Signature", "")):
            status = 200
            Handler.accepted = True
            print("RESULT_OK", self.path, body.decode(), flush=True)
        else:
            status = 401
            print("RESULT_BAD_SIGNATURE", flush=True)
        self.send_response(status)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *_args: object) -> None:
        pass


if sys.argv[1] == "ticket":
    match_id, player_id, seat = sys.argv[2:5]
    expires = int(time.time()) + TICKET_LIFETIME_S
    print(f"{expires}.{sign(f'{match_id}|{player_id}|{seat}|{expires}'.encode())}")
else:
    server = HTTPServer(("127.0.0.1", int(sys.argv[1])), Handler)
    while not Handler.accepted:
        server.handle_request()
