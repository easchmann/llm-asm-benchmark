# ni_flattening: x86-64 SysV implementation (GNU as, AT&T syntax)
#   void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# Cell i (-2 <= i <= n+1) starts at q + 56*(i+2) bytes.
# Within a cell: +8 = u, +32 = p, +40 = gamma.
# r8 points at cell i, so neighbours are at multiples of 56 bytes from r8.

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    leaq    112(%rsi), %r8          # r8 -> cell 0 = q + 56*2
    xorl    %ecx, %ecx              # i = 0

.Lloop:
    # d1 = |p[i+1] - p[i-1]|
    movsd   88(%r8), %xmm0          # p[i+1]
    subsd   -24(%r8), %xmm0         # - p[i-1]
    andpd   .Labsmask(%rip), %xmm0  # xmm0 = d1

    # d2 = |p[i+2] - p[i-2]|
    movsd   144(%r8), %xmm1         # p[i+2]
    subsd   -80(%r8), %xmm1         # - p[i-2]
    andpd   .Labsmask(%rip), %xmm1  # xmm1 = d2

    # b = d1 / max(d2, 1e-99)
    maxsd   .Lmin99(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # xmm2 = b

    # z = d1 / (gamma[i] * p[i])
    movsd   40(%r8), %xmm3          # gamma
    mulsd   32(%r8), %xmm3          # * p[i]
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4            # xmm4 = z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   .Lc085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   .Lc010(%rip), %xmm5
    minsd   .Lone(%rip), %xmm5
    maxsd   .Lzero(%rip), %xmm5     # xmm5 = a

    # f = 1; if u[i+1] < u[i]: f = max(a, min(1, (0.75 - z) / 0.50))
    movsd   .Lone(%rip), %xmm6
    movsd   64(%r8), %xmm8          # u[i+1]
    ucomisd 8(%r8), %xmm8           # CF=1 iff u[i+1] < u[i]
    jae     .Lstore
    movsd   .Lc075(%rip), %xmm6
    subsd   %xmm4, %xmm6
    divsd   .Lc050(%rip), %xmm6
    minsd   .Lone(%rip), %xmm6
    maxsd   %xmm5, %xmm6

.Lstore:
    minsd   .Lone(%rip), %xmm6      # flat = min(1, f)
    movsd   %xmm6, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.Labsmask:                          # clears the sign bit in both lanes
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .p2align 3
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Lmin99:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
