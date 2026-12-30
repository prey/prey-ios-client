#!/usr/bin/env python3
"""App Store Connect page for the Prey iOS app. Only previews changes unless you pass --apply."""
import argparse, base64, hashlib, json, os, re, subprocess, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

BUNDLE = 'com.prey'
HOME = Path.home() / '.appstoreconnect'
SETS = {'iphone': 'APP_IPHONE_67', 'ipad': 'APP_IPAD_PRO_3GEN_129'}
SIZES = {'iphone': (1320, 2868), 'ipad': (2064, 2752)}
EDITABLE = {'PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW', 'REJECTED', 'METADATA_REJECTED', 'DEVELOPER_REJECTED'}


def redact(text):
    text = re.sub(r'(https?://[^\s?\'"]+)\?[^\s\'"]+', r'\1?<hidden>', str(text))
    text = re.sub(r'[\w.+-]+@[\w-]+\.[\w.-]+', '<email>', text)
    return re.sub(r'[A-Za-z0-9_+=-]*[A-Za-z0-9]{32,}[A-Za-z0-9_+=-]*', '<hidden>', text)


def out(*parts):
    """Every line this tool prints goes through here: some API fields hold tokens and logins."""
    print(redact(' '.join(map(str, parts))), flush=True)


def fail(text):
    out('STOP:', text)
    sys.exit(1)


def token():
    keys = list((HOME / 'private_keys').glob('AuthKey_*.p8'))
    key_id = os.environ.get('ASC_KEY_ID') or (keys[0].stem.split('_', 1)[1] if len(keys) == 1 else None)
    issuer = os.environ.get('ASC_ISSUER_ID') or ((HOME / 'issuer_id').read_text().strip() if (HOME / 'issuer_id').exists() else None)
    if not key_id or not issuer:
        fail('needs one AuthKey_*.p8 in ~/.appstoreconnect/private_keys and the Issuer ID in ~/.appstoreconnect/issuer_id')
    path = HOME / 'private_keys' / f'AuthKey_{key_id}.p8'
    if path.stat().st_mode & 0o077:
        fail(f'other users can read the key: chmod 600 {path}')
    enc = lambda raw: base64.urlsafe_b64encode(raw).rstrip(b'=')
    now = int(time.time())
    message = enc(json.dumps({'alg': 'ES256', 'kid': key_id, 'typ': 'JWT'}).encode()) + b'.' + \
        enc(json.dumps({'iss': issuer, 'iat': now, 'exp': now + 1100, 'aud': 'appstoreconnect-v1'}).encode())
    der = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', str(path)], input=message, capture_output=True, check=True).stdout
    at, raw = 2, b''  # openssl gives DER; a JWT needs r and s, 32 bytes each
    for _ in range(2):
        size = der[at + 1]
        raw += der[at + 2:at + 2 + size].lstrip(b'\0').rjust(32, b'\0')
        at += 2 + size
    return (message + b'.' + enc(raw)).decode()


TOKEN = None


