    .text
    .globl scal
    .type scal, @function

/*
 * void scal(long n, double a, double *x)
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 */
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Broadcast a into ymm1 (4 doubles) */
    vmovddup    %xmm0, %xmm1            /* xmm1 = [a, a] */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = [a, a, a, a] */

    movq    %rdi, %rcx                  /* remaining count */
    xorq    %rax, %rax                  /* index */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq    %rcx, %rdx
    andq    $-16, %rdx                  /* rdx = n rounded down to mult of 16 */
    jz      .Ltail8

.Lloop16:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm2, (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    vmovupd %ymm4, 64(%rsi,%rax,8)
    vmovupd %ymm5, 96(%rsi,%rax,8)
    addq    $16, %rax
    cmpq    %rdx, %rax
    jb      .Lloop16

.Ltail8:
    movq    %rcx, %rdx
    subq    %rax, %rdx                  /* remaining */
    cmpq    $8, %rdx
    jb      .Ltail4

    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmovupd %ymm2, (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    addq    $8, %rax
    subq    $8, %rdx

.Ltail4:
    cmpq    $4, %rdx
    jb      .Ltail2

    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    subq    $4, %rdx

.Ltail2:
    cmpq    $2, %rdx
    jb      .Ltail1

    vmulpd  (%rsi,%rax,8), %xmm1, %xmm2
    vmovupd %xmm2, (%rsi,%rax,8)
    addq    $2, %rax
    subq    $2, %rdx

.Ltail1:
    testq   %rdx, %rdx
    jz      .Lend

    vmulsd  (%rsi,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)

.Lend:
    vzeroupper
.Ldone:
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
