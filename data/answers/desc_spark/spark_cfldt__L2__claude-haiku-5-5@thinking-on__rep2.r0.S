/* spark_cfldt: CFL timestep, x86-64 System V, GNU as (AT&T syntax).
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * Cell layout (7 doubles): rho@0, u@8, v@16, w@24, p@32, gamma@40, e@48
 * Register use:
 *   rdi = n, rsi = q pointer (advanced by 56 bytes per cell), rcx = loop index
 *   xmm0 = dx (then result), xmm1 = cfl, xmm2 = lambda = 1/dx
 *   xmm3 = R* (running max), xmm4 = cfl*R* (running max of scaled value)
 *   xmm5..xmm8 = scratch, xmm7 = |.| sign-clear mask
 */

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function

spark_cfldt:
    /* lambda = 1.0 / dx */
    movabsq $0x3FF0000000000000, %rax
    movq    %rax, %xmm2
    divsd   %xmm0, %xmm2

    /* abs mask */
    movabsq $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm7

    xorpd   %xmm3, %xmm3            /* R*       = 0 */
    xorpd   %xmm4, %xmm4            /* cfl*R*   = 0 */
    xorl    %ecx, %ecx              /* i        = 0 */

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   8(%rsi), %xmm5          /* u */
    andpd   %xmm7, %xmm5            /* |u| */

    movsd   40(%rsi), %xmm6         /* gamma */
    mulsd   32(%rsi), %xmm6         /* gamma * p */
    divsd   (%rsi), %xmm6           /* a^2 = gamma*p / rho */
    sqrtsd  %xmm6, %xmm6            /* sqrt(a^2) */
    addsd   %xmm5, %xmm6            /* s = |u| + sqrt(a^2) */
    mulsd   %xmm2, %xmm6            /* R = s * lambda */

    movapd  %xmm6, %xmm8
    mulsd   %xmm1, %xmm8            /* cfl * R */

    /* if (cfl*R > cfl*R*) { R* = R; cfl*R* = cfl*R } */
    ucomisd %xmm4, %xmm8
    jbe     .Lnext                  /* also taken on unordered (NaN) */
    movapd  %xmm6, %xmm3
    movapd  %xmm8, %xmm4

.Lnext:
    addq    $56, %rsi
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    je      .Lzero                  /* R* == 0 -> DBL_MAX */

    movapd  %xmm1, %xmm0            /* cfl / R* */
    divsd   %xmm3, %xmm0
    ret

.Lzero:
    movabsq $0x7FEFFFFFFFFFFFFF, %rax   /* DBL_MAX */
    movq    %rax, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
