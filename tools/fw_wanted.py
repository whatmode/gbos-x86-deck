#!/usr/bin/env python3
"""List the linux-firmware files the shipped kernel modules ask for (MODULE_FIRMWARE), resolved against linux-firmware.

  fw_wanted.py MODULES_DIR ALL_FILES.txt WHENCE [--unresolved] [--require-modules]
  fw_wanted.py MODULES_DIR ALL_FILES.txt WHENCE --by-module [--module NAME ...] [--require-modules]
  fw_wanted.py MODULES_DIR --requests [--module NAME ...] [--require-modules]

MODULES_DIR   usb/modules (any tree with kernel modules in it); the modinfo "firmware=" strings are read straight from the
              ELF files, and from modules.builtin.modinfo for drivers built into the kernel (their name is the module
              name kbuild records there, which uses underscores, e.g. hid_steam). Plain .ko files and .ko.xz / .ko.gz / .ko.zst (CONFIG_MODULE_COMPRESS_*) are read; a compressed module
              that cannot be decompressed is an error, never silently skipped.
ALL_FILES.txt `git ls-tree -r --name-only HEAD` of linux-firmware.
WHENCE        linux-firmware's WHENCE ("Link: a -> b" entries define names that are not in the git tree).
Prints one path (relative to the firmware root, as in the git tree) per line. With --unresolved it prints the names
nothing in the tree could satisfy instead (for the log).

--require-modules  exit 3 when MODULES_DIR holds no kernel module at all (an empty or wrong tree would otherwise resolve
                   to an empty firmware list and look like success).
--by-module        print "MODULE<TAB>REQUESTED<TAB>RESOLVED" lines, RESOLVED being the tree path or UNRESOLVED.
--requests         print "MODULE<TAB>REQUESTED" lines from the module metadata only (no linux-firmware tree needed).
--module NAME      limit --by-module / --requests to modules with this name (e.g. rtw88_8822c); repeatable. Names are
                   printed and matched with '_' for '-', as the kernel does (hid-steam.ko -> hid_steam).
                   A named module that is not in MODULES_DIR is reported as "NAME<TAB>MISSING-MODULE" and exits 4.

Resolution of one requested name:
  exact file, or name.zst / name.xz        -> that file
  a WHENCE Link                            -> the link's target (and the link name is created by fetch_firmware.sh)
  a wildcard (cirrus/cs35l41-*.bin)        -> every match
  iwlwifi-FAMILY-N.ucode                   -> the driver asks for API N and falls back to older ones, so the two newest files
                                              of that family with API <= N (a "c" API, e.g. c99, only compares with other "c" ones)

Firmware names a driver builds at run time (not in MODULE_FIRMWARE) are invisible here; fetch_firmware.sh ships those
drivers' whole families instead.
"""
import fnmatch, gzip, lzma, os, re, shutil, subprocess, sys

MODULE_SUFFIXES = ('.ko', '.ko.xz', '.ko.gz', '.ko.zst')


def die(msg, code=2):
    sys.stderr.write('fw_wanted.py: %s\n' % msg)
    raise SystemExit(code)


def parse_args(argv):
    flags = {'--unresolved': False, '--require-modules': False, '--by-module': False, '--requests': False}
    pos, only = [], []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in flags:
            flags[a] = True
        elif a == '--module':
            i += 1
            if i >= len(argv):
                die('--module needs a name')
            only.append(argv[i])
        elif a.startswith('--'):
            die('unknown option %s' % a)
        else:
            pos.append(a)
        i += 1
    if flags['--requests']:
        if len(pos) != 1:
            die('usage: fw_wanted.py MODULES_DIR --requests [--module NAME ...]')
    elif len(pos) != 3:
        die('usage: fw_wanted.py MODULES_DIR ALL_FILES.txt WHENCE [--unresolved|--by-module]')
    if only and not (flags['--by-module'] or flags['--requests']):
        die('--module only works with --by-module or --requests')
    return pos, flags, only


def norm(name):
    """Module names as the kernel compares them: '-' and '_' are the same (hid-steam.ko is module hid_steam)."""
    return name.replace('-', '_')


def module_name(fname):
    for s in MODULE_SUFFIXES:
        if fname.endswith(s):
            return norm(fname[:-len(s)])
    return None


