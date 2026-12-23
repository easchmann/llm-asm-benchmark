/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * returns result in xmm0
 *
 * Cell layout (7 doubles, 56 bytes):
 *   0: DENS   8: VELX   16: VELY   24: VELZ   32: PRES   40: GAMC   48: RHOE
 */

    .text
    .p2align 4
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    vmovsd   .LCone(%rip), %xmm4
    vdivsd   %xmm0, %xmm4, %xmm4        /* xmm4 = inv = 1.0 / dx */
    vmovapd  %xmm1, %xmm5               /* xmm5 = cfl */
    vxorpd   %xmm6, %xmm6, %xmm6        /* xmm6 = maxrate*cfl = 0.0 */
    vxorpd   %xmm7, %xmm7, %xmm7        /* xmm7 = maxrate = 0.0 */
    vmovsd   .LCabs(%rip), %xmm8        /* xmm8 = 0x7fff... (abs mask) */
    movq     %rsi, %rax                 /* c = q */
    movq     %rdi, %rcx                 /* remaining cells */
    .p2align 4
.Lloop:
    vmovsd   8(%rax), %xmm0             /* VELX */
    vandpd   %xmm8, %xmm0, %xmm0        /* u = |VELX| */
    vmovsd   40(%rax), %xmm1            /* GAMC */
    vmulsd   32(%rax), %xmm1, %xmm1     /* GAMC * PRES */
    vdivsd   (%rax), %xmm1, %xmm1       /* / DENS */
    vsqrtsd  %xmm1, %xmm1, %xmm1        /* sqrt(...) */
    vaddsd   %xmm1, %xmm0, %xmm0        /* u + sqrt(...) */
    vmulsd   %xmm4, %xmm0, %xmm0        /* rate = (...) * inv */
    vmulsd   %xmm5, %xmm0, %xmm1        /* rate * cfl */
    vucomisd %xmm6, %xmm1               /* rate*cfl vs maxrate*cfl */
    jbe      .Lskip                     /* not greater: keep old max */
    vmovapd  %xmm1, %xmm6               /* maxrate*cfl = rate*cfl */
    vmovapd  %xmm0, %xmm7               /* maxrate = rate */
.Lskip:
    addq     $56, %rax
    subq     $1, %rcx
    jne      .Lloop

    vxorpd   %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm7               /* maxrate != 0.0 ? */
    je       .Lbig
    vmovapd  %xmm5, %xmm0
    vdivsd   %xmm7, %xmm0, %xmm0        /* return cfl / maxrate */
    ret
.Lbig:
    vmovsd   .LCmax(%rip), %xmm0        /* return DBL_MAX */
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata.cst8,"aM",@progbits,8
    .p2align 3
.LCone:
    .double  1.0
.LCabs:
    .quad    0x7fffffffffffffff         /* clears the sign bit */
.LCmax:
    .quad    0x7fefffffffffffff         /* DBL_MAX */

    .section .note.GNU-stack,"",@progbits
