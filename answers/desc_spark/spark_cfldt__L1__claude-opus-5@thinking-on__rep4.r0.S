/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   n   -> %rdi
 *   q   -> %rsi
 *   dx  -> %xmm0
 *   cfl -> %xmm1
 *
 * Layout: 7 doubles per cell: rho, u, v, w, p, gamma, eint  (stride 56 bytes)
 *
 * maxrate = max_i ( |u_i| + sqrt(gamma_i*p_i/rho_i) ) * (1/dx)
 * return  cfl / maxrate   (DBL_MAX if maxrate == 0)
 *
 * Since 1/dx > 0, the scaling is monotone and can be applied once after the
 * maximum reduction; the per-element compare order is unaffected.
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
        .align  16
spark_cfldt:
        mov     %rdi, %rax                  /* trip counter          */
        mov     %rsi, %rcx                  /* running cell pointer  */

        vmovapd .Labsmask(%rip), %ymm15     /* 4x 0x7fff...ffff      */
        vxorpd  %xmm3, %xmm3, %xmm3         /* ymm3 = vector max     */
        vxorpd  %xmm2, %xmm2, %xmm2         /* xmm2 = scalar max     */

        sub     $4, %rax
        jb      .Ltail

        .align  16
.Lloop4:
        /* ---- gather 4 cells: deinterleave stride-7 data ---- */
        vmovupd    (%rcx), %xmm4            /* rho0, u0              */
        vmovupd 112(%rcx), %xmm5            /* rho2, u2              */
        vmovupd  32(%rcx), %xmm6            /* p0,   g0              */
        vmovupd 144(%rcx), %xmm7            /* p2,   g2              */

        vunpcklpd  56(%rcx), %xmm4, %xmm8   /* rho0, rho1            */
        vunpckhpd  56(%rcx), %xmm4, %xmm9   /* u0,   u1              */
        vunpcklpd 168(%rcx), %xmm5, %xmm10  /* rho2, rho3            */
        vunpckhpd 168(%rcx), %xmm5, %xmm11  /* u2,   u3              */
        vunpcklpd  88(%rcx), %xmm6, %xmm12  /* p0,   p1              */
        vunpckhpd  88(%rcx), %xmm6, %xmm13  /* g0,   g1              */
        vunpcklpd 200(%rcx), %xmm7, %xmm14  /* p2,   p3              */
        vunpckhpd 200(%rcx), %xmm7, %xmm4   /* g2,   g3              */

        vinsertf128 $1, %xmm10, %ymm8,  %ymm8    /* RHO               */
        vinsertf128 $1, %xmm11, %ymm9,  %ymm9    /* U                 */
        vinsertf128 $1, %xmm14, %ymm12, %ymm12   /* P                 */
        vinsertf128 $1, %xmm4,  %ymm13, %ymm13   /* G                 */

        vmulpd  %ymm12, %ymm13, %ymm13      /* gamma*p               */
        vdivpd  %ymm8,  %ymm13, %ymm13      /* gamma*p/rho           */
        vsqrtpd %ymm13, %ymm13              /* sound speed           */
        vandpd  %ymm15, %ymm9,  %ymm9       /* |u|                   */
        vaddpd  %ymm9,  %ymm13, %ymm13
        vmaxpd  %ymm13, %ymm3,  %ymm3

        add     $224, %rcx                  /* 4 cells * 56 bytes    */
        sub     $4, %rax
        jae     .Lloop4

.Ltail:
        add     $4, %rax                    /* 0..3 cells remaining  */
        jz      .Lreduce

        .align  16
.Ltail1:
        vmovsd  32(%rcx), %xmm5             /* p                     */
        vmulsd  40(%rcx), %xmm5, %xmm5      /* p*gamma               */
        vdivsd    (%rcx), %xmm5, %xmm5      /* /rho                  */
        vsqrtsd %xmm5, %xmm5, %xmm5
        vmovsd   8(%rcx), %xmm6             /* u                     */
        vandpd  %xmm15, %xmm6, %xmm6        /* |u|                   */
        vaddsd  %xmm6, %xmm5, %xmm5
        vmaxsd  %xmm5, %xmm2, %xmm2
        add     $56, %rcx
        dec     %rax
        jnz     .Ltail1

.Lreduce:
        vextractf128 $1, %ymm3, %xmm4
        vmaxpd  %xmm4, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm4
        vmaxsd  %xmm4, %xmm3, %xmm3
        vmaxsd  %xmm3, %xmm2, %xmm2         /* xmm2 = max speed      */

        vmovsd  .Lone(%rip), %xmm3
        vdivsd  %xmm0, %xmm3, %xmm3         /* 1/dx                  */
        vmulsd  %xmm3, %xmm2, %xmm2         /* maxrate               */

        vxorpd  %xmm4, %xmm4, %xmm4
        vucomisd %xmm4, %xmm2
        je      .Lzero

        vdivsd  %xmm2, %xmm1, %xmm0         /* cfl / maxrate         */
        vzeroupper
        ret

.Lzero:
        vmovsd  .Ldblmax(%rip), %xmm0
        vzeroupper
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .align  32
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.Lone:
        .quad   0x3ff0000000000000          /* 1.0                   */
.Ldblmax:
        .quad   0x7fefffffffffffff          /* DBL_MAX               */

        .section .note.GNU-stack,"",@progbits
