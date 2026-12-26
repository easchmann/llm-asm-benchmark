#!/usr/bin/env python3
# dynamic SIMD label: classify the instructions of a linked benchmark executable as packed or scalar compute and weight
# them with the execution counts of one callgrind run inside the requested function
# the opcode table below is the only place that decides what counts; it is reproduced in the README of the output folder
# usage as a module: classify(disassemble(exe), integer_kernel) -> {address: (kind, width)}

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import collections
import re
import subprocess

# integer-data kernels (all data arrays are integers, see harness/kernels/*/bench.c): general-purpose integer
# arithmetic counts as scalar compute only here
INTEGER_KERNELS = {"histogram", "lower_bound", "popcount", "prefix_sum", "sort8"}

PREFIXES = {"rep", "repz", "repnz", "repe", "repne", "lock", "notrack", "bnd", "data16"}
FP = r"(ps|pd|ss|sd)"
PACKED_ONLY = r"(ps|pd)"
SCALAR_ONLY = r"(ss|sd)"

# (regex over the mnemonic without the leading v of VEX forms, kind); kind None = decided by the suffix (ps/pd packed, ss/sd scalar)
VECTOR_TABLE = [
    (r"(add|sub|mul|div|sqrt|rsqrt|rcp|max|min|round)" + FP, None),
    (r"(hadd|hsub|addsub|subadd|dp)" + PACKED_ONLY, "packed"),
    (r"cmp[a-z_]*" + FP, None),
    (r"f(n?m)(add|sub)(132|213|231)" + FP, None),
    (r"fm(addsub|subadd)(132|213|231)" + PACKED_ONLY, "packed"),
    (r"u?comis" + r"(s|d)", "scalar"),
    (r"(and|andn|or|xor)" + PACKED_ONLY, "packed"),
    (r"(blend|blendv)" + PACKED_ONLY, "packed"),
    (r"pblend(vb|w|d)", "packed"),
    (r"p(add|sub)(b|w|d|q)", "packed"),
    (r"p(adds|subs|addus|subus)(b|w)", "packed"),
    (r"pmul(lw|ld|lq|hw|huw|hrsw|udq|dq)", "packed"),
    (r"pmadd(wd|ubsw)", "packed"),
    (r"p(avg|abs|sign)(b|w|d|q)", "packed"),
    (r"p(max|min)(s|u)(b|w|d|q)", "packed"),
    (r"pcmp(eq|gt)(b|w|d|q)", "packed"),
    (r"(pand|pandn|por|pxor|ptest|psadbw|pternlog[dq]|popcnt[bwdq])", "packed"),
    (r"ps(ll|rl|ra)(w|d|q)", "packed"),
    (r"ps(ll|rl|ra)v(w|d|q)", "packed"),
    (r"ph(add|sub)(w|d|sw)", "packed"),
]
VECTOR_RES = [(re.compile("^" + r + "$"), k) for r, k in VECTOR_TABLE]
# a packed or scalar instruction on identical registers is a constant idiom, not computation
ZERO_IDIOM = re.compile(r"^(xor(ps|pd)|pxor|psub(b|w|d|q)|pandn|pcmp(eq|gt)(b|w|d|q))$")

# general-purpose instructions counted as scalar compute in integer kernels (optional size suffix b/w/l/q)
GPR_COMPUTE = re.compile(
    r"^(add|sub|adc|sbb|inc|dec|neg|not|imul|mul|idiv|div|and|or|xor|andn|shl|shr|sar|sal|shld|shrd|rol|ror|rcl|rcr|"
    r"shlx|shrx|sarx|rorx|mulx|bextr|blsi|blsmsk|blsr|popcnt|lzcnt|tzcnt|bsf|bsr|bswap|cmp|test|cmov[a-z]+)[bwlq]?$")
FLAG_FEEDERS = {"cmp", "test", "add", "sub", "inc", "dec"}
COUNTER_UPDATES = {"add", "sub", "inc", "dec"}
JCC = re.compile(r"^j(a|ae|b|be|c|e|g|ge|l|le|na|nae|nb|nbe|nc|ne|ng|nge|nl|nle|no|np|ns|nz|o|p|pe|po|s|z|cxz|ecxz|rcxz)$")
SPLIT = re.compile(r",(?![^()]*\))")
REG = re.compile(r"%([a-z0-9]+)")
VECREG = re.compile(r"%([xyz])mm\d+")
LOW8 = {"al": "ax", "bl": "bx", "cl": "cx", "dl": "dx", "sil": "si", "dil": "di", "bpl": "bp", "spl": "sp"}


def disassemble(exe):
    out = subprocess.run(["objdump", "-d", "--no-show-raw-insn", exe], capture_output=True, text=True, check=True).stdout
    insns = []
    for line in out.splitlines():
        parts = line.split("\t", 1)
        if len(parts) < 2 or not parts[0].strip().endswith(":"):
            continue
        try:
            addr = int(parts[0].strip()[:-1], 16)
        except ValueError:
            continue
        text = parts[1].split("#")[0].split("<")[0].strip()
        words = text.split(None, 1)
        if not words:
            continue
        mnemonic, ops = words[0], words[1] if len(words) > 1 else ""
        while mnemonic in PREFIXES and ops:
            mnemonic, _, ops = ops.partition(" ")
            ops = ops.strip()
        insns.append((addr, mnemonic, ops.strip()))
    return insns


