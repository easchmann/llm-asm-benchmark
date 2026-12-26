    .text
    .globl scal
    .type scal, @function

/* void scal(long n, double a, double *x)
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 */
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Broadcast a into ymm1 (and xmm1 for scalar/SSE paths) */
    vmovddup %xmm0, %xmm1               /* xmm1 = [a, a] */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = [a, a, a, a] */

    xorq    %rax, %rax                  /* index i */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq    %rdi, %rdx
    andq    $-16, %rdx                  /* rdx = n & ~15 */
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
    /* remaining count in rcx */
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $8, %rcx
    jb      .Ltail4
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmovupd %ymm2, (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    addq    $8, %rax
    subq    $8, %rcx

.Ltail4:
    cmpq    $4, %rcx
    jb      .Ltail2
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx

.Ltail2:
    cmpq    $2, %rcx
    jb      .Ltail1
    vmulpd  (%rsi,%rax,8), %xmm1, %xmm2
    vmovupd %xmm2, (%rsi,%rax,8)
    addq    $2, %rax
    subq    $2, %rcx

.Ltail1:
    testq   %rcx, %rcx
    jz      .Lend
    vmulsd  (%rsi,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)

.Lend:
    vzeroupper
.Ldone:
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
