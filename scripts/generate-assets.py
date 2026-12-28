#!/usr/bin/env python3
"""Reproduce the original RGB book icon and tiny offline probe fixtures using only stdlib."""
import base64
import io
from pathlib import Path
import struct
import zipfile
import zlib

ROOT = Path(__file__).resolve().parents[1]


def png(width, height, pixels):
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
    scan = b''.join(b'\0' + pixels[y * width * 3:(y + 1) * width * 3] for y in range(height))
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(scan, 9)) + chunk(b'IEND', b'')


def main():
    pixels = bytearray()
    for y in range(1024):
        for x in range(1024):
            color = (19 + y // 85, 58 + x // 90, 85 + y // 45)
            if 175 < x < 497 and 240 < y < 762 - (x - 175) // 10:
                color = (238, 239, 215)
            if 527 < x < 849 and 240 < y < 730 + (x - 527) // 10:
                color = (250, 249, 230)
            if 505 < x < 519 and 250 < y < 750:
                color = (234, 185, 98)
            if any(320 + n * 72 < y < 329 + n * 72 for n in range(5)) and (220 < x < 450 or 574 < x < 800):
                color = (91, 132, 138)
            pixels.extend(color)
    icon = ROOT / 'Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png'
    icon.parent.mkdir(parents=True, exist_ok=True)
    icon.write_bytes(png(1024, 1024, pixels))
    fixtures = {}
    for name, method in [('stored', zipfile.ZIP_STORED), ('deflate', zipfile.ZIP_DEFLATED)]:
        out = io.BytesIO()
        with zipfile.ZipFile(out, 'w', compression=method) as archive:
            info = zipfile.ZipInfo('probe.txt', (2026, 1, 1, 0, 0, 0))
            info.compress_type = method
            archive.writestr(info, b'hello')
        fixtures[name] = out.getvalue()
    fixtures['image'] = png(2, 2, bytes([20, 100, 120]) * 4)
    swift = 'import Foundation\n\n// Fixed, tiny, non-user data used by the offline diagnostic probes.\nenum ProbeFixtures {\n'
    for name, data in fixtures.items():
        swift += f'    static let {name} = Data(base64Encoded: "{base64.b64encode(data).decode()}")!\n'
    swift += '}\n'
    (ROOT / 'Core/ProbeFixtures.swift').write_text(swift, encoding='utf-8', newline='\n')
    print('Generated RGB 1024x1024 icon and three offline fixtures.')


if __name__ == '__main__':
    main()
