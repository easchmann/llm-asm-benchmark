/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * SysV AMD64:  n -> %rdi, q -> %rsi, dx -> %xmm0, cfl -> %xmm1
 *
 * q layout: 7 doubles per cell:
 *   [0]=DENS [1]=VELX [2]=VELY [3]=VELZ [4]=PRES [5]=GAMC [6]=RHOE
 *
 * inv = 1/dx
 * maxrate = max over cells of ( |vx| + sqrt(gamc*pres/dens) ) * inv
 * return maxrate != 0 ? cfl/maxrate : DBL_MAX
 *
 * Main loop handles 4 cells per iteration with AVX/AVX2 (256-bit),
 * the remaining (n & 3) cells are done scalar.
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt,@function
        .align  16
spark_cfldt:
        vmovsd          .LC_one(%rip), %xmm2
        vdivsd          %xmm0, %xmm2, %xmm2        /* inv = 1.0 / dx            */
        vbroadcastsd    %xmm2, %ymm2               /* inv in all 4 lanes (AVX2) */
        vbroadcastsd    .LC_absmask(%rip), %ymm3   /* 0x7fff... in all lanes    */
        vxorpd          %ymm4, %ymm4, %ymm4        /* maxrate accumulator = 0   */

        movq            %rdi, %rax
        shrq            $2, %rax                   /* number of 4-cell blocks   */
        jz              .Lreduce

        .align  16
.Lloop4:
        /* ---- gather DENS / VELX of the 4 cells (they are adjacent pairs) ---- */
        vmovupd         0(%rsi), %xmm5             /* [d0,u0]                   */
        vmovupd         56(%rsi), %xmm6            /* [d1,u1]                   */
        vmovupd         112(%rsi), %xmm7           /* [d2,u2]                   */
        vmovupd         168(%rsi), %xmm8           /* [d3,u3]                   */
        vunpcklpd       %xmm6, %xmm5, %xmm9        /* [d0,d1]                   */
        vunpckhpd       %xmm6, %xmm5, %xmm10       /* [u0,u1]                   */
        vunpcklpd       %xmm8, %xmm7, %xmm11       /* [d2,d3]                   */
        vunpckhpd       %xmm8, %xmm7, %xmm12       /* [u2,u3]                   */
        vinsertf128     $1, %xmm11, %ymm9, %ymm9   /* dens = [d0,d1,d2,d3]      */
        vinsertf128     $1, %xmm12, %ymm10, %ymm10 /* velx = [u0,u1,u2,u3]      */

        /* ---- gather PRES / GAMC of the 4 cells (also adjacent pairs) ------- */
        vmovupd         32(%rsi), %xmm5            /* [p0,g0]                   */
        vmovupd         88(%rsi), %xmm6            /* [p1,g1]                   */
        vmovupd         144(%rsi), %xmm7           /* [p2,g2]                   */
        vmovupd         200(%rsi), %xmm8           /* [p3,g3]                   */
        vunpcklpd       %xmm6, %xmm5, %xmm11       /* [p0,p1]                   */
        vunpckhpd       %xmm6, %xmm5, %xmm12       /* [g0,g1]                   */
        vunpcklpd       %xmm8, %xmm7, %xmm13       /* [p2,p3]                   */
        vunpckhpd       %xmm8, %xmm7, %xmm14       /* [g2,g3]                   */
        vinsertf128     $1, %xmm13, %ymm11, %ymm11 /* pres                      */
        vinsertf128     $1, %xmm14, %ymm12, %ymm12 /* gamc                      */

        /* ---- rate = (|vx| + sqrt(gamc*pres/dens)) * inv -------------------- */
        vmulpd          %ymm12, %ymm11, %ymm11     /* gamc*pres                 */
        vdivpd          %ymm9, %ymm11, %ymm11      /* / dens                    */
        vsqrtpd         %ymm11, %ymm11             /* sound speed               */
        vandpd          %ymm3, %ymm10, %ymm10      /* |vx|                      */
        vaddpd          %ymm10, %ymm11, %ymm11
        vmulpd          %ymm2, %ymm11, %ymm11      /* * inv                     */

        /* acc = max(rate, acc); src2 (=acc) is returned on NaN, matching the
           reference where a NaN rate never replaces maxrate.                  */
        vmaxpd          %ymm4, %ymm11, %ymm4

        addq            $224, %rsi                 /* 4 cells * 56 bytes        */
        decq            %rax
        jnz             .Lloop4

.Lreduce:
        /* horizontal max of the 4 lanes into xmm4 low */
        vextractf128    $1, %ymm4, %xmm5
        vmaxpd          %xmm5, %xmm4, %xmm4
        vpermilpd       $1, %xmm4, %xmm5
        vmaxsd          %xmm5, %xmm4, %xmm4

        /* ---- scalar tail: n & 3 cells -------------------------------------- */
        movq            %rdi, %rax
        andq            $3, %rax
        jz              .Ldone

        .align  16
.Lloop1:
        vmovsd          32(%rsi), %xmm5            /* pres                      */
        vmulsd          40(%rsi), %xmm5, %xmm5     /* * gamc                    */
        vdivsd          0(%rsi), %xmm5, %xmm5      /* / dens                    */
        vsqrtsd         %xmm5, %xmm5, %xmm5
        vmovsd          8(%rsi), %xmm6             /* vx                        */
        vandpd          %xmm3, %xmm6, %xmm6        /* |vx|                      */
        vaddsd          %xmm6, %xmm5, %xmm5
        vmulsd          %xmm2, %xmm5, %xmm5        /* * inv                     */
        vmaxsd          %xmm4, %xmm5, %xmm4        /* acc = max(rate, acc)      */
        addq            $56, %rsi
        decq            %rax
        jnz             .Lloop1

.Ldone:
        vxorpd          %xmm5, %xmm5, %xmm5
        vucomisd        %xmm5, %xmm4               /* maxrate vs 0.0            */
        jne             .Lnonzero
        vmovsd          .LC_dblmax(%rip), %xmm0    /* all rates zero -> DBL_MAX */
        vzeroupper
        ret

.Lnonzero:
        vdivsd          %xmm4, %xmm1, %xmm0        /* cfl / maxrate             */
        vzeroupper
        ret

        .size   spark_cfldt,.-spark_cfldt

        .section .rodata
        .align  8
.LC_one:
        .quad   0x3ff0000000000000                 /* 1.0                       */
.LC_absmask:
        .quad   0x7fffffffffffffff
.LC_dblmax:
        .quad   0x7fefffffffffffff                 /* DBL_MAX                   */

        .section .note.GNU-stack,"",@progbits
