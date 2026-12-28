#!/usr/bin/env python3
"""Offline structural checks, not a substitute for Swift type checking or xcodebuild.

Cloud execution uses stdlib only. A strict parser covers the YAML subset used here;
if PyYAML is installed, its independent parser is also run (BaseLoader preserves 'on').
"""
import base64
import binascii
import json
import os
from pathlib import Path
import plistlib
import re
import struct
import sys
import zipfile
import io
import zlib

ROOT = Path(__file__).resolve().parents[1]
CHECKS = 0


def require(condition, message):
    global CHECKS
    CHECKS += 1
    if not condition:
        raise ValueError(message)


def text(name):
    return (ROOT / name).read_text(encoding='utf-8')


def yaml_subset(source):
    """Parse only indentation maps/lists, scalar values, flow lists and | blocks.

    Reject unsupported syntax rather than accepting it as valid YAML. Build files
    intentionally stay in this small subset so a clean runner needs no pip install.
    """
    rows = []
    for number, raw in enumerate(source.splitlines(), 1):
        if not raw.strip() or raw.lstrip().startswith('#'):
            continue
        if '\t' in raw:
            raise ValueError(f'YAML tab at {number}')
        indent = len(raw) - len(raw.lstrip())
        rows.append((indent, raw.strip(), number, raw))

    def scalar(value):
        if value.startswith('"'):
            return json.loads(value)
        if value.startswith("'"):
            require(value.endswith("'"), 'YAML unterminated single quote')
            return value[1:-1].replace("''", "'")
        if value.startswith('['):
            require(value.endswith(']'), 'YAML invalid flow sequence')
            return [scalar(x.strip()) for x in value[1:-1].split(',') if x.strip()]
        require(not value.startswith(('{', '&', '*', '!', '>', '- ')), 'YAML unsupported scalar')
        require(': ' not in value, 'YAML unquoted colon')
        return value

    def field(value):
        match = re.fullmatch(r'([A-Za-z_][A-Za-z0-9_.-]*):(?:\s+(.*))?', value)
        require(match is not None, 'YAML invalid mapping: ' + value)
        return match.group(1), match.group(2) or ''

    def value_after(i, parent, value):
        if value == '|':
            end = i + 1
            while end < len(rows) and rows[end][0] > parent:
                end += 1
            require(end > i + 1, 'YAML empty script block')
            return '\n'.join(row[3] for row in rows[i+1:end]), end
        if value:
            return scalar(value), i + 1
        if i + 1 < len(rows) and rows[i + 1][0] > parent:
            return node(i + 1, rows[i + 1][0])
        return None, i + 1

    def mapping(i, indent, initial=None):
        result = {} if initial is None else initial
        while i < len(rows) and rows[i][0] == indent and not rows[i][1].startswith('- '):
            key, value = field(rows[i][1])
            require(key not in result, 'YAML duplicate key ' + key)
            result[key], i = value_after(i, indent, value)
        return result, i

    def node(i, indent):
        if not rows[i][1].startswith('- '):
            return mapping(i, indent)
        result = []
        while i < len(rows) and rows[i][0] == indent and rows[i][1].startswith('- '):
            rest = rows[i][1][2:]
            if re.match(r'^[A-Za-z_][A-Za-z0-9_.-]*:', rest):
                key, value = field(rest)
                first, i = value_after(i, indent + 2, value)
                item, i = mapping(i, indent + 2, {key: first})
            else:
                item, i = scalar(rest), i + 1
            result.append(item)
        return result, i

    require(bool(rows), 'Empty YAML')
    result, consumed = node(0, 0)
    require(consumed == len(rows), 'YAML unexpected indentation or unparsed input')
    return result


def strings(name):
    source = text(name)
    pattern = re.compile(r'\s*("(?:[^"\\]|\\.)*")\s*=\s*("(?:[^"\\]|\\.)*")\s*;', re.S)
    values = {}
    pos = 0
    for match in pattern.finditer(source):
        require(not source[pos:match.start()].strip(), name + ': invalid syntax')
        key, value = json.loads(match[1]), json.loads(match[2])
        require(key not in values, name + ': duplicate ' + key)
        values[key] = value
        pos = match.end()
    require(not source[pos:].strip(), name + ': trailing syntax')
    return values


