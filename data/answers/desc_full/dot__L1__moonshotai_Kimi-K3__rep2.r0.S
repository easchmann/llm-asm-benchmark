    .text
    .p2align 4
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
dot:
    vxorpd  %ymm0, %ymm0, %ymm0       # accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rax, %rax                # element index
    movq    %rdi, %rcx
    shrq    $4, %rcx                  # number of 16-element blocks
    jz      .Ltail_setup

.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rax,8), %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi,%rax,8), %ymm4
    vmulpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi,%rax,8), %ymm4
    vmulpd  96(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rax
    decq    %rcx
    jnz     .Lloop16

.Ltail_setup:
    movq    %rdi, %rcx
    andq    $15, %rcx                 # remaining elements
    cmpq    $4, %rcx
    jb      .Lreduce

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lloop4

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    decq    %rcx
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
