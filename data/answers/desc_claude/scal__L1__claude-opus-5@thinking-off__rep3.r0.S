    .text
    .globl scal
    .type scal, @function

/*
 * void scal(long n, double a, double *x)
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *
 * x[i] = a * x[i]  for i in [0, n)
 */
scal:
    testq       %rdi, %rdi
    jle         .Ldone

    /* broadcast a into ymm1 (4 doubles) */
    vmovddup    %xmm0, %xmm1            /* xmm1 = {a, a} */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = {a, a, a, a} */

    xorq        %rax, %rax              /* i = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq        %rdi, %rcx
    andq        $-16, %rcx               /* rcx = n & ~15 */
    jz          .Ltail8

.Lloop16:
    vmulpd      0(%rsi,%rax,8), %ymm1, %ymm2
    vmulpd      32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd      64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd      96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd     %ymm2, 0(%rsi,%rax,8)
    vmovupd     %ymm3, 32(%rsi,%rax,8)
    vmovupd     %ymm4, 64(%rsi,%rax,8)
    vmovupd     %ymm5, 96(%rsi,%rax,8)
    addq        $16, %rax
    cmpq        %rcx, %rax
    jb          .Lloop16

.Ltail8:
    /* ---- 8 doubles ---- */
    movq        %rdi, %rcx
    subq        %rax, %rcx               /* remaining */
    cmpq        $8, %rcx
    jb          .Ltail4
    vmulpd      0(%rsi,%rax,8), %ymm1, %ymm2
    vmulpd      32(%rsi,%rax,8), %ymm1, %ymm3
    vmovupd     %ymm2, 0(%rsi,%rax,8)
    vmovupd     %ymm3, 32(%rsi,%rax,8)
    addq        $8, %rax
    subq        $8, %rcx

.Ltail4:
    /* ---- 4 doubles ---- */
    cmpq        $4, %rcx
    jb          .Ltail2
    vmulpd      0(%rsi,%rax,8), %ymm1, %ymm2
    vmovupd     %ymm2, 0(%rsi,%rax,8)
    addq        $4, %rax
    subq        $4, %rcx

.Ltail2:
    /* ---- 2 doubles ---- */
    cmpq        $2, %rcx
    jb          .Ltail1
    vmulpd      0(%rsi,%rax,8), %xmm1, %xmm2
    vmovupd     %xmm2, 0(%rsi,%rax,8)
    addq        $2, %rax
    subq        $2, %rcx

.Ltail1:
    /* ---- 1 double ---- */
    testq       %rcx, %rcx
    jz          .Lcleanup
    vmulsd      0(%rsi,%rax,8), %xmm1, %xmm2
    vmovsd      %xmm2, 0(%rsi,%rax,8)

.Lcleanup:
    vzeroupper
.Ldone:
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
