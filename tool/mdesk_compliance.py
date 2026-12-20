"""Check an audited set of inputs and collect build-specific notices. No network access."""
import csv
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
REPORT = ROOT / 'compliance'
CLIENT = (ROOT / 'flutter/pubspec.yaml').is_file()
ASSETS = ROOT / 'flutter/assets'
NOTICES = ASSETS / 'mdesk_notices.txt' if CLIENT else REPORT / 'THIRD_PARTY_NOTICES.txt'
SEPARATOR = '\n\n===== MDesk notice =====\n\n'
REQUIRED = {'hbb_common', 'native', 'source', 'privacy', 'mainland'}
if CLIENT:
    REQUIRED.update({'attribution', 'mobile'})


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def validate_notice(body):
    text = body.strip().lower()
    require(text and 'todo: add your license here' not in text
            and not re.fullmatch(r'(?:\.\.?/)+(?:licen[cs]e|copying)(?:\.\w+)?', text),
            'Missing license or unresolved license reference')


def inputs():
    paths = ['Cargo.toml', 'Cargo.lock', 'libs/mdesk-net/Cargo.toml',
             'libs/mdesk-net/src/lib.rs', 'compliance/dependencies.tsv',
             NOTICES.relative_to(ROOT).as_posix()]
    if CLIENT:
        paths += ['tool/mdesk_apple_privacy.py', 'flutter/windows/runner/Runner.rc',
                  'LICENCE', 'vcpkg.json', 'flutter/pubspec.yaml', 'flutter/pubspec.lock',
                  '.github/patches/flutter_3.44_pubspec.lock.diff', 'flutter/ios/Podfile.lock',
                  'flutter/macos/Podfile.lock', 'flutter/android/app/build.gradle',
                  'flutter/android/app/src/main/AndroidManifest.xml',
                  'flutter/ios/Runner/Info.plist', 'flutter/macos/Runner/Info.plist',
                  'flutter/assets/mdesk_privacy.txt', 'flutter/assets/mdesk_terms.txt',
                  '.github/workflows/mdesk-mobile.yml', '.github/workflows/mdesk-desktop.yml',
                  'build.py']
        for pattern in ['libs/*/Cargo.toml', 'res/vcpkg/*/portfile.cmake', 'res/vcpkg/*/vcpkg.json']:
            paths += [p.relative_to(ROOT).as_posix() for p in ROOT.glob(pattern)
                      if 'hbb_common' not in p.parts]
    else:
        paths += ['LICENSE', 'docker-classic/Dockerfile.mdesk', 'tool/source_bundle.sh',
                  'docs/operator.md', '.github/workflows/mdesk-ci.yml']
    return {name: sha((ROOT / name).read_bytes().replace(b'\r\n', b'\n')) for name in sorted(set(paths))}


def check():
    expected = json.loads((REPORT / 'inputs.json').read_text(encoding='utf-8'))
    actual = inputs()
    changes = sorted(k for k in set(actual) | set(expected) if actual.get(k) != expected.get(k))
    require(not changes, 'Review changed inputs and regenerate notices: ' + ', '.join(changes))
    rows = list(csv.DictReader((REPORT / 'dependencies.tsv').read_text(encoding='utf-8').splitlines(),
                               delimiter='\t'))
    rev = subprocess.check_output(['git', 'rev-parse', 'HEAD:libs/hbb_common'],
                                  cwd=ROOT, text=True).strip()
    require([item['checksum_or_revision'] for item in rows if item['ecosystem'] == 'submodule']
            == [rev], 'Unexpected hbb_common revision')
    sub = ROOT / 'libs/hbb_common'
    if (sub / '.git').exists():
        checked_out = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=sub, text=True).strip()
        require(checked_out == rev, 'hbb_common checkout does not match the recorded gitlink')
    texts = set()
    for section in NOTICES.read_text(encoding='utf-8').split(SEPARATOR):
        title, body = section.split('\n', 1)
        require(title.strip() and body.strip(), 'Empty notice')
        validate_notice(body)
        texts.add(sha(body.strip().encode()))
    license_text = (ROOT / ('LICENCE' if CLIENT else 'LICENSE')).read_text(encoding='utf-8')
    normalized = '\n'.join(line.rstrip() for line in license_text.splitlines()).strip()
    require(sha(normalized.encode()) in texts, 'Missing AGPL text')
    for row in rows:
        for digest in filter(None, row['notice_sha256'].split(',')):
            require(digest in texts, 'Missing license text for ' + row['name'])
        if row['name'] in {'hwcodec', 'impersonate_system'}:
            require(row['target_or_flutter_sdk'] == 'lock-only', 'Unreviewed optional component')
    require('rustdesk-org/default_net#' not in (ROOT / 'Cargo.lock').read_text(encoding='utf-8'),
            'Unexpected external default_net')
    for name in ['flutter/pubspec.yaml', 'flutter/pubspec.lock',
                 '.github/patches/flutter_3.44_pubspec.lock.diff']:
        require('flutter_gpu_texture_renderer' not in (ROOT / name).read_text(encoding='utf-8'),
                'Unreviewed GPU plugin')
    print(f'{len(rows)} inventory rows and {len(texts)} notice blocks verified')
    return rows


