/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * q: array of n cells, 7 doubles each:
 *    rho, u, v, w, p, gamma, eint
 *
 * a^2 = gamma*p/rho
 * s = |u| + sqrt(a^2)
 * lambda = 1/dx
 * R_i = s_i * lambda
 * R* = max(0, max_i R_i)
 * result = cfl/R* if R* != 0 else DBL_MAX
 *
 * Calling convention (SysV):
 *   rdi = n
 *   rsi = q
 *   xmm0 = dx
 *   xmm1 = cfl
 */

    .text
    .globl spark_cfldt
    .type spark_cfldt,@function

spark_cfldt:
    /* save cfl in xmm3, compute lambda = 1/dx in xmm2 */
    movapd  %xmm1, %xmm3        /* xmm3 = cfl */
    movsd   %xmm0, %xmm2        /* xmm2 = dx */

    movsd   .Lone(%rip), %xmm4
    divsd   %xmm2, %xmm4        /* xmm4 = lambda = 1/dx */

    xorpd   %xmm5, %xmm5        /* xmm5 = Rstar = 0.0 */

    xorq    %rax, %rax          /* i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movq    %rax, %rcx
    leaq    (%rcx,%rcx,2), %rcx   /* rcx = 3*i */
    leaq    (%rcx,%rcx), %rcx     /* rcx = 6*i */
    addq    %rax, %rcx            /* rcx = 7*i */
    shlq    $3, %rcx               /* byte offset = 7*i*8 */
    leaq    (%rsi,%rcx), %rdx     /* rdx -> &q[7*i] */

    movsd   (%rdx), %xmm6        /* rho */
    movsd   8(%rdx), %xmm7       /* u */
    movsd   32(%rdx), %xmm8      /* p */
    movsd   40(%rdx), %xmm9      /* gamma */

    /* a2 = gamma*p/rho */
    mulsd   %xmm8, %xmm9         /* gamma*p */
    divsd   %xmm6, %xmm9         /* a2 */

    sqrtsd  %xmm9, %xmm9         /* sqrt(a2) */

    /* |u| */
    movapd  %xmm7, %xmm10
    andpd   .Labsmask(%rip), %xmm10

    addsd   %xmm10, %xmm9        /* s = |u| + sqrt(a2) */

    mulsd   %xmm4, %xmm9         /* R_i = s * lambda */

    maxsd   %xmm9, %xmm5         /* Rstar = max(Rstar, R_i) */

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    /* if Rstar == 0 -> DBL_MAX, else cfl/Rstar */
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm5
    je      .Lzero

    movapd  %xmm3, %xmm0
    divsd   %xmm5, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lone:
    .double 1.0

    .align 8
.Ldblmax:
    .quad 0x7fefffffffffffff
