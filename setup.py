import os, shutil, subprocess, tempfile
from pathlib import Path
os.chdir(Path(__file__).resolve().parent)
def run(*args):
    subprocess.run([shutil.which(args[0]) or args[0], *args[1:]], check=True)
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)/'trackit_mobile'
    run('flutter','create','--no-pub','--platforms=android,ios','--org=com.trackit',str(root))
    for name in ['android','ios','.metadata','.gitignore']:
        source = root/name
        if not Path(name).exists():
            (shutil.copytree if source.is_dir() else shutil.copy2)(source,name)
manifest = Path('android/app/src/main/AndroidManifest.xml')
s = manifest.read_text().replace('android:label="trackit_mobile"', 'android:label="TrackIt"')
if 'android.permission.INTERNET' not in s:
    s = s.replace('<application','<uses-permission android:name="android.permission.INTERNET"/>\n    <application',1)
manifest.write_text(s)
plist = Path('ios/Runner/Info.plist')
plist.write_text(plist.read_text().replace('Trackit Mobile','TrackIt').replace('>trackit_mobile<','>TrackIt<'))
run('flutter','pub','get')
run('dart','run','flutter_launcher_icons')
run('dart','format','lib','test')
run('flutter','analyze','--no-fatal-infos')
run('flutter','test')
