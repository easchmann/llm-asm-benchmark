    .text
    .globl axpy
    .type axpy, @function

/* void axpy(long n, double a, const double *x, double *y)
 * rdi = n, xmm0 = a, rsi = x, rdx = y
 */
axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    /* broadcast a into ymm1 (low 128 also usable as xmm1) */
    vmovddup %xmm0, %xmm1              /* xmm1 = {a, a} */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = {a,a,a,a} */

    xorq    %rax, %rax                 /* i = 0 */

    /* main loop: 16 doubles per iteration */
    movq    %rdi, %rcx
    andq    $-16, %rcx
    jz      .Ltail8
.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5

    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  96(%rdx,%rax,8), %ymm5, %ymm5

    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    vmovupd %ymm4, 64(%rdx,%rax,8)
    vmovupd %ymm5, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Ltail8:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $8, %rcx
    jb      .Ltail4

    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    addq    $8, %rax

.Ltail4:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jb      .Ltail2

    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax

.Ltail2:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $2, %rcx
    jb      .Ltail1

    vmovupd (%rsi,%rax,8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovupd %xmm2, (%rdx,%rax,8)
    addq    $2, %rax

.Ltail1:
    cmpq    %rdi, %rax
    jae     .Lend

    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)

.Lend:
    vzeroupper
.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
