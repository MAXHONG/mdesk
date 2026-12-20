"""Verify the expected SDK privacy resources in an actual Apple application bundle.

This tests packaging only. The app's own declarations and the SDKs' statements
must separately be compared with intended use and actual data processing.
"""
from pathlib import Path
import plistlib
import sys


IOS = {
    'Flutter', 'device_info_plus', 'DKImagePickerController', 'DKPhotoGallery',
    'file_picker', 'image_picker_ios', 'package_info_plus', 'SDWebImage',
    'sqflite', 'SwiftyGif', 'url_launcher_ios', 'video_player_avfoundation',
    'path_provider_foundation',
}
MACOS = {'FlutterMacOS', 'sqflite'}


def verify(platform, app):
    if platform not in ('ios', 'macos') or not app.is_dir() or app.suffix != '.app':
        raise SystemExit('Expected ios or macos and an extracted .app')
    frameworks = (app / 'Contents' if platform == 'macos' else app) / 'Frameworks'
    expected = MACOS if platform == 'macos' else IOS
    missing = []
    for name in sorted(expected):
        resources = sorted((frameworks / (name + '.framework')).rglob('PrivacyInfo.xcprivacy'))
        if not resources:
            missing.append(name)
        for path in resources:
            if not path.resolve().is_relative_to(app.resolve()):
                raise SystemExit('Unexpected resource path for ' + name)
            data = plistlib.loads(path.read_bytes())
            if not isinstance(data, dict) or not any(k.startswith('NSPrivacy') for k in data):
                raise SystemExit('Missing privacy declaration for ' + name)
            for key in ('NSPrivacyAccessedAPITypes', 'NSPrivacyCollectedDataTypes',
                        'NSPrivacyTrackingDomains'):
                if key in data and not isinstance(data[key], list):
                    raise SystemExit('Invalid ' + key + ' in ' + name)
            if 'NSPrivacyTracking' in data and type(data['NSPrivacyTracking']) is not bool:
                raise SystemExit('Invalid tracking declaration for ' + name)
    if missing:
        raise SystemExit('Missing SDK privacy resources: ' + ', '.join(missing))
    print(f'{platform}: verified packaged privacy files for {len(expected)} SDKs')


if __name__ == '__main__':
    verify(sys.argv[1], Path(sys.argv[2]))
