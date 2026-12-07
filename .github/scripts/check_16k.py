import sys, zipfile

def fields(b):
    i = 0
    while i < len(b):
        k = v = s = 0
        while True:
            c = b[i]; i += 1; k |= (c & 0x7f) << s; s += 7
            if c < 0x80: break
        n, t = k >> 3, k & 7
        if t == 0:
            s = 0
            while True:
                c = b[i]; i += 1; v |= (c & 0x7f) << s; s += 7
                if c < 0x80: break
            yield n, v
        elif t == 2:
            s = ln = 0
            while True:
                c = b[i]; i += 1; ln |= (c & 0x7f) << s; s += 7
                if c < 0x80: break
            yield n, b[i:i + ln]; i += ln
        else:
            raise SystemExit(f'unexpected wire type {t}')

cfg = zipfile.ZipFile(sys.argv[1]).read('BundleConfig.pb')
opt = b''.join(v for n, v in fields(cfg) if n == 2)
unc = b''.join(v for n, v in fields(opt) if n == 2)
u = dict(fields(unc))
if u.get(1) and u.get(2) not in (2, 3):
    sys.exit('Native libraries are uncompressed without 16 KB alignment: Play rejects it on 16 KB pages')
print('16 KB ok: native libraries', 'uncompressed, 16 KB aligned' if u.get(1) else 'compressed')
