"""Builds game/bin/haptics.exe (DualSense haptic feedback) with the C# compiler that ships with Windows.

    python -X utf8 tools/build_haptics.py
"""
import os, subprocess
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CSC = os.path.join(os.environ['WINDIR'], r'Microsoft.NET\Framework64\v4.0.30319\csc.exe')
for src, out, kind in (('Haptics.cs', r'game\bin\haptics.exe', 'winexe'),):
    out = os.path.join(ROOT, out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    subprocess.run([CSC, '-nologo', '-optimize+', '-codepage:65001', '-target:' + kind, '-out:' + out,
                    os.path.join(ROOT, 'tools', 'haptics', src)], check=True)
    print(out, os.path.getsize(out))
