.section .rodata
.align 16
one:
    .double 1.0
zero:
    .double 0.0
abs_mask128:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
dbl_max:
    .double 1.7976931348623157e+308

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    /* Compute inv_dx = 1.0 / dx */
    movsd   one(%rip), %xmm2        /* xmm2 = 1.0 */
    divsd   %xmm0, %xmm2            /* xmm2 = 1.0 / dx */
    /* max_R = 0.0 */
    movsd   zero(%rip), %xmm3       /* xmm3 = 0.0 */
    /* Load absolute value mask (128-bit, both lanes) */
    movapd  abs_mask128(%rip), %xmm4  /* xmm4 = abs mask */

    /* Check n <= 0 (spec says n>=1, but be safe) */
    testq   %rdi, %rdi
    jle     .Lcheck_zero

    movq    %rdi, %rcx              /* rcx = n */
    movq    %rsi, %rdx              /* rdx = pointer to current cell */

.Lloop:
    /* Load rho, ux, p, gamma */
    movsd   (%rdx), %xmm5           /* rho */
    movsd   8(%rdx), %xmm6          /* ux */
    movsd   32(%rdx), %xmm7         /* p */
    movsd   40(%rdx), %xmm0         /* gamma (reuse xmm0, dx no longer needed) */

    /* a2 = gamma * p / rho */
    mulsd   %xmm7, %xmm0            /* gamma * p */
    divsd   %xmm5, %xmm0            /* a2 */
    sqrtsd  %xmm0, %xmm0            /* a = sqrt(a2) */

    /* s = |ux| + a */
    andpd   %xmm4, %xmm6            /* absolute value of ux */
    addsd   %xmm0, %xmm6            /* s */

    /* R_i = s * inv_dx */
    mulsd   %xmm2, %xmm6            /* R_i */

    /* max_R = max(max_R, R_i) */
    maxsd   %xmm6, %xmm3

    addq    $56, %rdx               /* advance to next cell (7 doubles = 56 bytes) */
    decq    %rcx
    jne     .Lloop

.Lcheck_zero:
    /* if max_R == 0 return DBL_MAX else return cfl / max_R */
    ucomisd zero(%rip), %xmm3       /* compare max_R with 0 */
    je      .Lreturn_max
    divsd   %xmm3, %xmm1            /* cfl / max_R */
    movapd  %xmm1, %xmm0
    ret

.Lreturn_max:
    movsd   dbl_max(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt

.section .note.GNU-stack,"",@progbits
