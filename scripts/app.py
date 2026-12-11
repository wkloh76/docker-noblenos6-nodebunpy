import os
from http.server import HTTPServer, BaseHTTPRequestHandler

try:
    port = int(os.environ.get("PORT") or 0)
except ValueError:
    port = 0
port = port or 3001


class SimpleHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        self.wfile.write(b"Hello from Python Server!")


server = HTTPServer(("", port), SimpleHandler)
print(f"Dummy Server running at http://localhost:{port}")
server.serve_forever()