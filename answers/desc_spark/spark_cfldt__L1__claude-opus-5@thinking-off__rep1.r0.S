/* call-id: 968544 */
/* double spark_cfldt(long n, const double *q, double dx, double cfl) */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        /* %rdi = n, %rsi = q, %xmm0 = dx, %xmm1 = cfl */

        vmovsd      %xmm0, %xmm0, %xmm3        /* xmm3 = dx            */
        vmovsd      %xmm1, %xmm1, %xmm4        /* xmm4 = cfl           */
        vxorpd      %xmm2, %xmm2, %xmm2        /* xmm2 = maxrate = 0   */

        /* sign mask for fabs */
        vpcmpeqd    %xmm7, %xmm7, %xmm7
        vpsrlq      $1, %xmm7, %xmm7           /* 0x7fffffffffffffff   */

.Lloop:
        vmovsd      (%rsi), %xmm5              /* rho   */
        vmovsd      8(%rsi), %xmm6             /* u     */
        vmovsd      32(%rsi), %xmm0            /* p     */
        vmovsd      40(%rsi), %xmm1            /* gamma */

        vmulsd      %xmm1, %xmm0, %xmm0        /* gamma*p            */
        vdivsd      %xmm5, %xmm0, %xmm0        /* gamma*p/rho        */
        vsqrtsd     %xmm0, %xmm0, %xmm0        /* c                  */
        vandpd      %xmm7, %xmm6, %xmm6        /* |u|                */
        vaddsd      %xmm0, %xmm6, %xmm0        /* |u| + c            */
        vdivsd      %xmm3, %xmm0, %xmm0        /* rate = (|u|+c)/dx  */

        vmaxsd      %xmm2, %xmm0, %xmm2        /* maxrate            */

        addq        $56, %rsi
        decq        %rdi
        jnz         .Lloop

        /* if maxrate == 0 return DBL_MAX */
        vxorpd      %xmm1, %xmm1, %xmm1
        vucomisd    %xmm1, %xmm2
        je          .Lzero

        vdivsd      %xmm2, %xmm4, %xmm0        /* cfl / maxrate */
        ret

.Lzero:
        vmovsd      .LDBLMAX(%rip), %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .align  8
.LDBLMAX:
        .quad   0x7fefffffffffffff             /* DBL_MAX */

        .section .note.GNU-stack,"",@progbits
