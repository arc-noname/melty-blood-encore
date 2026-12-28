"""Reader for the .p archives of MELTY BLOOD Actress Again Current Code (header "FilePacHeaderA").

    python -X utf8 tools/mb_pac.py <archive.p> [--list] [--out=FOLDER]

Header: 0x14 seed (4 bytes), 0x18 header size, 0x20 folder count, 0x24 file count, 0x30 encrypted bytes per file.
Folders at 0x34, 0x10C each: data offset, first file, data size, name[256]. Files follow, 0x2C each: offset from the end
of the header, unused, size, name[32]. Names and the first 4096 bytes of every file are XORed with a key grown from the seed
(content: step 3; names: a step of their own).
"""
import os
import struct
import sys


def _key(seed, n, step):
    return bytes((seed[i % 4] + i // 4 * step) & 255 for i in range(n))


class Pac:
    def __init__(self, path):
        self.f = open(path, 'rb')
        head = self.f.read(0x34)
        if head[:14] != b'FilePacHeaderA':
            raise ValueError('%s: not a MBAACC archive' % path)
        seed = head[0x14:0x18]
        self.base, _, folders, count = struct.unpack_from('<4I', head, 0x18)
        self.crypt = struct.unpack_from('<I', head, 0x30)[0]
        self.key = _key(seed, self.crypt, 3)
        table = self.f.read(self.base - 0x34)

        def name(o, n):
            # Every entry has its own key step; the zero padding at the end of the field gives it away.
            raw = table[o:o + n]
            steps = [(raw[-1] - raw[-5]) & 255] + list(range(256))
            for st in steps:
                s = bytes(a ^ b for a, b in zip(raw, _key(seed, n, st)))
                body, _, pad = s.partition(b'\0')
                if not any(pad) and min(body, default=32) >= 32:
                    return body.decode('cp932', 'replace')
            raise ValueError('cannot read a name in ' + path)
        dirs = [struct.unpack_from('<3I', table, i * 0x10C) + (name(i * 0x10C + 12, 256),) for i in range(folders)]
        self.files = []     # (path with /, offset, size)
        # a folder without files of its own repeats a neighbour's index or keeps 0, so take the last folder that starts here
        start = {first: folder for off, first, size, folder in dirs if size}
        folder = ''
        for j in range(count):
            folder = start.get(j, folder)
            o = folders * 0x10C + j * 0x2C
            rel, _, size = struct.unpack_from('<3I', table, o)
            p = (folder + '/' + name(o + 12, 32)).replace('\\', '/')
            self.files.append((os.path.normpath(p).replace('\\', '/'), rel, size))

    def read(self, off, size):
        self.f.seek(self.base + off)
        d = self.f.read(size)
        n = min(size, self.crypt)
        return bytes(a ^ b for a, b in zip(d[:n], self.key)) + d[n:]

    def extract(self, out, only=()):
        """Unpacks everything (or the paths that start with one of `only`), returns the number of files.
        Paths that leave the folder are refused."""
        root = os.path.realpath(out)
        n = 0
        for p, off, size in self.files:
            if only and not p.startswith(tuple(only)):
                continue
            n += 1
            dst = os.path.realpath(os.path.join(root, p))
            if not dst.startswith(root + os.sep):
                raise ValueError('unsafe path in the archive: ' + p)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            with open(dst, 'wb') as f:
                f.write(self.read(off, size))
        return n


if __name__ == '__main__':
    pac = Pac(sys.argv[1])
    out = next((a[6:] for a in sys.argv[2:] if a.startswith('--out=')), '')
    if out:
        print(pac.extract(out), 'files')
    else:
        for p, _, size in pac.files:
            print('%10d  %s' % (size, p))
