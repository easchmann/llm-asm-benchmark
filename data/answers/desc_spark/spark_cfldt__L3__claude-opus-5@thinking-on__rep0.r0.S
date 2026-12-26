/* spark_cfldt: largest stable timestep from CFL condition
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * q layout (7 doubles per cell): rho, vx, vy, vz, p, gamma, eint
 *   byte offsets inside a cell: rho=0, vx=8, p=32, gamma=40 ; stride = 56
 *
 * rate_i = (|vx_i| + sqrt(gamma_i*p_i/rho_i)) * (1/dx)
 * result = (max rate > 0) ? cfl / max rate : DBL_MAX
 *
 * call-id: 622951
 */

    .section .rodata.cst32
    .balign 32
.LC_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .section .rodata.cst8
    .balign 8
.LC_one:
    .quad 0x3ff0000000000000          /* 1.0     */
.LC_dblmax:
    .quad 0x7fefffffffffffff          /* DBL_MAX */

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function
spark_cfldt:
    /* inv_dx = 1.0 / dx  (scalar in xmm3, broadcast in ymm6) */
    vmovsd       .LC_one(%rip), %xmm3
    vdivsd       %xmm0, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm6

    vmovapd      .LC_abs(%rip), %ymm5        /* sign-bit mask        */
    vxorpd       %xmm7, %xmm7, %xmm7         /* accumulator = 0      */

    movq         %rdi, %rax
    subq         $4, %rax                    /* rax = n - 4          */
    js           .Ltail                      /* fewer than 4 cells   */

    .balign 16
.L4:
    /* gather four cells (224 bytes) using 128-bit pair loads */
    vmovupd      (%rsi), %xmm8
    vinsertf128  $1, 112(%rsi), %ymm8, %ymm8     /* [r0,v0 | r2,v2]  */
    vmovupd      56(%rsi), %xmm9
    vinsertf128  $1, 168(%rsi), %ymm9, %ymm9     /* [r1,v1 | r3,v3]  */
    vmovupd      32(%rsi), %xmm10
    vinsertf128  $1, 144(%rsi), %ymm10, %ymm10   /* [p0,g0 | p2,g2]  */
    vmovupd      88(%rsi), %xmm11
    vinsertf128  $1, 200(%rsi), %ymm11, %ymm11   /* [p1,g1 | p3,g3]  */

    vunpcklpd    %ymm9,  %ymm8,  %ymm12         /* rho   */
    vunpckhpd    %ymm9,  %ymm8,  %ymm8          /* vx    */
    vunpcklpd    %ymm11, %ymm10, %ymm13         /* p     */
    vunpckhpd    %ymm11, %ymm10, %ymm10         /* gamma */

    vmulpd       %ymm13, %ymm10, %ymm10         /* gamma*p          */
    vdivpd       %ymm12, %ymm10, %ymm10         /* gamma*p/rho      */
    vsqrtpd      %ymm10, %ymm10                 /* sound speed      */
    vandpd       %ymm5,  %ymm8,  %ymm8          /* |vx|             */
    vaddpd       %ymm10, %ymm8,  %ymm8          /* |vx| + cs        */
    vmulpd       %ymm6,  %ymm8,  %ymm8          /* * (1/dx)         */
    vmaxpd       %ymm8,  %ymm7,  %ymm7          /* running maximum  */

    addq         $224, %rsi
    subq         $4, %rax
    jns          .L4

.Ltail:
    addq         $4, %rax                       /* remaining cells  */

    /* horizontal maximum of ymm7 -> xmm7 (scalar) */
    vextractf128 $1, %ymm7, %xmm8
    vmaxpd       %xmm8, %xmm7, %xmm7
    vunpckhpd    %xmm7, %xmm7, %xmm8
    vmaxsd       %xmm8, %xmm7, %xmm7

    testq        %rax, %rax
    jle          .Lfinish

    .balign 16
.Lt1:
    vmovsd       32(%rsi), %xmm8                /* p                */
    vmulsd       40(%rsi), %xmm8, %xmm8         /* p*gamma          */
    vdivsd       (%rsi),   %xmm8, %xmm8         /* /rho             */
    vsqrtsd      %xmm8, %xmm8, %xmm8            /* sound speed      */
    vmovsd       8(%rsi),  %xmm9                /* vx               */
    vandpd       %xmm5, %xmm9, %xmm9            /* |vx|             */
    vaddsd       %xmm8, %xmm9, %xmm9
    vmulsd       %xmm3, %xmm9, %xmm9            /* * (1/dx)         */
    vmaxsd       %xmm9, %xmm7, %xmm7

    addq         $56, %rsi
    decq         %rax
    jnz          .Lt1

.Lfinish:
    vxorpd       %xmm0, %xmm0, %xmm0
    vucomisd     %xmm0, %xmm7                   /* max rate vs 0    */
    jbe          .Lbig                          /* <= 0 (or NaN)    */
    vdivsd       %xmm7, %xmm1, %xmm0            /* cfl / max rate   */
    vzeroupper
    ret

.Lbig:
    vmovsd       .LC_dblmax(%rip), %xmm0
    vzeroupper
    ret

    .size spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
