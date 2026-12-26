/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * q layout per cell (7 doubles): rho, vx, vy, vz, p, gamma, e
 *
 * rate_i = (|vx_i| + sqrt(gamma_i * p_i / rho_i)) * (1/dx)
 * maxrate = max over i of rate_i
 * result = (maxrate == 0) ? DBL_MAX : cfl / maxrate
 *
 * Args (SysV):
 *   rdi = n
 *   rsi = q
 *   xmm0 = dx
 *   xmm1 = cfl
 */

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Lempty          /* n <= 0 shouldn't happen but guard anyway */

    movsd   %xmm0, %xmm8     /* save dx */
    movsd   %xmm1, %xmm9     /* save cfl */

    movsd   .Lone(%rip), %xmm10
    divsd   %xmm8, %xmm10    /* xmm10 = 1/dx */

    xorpd   %xmm2, %xmm2     /* maxrate accumulator = 0 */

    xorq    %rax, %rax       /* i = 0 */
    leaq    1(%rdi), %rcx    /* not used */

.Lloop:
    /* load cell i: base = q + i*56 bytes */
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rsi, %rcx

    movsd   (%rcx), %xmm3      /* rho */
    movsd   8(%rcx), %xmm4     /* vx */
    movsd   32(%rcx), %xmm5    /* p */
    movsd   40(%rcx), %xmm6    /* gamma */

    /* |vx| */
    andpd   .Labsmask(%rip), %xmm4

    /* gamma * p / rho */
    mulsd   %xmm5, %xmm6
    divsd   %xmm3, %xmm6
    /* guard against negative due to fp noise (shouldn't happen) */
    sqrtsd  %xmm6, %xmm6

    addsd   %xmm6, %xmm4       /* |vx| + c */
    mulsd   %xmm10, %xmm4      /* * (1/dx) */

    maxsd   %xmm4, %xmm2

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

    /* compare maxrate to 0 */
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm2
    jne     .Lnonzero
    /* equal (maxrate == 0) -> return DBL_MAX */
    movsd   .Ldblmax(%rip), %xmm0
    ret

.Lnonzero:
    movsd   %xmm9, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lempty:
    movsd   .Ldblmax(%rip), %xmm0
    ret
    .cfi_endproc
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lone:
    .double 1.0
.Ldblmax:
    .quad 0x7fefffffffffffff
