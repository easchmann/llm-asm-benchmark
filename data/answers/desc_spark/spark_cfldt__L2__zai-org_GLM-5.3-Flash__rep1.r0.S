/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
 * Uses SSE2 only. No external calls.
 *
 * Cell layout (7 doubles each):
 *   q[7*i+0] = density
 *   q[7*i+1] = x-velocity
 *   q[7*i+4] = pressure
 *   q[7*i+5] = gamma
 *
 * Computes R* = max(0, max_i (|u_i| + sqrt(gamma_i*p_i/rho_i)) / dx)
 * and returns cfl / R*, or DBL_MAX if R* == 0.
 */
    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */

    pxor    %xmm2, %xmm2                /* xmm2 = R* accumulator, start at 0 */

    /* lambda = 1.0 / dx */
    movsd   .Lone(%rip), %xmm7
    divsd   %xmm0, %xmm7                /* xmm7 = 1/dx */

    /* end pointer: q + 7*n doubles = q + 56*n bytes */
    imul    $56, %rdi, %rcx
    lea     (%rsi,%rcx,1), %rdx         /* rdx = one-past-the-end of cells */

.Lloop:
    movsd   (%rsi), %xmm3               /* rho   */
    movsd   8(%rsi), %xmm4              /* u     */
    movsd   32(%rsi), %xmm5             /* p     */
    movsd   40(%rsi), %xmm6             /* gamma */

    mulsd   %xmm6, %xmm5                /* p * gamma         */
    divsd   %xmm3, %xmm5                /* a^2 = gamma*p/rho */
    sqrtsd  %xmm5, %xmm5                /* sqrt(a^2)         */

    andpd   .Labsmask(%rip), %xmm4      /* |u|               */
    addsd   %xmm4, %xmm5                /* s = |u| + sqrt(a^2) */
    mulsd   %xmm7, %xmm5                /* R = s * (1/dx)    */

    maxsd   %xmm5, %xmm2                /* R* = max(R*, R)   */

    add     $56, %rsi
    cmp     %rdx, %rsi
    jb      .Lloop

.Ldone:
    /* if R* != 0: result = cfl / R*, else DBL_MAX */
    pxor    %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jne     .Lok                        /* R* != 0 (also excludes NaN path) */

    movabsq $0x7fefffffffffffff, %rax   /* DBL_MAX bit pattern */
    movq    %rax, %xmm0
    ret

.Lok:
    movaps  %xmm1, %xmm0                /* cfl */
    divsd   %xmm2, %xmm0                /* cfl / R* */
    ret
.Lend:
    .size   spark_cfldt, .Lend - spark_cfldt

    .section .rodata
    .balign 16
.Labsmask:
    .quad 0x7fffffffffffffff            /* |x| mask, lane 0 */
    .quad 0x7fffffffffffffff            /* |x| mask, lane 1 */
.Lone:
    .double 1.0
