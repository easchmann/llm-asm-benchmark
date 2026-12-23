    .text
    .globl  axpy
    .type   axpy, @function
# void axpy(long n /* rdi */, double a /* xmm0 */,
#           const double *x /* rsi */, double *y /* rdx */)
axpy:
    vbroadcastsd %xmm0, %ymm2       # ymm2 = { a, a, a, a }

    xorl    %ecx, %ecx              # i = 0

    # Main loop: 16 elements per iteration
    movq    %rdi, %rax
    andq    $-16, %rax              # n rounded down to multiple of 16
    jmp     .Ltest16
.Lloop16:
    vmovupd 0(%rsi,%rcx,8), %ymm0
    vmovupd 32(%rsi,%rcx,8), %ymm1
    vmovupd 64(%rsi,%rcx,8), %ymm3
    vmovupd 96(%rsi,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  0(%rdx,%rcx,8), %ymm0, %ymm0
    vaddpd  32(%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  64(%rdx,%rcx,8), %ymm3, %ymm3
    vaddpd  96(%rdx,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm0, 0(%rdx,%rcx,8)
    vmovupd %ymm1, 32(%rdx,%rcx,8)
    vmovupd %ymm3, 64(%rdx,%rcx,8)
    vmovupd %ymm4, 96(%rdx,%rcx,8)
    addq    $16, %rcx
.Ltest16:
    cmpq    %rax, %rcx
    jl      .Lloop16

    # Remaining blocks of 4 elements
    movq    %rdi, %rax
    andq    $-4, %rax               # n rounded down to multiple of 4
    jmp     .Ltest4
.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  (%rdx,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
.Ltest4:
    cmpq    %rax, %rcx
    jl      .Lloop4

    # Scalar tail
    jmp     .Ltest1
.Lloop1:
    vmovsd  (%rsi,%rcx,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0     # low lane of ymm2 still holds a
    vaddsd  (%rdx,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rcx,8)
    incq    %rcx
.Ltest1:
    cmpq    %rdi, %rcx
    jl      .Lloop1

    vzeroupper
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
