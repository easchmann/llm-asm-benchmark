/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   maxrate = max_i ( |u_i| + sqrt(g_i * p_i / rho_i) ) * (1/dx)
 *   return  cfl / maxrate   (DBL_MAX if maxrate == 0)
 *
 * Cell layout (7 doubles): rho, u, v, w, p, gamma, eint   -> stride 56 bytes
 *
 * SysV: n=%rdi, q=%rsi, dx=%xmm0, cfl=%xmm1, result=%xmm0
 */

    .section .rodata
    .align 32
.LCabs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LCone:
    .quad 0x3ff0000000000000          /* 1.0     */
.LCdblmax:
    .quad 0x7fefffffffffffff          /* DBL_MAX */

    .text
    .globl spark_cfldt
    .type  spark_cfldt,@function
spark_cfldt:
    vmovsd      .LCone(%rip), %xmm2
    vdivsd      %xmm0, %xmm2, %xmm2          /* xmm2 = 1/dx                  */

    vxorpd      %xmm3, %xmm3, %xmm3          /* scalar accumulator (max s)   */
    vxorpd      %xmm4, %xmm4, %xmm4          /* vector accumulator (ymm4=0)  */
    vmovapd     .LCabs(%rip), %ymm5          /* |x| mask                     */

    movq        %rdi, %rcx                   /* remaining cells              */
    cmpq        $4, %rcx
    jl          .Ltail

/* ---- 4 cells per iteration -------------------------------------------- */
.Lvloop:
    /* A01 = [rho0,u0 | rho1,u1]   A23 = [rho2,u2 | rho3,u3] */
    vmovupd     (%rsi), %xmm6
    vinsertf128 $1, 56(%rsi), %ymm6, %ymm6
    vmovupd     112(%rsi), %xmm7
    vinsertf128 $1, 168(%rsi), %ymm7, %ymm7
    /* B01 = [p0,g0 | p1,g1]       B23 = [p2,g2 | p3,g3] */
    vmovupd     32(%rsi), %xmm8
    vinsertf128 $1, 88(%rsi), %ymm8, %ymm8
    vmovupd     144(%rsi), %xmm9
    vinsertf128 $1, 200(%rsi), %ymm9, %ymm9

    /* de-interleave (lane-local; element order is permuted but consistent) */
    vunpcklpd   %ymm7, %ymm6, %ymm10         /* rho0,rho2,rho1,rho3 */
    vunpckhpd   %ymm7, %ymm6, %ymm11         /* u0 , u2 , u1 , u3   */
    vunpcklpd   %ymm9, %ymm8, %ymm12         /* p0 , p2 , p1 , p3   */
    vunpckhpd   %ymm9, %ymm8, %ymm13         /* g0 , g2 , g1 , g3   */

    vmulpd      %ymm13, %ymm12, %ymm12       /* g*p         */
    vdivpd      %ymm10, %ymm12, %ymm12       /* g*p/rho     */
    vsqrtpd     %ymm12, %ymm12               /* sound speed */
    vandpd      %ymm5,  %ymm11, %ymm11       /* |u|         */
    vaddpd      %ymm12, %ymm11, %ymm11       /* s = |u|+c   */
    vmaxpd      %ymm11, %ymm4,  %ymm4

    addq        $224, %rsi                   /* 4 * 56 */
    subq        $4, %rcx
    cmpq        $4, %rcx
    jge         .Lvloop

    /* horizontal max of ymm4 into xmm3 */
    vextractf128 $1, %ymm4, %xmm6
    vmaxpd      %xmm6, %xmm4, %xmm4
    vunpckhpd   %xmm4, %xmm4, %xmm6
    vmaxsd      %xmm6, %xmm4, %xmm3

/* ---- remaining cells, one at a time ----------------------------------- */
.Ltail:
    testq       %rcx, %rcx
    jle         .Ldone
.Lsloop:
    vmovsd      32(%rsi), %xmm6              /* p            */
    vmulsd      40(%rsi), %xmm6, %xmm6       /* g*p          */
    vdivsd      (%rsi), %xmm6, %xmm6         /* g*p/rho      */
    vsqrtsd     %xmm6, %xmm6, %xmm6          /* c            */
    vmovsd      8(%rsi), %xmm7               /* u            */
    vandpd      %xmm5, %xmm7, %xmm7          /* |u|          */
    vaddsd      %xmm7, %xmm6, %xmm6          /* s = |u| + c  */
    vmaxsd      %xmm6, %xmm3, %xmm3

    addq        $56, %rsi
    decq        %rcx
    jnz         .Lsloop

/* ---- finish ----------------------------------------------------------- */
.Ldone:
    vmulsd      %xmm2, %xmm3, %xmm3          /* maxrate = s_max * (1/dx) */
    vxorpd      %xmm0, %xmm0, %xmm0
    vucomisd    %xmm0, %xmm3
    jne         .Lnonzero
    jp          .Lnonzero
    vmovsd      .LCdblmax(%rip), %xmm0
    vzeroupper
    ret
.Lnonzero:
    vdivsd      %xmm3, %xmm1, %xmm0          /* cfl / maxrate */
    vzeroupper
    ret

    .size spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
