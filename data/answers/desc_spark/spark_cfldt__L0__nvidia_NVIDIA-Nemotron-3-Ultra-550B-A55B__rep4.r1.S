.section .rodata
.align 16
one:        .double 1.0
zero:       .double 0.0
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF
dbl_max:    .double 1.7976931348623157e+308

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    .cfi_startproc
    /* xmm0 = dx, xmm1 = cfl, rdi = n, rsi = q */
    vmovsd  xmm3, one(%rip)
    vdivsd  xmm0, xmm3, xmm0          /* xmm0 = 1.0 / dx (inv) */
    vxorpd  xmm2, xmm2, xmm2          /* maxrate = 0.0 */

    mov     rcx, rdi                  /* rcx = n */
    test    rcx, rcx
    jle     .Lend_loop                /* n >= 1 per spec, but safe */

    mov     r8, rsi                   /* r8 = current cell pointer */

.Lloop:
    /* Load cell data: 7 doubles per cell, stride 56 bytes */
    vmovsd  xmm3, 8(r8)               /* VELX */
    vmovsd  xmm4, 0(r8)               /* DENS */
    vmovsd  xmm5, 32(r8)              /* PRES */
    vmovsd  xmm6, 40(r8)              /* GAMC */

    /* u = fabs(VELX) */
    vandpd  xmm3, xmm3, abs_mask(%rip)

    /* term = GAMC * PRES / DENS */
    vmulsd  xmm5, xmm6, xmm5          /* GAMC * PRES */
    vdivsd  xmm5, xmm5, xmm4          /* term */

    /* sqrt_term = sqrt(term) */
    vsqrtsd xmm5, xmm5, xmm5

    /* rate = (u + sqrt_term) * inv */
    vaddsd  xmm3, xmm3, xmm5
    vmulsd  xmm3, xmm3, xmm0

    /* maxrate = max(maxrate, rate) */
    vmaxsd  xmm2, xmm2, xmm3

    add     r8, 56
    dec     rcx
    jnz     .Lloop

.Lend_loop:
    /* if maxrate != 0.0 return cfl / maxrate else return DBL_MAX */
    vxorpd  xmm3, xmm3, xmm3
    vucomisd xmm2, xmm3
    jp      .Ldivide                  /* unordered (NaN) -> treat as non-zero */
    je      .Lreturn_dbl_max          /* maxrate == 0.0 */

.Ldivide:
    vdivsd  xmm0, xmm1, xmm2          /* xmm0 = cfl / maxrate */
    ret

.Lreturn_dbl_max:
    vmovsd  xmm0, dbl_max(%rip)
    ret
    .cfi_endproc
.size spark_cfldt, .-spark_cfldt
