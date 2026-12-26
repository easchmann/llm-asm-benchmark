/* spark_cfldt: x86-64 GNU as (AT&T), System V ABI.
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * Scalar SSE2 implementation. Per cell:
 *   rate = (|velx| + sqrt(gamma*p/rho)) * (1/dx)
 *   update maxrate when rate*cfl > maxrate*cfl (maxrate*cfl is cached in xmm4)
 * Returns cfl/maxrate, or DBL_MAX if maxrate == 0.
 */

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

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            /* xmm2 = inv = 1.0/dx */

    xorpd   %xmm3, %xmm3            /* xmm3 = maxrate = 0.0 */
    xorpd   %xmm4, %xmm4
    mulsd   %xmm1, %xmm4            /* xmm4 = maxrate*cfl */

    xor     %eax, %eax              /* i = 0 */
    mov     %rsi, %rcx              /* c = q */
    test    %rdi, %rdi
    jle     .Lfinish

.Lloop:
    movsd   8(%rcx), %xmm5          /* VELX */
    andpd   .Labsmask(%rip), %xmm5  /* u = |velx| */

    movsd   40(%rcx), %xmm7         /* GAMC */
    mulsd   32(%rcx), %xmm7         /* gamma * PRES */
    movsd   (%rcx), %xmm6           /* DENS */
    divsd   %xmm6, %xmm7            /* gamma*p/rho */
    sqrtsd  %xmm7, %xmm7            /* sqrt(...) */
    addsd   %xmm5, %xmm7            /* u + sqrt */
    mulsd   %xmm2, %xmm7            /* rate = (...) * inv */

    movapd  %xmm7, %xmm5
    mulsd   %xmm1, %xmm5            /* t = rate*cfl */
    ucomisd %xmm4, %xmm5            /* t > maxrate*cfl ? (false if unordered) */
    jbe     .Lnext
    movapd  %xmm7, %xmm3            /* maxrate = rate */
    movapd  %xmm5, %xmm4            /* maxrate*cfl = t */

.Lnext:
    inc     %rax
    add     $56, %rcx               /* 7 doubles per cell */
    cmp     %rdi, %rax
    jl      .Lloop

.Lfinish:
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm3            /* maxrate != 0.0 ? */
    jne     .Lnonzero
    jp      .Lnonzero
    movsd   .Ldblmax(%rip), %xmm0  /* return DBL_MAX */
    ret

.Lnonzero:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0            /* cfl / maxrate */
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