def api(method, path, body=None):
    global TOKEN
    TOKEN = TOKEN or token()
    request = urllib.request.Request('https://api.appstoreconnect.apple.com' + path, method=method,
                                     data=json.dumps(body).encode() if body else None,
                                     headers={'Authorization': 'Bearer ' + TOKEN, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            raw = response.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as error:
        try:
            details = '; '.join(e.get('detail', '') for e in json.loads(error.read()).get('errors', []))
        except ValueError:
            details = ''
        fail(f'{method} {path.split("?")[0]}: {error.code} {details}')


def get(path):
    return api('GET', path)['data']


def update(kind, item, attributes):
    api('PATCH', f'/v1/{kind}/{item}', {'data': {'type': kind, 'id': item, 'attributes': attributes}})


def app_id():
    return next(a['id'] for a in get(f'/v1/apps?filter[bundleId]={BUNDLE}&fields[apps]=bundleId') if a['attributes']['bundleId'] == BUNDLE)


def versions(app):
    return [(v['id'], v['attributes']['versionString'], v['attributes']['appVersionState'], v['attributes']['releaseType'])
            for v in get(f'/v1/apps/{app}/appStoreVersions?filter[platform]=IOS&limit=5')]


def open_version(app):
    found = [v for v in versions(app) if v[2] in EDITABLE]
    if not found:
        fail('no version can be edited; `status` shows them')
    return found[0]


def localizations(version):
    return get(f'/v1/appStoreVersions/{version}/appStoreVersionLocalizations')


def image_sets(localization):
    return {s['attributes']['screenshotDisplayType']: s['id'] for s in get(f'/v1/appStoreVersionLocalizations/{localization}/appScreenshotSets')}


def images(image_set):
    return get(f'/v1/appScreenshotSets/{image_set}/appScreenshots?limit=50')


def store_versions():
    found = {}
    for country in ('us', 'cl', 'es'):
        url = f'https://itunes.apple.com/lookup?bundleId={BUNDLE}&country={country}&t={int(time.time())}'
        with urllib.request.urlopen(url, timeout=20) as response:
            found[country] = json.load(response)['results'][0]['version']
    return found


def status(_):
    app = app_id()
    out('PUBLIC STORE', store_versions())
    for build in get(f'/v1/builds?filter[app]={app}&sort=-uploadedDate&limit=3'):
        out('BUILD', build['attributes']['version'], build['attributes']['processingState'], build['attributes']['uploadedDate'])
    for item in versions(app):
        out('VERSION', *item[1:])
    for submission in get(f'/v1/reviewSubmissions?filter[app]={app}&limit=3'):
        out('SUBMISSION', submission['attributes']['state'], submission['attributes']['submittedDate'])
    for group in get(f'/v1/apps/{app}/subscriptionGroups'):
        for item in get(f"/v1/subscriptionGroups/{group['id']}/subscriptions"):
            out('SUBSCRIPTION', item['attributes']['productId'], item['attributes']['state'])
    version, name, *_ = next((v for v in versions(app) if v[2] != 'READY_FOR_DISTRIBUTION'), versions(app)[0])
    out('\nPAGE', name)
    for item in localizations(version):
        text = item['attributes']
        out(f"\n[{text['locale']}] What's New:\n{text['whatsNew']}\nDescription:\n{text['description']}")
        for kind, image_set in image_sets(item['id']).items():
            out(' ', kind, [i['attributes']['fileName'] for i in images(image_set)])
    review = get(f'/v1/appStoreVersions/{version}/appStoreReviewDetail')
    if review:
        fields = review['attributes']
        out('\nDEMO LOGIN SET', bool(fields['demoAccountName'] and fields['demoAccountPassword']), f"\nREVIEW NOTES:\n{fields['notes']}")


def live(args):
    found = store_versions()
    state = next((v[2] for v in versions(app_id()) if v[1] == args.version), 'missing')
    out('App Store Connect:', state, '| public store:', found)
    if state != 'READY_FOR_DISTRIBUTION' or set(found.values()) != {args.version}:
        fail(f'{args.version} is NOT live everywhere: do not push its code yet')
    out(args.version, 'is live')


def prepare(args):
    app = app_id()
    version, name, state, _ = open_version(app)
    builds = get(f'/v1/builds?filter[app]={app}&filter[version]={args.build}&filter[preReleaseVersion.version]={args.version}&filter[processingState]=VALID')
    if len(builds) != 1:
        fail(f'build {args.version} ({args.build}) is not ready yet')
    out(f'{name} ({state}) -> {args.version}, build {args.build}')
    if args.apply:
        if name != args.version:
            update('appStoreVersions', version, {'versionString': args.version})
        api('PATCH', f'/v1/appStoreVersions/{version}/relationships/build', {'data': {'type': 'builds', 'id': builds[0]['id']}})


def texts(args):
    version, name, *_ = open_version(app_id())
    folder = Path(args.folder)
    changes = []
    for item in localizations(version):
        for field in ('whatsNew', 'description'):
            file = folder / f"{field}.{item['attributes']['locale']}.txt"
            if file.exists():
                changes.append(('appStoreVersionLocalizations', item['id'], field, item['attributes'][field], file))
    review = get(f'/v1/appStoreVersions/{version}/appStoreReviewDetail')
    if (folder / 'review-notes.txt').exists():
        changes.append(('appStoreReviewDetails', review['id'], 'notes', review['attributes']['notes'], folder / 'review-notes.txt'))
    known = {c[4].name for c in changes}
    unknown = [f.name for f in folder.glob('*.txt') if f.name not in known]
    if unknown or not changes:
        fail(f'nothing to do or unknown files {unknown}; use whatsNew.<locale>.txt, description.<locale>.txt, review-notes.txt')
    for *_, file in changes:
        if redact(file.read_text()) != file.read_text():
            fail(f'{file.name} looks like it has a login, token or email; the demo login has its own fields')
    for kind, item, field, old, file in changes:
        new = file.read_text().strip()
        out(f'\n{name} {file.name}: ' + ('no change' if new == old else f'\n--- now\n{old}\n--- new\n{new}'))
        if args.apply and new != old:
            backup = folder / 'previous'
            backup.mkdir(exist_ok=True)
            if not (backup / file.name).exists():
                (backup / file.name).write_text(old or '')
            update(kind, item, {field: new})
            if get(f'/v1/{kind}/{item}')['attributes'][field] != new:
                fail(f'{file.name} was not saved as written')


def save_backup(image, folder):
    asset = image['attributes']['imageAsset']
    url = asset['templateUrl'].replace('{w}', str(asset['width'])).replace('{h}', str(asset['height'])).replace('{f}', 'png')
    folder.mkdir(parents=True, exist_ok=True)
    file = folder / f"{image['id'][:8]}-{Path(image['attributes']['fileName']).name}"
    with urllib.request.urlopen(url, timeout=60) as response:
        file.write_bytes(response.read())
    if file.stat().st_size < 10_000:
        fail(f'the backup of {file.name} looks broken; nothing was deleted')


def send_image(image_set, file):
    data = file.read_bytes()
    created = api('POST', '/v1/appScreenshots', {'data': {
        'type': 'appScreenshots', 'attributes': {'fileName': file.name, 'fileSize': len(data)},
        'relationships': {'appScreenshotSet': {'data': {'type': 'appScreenshotSets', 'id': image_set}}}}})['data']
    for part in created['attributes']['uploadOperations']:
        request = urllib.request.Request(part['url'], method=part['method'], data=data[part['offset']:part['offset'] + part['length']],
                                         headers={h['name']: h['value'] for h in part['requestHeaders']})
        urllib.request.urlopen(request, timeout=120).read()
    update('appScreenshots', created['id'], {'uploaded': True, 'sourceFileChecksum': hashlib.md5(data).hexdigest()})


def replace_images(args):
    version, name, *_ = open_version(app_id())
    folder, backup = Path(args.folder), Path(args.backup)
    for item in localizations(version):
        locale = item['attributes']['locale']
        existing = image_sets(item['id'])
        wanted = {}
        for device, kind in SETS.items():
            files = sorted((folder / f'{device}-{locale[:2]}').glob('*.png'))
            if not 1 <= len(files) <= 10:
                fail(f'{device}-{locale[:2]} needs 1 to 10 PNG files, it has {len(files)}')
            for file in files:
                header = file.read_bytes()[16:24]
                if (int.from_bytes(header[:4], 'big'), int.from_bytes(header[4:], 'big')) != SIZES[device]:
                    fail(f'{file} must be {SIZES[device]}')
            wanted[kind] = files
        # Sets for other sizes go too: older devices would keep showing the old app instead of the scaled new images.
        for kind in list(wanted) + [k for k in existing if k not in wanted and k.startswith(('APP_IPHONE', 'APP_IPAD'))]:
            files = wanted.get(kind, [])
            sums = [hashlib.md5(f.read_bytes()).hexdigest() for f in files]
            now = images(existing[kind]) if kind in existing else []
            kept = {i['attributes']['sourceFileChecksum'] for i in now} & set(sums)
            old = [i for i in now if i['attributes']['sourceFileChecksum'] not in sums]
            out(f'{name} {locale} {kind}: upload {len(sums) - len(kept)}, keep {len(kept)}, delete {len(old)}')
            if not args.apply or (not old and len(kept) == len(sums)):
                continue
            with ThreadPoolExecutor(4) as pool:
                list(pool.map(lambda i: save_backup(i, backup / locale / kind), old))
            image_set = existing.get(kind) or api('POST', '/v1/appScreenshotSets', {'data': {
                'type': 'appScreenshotSets', 'attributes': {'screenshotDisplayType': kind},
                'relationships': {'appStoreVersionLocalization': {'data': {'type': 'appStoreVersionLocalizations', 'id': item['id']}}}}})['data']['id']
            # Apple allows 10 per set, so make room first only when both don't fit.
            room = max(0, len(now) + len(sums) - len(kept) - 10)
            for image in old[:room]:
                api('DELETE', f"/v1/appScreenshots/{image['id']}")
            for file, checksum in zip(files, sums):
                if checksum not in kept:
                    send_image(image_set, file)
            for _ in range(40):
                new = {i['attributes']['sourceFileChecksum']: i for i in images(image_set) if i['attributes']['sourceFileChecksum'] in sums}
                states = [((i['attributes'].get('assetDeliveryState') or {}).get('state')) for i in new.values()]
                if len(new) == len(sums) and all(s == 'COMPLETE' for s in states):
                    break
                if 'FAILED' in states:
                    fail(f'Apple rejected an image in {locale} {kind}; the remaining old ones are still there')
                time.sleep(5)
            else:
                fail(f'{locale} {kind} is still processing; run it again later')
            for image in old[room:]:
                api('DELETE', f"/v1/appScreenshots/{image['id']}")
            if files:
                api('PATCH', f'/v1/appScreenshotSets/{image_set}/relationships/appScreenshots',
                    {'data': [{'type': 'appScreenshots', 'id': new[s]['id']} for s in sums]})
            else:
                api('DELETE', f'/v1/appScreenshotSets/{image_set}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(required=True)
    commands.add_parser('status', help='read the whole page, builds, reviews and subscriptions').set_defaults(run=status)
    command = commands.add_parser('live', help='fails unless this version is on the public store')
    command.add_argument('version')
    command.set_defaults(run=live)
    command = commands.add_parser('prepare', help='set the version number and build of the open version')
    command.add_argument('version')
    command.add_argument('build')
    command.set_defaults(run=prepare)
    command = commands.add_parser('texts', help="What's New, description and review notes from .txt files")
    command.add_argument('folder')
    command.set_defaults(run=texts)
    command = commands.add_parser('images', help='replace the images with iphone-en, iphone-es, ipad-en and ipad-es')
    command.add_argument('folder')
    command.add_argument('backup')
    command.set_defaults(run=replace_images)
    for name in ('prepare', 'texts', 'images'):
        commands.choices[name].add_argument('--apply', action='store_true', help='make the change; without it, only a preview')
    args = parser.parse_args()
    args.run(args)


if __name__ == '__main__':
    main()
