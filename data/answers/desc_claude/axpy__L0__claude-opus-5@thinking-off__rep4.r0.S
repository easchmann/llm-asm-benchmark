    .text
    .globl axpy
    .type axpy, @function
# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1        # ymm1 = {a,a,a,a}
    xorq    %rax, %rax               # i = 0

    movq    %rdi, %rcx
    andq    $-16, %rcx               # rcx = n rounded down to multiple of 16
    jz      .Ltail4

.Lloop16:
    vmovupd 0(%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmovupd 0(%rdx,%rax,8), %ymm6
    vmovupd 32(%rdx,%rax,8), %ymm7
    vmovupd 64(%rdx,%rax,8), %ymm8
    vmovupd 96(%rdx,%rax,8), %ymm9

    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5

    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5

    vmovupd %ymm2, 0(%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    vmovupd %ymm4, 64(%rdx,%rax,8)
    vmovupd %ymm5, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Ltail4:
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Ltail1

.Lloop4:
    vmovupd 0(%rsi,%rax,8), %ymm2
    vmovupd 0(%rdx,%rax,8), %ymm6
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd %ymm2, 0(%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail1:
    cmpq    %rdi, %rax
    jae     .Lend

.Lloop1:
    vmovsd  0(%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  0(%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, 0(%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lend:
    vzeroupper
.Ldone:
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
