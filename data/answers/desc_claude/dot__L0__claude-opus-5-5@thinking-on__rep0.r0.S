    .text
    .globl  dot
    .type   dot, @function
# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y; result in xmm0
dot:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rax, %rax              # i = 0

    # Main loop: 16 doubles per iteration
    movq    %rdi, %rcx
    subq    $16, %rcx               # rcx = n - 16
    jl      .Lafter16
.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7
    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %rcx, %rax
    jle     .Lloop16
.Lafter16:

    # Loop: 4 doubles per iteration
    movq    %rdi, %rcx
    subq    $4, %rcx                # rcx = n - 4
    cmpq    %rcx, %rax
    jg      .Lafter4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .Lloop4
.Lafter4:

    # Combine accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # scalar sum in xmm0[0]

    # Scalar tail
    cmpq    %rdi, %rax
    jge     .Ldone
.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail
.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