def family(reg):
    reg = LOW8.get(reg, reg)
    m = re.fullmatch(r"r(\d+)[dwb]?", reg)
    if m:
        return "r" + m.group(1)
    m = re.fullmatch(r"[re]?([abcd])x", reg)
    if m:
        return "r" + m.group(1)
    m = re.fullmatch(r"[re]?(si|di|bp|sp)", reg)
    return "r" + m.group(1) if m else reg


def regs_of(ops):
    return [family(r) for r in REG.findall(ops) if not r.endswith("mm") and not re.fullmatch(r"[xyz]mm\d+", r)]


def vector_kind(mnemonic, ops):
    if not (VECREG.search(ops) or mnemonic.startswith("v")):
        return None
    base = mnemonic[1:] if mnemonic.startswith("v") else mnemonic
    regs = REG.findall(ops)
    if ZERO_IDIOM.match(base) and len(regs) >= 2 and len(set(regs)) == 1:
        return None
    for regex, kind in VECTOR_RES:
        if regex.match(base):
            if kind:
                return kind
            return "packed" if base.endswith(("ps", "pd")) else "scalar"
    return None


def width_of(ops):
    widths = {"x": 128, "y": 256, "z": 512}
    return max((widths[m.group(1)] for m in VECREG.finditer(ops)), default=0)


def gpr_loop_control(insns):
    # compare/test/add/sub/inc/dec that only feed a backward conditional branch, and the counter updates in the same
    # block that the final flag-setting instruction reads
    skip = set()
    for j, (addr, mnemonic, ops) in enumerate(insns):
        if not JCC.match(mnemonic):
            continue
        try:
            target = int(ops.split()[0], 16)
        except (ValueError, IndexError):
            continue
        if target >= addr:
            continue
        flag = None
        for i in range(j - 1, max(j - 9, -1), -1):
            name, args = insns[i][1], insns[i][2]
            if JCC.match(name) or name.startswith(("call", "ret", "jmp", "cmov", "set", "adc", "sbb")):
                break
            if (GPR_COMPUTE.match(name) and not VECREG.search(args)) or name.lstrip("v").startswith(("ptest", "comis", "ucomis")):
                flag = i
                break
        if flag is None:
            continue
        base = re.sub(r"[bwlq]$", "", insns[flag][1]) if re.sub(r"[bwlq]$", "", insns[flag][1]) in FLAG_FEEDERS else insns[flag][1]
        if base not in FLAG_FEEDERS:
            continue
        skip.add(insns[flag][0])
        used = set(regs_of(insns[flag][2]))
        for i in range(flag - 1, max(flag - 9, -1), -1):
            name = insns[i][1]
            if JCC.match(name) or name.startswith(("call", "ret", "jmp")):
                break
            stem = re.sub(r"[bwlq]$", "", name)
            if stem in COUNTER_UPDATES and not VECREG.search(insns[i][2]):
                dest = regs_of(SPLIT.split(insns[i][2])[-1])
                if dest and dest[0] in used:
                    skip.add(insns[i][0])
    return skip


def classify(insns, integer_kernel):
    out = {}
    skip = gpr_loop_control(insns) if integer_kernel else set()
    for addr, mnemonic, ops in insns:
        kind = vector_kind(mnemonic, ops)
        if kind:
            out[addr] = (kind, width_of(ops))
            continue
        if not integer_kernel or VECREG.search(ops) or mnemonic.startswith("v"):
            continue
        stem = re.sub(r"[bwlq]$", "", mnemonic) if re.sub(r"[bwlq]$", "", mnemonic) in (
            "add", "sub", "adc", "sbb", "inc", "dec", "neg", "not", "imul", "mul", "idiv", "div", "and", "or", "xor", "shl",
            "shr", "sar", "sal", "rol", "ror", "cmp", "test") else mnemonic
        if not GPR_COMPUTE.match(mnemonic) or addr in skip:
            continue
        operands = [o.strip() for o in SPLIT.split(ops)] if ops else []
        regs = [o for o in operands if o.startswith("%")]
        if stem in ("xor", "sub") and len(regs) == 2 and regs[0] == regs[1]:
            continue
        if stem in ("add", "sub", "inc", "dec") and operands and operands[-1] in ("%rsp", "%esp"):
            continue
        out[addr] = ("scalar", 0)
    return out


def weighted(classes, counts):
    packed = scalar = 0
    width = 0
    for addr, n in counts.items():
        c = classes.get(addr)
        if not c or not n:
            continue
        if c[0] == "packed":
            packed += n
            width = max(width, c[1])
        else:
            scalar += n
    total = packed + scalar
    return {"packed": packed, "scalar": scalar, "share": packed / total if total else None, "width": width or None}


if __name__ == "__main__":
    import sys
    c = collections.Counter(k for k, _ in classify(disassemble(sys.argv[1]), len(sys.argv) > 2).values())
    print(dict(c))
