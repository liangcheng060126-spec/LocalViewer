import hashlib
import json
from pathlib import Path
import sys
import zipfile

project=Path(__file__).resolve().parent.parent
apk=Path(sys.argv[1])
manifest=json.loads((project/'native-prebuilt.json').read_text(encoding='utf-8-sig'))
checked=[]
with zipfile.ZipFile(apk) as z:
    for entry in z.namelist():
        if entry.startswith('lib/') and entry.rsplit('/', 1)[-1] in ('libehviewer.so', 'libffmpegJNI.so'):
            abi=entry.split('/')[1]
            key='ffmpegSha256' if entry.endswith('/libffmpegJNI.so') else 'sha256'
            expected=next(item[key] for item in manifest['libraries'] if item['abi']==abi)
            actual=hashlib.sha256(z.read(entry)).hexdigest()
            if expected!=actual:
                raise RuntimeError('Packaged native library differs from upstream release: '+abi)
            checked.append(entry)
if not checked:
    raise RuntimeError('No LocalViewer native library packaged')
for abi in {entry.split('/')[1] for entry in checked}:
    for name in ('libehviewer.so', 'libffmpegJNI.so'):
        if f'lib/{abi}/{name}' not in checked:
            raise RuntimeError('Missing native library: '+abi+'/'+name)
report={'apk':str(apk.resolve()),'apkSha256':hashlib.sha256(apk.read_bytes()).hexdigest(),'nativeLibrariesMatchOfficialRelease':checked}
(project/'verification/apk-native-check.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
