    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
# Each cell is 7 doubles (56 bytes). Cell 0 is at q + 112.
# Byte offsets within a cell: vx = 8, pressure = 32, gamma = 40.
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    leaq    112(%rsi), %rax             # rax -> cell 0
    xorl    %ecx, %ecx                  # i = 0

    movapd  .Labsmask(%rip), %xmm15     # abs mask
    movsd   .Lone(%rip), %xmm14         # 1.0
    movsd   .Ltiny(%rip), %xmm13        # 1e-99
    movsd   .Lc085(%rip), %xmm12        # 0.85
    movsd   .Lc010(%rip), %xmm11        # 0.10
    movsd   .Lc075(%rip), %xmm10        # 0.75
    movsd   .Lc050(%rip), %xmm9         # 0.50
    xorpd   %xmm8, %xmm8                # 0.0

.Lloop:
    # Velocity test: vx[i+1] < vx[i] ?
    movsd   64(%rax), %xmm5             # vx[i+1]
    movsd   8(%rax), %xmm6              # vx[i]
    ucomisd %xmm5, %xmm6                # vx[i] > vx[i+1] ?
    ja      .Lcompute

    movsd   %xmm14, (%rdx,%rcx,8)       # flat[i] = 1
    jmp     .Lnext

.Lcompute:
    # d = |p[i+1] - p[i-1]|
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm15, %xmm0

    # den = max(|p[i+2] - p[i-2]|, 1e-99)
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm13, %xmm1

    # b = d / den
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    # z = d / (gamma[i] * p[i])
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4

    # f1 = clamp((0.85 - b) / 0.10, 0, 1)
    movapd  %xmm12, %xmm7
    subsd   %xmm2, %xmm7
    divsd   %xmm11, %xmm7
    minsd   %xmm14, %xmm7
    maxsd   %xmm8, %xmm7

    # f2 = min((0.75 - z) / 0.50, 1)
    movapd  %xmm10, %xmm3
    subsd   %xmm4, %xmm3
    divsd   %xmm9, %xmm3
    minsd   %xmm14, %xmm3

    # f = min(max(f1, f2), 1)
    maxsd   %xmm3, %xmm7
    minsd   %xmm14, %xmm7
    movsd   %xmm7, (%rdx,%rcx,8)

.Lnext:
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
    .align  8
.Lone:
    .double 1.0
.Ltiny:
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
