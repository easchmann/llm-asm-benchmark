# double dot(long n, const double *x, const double *y)
# Computes sum over i of x[i] * y[i].
# GNU assembler, AT&T syntax, x86-64 System V ABI.
# Uses AVX (no AVX-512).

    .text
    .globl  dot
    .type   dot, @function
dot:
    # %rdi = n, %rsi = x, %rdx = y
    vpxor   %xmm4, %xmm4, %xmm4        # acc0 (ymm4) = 0
    vpxor   %xmm5, %xmm5, %xmm5        # acc1 (ymm5) = 0
    vpxor   %xmm6, %xmm6, %xmm6        # scalar accumulator (xmm6) = 0
    xorl    %eax, %eax                 # i = 0

    cmpq    $16, %rdi
    jb      .Ltail

    # Main loop: 16 doubles per iteration with 4 independent
    # 4-wide double accumulators to hide latency.
.Lloop16:
    vmovupd    (%rsi,%rax,8),      %ymm0
    vmovupd    32(%rsi,%rax,8),    %ymm1
    vmovupd    64(%rsi,%rax,8),    %ymm2
    vmovupd    96(%rsi,%rax,8),    %ymm3

    vmovupd    (%rdx,%rax,8),      %ymm8
    vmulpd     %ymm8,  %ymm0, %ymm0
    vaddpd     %ymm0,  %ymm4, %ymm4

    vmovupd    32(%rdx,%rax,8),    %ymm9
    vmulpd     %ymm9,  %ymm1, %ymm1
    vaddpd     %ymm1,  %ymm4, %ymm4

    vmovupd    64(%rdx,%rax,8),    %ymm10
    vmulpd     %ymm10, %ymm2, %ymm2
    vaddpd     %ymm2,  %ymm4, %ymm4

    vmovupd    96(%rdx,%rax,8),    %ymm11
    vmulpd     %ymm11, %ymm3, %ymm3
    vaddpd     %ymm3,  %ymm4, %ymm4

    addq       $16, %rax
    subq       $16, %rdi
    cmpq       $16, %rdi
    jae        .Lloop16

.Ltail:
    # Tail: 4 doubles per iteration (0 <= remaining < 16)
    cmpq    $4, %rdi
    jb      .Lscalar
.Lloop4:
    vmovupd    (%rsi,%rax,8),      %ymm0
    vmovupd    (%rdx,%rax,8),      %ymm1
    vmulpd     %ymm1, %ymm0, %ymm0
    vaddpd     %ymm0, %ymm5, %ymm5

    addq       $4, %rax
    subq       $4, %rdi
    cmpq       $4, %rdi
    jae        .Lloop4

.Lscalar:
    # Scalar tail (0 <= remaining < 4)
    testq   %rdi, %rdi
    jz      .Ldone
.Lloop1:
    vmovsd     (%rsi,%rax,8),      %xmm0
    vmulsd     (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd     %xmm0, %xmm6, %xmm6

    incq       %rax
    decq       %rdi
    jnz        .Lloop1

.Ldone:
    # Combine accumulators
    vaddpd        %ymm5, %ymm4, %ymm4        # acc0 + acc1 (4 lanes)
    vextractf128  $1, %ymm4, %xmm0           # upper two lanes
    vaddpd        %xmm4, %xmm0, %xmm0        # pairwise lane sums
    vhaddpd       %xmm0, %xmm0, %xmm0        # both lanes = total of 4
    vaddsd        %xmm6, %xmm0, %xmm0        # add scalar remainder
    vzeroupper
    ret

    .size   dot, .-dot
