#!/usr/bin/env python3
"""Static server that mirrors GitHub Pages gzip and cache headers for startup profiling."""
import argparse
import gzip
import os
import threading
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer


class CacheAwareHandler(SimpleHTTPRequestHandler):
    def end_headers(self):
        path = self.path.split("?", 1)[0].lower()
        if path.endswith((".pck", ".wasm", ".js")):
            self.send_header("Cache-Control", "public, max-age=31536000, immutable")
        else:
            self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def do_GET(self):
        path = self.translate_path(self.path)
        accepts_gzip = "gzip" in self.headers.get("Accept-Encoding", "").lower()
        if accepts_gzip and path.lower().endswith((".pck", ".wasm", ".js")) and os.path.isfile(path):
            with self.server.gzip_lock:
                compressed = self.server.gzip_cache.get(path)
                if compressed is None:
                    with open(path, "rb") as source:
                        compressed = gzip.compress(source.read(), compresslevel=6, mtime=0)
                    self.server.gzip_cache[path] = compressed
            self.send_response(200)
            self.send_header("Content-type", self.guess_type(path))
            self.send_header("Content-Encoding", "gzip")
            self.send_header("Vary", "Accept-Encoding")
            self.send_header("Content-Length", str(len(compressed)))
            self.send_header("Last-Modified", self.date_time_string(os.path.getmtime(path)))
            self.end_headers()
            self.wfile.write(compressed)
            return
        super().do_GET()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--directory", default="site")
    parser.add_argument("--port", type=int, default=4174)
    args = parser.parse_args()
    os.chdir(args.directory)
    server = ThreadingHTTPServer(("127.0.0.1", args.port), CacheAwareHandler)
    server.gzip_cache = {}
    server.gzip_lock = threading.Lock()
    print(f"[StartupProfileServer] serving {os.getcwd()} on {args.port} with gzip + immutable payload caching", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
