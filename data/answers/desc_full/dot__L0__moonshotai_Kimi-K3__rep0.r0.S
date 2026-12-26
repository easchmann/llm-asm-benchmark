# double dot(long n, const double *x, const double *y)
#
# System V AMD64 ABI:
#   rdi = n, rsi = x, rdx = y
#   returns sum(x[i]*y[i]) in xmm0
#
# Implementation: AVX, 4 YMM accumulators (16 doubles per main-loop
# iteration), then 8/4-wide epilogues and a scalar tail.

    .text
    .globl  dot
    .type   dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator 1
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator 2
    vxorpd  %ymm3, %ymm3, %ymm3     # accumulator 3
    xorq    %rcx, %rcx              # element index i = 0

    movq    %rdi, %rax
    shrq    $4, %rax                # main-loop trip count = n / 16
    jz      .Lcheck8

.Lloop16:
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  (%rdx,%rcx,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rcx,8), %ymm5
    vmulpd  32(%rdx,%rcx,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi,%rcx,8), %ymm6
    vmulpd  64(%rdx,%rcx,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rsi,%rcx,8), %ymm7
    vmulpd  96(%rdx,%rcx,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rcx
    decq    %rax
    jnz     .Lloop16

.Lcheck8:
    movq    %rdi, %rax
    andq    $15, %rax               # remaining elements = n % 16
    cmpq    $8, %rax
    jb      .Lcheck4
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  (%rdx,%rcx,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%rsi,%rcx,8), %ymm5
    vmulpd  32(%rdx,%rcx,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $8, %rcx
    subq    $8, %rax

.Lcheck4:
    cmpq    $4, %rax
    jb      .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  (%rdx,%rcx,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rcx
    subq    $4, %rax

.Lreduce:
    # horizontal reduction of the 4 YMM accumulators into xmm0 (scalar)
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:                              # at most 3 elements remain
    testq   %rax, %rax
    jz      .Ldone
.Lscalar:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rcx
    subq    $1, %rax
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
