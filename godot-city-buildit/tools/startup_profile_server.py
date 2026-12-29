#!/usr/bin/env python3
"""Static server that mirrors GitHub Pages raw binary and immutable-cache behavior."""
import argparse
import os
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer


class CacheAwareHandler(SimpleHTTPRequestHandler):
    def end_headers(self):
        path = self.path.split("?", 1)[0].lower()
        if path.endswith((".pck", ".wasm", ".js", ".wasm.gz")):
            self.send_header("Cache-Control", "public, max-age=31536000, immutable")
        else:
            self.send_header("Cache-Control", "no-cache")
        super().end_headers()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--directory", default="site")
    parser.add_argument("--port", type=int, default=4174)
    args = parser.parse_args()
    os.chdir(args.directory)
    server = ThreadingHTTPServer(("127.0.0.1", args.port), CacheAwareHandler)
    print(f"[StartupProfileServer] serving {os.getcwd()} on {args.port} with GitHub Pages-style raw assets and immutable cache headers", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