def stripped_swift(source):
    # Preserve line counts while removing comments and ordinary/raw string contents.
    result = []
    i = 0
    while i < len(source):
        if source.startswith('//', i):
            end = source.find('\n', i)
            i = len(source) if end < 0 else end
            continue
        if source.startswith('/*', i):
            depth = 1; i += 2
            while i < len(source) and depth:
                if source.startswith('/*', i): depth += 1; i += 2
                elif source.startswith('*/', i): depth -= 1; i += 2
                else:
                    if source[i] == '\n': result.append('\n')
                    i += 1
            require(depth == 0, 'Unclosed Swift comment')
            continue
        match = re.match(r'(#{0,8})("""|")', source[i:])
        if match:
            hashes, quote = match.groups(); i += len(match[0]); ending = quote + hashes
            while i < len(source):
                if source.startswith('\\' + hashes, i):
                    i += 2 + len(hashes); continue
                if source.startswith(ending, i):
                    i += len(ending); break
                if source[i] == '\n': result.append('\n')
                i += 1
            else: raise ValueError('Unclosed Swift string')
            result.append('0')
            continue
        result.append(source[i]); i += 1
    return ''.join(result)


def check_swift(path):
    source = path.read_text(encoding='utf-8')
    clean = stripped_swift(source)
    stack = []
    for c in clean:
        if c in '([{': stack.append(c)
        elif c in ')]}':
            require(stack and stack.pop() == {')': '(', ']': '[', '}': '{'}[c], f'{path.name}: bracket mismatch')
    require(not stack, f'{path.name}: unclosed brackets')
    forbidden = [r'@Observable\b', r'\bimport SwiftData\b', r'\bContentUnavailableView\b', r'\bcontainerRelativeFrame\s*\(', r'\bscrollPosition\s*\(', r'\bsensoryFeedback\s*\(', r'\bMeshGradient\b', r'\bphaseAnimator\s*\(', r'\.onChange\([^\n]*\)\s*\{\s*\w+\s*,\s*\w+\s+in']
    for pattern in forbidden:
        require(not re.search(pattern, clean), f'{path.name}: post-iOS16 API {pattern}')
    require('URLSession' not in clean and 'NWConnection' not in clean and 'WKWebView' not in clean, path.name + ': Stage 0/1 network code')
    if path.parent.name == 'Core':
        require(not re.search(r'import\s+(UIKit|SwiftUI|PDFKit|ImageIO|CoreText|Combine)\b', clean), path.name + ': UI framework in core')
    return source, clean


