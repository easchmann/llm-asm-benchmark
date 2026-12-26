    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n
 *   rsi = q
 *   xmm0 = dx
 *   xmm1 = cfl
 */
spark_cfldt:
    .cfi_startproc
    /* inv = 1.0 / dx */
    vmovsd      .LC_one(%rip), %xmm2
    vdivsd      %xmm0, %xmm2, %xmm2      /* xmm2 = inv */
    vxorpd      %xmm3, %xmm3, %xmm3      /* xmm3 = maxrate = 0.0 */

    testq       %rdi, %rdi
    jle         .Ldone

    vmovapd     .LC_absmask(%rip), %xmm5 /* abs mask */

.Lloop:
    vmovsd      0(%rsi), %xmm4           /* dens  */
    vmovsd      8(%rsi), %xmm0           /* velx  */
    vmovsd      32(%rsi), %xmm6          /* pres  */
    vmovsd      40(%rsi), %xmm7          /* gamc  */

    vandpd      %xmm5, %xmm0, %xmm0      /* u = |velx| */
    vmulsd      %xmm6, %xmm7, %xmm7      /* gamc*pres */
    vdivsd      %xmm4, %xmm7, %xmm7      /* /dens */
    vsqrtsd     %xmm7, %xmm7, %xmm7      /* sqrt(...) */
    vaddsd      %xmm7, %xmm0, %xmm0      /* u + c */
    vmulsd      %xmm2, %xmm0, %xmm0      /* * inv -> rate */

    /* if (rate > maxrate) maxrate = rate; */
    vcmpltsd    %xmm0, %xmm3, %xmm7      /* mask = (maxrate < rate) */
    vblendvpd   %xmm7, %xmm0, %xmm3, %xmm3

    addq        $56, %rsi
    decq        %rdi
    jne         .Lloop

.Ldone:
    /* return maxrate != 0.0 ? cfl / maxrate : DBL_MAX */
    vxorpd      %xmm4, %xmm4, %xmm4
    vucomisd    %xmm4, %xmm3
    je          .Lmax
    vdivsd      %xmm3, %xmm1, %xmm0
    ret
.Lmax:
    vmovsd      .LC_dblmax(%rip), %xmm0
    ret
    .cfi_endproc
    .size spark_cfldt, .-spark_cfldt

    .section    .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LC_one:
    .quad   0x3ff0000000000000      /* 1.0 */
.LC_dblmax:
    .quad   0x7fefffffffffffff      /* DBL_MAX */
    .section    .note.GNU-stack,"",@progbits
