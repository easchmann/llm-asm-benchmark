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

    /* broadcast a into ymm1 (and xmm1) */
    vmovddup %xmm0, %xmm1              /* xmm1 = [a, a] */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = [a,a,a,a] */

    xorq    %rax, %rax                 /* index i = 0 */

    movq    %rdi, %rdx
    andq    $-16, %rdx                 /* rdx = n & ~15 */
    jz      .Ltail8

.Lloop16:
    vmulpd  0(%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm2, 0(%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    vmovupd %ymm4, 64(%rsi,%rax,8)
    vmovupd %ymm5, 96(%rsi,%rax,8)
    addq    $16, %rax
    cmpq    %rdx, %rax
    jb      .Lloop16

.Ltail8:
    movq    %rdi, %rdx
    andq    $-8, %rdx                  /* rdx = n & ~7 */
    cmpq    %rdx, %rax
    jae     .Ltail4

    vmulpd  0(%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmovupd %ymm2, 0(%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    addq    $8, %rax

.Ltail4:
    movq    %rdi, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jae     .Ltail2

    vmulpd  0(%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, 0(%rsi,%rax,8)
    addq    $4, %rax

.Ltail2:
    movq    %rdi, %rdx
    andq    $-2, %rdx
    cmpq    %rdx, %rax
    jae     .Ltail1

    vmulpd  0(%rsi,%rax,8), %xmm1, %xmm2
    vmovupd %xmm2, 0(%rsi,%rax,8)
    addq    $2, %rax

.Ltail1:
    cmpq    %rdi, %rax
    jae     .Lcleanup

    vmulsd  0(%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, 0(%rsi,%rax,8)

.Lcleanup:
    vzeroupper
.Ldone:
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
