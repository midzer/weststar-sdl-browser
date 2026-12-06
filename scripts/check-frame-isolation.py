#!/usr/bin/env python3
"""check-frame-isolation.py: frames of another origin are kept apart.

    python3 scripts/check-frame-isolation.py path/to/weststar

Starts an HTTP proxy on 127.0.0.1 that serves the pages of
data/fixtures/frame-isolation/ under any host name, and has the browser
(headless, in a fresh profile, with NS_HTTP_PROXY pointing at the proxy)
load http://page.example/top.html. That page frames one page of its own
origin and one of another, http://frame.example/, which frames a third.
Each reports what it could reach of the others; the page prints every
answer as a PASS or FAIL line beside the value it must have. A frame of
the page's own origin must still reach the page and be reached by it.
Exit status 0 when every line passes, 1 otherwise.
"""
import http.server
import os
import shutil
import subprocess
import sys
import tempfile
import threading

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PAGES = os.path.join(ROOT, 'data', 'fixtures', 'frame-isolation')
HOSTS = ('page.example', 'frame.example')


class Proxy(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        host = (self.headers.get('Host') or '').split(':')[0].lower()
        name = self.path.rsplit('/', 1)[-1].split('?')[0]
        path = os.path.join(PAGES, name)
        if (host not in HOSTS or not self.path.startswith('http://')
                or not name.endswith('.html') or not os.path.isfile(path)):
            self.send_response(404)
            self.send_header('Content-Length', '0')
            self.end_headers()
            return
        with open(path, 'rb') as f:
            body = f.read()
        self.send_response(200)
        self.send_header('Content-Type', 'text/html; charset=utf-8')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        pass


def main():
    if len(sys.argv) != 2:
        sys.exit('usage: check-frame-isolation.py path/to/weststar')
    browser = os.path.abspath(sys.argv[1])
    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Proxy)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    profile = tempfile.mkdtemp(prefix='weststar-frame-isolation-')
    try:
        env = dict(os.environ)
        for var in ('XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_CACHE_HOME',
                    'XDG_RUNTIME_DIR'):
            path = os.path.join(profile, var.lower())
            os.makedirs(path)
            env[var] = path
        env['HOME'] = profile
        env['NS_HTTP_PROXY'] = 'http://127.0.0.1:%d' % server.server_address[1]
        env['NS_ALLOW_ROOT'] = '1'
        out = subprocess.run(
            [browser, '--headless', '--dump=text', '--settle-ms=4000',
             'http://page.example/top.html'],
            env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            timeout=120).stdout.decode('utf-8', 'replace')
    finally:
        shutil.rmtree(profile, ignore_errors=True)
        server.shutdown()
    lines = [line.strip() for line in out.splitlines()]
    results = [line for line in lines if line.startswith(('PASS ', 'FAIL '))]
    print('\n'.join(results))
    if 'END' not in lines:
        print('FAIL the page did not finish:\n%s' % out)
        return 1
    failures = sum(1 for line in results if line.startswith('FAIL '))
    if failures or not results:
        print('%d failures' % failures)
        return 1
    print('all as expected')
    return 0


if __name__ == '__main__':
    sys.exit(main())
