/* spark_cfldt: CFL time-step from primitive state array
 *   double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 *   maxval = max_i ( |u_i| + sqrt(gamma_i * p_i / rho_i) )
 *   maxrate = maxval * (1/dx)
 *   return maxrate != 0 ? cfl/maxrate : DBL_MAX
 *
 * (max of x*c over i equals (max x)*c for a fixed positive c, since
 *  rounding of multiplication is monotone, so the result is identical
 *  to scaling each cell's rate individually.)
 *
 * call-id: 980607
 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    /* absolute-value mask 0x7fffffffffffffff in all lanes */
    vpcmpeqd    %ymm5, %ymm5, %ymm5
    vpsrlq      $1, %ymm5, %ymm5
    /* accumulator = 0 */
    vxorpd      %ymm3, %ymm3, %ymm3

    cmpq        $4, %rdi
    jl          .Lreduce

.Lloop4:
    /* rho: offsets 0, 56, 112, 168 */
    vmovsd      0(%rsi), %xmm4
    vmovhpd     56(%rsi), %xmm4, %xmm4
    vmovsd      112(%rsi), %xmm6
    vmovhpd     168(%rsi), %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm4, %ymm4

    /* u: offsets 8, 64, 120, 176 */
    vmovsd      8(%rsi), %xmm7
    vmovhpd     64(%rsi), %xmm7, %xmm7
    vmovsd      120(%rsi), %xmm6
    vmovhpd     176(%rsi), %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm7, %ymm7

    /* p: offsets 32, 88, 144, 200 */
    vmovsd      32(%rsi), %xmm8
    vmovhpd     88(%rsi), %xmm8, %xmm8
    vmovsd      144(%rsi), %xmm6
    vmovhpd     200(%rsi), %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm8, %ymm8

    /* gamma: offsets 40, 96, 152, 208 */
    vmovsd      40(%rsi), %xmm9
    vmovhpd     96(%rsi), %xmm9, %xmm9
    vmovsd      152(%rsi), %xmm6
    vmovhpd     208(%rsi), %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm9, %ymm9

    vmulpd      %ymm9, %ymm8, %ymm8     /* gamma*p            */
    vdivpd      %ymm4, %ymm8, %ymm8     /* gamma*p/rho        */
    vsqrtpd     %ymm8, %ymm8            /* sound speed        */
    vandpd      %ymm5, %ymm7, %ymm7     /* |u|                */
    vaddpd      %ymm8, %ymm7, %ymm7     /* |u| + c            */
    vmaxpd      %ymm7, %ymm3, %ymm3     /* running maximum    */

    addq        $224, %rsi
    subq        $4, %rdi
    cmpq        $4, %rdi
    jge         .Lloop4

.Lreduce:
    /* horizontal maximum of ymm3 -> xmm3 (scalar) */
    vextractf128 $1, %ymm3, %xmm4
    vmaxpd      %xmm4, %xmm3, %xmm3
    vunpckhpd   %xmm3, %xmm3, %xmm4
    vmaxsd      %xmm4, %xmm3, %xmm3

    testq       %rdi, %rdi
    jle         .Ldone

.Lloop1:
    vmovsd      32(%rsi), %xmm8         /* p                  */
    vmulsd      40(%rsi), %xmm8, %xmm8  /* * gamma            */
    vdivsd      0(%rsi), %xmm8, %xmm8   /* / rho              */
    vsqrtsd     %xmm8, %xmm8, %xmm8
    vmovsd      8(%rsi), %xmm7          /* u                  */
    vandpd      %xmm5, %xmm7, %xmm7     /* |u|                */
    vaddsd      %xmm8, %xmm7, %xmm7
    vmaxsd      %xmm7, %xmm3, %xmm3
    addq        $56, %rsi
    decq        %rdi
    jnz         .Lloop1

.Ldone:
    vmovsd      .LC_one(%rip), %xmm2
    vdivsd      %xmm0, %xmm2, %xmm2     /* 1/dx               */
    vmulsd      %xmm2, %xmm3, %xmm3     /* maxrate            */

    vxorpd      %xmm4, %xmm4, %xmm4
    vucomisd    %xmm4, %xmm3
    je          .Lzero

    vdivsd      %xmm3, %xmm1, %xmm0     /* cfl / maxrate      */
    vzeroupper
    ret

.Lzero:
    vmovsd      .LC_dblmax(%rip), %xmm0
    vzeroupper
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  8
.LC_one:
    .quad   0x3FF0000000000000          /* 1.0      */
.LC_dblmax:
    .quad   0x7FEFFFFFFFFFFFFF          /* DBL_MAX  */

    .section .note.GNU-stack,"",@progbits
