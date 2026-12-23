# void ni_flattening(long n, const double *q, double *flat)
# q cell i (−2..n+1) has 7 doubles at q[7*(i+2)+v]:
#   0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 int-energy
#
# for i = 0..n-1:
#   d1 = |p[i+1] - p[i-1]|
#   d2 = |p[i+2] - p[i-2]|
#   b  = d1 / max(d2, 1e-99)
#   z  = d1 / (gamma[i]*p[i])
#   a  = clamp01((0.85 - b)/0.10)
#   f  = 1
#   if u[i+1] < u[i]: f = max(a, clamp01((0.75 - z)/0.50))
#   flat[i] = min(1, f)
#
# rdi = n, rsi = q, rdx = flat

.globl ni_flattening
.text
.align 16
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lone(%rip), %xmm8
    movsd   .Lzero(%rip), %xmm9
    movsd   .Ltiny(%rip), %xmm10      # 1e-99
    movsd   .Lc85(%rip), %xmm11       # 0.85
    movsd   .Linv10(%rip), %xmm12     # 1/0.10
    movsd   .Lc75(%rip), %xmm13       # 0.75
    movsd   .Linv50(%rip), %xmm14     # 1/0.50

    xorq    %rcx, %rcx                # i = 0

.Lloop:
    # cell indices in q array: idx = i + 2 (since cell -2 is q index 0)
    # address of cell k (relative to cell i): base = rsi + 7*8*(i+2+k) = rsi + 56*(i+2+k)
    leaq    2(%rcx), %rax             # rax = i+2
    imulq   $56, %rax, %rax
    addq    %rsi, %rax                # rax = &q[cell i], (i.e. index i+2 -> offset)
    # now:
    # cell i-2: rax - 2*56
    # cell i-1: rax - 56
    # cell i  : rax
    # cell i+1: rax + 56
    # cell i+2: rax + 112

    movsd   32(%rax), %xmm0           # p[i+1]   (offset 56+... wait fix below)
    # Note: field offsets within a cell: 0 density,8 u,16 v,24 w,32 pressure,40 gamma,48 ie
    movsd   56+32(%rax), %xmm0        # p[i+1]
    movsd   -56+32(%rax), %xmm1       # p[i-1]
    subsd   %xmm1, %xmm0
    andpd   .Labs(%rip), %xmm0        # d1 = |p[i+1]-p[i-1]|

    movsd   112+32(%rax), %xmm2       # p[i+2]
    movsd   -112+32(%rax), %xmm3      # p[i-2]
    subsd   %xmm3, %xmm2
    andpd   .Labs(%rip), %xmm2        # d2 = |p[i+2]-p[i-2]|

    maxsd   %xmm10, %xmm2             # max(d2, 1e-99)
    movapd  %xmm0, %xmm3              # d1
    divsd   %xmm2, %xmm3              # b = d1 / max(d2,eps)

    movsd   32(%rax), %xmm4           # p[i]
    movsd   40(%rax), %xmm5           # gamma[i]
    mulsd   %xmm4, %xmm5              # gamma[i]*p[i]
    movapd  %xmm0, %xmm6              # d1
    divsd   %xmm5, %xmm6              # z = d1 / (gamma[i]*p[i])

    # a = clamp01((0.85 - b)/0.10)
    movapd  %xmm11, %xmm1
    subsd   %xmm3, %xmm1              # 0.85 - b
    mulsd   %xmm12, %xmm1             # *10
    maxsd   %xmm9, %xmm1
    minsd   %xmm8, %xmm1              # a in xmm1

    # f = 1 initially
    movapd  %xmm8, %xmm0              # f

    # condition: u[i+1] < u[i]
    movsd   56+8(%rax), %xmm3         # u[i+1]
    movsd   8(%rax), %xmm4            # u[i]
    comisd  %xmm4, %xmm3              # compare u[i+1] vs u[i]; CF set if u[i+1] < u[i]
    jae     .Lskip

    # f = max(a, clamp01((0.75 - z)/0.50))
    movapd  %xmm13, %xmm5
    subsd   %xmm6, %xmm5              # 0.75 - z
    mulsd   %xmm14, %xmm5             # *2
    maxsd   %xmm9, %xmm5
    minsd   %xmm8, %xmm5              # clamp01 value
    maxsd   %xmm1, %xmm5              # max(a, that)
    movapd  %xmm5, %xmm0              # f

.Lskip:
    minsd   %xmm8, %xmm0              # min(1, f)
    movsd   %xmm0, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Ltiny:
    .double 1e-99
.Lc85:
    .double 0.85
.Linv10:
    .double 10.0
.Lc75:
    .double 0.75
.Linv50:
    .double 2.0
