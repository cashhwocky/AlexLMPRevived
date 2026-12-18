#!/usr/bin/env python3
"""Sunset A launcher icon: a glossy A with a little waveform on an
orange-to-magenta gradient. Writes adaptive-icon vectors and legacy PNGs.
Usage: make_sunset_a.py <res folder>   (PNGs are pre-rendered in custom/icon)"""
import os, sys
R = sys.argv[1] if len(sys.argv) > 1 else "res"
HEAD = '<?xml version="1.0" encoding="utf-8"?>\n'
NS = 'xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt"'
K = .66
def m(x, y): return 54 + (x - 50) * K, 54 + (y - 50) * K
ax = [m(28, 76), m(50, 22), m(72, 76)]
A = "M%.2f,%.2f L%.2f,%.2f L%.2f,%.2f" % (ax[0] + ax[1] + ax[2])
bars = []
for i, h in enumerate([8, 16, 22, 14, 8]):
    x, y = m(36 + i * 6.2 + 1.8, 58)
    hh = h * K / 2
    bars.append("M%.2f,%.2f L%.2f,%.2f" % (x, y - hh, x, y + hh))
BARS = " ".join(bars)
def vec(body):
    return HEAD + '<vector %s android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">%s</vector>\n' % (NS, body)
bg = vec('''<path android:pathData="M0,0h108v108h-108z"><aapt:attr name="android:fillColor"><gradient android:type="linear" android:startX="0" android:startY="0" android:endX="108" android:endY="108"><item android:offset="0" android:color="#FFFF9A5A"/><item android:offset="0.55" android:color="#FFFF5E3A"/><item android:offset="1" android:color="#FFC2185B"/></gradient></aapt:attr></path>
<path android:pathData="M21.6,16.2 m-43.2,0 a43.2,43.2 0 1,0 86.4,0 a43.2,43.2 0 1,0 -86.4,0" android:fillColor="#1FFFFFFF"/>''')
fg = vec('''<path android:pathData="%s" android:strokeWidth="7.3" android:strokeLineCap="round" android:strokeLineJoin="round"><aapt:attr name="android:strokeColor"><gradient android:type="linear" android:startX="54" android:startY="35" android:endX="54" android:endY="72"><item android:offset="0" android:color="#F2FFFFFF"/><item android:offset="1" android:color="#59FFFFFF"/></gradient></aapt:attr></path>
<path android:pathData="%s" android:strokeWidth="2.4" android:strokeLineCap="round" android:strokeColor="#FFFFFFFF"/>''' % (A, BARS))
mono = vec('<path android:pathData="%s" android:strokeWidth="7.3" android:strokeLineCap="round" android:strokeLineJoin="round" android:strokeColor="#FF000000"/><path android:pathData="%s" android:strokeWidth="2.4" android:strokeLineCap="round" android:strokeColor="#FF000000"/>' % (A, BARS))
def adaptive(b, f):
    return HEAD + '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n  <background android:drawable="@drawable/%s"/>\n  <foreground android:drawable="@drawable/%s"/>\n  <monochrome android:drawable="@drawable/ic_sunset_a_mono"/>\n</adaptive-icon>\n' % (b, f)
os.makedirs(R + "/drawable", exist_ok=True)
os.makedirs(R + "/mipmap-anydpi-v26", exist_ok=True)
open(R + "/drawable/ic_sunset_a_bg.xml", "w").write(bg)
open(R + "/drawable/ic_sunset_a_fg.xml", "w").write(fg)
open(R + "/drawable/ic_sunset_a_mono.xml", "w").write(mono)
# Default launcher and the default in-app choices all become Sunset A.
for stem in ("ic_launcher", "ic_launcher_round", "ic_alt_bloom", "ic_alt_bitlmp", "ic_alt_sunset"):
    open(R + "/mipmap-anydpi-v26/%s.xml" % stem, "w").write(adaptive("ic_sunset_a_bg", "ic_sunset_a_fg"))
for n in ("ic_launcher_background", "ic_alt_bloom_bg", "ic_alt_bitlmp_bg", "ic_alt_sunset_bg"):
    open(R + "/drawable/%s.xml" % n, "w").write(bg)
for n in ("ic_launcher_foreground", "ic_alt_bloom_fg", "ic_alt_bitlmp_fg", "ic_alt_sunset_fg"):
    open(R + "/drawable/%s.xml" % n, "w").write(fg)
print("Sunset A vectors written")
