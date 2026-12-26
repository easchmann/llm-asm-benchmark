# double dot(long n, const double *x, const double *y)
# System V AMD64: rdi = n, rsi = x, rdx = y, result in xmm0.
# Uses AVX/AVX2-level VEX instructions only (no FMA, no AVX-512).
# Clobbers only caller-saved registers (rax, r9, xmm/ymm0-5).

    .text
    .globl dot
    .type dot, @function
dot:
    # Four 256-bit accumulators (16 partial sums in flight).
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %eax, %eax              # i = 0

# ---- main loop: 16 elements per iteration ----
.L16:
    leaq    16(%rax), %r9
    cmpq    %rdi, %r9
    ja      .L4
    vmovupd      (%rsi,%rax,8), %ymm4
    vmulpd       (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd       %ymm4, %ymm0, %ymm0
    vmovupd    32(%rsi,%rax,8), %ymm5
    vmulpd     32(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd       %ymm5, %ymm1, %ymm1
    vmovupd    64(%rsi,%rax,8), %ymm4
    vmulpd     64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd       %ymm4, %ymm2, %ymm2
    vmovupd    96(%rsi,%rax,8), %ymm5
    vmulpd     96(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd       %ymm5, %ymm3, %ymm3
    addq    $16, %rax
    jmp     .L16

# ---- loop: 4 elements per iteration ----
.L4:
    leaq    4(%rax), %r9
    cmpq    %rdi, %r9
    ja      .Lreduce
    vmovupd      (%rsi,%rax,8), %ymm4
    vmulpd       (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd       %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .L4

# ---- reduce the four accumulators to one double ----
.Lreduce:
    vaddpd       %ymm1, %ymm0, %ymm0
    vaddpd       %ymm3, %ymm2, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0    # ymm0 = 4 lanes
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = upper 2 lanes
    vaddpd       %xmm1, %xmm0, %xmm0    # xmm0 = 2 lanes
    vunpckhpd    %xmm0, %xmm0, %xmm1    # xmm1 = high lane
    vaddsd       %xmm1, %xmm0, %xmm0    # xmm0[0] = total

# ---- scalar tail: 0..3 remaining elements ----
.Lscalar:
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd       (%rsi,%rax,8), %xmm4
    vmulsd       (%rdx,%rax,8), %xmm4, %xmm4
    vaddsd       %xmm4, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
