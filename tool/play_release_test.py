#!/usr/bin/env python3
"""Runs play_release.py against a stand-in for Google Play."""

import json
import os
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

TOOL = Path(__file__).with_name('play_release.py')
NOTES = TOOL.parent.parent / 'android/play/release-notes.txt'
EDIT = '/androidpublisher/v3/applications/com.hasanawas.walletwise/edits/7'


class FakePlay(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def answer(self):
        server = self.server
        body = self.rfile.read(int(self.headers.get('Content-Length') or 0))
        server.calls.append((self.command, self.path, body))
        code, reply = 200, {}
        if self.path == '/token':
            reply = {'access_token': 'secret-token'}
        elif self.headers.get('Authorization') != 'Bearer secret-token':
            code, reply = 401, {'error': {'message': 'no token'}}
        elif self.path.endswith('/edits'):
            reply = {'id': '7'}
        elif self.path == f'{EDIT}/tracks':
            reply = {'tracks': [{'track': 'production'}, {'track': 'alpha'}]}
        elif self.path == f'{EDIT}/details':
            reply = {'defaultLanguage': 'en-GB'}
        elif self.path.startswith('/upload' + EDIT):
            reply = {'versionCode': 25}
        elif self.path.startswith(f'{EDIT}:commit') and server.refusals:
            code, reply = 400, {'error': {'message': server.refusals.pop(0)}}
        data = json.dumps(reply).encode()
        self.send_response(code)
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    do_GET = do_POST = do_PUT = answer


class PlayReleaseTest(unittest.TestCase):
    def setUp(self):
        self.server = ThreadingHTTPServer(('127.0.0.1', 0), FakePlay)
        self.server.calls, self.server.refusals = [], []
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        self.url = f'http://127.0.0.1:{self.server.server_port}'
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.bundle = Path(folder.name, 'app.aab')
        self.bundle.write_bytes(b'bundle')
        key = subprocess.run(['openssl', 'genpkey', '-algorithm', 'RSA'],
                             capture_output=True, check=True, text=True).stdout
        self.account = json.dumps({'client_email': 'robot@example.com', 'private_key': key,
                                   'token_uri': f'{self.url}/token'})

    def run_tool(self, notes=NOTES, **env):
        return subprocess.run(
            [sys.executable, TOOL, self.bundle, notes, '1.3.0'], capture_output=True, text=True,
            env={**os.environ, 'NO_PROXY': '127.0.0.1', 'no_proxy': '127.0.0.1',
                 'PLAY_API': self.url, 'PLAY_TRACK': '',
                 'PLAY_SERVICE_ACCOUNT_JSON': self.account, **env})

    def releases(self):
        return [json.loads(body)['releases'][0] for method, _, body in self.server.calls
                if method == 'PUT']

    def test_releases_to_closed_testing(self):
        result = self.run_tool()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.releases(), [{
            'name': '1.3.0', 'versionCodes': ['25'], 'status': 'completed',
            'releaseNotes': [{'language': 'en-GB',
                              'text': NOTES.read_text(encoding='utf-8').strip()}],
        }])
        paths = [path for _, path, _ in self.server.calls]
        self.assertIn(f'{EDIT}/tracks/alpha', paths)
        self.assertEqual(paths[-1], f'{EDIT}:commit')
        self.assertIn(b'bundle', [body for _, _, body in self.server.calls])
        self.assertNotIn('secret-token', result.stdout + result.stderr)

    def test_saves_a_draft_while_the_app_is_unpublished(self):
        self.server.refusals = ['Only releases with status draft may be created on draft app.']
        result = self.run_tool()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([r['status'] for r in self.releases()], ['completed', 'draft'])
        self.assertIn('::warning::', result.stdout)

    def test_says_when_a_person_must_send_it_for_review(self):
        self.server.refusals = ['Changes cannot be sent for review automatically. Please set '
                                'the query parameter changesNotSentForReview to true.']
        result = self.run_tool()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.server.calls[-1][1], f'{EDIT}:commit?changesNotSentForReview=true')
        self.assertIn('Publishing overview', result.stdout)

    def test_stops_on_any_other_refusal(self):
        self.server.refusals = ['The caller does not have permission']
        result = self.run_tool()
        self.assertEqual(result.returncode, 1)
        self.assertIn('::error::Google Play answered 400: The caller', result.stderr)

    def test_never_touches_production_or_an_unknown_track(self):
        for track, message in (('production', 'only releases to testing'), ('beta', 'has: ')):
            result = self.run_tool(PLAY_TRACK=track)
            self.assertEqual(result.returncode, 1)
            self.assertIn(message, result.stderr)
        self.assertEqual(self.releases(), [])

    def test_needs_a_key_and_short_notes(self):
        self.assertIn('whole JSON key', self.run_tool(PLAY_SERVICE_ACCOUNT_JSON='').stderr)
        long = self.bundle.with_name('notes.txt')
        long.write_text('a' * 501)
        self.assertIn('allows 500', self.run_tool(notes=long).stderr)
        self.assertEqual(self.server.calls, [])


if __name__ == '__main__':
    unittest.main()
