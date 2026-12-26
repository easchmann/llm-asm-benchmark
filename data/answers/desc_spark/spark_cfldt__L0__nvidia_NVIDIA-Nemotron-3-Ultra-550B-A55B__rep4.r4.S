.section .rodata
.align 8
one:        .double 1.0
dbl_max:    .double 1.7976931348623157e+308

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    .cfi_startproc
    /* %rdi = n, %rsi = q, %xmm0 = dx, %xmm1 = cfl */

    /* inv = 1.0 / dx */
    vmovsd  one(%rip), %xmm3
    vdivsd  %xmm0, %xmm3, %xmm0          /* %xmm0 = 1.0 / dx */

    /* maxrate = 0.0 */
    vxorpd  %xmm2, %xmm2, %xmm2

    /* generate absolute value mask (clear sign bit) in %xmm7 */
    vxorpd  %xmm7, %xmm7, %xmm7
    vcmpeqpd %xmm7, %xmm7, %xmm7         /* all bits 1 */
    vpsrlq  $1, %xmm7, %xmm7             /* 0x7FFFFFFFFFFFFFFF in each 64-bit lane */

    /* loop counter */
    movq    %rdi, %rcx                   /* %rcx = n */
    testq   %rcx, %rcx
    jle     .Lend_loop                   /* n >= 1 per spec, but safe */

    /* cell pointer */
    movq    %rsi, %r8                    /* %r8 = q */

.Lloop:
    /* Load cell data: 7 doubles per cell, stride 56 bytes */
    vmovsd  8(%r8), %xmm3                /* VELX */
    vmovsd  0(%r8), %xmm4                /* DENS */
    vmovsd  32(%r8), %xmm5               /* PRES */
    vmovsd  40(%r8), %xmm6               /* GAMC */

    /* u = fabs(VELX) */
    vandpd  %xmm7, %xmm3, %xmm3          /* %xmm3 = |VELX| */

    /* term = GAMC * PRES / DENS */
    vmulsd  %xmm6, %xmm5, %xmm5          /* %xmm5 = GAMC * PRES */
    vdivsd  %xmm4, %xmm5, %xmm5          /* %xmm5 = term */

    /* sqrt_term = sqrt(term) */
    vsqrtsd %xmm5, %xmm5, %xmm5

    /* rate = (u + sqrt_term) * inv */
    vaddsd  %xmm3, %xmm5, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3

    /* maxrate = max(maxrate, rate) */
    vmaxsd  %xmm3, %xmm2, %xmm2

    addq    $56, %r8
    decq    %rcx
    jnz     .Lloop

.Lend_loop:
    /* if maxrate != 0.0 return cfl / maxrate else return DBL_MAX */
    vxorpd  %xmm3, %xmm3, %xmm3          /* zero */
    vucomisd %xmm2, %xmm3                /* compare maxrate with 0 */
    jp      .Ldivide                     /* unordered (NaN) -> treat as non-zero */
    je      .Lreturn_dbl_max             /* maxrate == 0.0 */

.Ldivide:
    vdivsd  %xmm2, %xmm1, %xmm0          /* %xmm0 = cfl / maxrate */
    ret

.Lreturn_dbl_max:
    vmovsd  dbl_max(%rip), %xmm0
    ret
    .cfi_endproc
.size spark_cfldt, .-spark_cfldt