def read_module(path):
    if path.endswith('.ko'):
        return open(path, 'rb').read()
    if path.endswith('.ko.xz'):
        return lzma.open(path).read()
    if path.endswith('.ko.gz'):
        return gzip.open(path).read()
    if path.endswith('.ko.zst'):
        try:
            import zstandard  # optional
            with open(path, 'rb') as f:
                return zstandard.ZstdDecompressor().stream_reader(f).read()
        except ImportError:
            pass
        if not shutil.which('zstd'):
            die('%s is zstd-compressed and neither the zstandard Python module nor the zstd tool is installed' % path)
        return subprocess.run(['zstd', '-dc', path], check=True, stdout=subprocess.PIPE).stdout
    raise ValueError(path)


def scan(mods):
    """{module base name: set(requested firmware names)} for every module in the tree."""
    found = {}
    for d, _, fs in os.walk(mods):
        for f in sorted(fs):
            name = module_name(f)
            if name is None:
                continue
            b = read_module(os.path.join(d, f))
            reqs = found.setdefault(name, set())
            for m in re.finditer(rb'(?:^|\0)firmware=([^\0]+)', b):
                reqs.add(m.group(1).decode())
        # Drivers built into the kernel (=y) have no .ko; kbuild writes their modinfo, prefixed with the module name,
        # to modules.builtin.modinfo. Their firmware is loaded from the same /lib/firmware, so it counts too.
        if 'modules.builtin.modinfo' in fs:
            b = open(os.path.join(d, 'modules.builtin.modinfo'), 'rb').read()
            for m in re.finditer(rb'(?:^|\0)([^\0.]+)\.firmware=([^\0]+)', b):
                name = norm(m.group(1).decode())
                found.setdefault(name, set()).add(m.group(2).decode())
    return found


def main(argv):
    pos, flags, only = parse_args(argv)
    mods = pos[0]
    per_module = scan(mods)
    if flags['--require-modules'] and not per_module:
        die('no kernel modules (%s) under %s' % ('/'.join(MODULE_SUFFIXES), mods), 3)

    only = [norm(n) for n in only]
    missing = [n for n in only if n not in per_module]
    selected = {n: per_module[n] for n in (only or per_module) if n in per_module}

    if flags['--requests']:
        for n in sorted(selected):
            for r in sorted(selected[n]):
                print('%s\t%s' % (n, r))
        for n in missing:
            print('%s\tMISSING-MODULE' % n)
        return 4 if missing else 0

    allf_path, whence = pos[1:3]
    tree = set(l for l in open(allf_path).read().split('\n') if l)
    links = {}
    for l in open(whence, errors='replace'):
        m = re.match(r'Link: (\S+) -> (\S+)', l)
        if m:
            a, t = m.groups()
            links[a] = os.path.normpath(os.path.join(os.path.dirname(a), t))

    # iwlwifi lives in intel/iwlwifi/ in the tree but is requested from the root.
    def in_tree(n):
        for c in (n, n + '.zst', n + '.xz', 'intel/iwlwifi/' + n):
            if c in tree:
                return c
        return None

    iwl = {}
    for p in tree:
        m = re.match(r'intel/iwlwifi/(iwlwifi-.+?)-(c?)(\d+)\.ucode$', p)
        if m:
            iwl.setdefault((m.group(1), m.group(2)), []).append((int(m.group(3)), p))

    def resolve(n):
        """The tree paths that satisfy one requested name (empty: unresolved)."""
        if '*' in n or '%' in n:
            return sorted(p for p in tree if fnmatch.fnmatch(p, n))
        p = in_tree(n)
        if p:
            return [p]
        if n in links and (links[n] in tree or in_tree(links[n])):
            return [in_tree(links[n]) or links[n]]
        m = re.match(r'(iwlwifi-.+?)-(c?)(\d+)\.ucode$', n)
        if m:
            cands = sorted(c for c in iwl.get((m.group(1), m.group(2)), []) if c[0] <= int(m.group(3)))
            if cands:
                return [p for _, p in cands[-2:]]
        return []

    if flags['--by-module']:
        for n in sorted(selected):
            for r in sorted(selected[n]):
                hit = resolve(r)
                print('%s\t%s\t%s' % (n, r, ','.join(hit) if hit else 'UNRESOLVED'))
        for n in missing:
            print('%s\tMISSING-MODULE' % n)
        return 4 if missing else 0

    req = set()
    for reqs in per_module.values():
        req.update(reqs)
    out, bad = set(), []
    for n in sorted(req):
        hit = resolve(n)
        if hit:
            out.update(hit)
        else:
            bad.append(n)
    if flags['--unresolved']:
        print('\n'.join(bad))
    else:
        print('\n'.join(sorted(out)))
    return 0


if __name__ == '__main__':
    raise SystemExit(main(sys.argv[1:]))