def main():
    required = ['README.md', 'LICENSE', 'NOTICE', '.gitattributes', '.gitignore', 'project.yml', 'Package.swift', 'codemagic.yaml', '.github/workflows/ios-unsigned-ipa.yml', 'Config/Info.plist', 'Resources/PrivacyInfo.xcprivacy']
    groups = {
        'Core': 'ReaderRules AutoTurnMachine SpreadLayout LibraryModels ChapterParser TextDecoder ComicInfoParser ZIPReader DiagnosticReport ProbeFixtures',
        'App': 'LocalViewerReaderApp AppModel',
        'App/Library': 'LibraryStore DocumentPicker LibraryView TrashView ThumbnailService',
        'App/Reader': 'ReaderScreen ReaderSession ReaderCanvas ReaderGestures AutoTurnDriver SpeedPanel ImagePageSource PDFPageSource TextPageSource TextPaginator ContentsView',
        'App/Settings': 'ReaderPreferences SettingsView DiagnosticsService DiagnosticsView',
        'Tests/ReaderCoreTests': 'ReaderRulesTests GestureTests DocumentTests ArchiveTests PrivacyTests'
    }
    required += [f'{folder}/{name}.swift' for folder, names in groups.items() for name in names.split()]
    for name in required: require((ROOT / name).is_file(), 'Missing ' + name)
    print('PASS required file structure')

    parsed = {}
    for name in ['project.yml', 'codemagic.yaml', '.github/workflows/ios-unsigned-ipa.yml']:
        parsed[name] = yaml_subset(text(name))
        try: import yaml
        except ImportError: pass
        else:
            independent = yaml.load(text(name), Loader=yaml.BaseLoader)
            require(isinstance(independent, dict) and independent.keys() == parsed[name].keys(), name + ': independent YAML parser mismatch')
    project = parsed['project.yml']; settings = project['settings']['base']
    require(project['name'] == 'LocalViewerReader', 'Project name')
    for key, expected in {'SWIFT_VERSION': '5.0', 'SWIFT_STRICT_CONCURRENCY': 'minimal', 'IPHONEOS_DEPLOYMENT_TARGET': '16.0', 'MARKETING_VERSION': '1.0.0', 'CURRENT_PROJECT_VERSION': '1', 'TARGETED_DEVICE_FAMILY': '1,2'}.items(): require(settings[key] == expected, key)
    target = project['targets']['LocalViewerReader']
    require([x['path'] for x in target['sources']] == ['App', 'Core', 'Resources'], 'Target file membership')
    require(target['settings']['base']['PRODUCT_BUNDLE_IDENTIFIER'] == 'moe.tarsin.localviewer.ios', 'Bundle ID')
    require(target['settings']['base']['GENERATE_INFOPLIST_FILE'] == 'NO', 'Generated plist conflict')
    actions = parsed['.github/workflows/ios-unsigned-ipa.yml']
    require(actions['on']['push']['branches'] == ['ios-custom'] and 'workflow_dispatch' in actions['on'], 'Workflow triggers')
    require(actions['jobs']['ipa']['runs-on'] == 'macos-15', 'GitHub runner')
    require(parsed['codemagic.yaml']['workflows']['ios-unsigned-ipa']['environment']['xcode'] == '16.4', 'Codemagic Xcode')
    print('PASS YAML syntax, target ownership, iOS16 / Swift5 settings and dual-cloud triggers')

    for name in ['Config/Info.plist', 'Resources/PrivacyInfo.xcprivacy']:
        plist = plistlib.loads((ROOT / name).read_bytes())
        require(isinstance(plist, dict), 'Plist root')
    info = plistlib.loads((ROOT / 'Config/Info.plist').read_bytes())
    require(info['LVReaderRulesVersion'] == '1.14.28.1', 'Rules baseline')
    require(info['CFBundleIdentifier'] == '$(PRODUCT_BUNDLE_IDENTIFIER)', 'Info bundle ID')
    require('moe.tarsin.localviewer.cbz' in info['CFBundleDocumentTypes'][0]['LSItemContentTypes'], 'CBZ registration')
    require(not any('UsageDescription' in key for key in info), 'Unexpected permission prompt')
    privacy = plistlib.loads((ROOT / 'Resources/PrivacyInfo.xcprivacy').read_bytes())
    require(privacy['NSPrivacyCollectedDataTypes'] == [] and privacy['NSPrivacyTracking'] is False, 'Privacy declaration')
    for path in (ROOT / 'Resources').rglob('*.json'): json.loads(path.read_text(encoding='utf-8'))
    icon = (ROOT / 'Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png').read_bytes()
    require(icon[:8] == b'\x89PNG\r\n\x1a\n', 'Icon PNG signature')
    require(struct.unpack('>IIBBBBB', icon[16:29]) == (1024, 1024, 8, 2, 0, 0, 0), 'Icon RGB dimensions/alpha')
    cursor = 8; compressed = bytearray()
    while cursor < len(icon):
        n = struct.unpack('>I', icon[cursor:cursor+4])[0]; kind = icon[cursor+4:cursor+8]; data = icon[cursor+8:cursor+8+n]
        require(zlib.crc32(kind+data) == struct.unpack('>I', icon[cursor+8+n:cursor+12+n])[0], 'PNG chunk CRC')
        if kind == b'IDAT': compressed.extend(data)
        cursor += n + 12
    require(len(zlib.decompress(compressed)) == 1024 * (1 + 1024 * 3), 'PNG decoded size')
    print('PASS plist / privacy XML, asset JSON and real RGB 1024x1024 PNG')

    en, zh = strings('Resources/en.lproj/Localizable.strings'), strings('Resources/zh-Hans.lproj/Localizable.strings')
    require(en.keys() == zh.keys(), 'Bilingual key mismatch')
    for key in en:
        require(re.findall(r'%(?:\d+\$)?[@diufsg]', en[key]) == re.findall(r'%(?:\d+\$)?[@diufsg]', zh[key]), 'Format mismatch ' + key)
        require('???' not in zh[key], 'Encoding corruption ' + key)
    for key, a, b in [('reader_auto_turn_scroll', 'Scroll mode', '滚动模式'), ('reader_auto_turn_page', 'Page mode', '翻页模式'), ('reader_auto_turn_expand', 'Expand speed control', '展开调速面板'), ('reader_auto_turn_line', 'By line', '按行滚动'), ('reader_auto_turn_page_scroll', 'By page', '按页滚动')]:
        require(en[key] == a and zh[key] == b, 'Exact reader copy ' + key)
    print(f'PASS {len(en)} bilingual keys, placeholders and five exact reading labels')

    swift_files = sorted(list((ROOT / 'Core').glob('*.swift')) + list((ROOT / 'App').rglob('*.swift')) + list((ROOT / 'Tests').rglob('*.swift')))
    sources = [check_swift(path) for path in swift_files]
    require(sum(source.count('@main') for source, _ in sources) == 1, 'Unique app entry')
    package = text('Package.swift')
    require(package.startswith('// swift-tools-version: 5.9'), 'Swift package tools')
    require('.package(' not in package and '.v5' in package and 'path: "Core"' in package, 'Zero runtime dependencies')
    preferences = text('App/Settings/ReaderPreferences.swift')
    for key in ['reader_auto_turn_position', 'image_auto_turn_mode', 'ebook_auto_turn_mode', 'reader_double_tap_action', 'reader_fast_tap', 'pref_double_tap_to_zoom', 'pref_press_hold_zoom', 'pref_last_press_hold_zoom', 'pref_press_hold_zoom_toggle', 'pref_default_reading_mode_key', 'pref_dual_page_landscape', 'pref_landscape_cover_mode', 'pref_dual_page_gap', 'pref_webtoon_landscape_mode', 'pref_pdf_webtoon_landscape_mode', 'pref_webtoon_rtl', 'pref_ebook_charset', 'pref_ebook_font_size', 'pref_ebook_line_height']:
        require('"' + key + '"' in preferences, 'Stable preference ' + key)
    rules = text('Core/ReaderRules.swift')
    require('case scroll = 1, page = 2' in rules and 'floor(clamp(position) * 10_000 + 0.5)' in rules, 'Mode values / Kotlin rounding')
    all_source = '\n'.join(source for source, _ in sources)
    require('compression_stream_process' in all_source and 'COMPRESSION_STATUS_END' in all_source and 'COMPRESSION_STREAM_FINALIZE' in all_source, 'Bounded deflate end check')
    require('externalEntityResolvingPolicy = .never' in all_source and '<!DOCTYPE' in all_source, 'XML external entity boundary')
    print(f'PASS {len(swift_files)} Swift files: delimiters, imports boundary, unique entry, API denylist, rules and parser guards')

    report = text('Core/DiagnosticReport.swift')
    expected = {'schema_version','app_version','build','rules_version','build_channel','device_class','system_version','is_physical_device','probes'}
    coding = report.split('enum CodingKeys',1)[1].split('init(',1)[0]
    literals = set(re.findall(r'"([a-z_]+)"', coding))
    # The two implicit names are emitted without raw strings.
    require(literals | {'build','probes'} == expected, 'Report exact field whitelist')
    require('statuses: [Probe: ProbeStatus]' in report and 'private let systemVersion: String' in report, 'Typed report inputs')
    for forbidden in ['localizedDescription','identifierForVendor','deviceName','fileName','filePath','token','password','stackTrace']:
        require(forbidden not in report, 'Forbidden report input ' + forbidden)
    fixtures = text('Core/ProbeFixtures.swift')
    for name in ['stored','deflate','image']:
        raw = base64.b64decode(re.search(r'static let '+name+r' = Data\(base64Encoded: "([^"]+)"', fixtures)[1], validate=True)
        if name != 'image':
            with zipfile.ZipFile(io.BytesIO(raw)) as archive: require(archive.read('probe.txt') == b'hello', 'Embedded ZIP fixture')
    print('PASS diagnostic whitelist and embedded Stored / Deflate / image fixtures')

    installer = text('scripts/install-xcodegen.sh'); build = text('scripts/build-unsigned-ipa.sh')
    checksum = 'a2e905fb68446e9bb4008cdfe2e13e3f176d0cbcca828b71770f8e53fca91b73'
    require('version=2.44.1' in installer and 'checksum='+checksum in installer and 'xcodegen/bin/xcodegen' in installer, 'Pinned generator')
    require(project['options']['minimumXcodeGenVersion'] == '2.44.1', 'Generator version consistency')
    for marker in ['CODE_SIGNING_ALLOWED=NO','CODE_SIGNING_REQUIRED=NO','CODE_SIGN_IDENTITY=""','ARCHS=arm64','DTPlatformName','vtool -show-build','IOS','Payload','unzip -tq','SHA256SUMS.txt','swift test','bash scripts/install-xcodegen.sh']:
        require(marker in build, 'Build guard ' + marker)
    for name in ['codemagic.yaml','.github/workflows/ios-unsigned-ipa.yml']: require('bash scripts/build-unsigned-ipa.sh' in text(name), 'Shared build script')
    for path in (ROOT / 'scripts').glob('*.sh'):
        raw = path.read_bytes(); require(b'\r' not in raw and not raw.startswith(b'\xef\xbb\xbf'), path.name + ': LF/UTF8')
    print('PASS XcodeGen 2.44.1 SHA-256 pin, shared dual-cloud build and unsigned arm64 IPA guards')

    # Inspect source files only; generated .build/build directories are intentionally ignored on cloud reruns.
    forbidden_extensions = {'.apk','.aab','.kt','.java','.jks','.keystore','.p12','.mobileprovision'}
    files = []
    for directory, dirs, names in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in {'.git','.build','build','.swiftpm','__pycache__'} and not d.endswith(('.xcodeproj','.xcworkspace'))]
        for name in names:
            if name == '.git': continue
            path = Path(directory) / name; files.append(path)
            require(path.suffix.lower() not in forbidden_extensions and name not in {'Podfile','Podfile.lock','local.properties','google-services.json'}, 'Foreign artifact ' + str(path.relative_to(ROOT)))
            if path.suffix in {'.swift','.sh','.yml','.yaml','.plist'}:
                content = path.read_text(encoding='utf-8')
                require(not re.search(r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|ghp_[A-Za-z0-9]{30,}|AKIA[A-Z0-9]{16}', content), 'Secret material')
    tests = sum(len(re.findall(r'func test\w+\(', path.read_text(encoding='utf-8'))) for path in (ROOT / 'Tests').rglob('*.swift'))
    print(f'PASS source hygiene: {len(files)} files; {tests} Swift test methods registered (execution requires Swift)')
    print(f'PASS verify-ios: {CHECKS} checks; structural verification only, macOS swift test / xcodebuild still required')


if __name__ == '__main__':
    try:
        main()
    except (ValueError, KeyError, IndexError, OSError, json.JSONDecodeError, plistlib.InvalidFileException, binascii.Error) as error:
        print('FAIL verify-ios: ' + str(error), file=sys.stderr)
        sys.exit(1)
