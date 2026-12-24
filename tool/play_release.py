#!/usr/bin/env python3
"""Releases a signed app bundle to a Google Play testing track.

Usage: play_release.py BUNDLE NOTES_FILE RELEASE_NAME

Reads the service account key from PLAY_SERVICE_ACCOUNT_JSON and the track from
PLAY_TRACK. Google Play calls its first closed testing track "alpha". It refuses
the production track, so a mistake here can't publish the app to everyone.

It uses only Python and openssl, so no third-party code sees the key.
"""

import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

PACKAGE = 'com.hasanawas.walletwise'
API = os.environ.get('PLAY_API', 'https://androidpublisher.googleapis.com')
SCOPE = 'https://www.googleapis.com/auth/androidpublisher'
MAX_NOTES = 500


class PlayError(Exception):
    pass


def call(method, url, token=None, body=None, content_type='application/json'):
    headers = {'Content-Type': content_type}
    if token:
        headers['Authorization'] = f'Bearer {token}'
    request = urllib.request.Request(url, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=600) as response:
            return json.loads(response.read() or b'{}')
    except urllib.error.HTTPError as error:
        text = error.read().decode(errors='replace')
        try:
            details = json.loads(text)
            message = details.get('error_description') or details['error']['message']
        except (ValueError, KeyError, TypeError, AttributeError):
            message = text[:500]
        raise PlayError(f'Google Play answered {error.code}: {message}') from None
    except OSError as error:
        raise PlayError(f'Could not reach Google Play: {error}') from None


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=')


def sign_in(account):
    """Swaps the service account key for a token that lasts an hour."""
    now = int(time.time())
    claims = {
        'iss': account['client_email'],
        'scope': SCOPE,
        'aud': account['token_uri'],
        'iat': now,
        'exp': now + 3600,
    }
    unsigned = b64(b'{"alg":"RS256","typ":"JWT"}') + b'.' + b64(json.dumps(claims).encode())
    # mkstemp makes a file that only this user can read.
    handle, path = tempfile.mkstemp()
    try:
        with os.fdopen(handle, 'w') as file:
            file.write(account['private_key'])
        signature = subprocess.run(
            ['openssl', 'dgst', '-sha256', '-sign', path],
            input=unsigned, capture_output=True, check=True,
        ).stdout
    except subprocess.CalledProcessError:
        raise PlayError('PLAY_SERVICE_ACCOUNT_JSON does not hold a valid private key.') from None
    finally:
        os.unlink(path)
    form = urllib.parse.urlencode({
        'grant_type': 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        'assertion': (unsigned + b'.' + b64(signature)).decode(),
    }).encode()
    answer = call('POST', account['token_uri'], body=form,
                  content_type='application/x-www-form-urlencoded')
    return answer['access_token']


def read_notes(path):
    notes = Path(path).read_text(encoding='utf-8').strip()
    if not notes:
        raise PlayError(f'{path} is empty.')
    if len(notes) > MAX_NOTES:
        raise PlayError(f'{path} has {len(notes)} characters. Google Play allows {MAX_NOTES}.')
    return notes


def release(token, bundle, notes, name, track):
    """Uploads the bundle, releases it, and returns lines that say what happened."""
    app = f'{API}/androidpublisher/v3/applications/{PACKAGE}'
    edit = f"{app}/edits/{call('POST', f'{app}/edits', token, b'{}')['id']}"

    tracks = [t['track'] for t in call('GET', f'{edit}/tracks', token).get('tracks', [])]
    if track not in tracks:
        raise PlayError(f'There is no track called "{track}". This app has: {", ".join(tracks)}. '
                        'Set the PLAY_TRACK repository variable to one of them.')
    language = call('GET', f'{edit}/details', token)['defaultLanguage']

    upload = edit.replace(f'{API}/', f'{API}/upload/', 1) + '/bundles?uploadType=media'
    code = call('POST', upload, token, Path(bundle).read_bytes(),
                'application/octet-stream')['versionCode']

    def set_status(status):
        call('PUT', f'{edit}/tracks/{urllib.parse.quote(track, safe="")}', token, json.dumps({
            'track': track,
            'releases': [{
                'name': name,
                'versionCodes': [str(code)],
                'status': status,
                'releaseNotes': [{'language': language, 'text': notes}],
            }],
        }).encode())

    def commit():
        """Returns whether Google sends the change for review by itself."""
        try:
            call('POST', f'{edit}:commit', token, b'')
            return True
        except PlayError as error:
            # Google asks for this when a person must send the change for review.
            if 'set the query parameter changesNotSentForReview' not in str(error):
                raise
        call('POST', f'{edit}:commit?changesNotSentForReview=true', token, b'')
        return False

    done = f'{name} (version code {code}) is on the "{track}" track.'
    try:
        set_status('completed')
        sent = commit()
    except PlayError as error:
        # Until Google approves the app once, it only accepts drafts.
        if 'draft app' not in str(error):
            raise
        set_status('draft')
        commit()
        return [done, '::warning::It was saved as a draft, because the app is not published yet. '
                      'Open the release in Play Console, and send it for review there.']
    if not sent:
        return [done, '::warning::Open Publishing overview in Play Console and send the '
                      'changes for review. Google does not do it by itself this time.']
    return [done, 'Testers get it after Google has reviewed it.']


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    bundle, notes_file, name = sys.argv[1:]
    track = os.environ.get('PLAY_TRACK') or 'alpha'
    try:
        if track.split(':')[-1] == 'production':
            raise PlayError('This pipeline only releases to testing tracks.')
        notes = read_notes(notes_file)
        try:
            account = json.loads(os.environ.get('PLAY_SERVICE_ACCOUNT_JSON') or '')
            token = sign_in(account)
        except (ValueError, KeyError, TypeError):
            raise PlayError('PLAY_SERVICE_ACCOUNT_JSON must hold the whole JSON key file of the '
                            'service account.') from None
        print('\n'.join(release(token, bundle, notes, name, track)))
    except PlayError as error:
        sys.exit(f'::error::{error}')


if __name__ == '__main__':
    main()