def pending(rows):
    reviews = json.loads((REPORT / 'review.json').read_text(encoding='utf-8'))
    require(set(reviews) == REQUIRED, 'Missing or unexpected review categories')
    missing = []
    for category in sorted(REQUIRED):
        item = reviews[category]
        if item['status'] != 'reviewed':
            missing.append(category)
            continue
        evidence = REPORT / 'evidence' / (category + '.md')
        require(evidence.is_file() and sha(evidence.read_bytes().replace(b'\r\n', b'\n')) == item['evidence_sha256'],
                'Missing or altered review evidence for ' + category)
        require(item['inputs_sha256'] == sha((REPORT / 'inputs.json').read_bytes().replace(b'\r\n', b'\n')),
                'Evidence was reviewed for different inputs')
    for r in rows:
        if r['evidence'] == 'needs-review' and r['target_or_flutter_sdk'] != 'lock-only':
            missing.append(r['name'])
    if CLIENT:
        for filename in ['mdesk_privacy.txt', 'mdesk_terms.txt']:
            if '草案' in (ASSETS / filename).read_text(encoding='utf-8'):
                missing.append(filename)
    return sorted(set(missing))


def prepare():
    # Keep CPU codecs. The optional acceleration toolchain is outside this profile.
    path = ROOT / 'vcpkg.json'
    data = json.loads(path.read_text(encoding='utf-8'))
    data['dependencies'] = [d for d in data['dependencies'] if d['name'] not in {'ffmpeg', 'mfx-dispatch'}]
    data['overrides'] = [d for d in data.get('overrides', []) if d['name'] not in {'ffnvcodec', 'amd-amf'}]
    if not data['overrides']:
        del data['overrides']
    path.write_text(json.dumps(data, indent=2) + '\n', encoding='utf-8')


def native():
    base = Path(os.environ['VCPKG_ROOT']) / 'installed'
    copyrights = sorted(base.glob('*/share/*/copyright'))
    require(copyrights, 'No native license files found')
    with NOTICES.open('a', encoding='utf-8', newline='\n') as dest:
        for file in copyrights:
            package = file.parent.name
            require(package not in {'ffmpeg', 'mfx-dispatch', 'amd-amf', 'ffnvcodec'},
                    'Excluded native dependency found: ' + package)
            require(file.resolve().is_relative_to(base.resolve()), 'Unexpected license path')
            body = file.read_bytes()
            try:
                text = body.decode('utf-8-sig')
            except UnicodeDecodeError:
                text = body.decode('latin-1')
            require(text.strip() and '\x00' not in text and SEPARATOR not in text, 'Bad native notice')
            validate_notice(text)
            dest.write(SEPARATOR + 'vcpkg / ' + package + '\n' + text.strip() + '\n')
    print(f'Added {len(copyrights)} installed native notices')


def main(mode):
    if mode == 'native' and CLIENT:
        return native()
    require(mode in ('check', 'release', 'prepare', 'ci'), 'Unknown mode')
    issues = pending(check())
    print('Pending review: ' + ', '.join(issues) if issues else 'Recorded checks complete')
    if mode == 'release':
        require(not issues, 'Public release held. See compliance/review.json and docs/compliance.md')
    if mode in ('prepare', 'ci'):
        if mode == 'prepare':
            require(CLIENT, 'prepare only applies to the client')
            prepare()
        if 'GITHUB_OUTPUT' in os.environ:
            with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as out:
                print('distributable=' + ('false' if issues else 'true'), file=out)


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else 'check')
