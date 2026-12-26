/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * Layout: 7 doubles per cell: DENS,VELX,VELY,VELZ,PRES,GAMC,RHOE  (stride 56 bytes)
 * Note that DENS/VELX are adjacent (offset 0,8) and PRES/GAMC are adjacent
 * (offset 32,40), which lets us load each cell's needed fields with two
 * 128-bit loads and shuffle 4 cells into vectors.
 *
 * call-id: 532372
 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
    .p2align 4
spark_cfldt:
    vmovsd          .LCone(%rip), %xmm2
    vdivsd          %xmm0, %xmm2, %xmm2         /* inv = 1.0 / dx            */
    vbroadcastsd    %xmm2, %ymm15               /* inv (bcast)               */
    vbroadcastsd    %xmm1, %ymm14               /* cfl (bcast)               */
    vbroadcastsd    .LCabs(%rip), %ymm11        /* 0x7fff...ff abs mask      */

    vxorpd          %xmm12, %xmm12, %xmm12      /* maxrate lanes = 0         */
    vxorpd          %xmm13, %xmm13, %xmm13      /* maxrate*cfl lanes = 0     */

    movq            %rdi, %rcx
    shrq            $2, %rcx                    /* number of 4-cell blocks   */
    andq            $3, %rdi                    /* scalar remainder          */
    testq           %rcx, %rcx
    je              .Lreduce

    .p2align 4
.Lloop4:
    /* ---- load (dens,velx) pairs of 4 cells ---- */
    vmovupd         (%rsi), %xmm0               /* [d0,u0]                   */
    vinsertf128     $1, 56(%rsi), %ymm0, %ymm0  /* [d0,u0 | d1,u1]           */
    vmovupd         112(%rsi), %xmm1            /* [d2,u2]                   */
    vinsertf128     $1, 168(%rsi), %ymm1, %ymm1 /* [d2,u2 | d3,u3]           */
    vunpcklpd       %ymm1, %ymm0, %ymm2         /* dens = [d0,d2 | d1,d3]    */
    vunpckhpd       %ymm1, %ymm0, %ymm3         /* velx = [u0,u2 | u1,u3]    */

    /* ---- load (pres,gamc) pairs of 4 cells ---- */
    vmovupd         32(%rsi), %xmm4             /* [p0,g0]                   */
    vinsertf128     $1, 88(%rsi), %ymm4, %ymm4  /* [p0,g0 | p1,g1]           */
    vmovupd         144(%rsi), %xmm5            /* [p2,g2]                   */
    vinsertf128     $1, 200(%rsi), %ymm5, %ymm5 /* [p2,g2 | p3,g3]           */
    vunpcklpd       %ymm5, %ymm4, %ymm6         /* pres                      */
    vunpckhpd       %ymm5, %ymm4, %ymm7         /* gamc                      */

    /* ---- rate = (|velx| + sqrt(gamc*pres/dens)) * inv ---- */
    vmulpd          %ymm6, %ymm7, %ymm6         /* gamc*pres                 */
    vdivpd          %ymm2, %ymm6, %ymm6         /* /dens                     */
    vsqrtpd         %ymm6, %ymm6                /* sound speed               */
    vandpd          %ymm11, %ymm3, %ymm3        /* |velx|                    */
    vaddpd          %ymm6, %ymm3, %ymm3
    vmulpd          %ymm15, %ymm3, %ymm3        /* rate                      */

    /* ---- if (rate*cfl > maxrate*cfl) maxrate = rate ---- */
    vmulpd          %ymm14, %ymm3, %ymm7        /* rate*cfl                  */
    vcmppd          $14, %ymm13, %ymm7, %ymm8   /* GT_OQ: prod > maxprod     */
    vblendvpd       %ymm8, %ymm3, %ymm12, %ymm12
    vblendvpd       %ymm8, %ymm7, %ymm13, %ymm13

    addq            $224, %rsi                  /* 4 cells * 56 bytes        */
    decq            %rcx
    jne             .Lloop4

.Lreduce:
    /* fold the 4 lanes down to one, using the same comparison rule */
    vextractf128    $1, %ymm12, %xmm0           /* rates (hi lane)           */
    vextractf128    $1, %ymm13, %xmm1           /* prods (hi lane)           */
    vcmppd          $14, %xmm13, %xmm1, %xmm2
    vblendvpd       %xmm2, %xmm0, %xmm12, %xmm12
    vblendvpd       %xmm2, %xmm1, %xmm13, %xmm13

    vpermilpd       $1, %xmm12, %xmm0
    vpermilpd       $1, %xmm13, %xmm1
    vcmpsd          $14, %xmm13, %xmm1, %xmm2
    vblendvpd       %xmm2, %xmm0, %xmm12, %xmm12
    vblendvpd       %xmm2, %xmm1, %xmm13, %xmm13

    testq           %rdi, %rdi
    je              .Lfinish

    .p2align 4
.Lloop1:
    vmovsd          32(%rsi), %xmm3             /* pres                      */
    vmulsd          40(%rsi), %xmm3, %xmm3      /* gamc*pres                 */
    vdivsd          (%rsi), %xmm3, %xmm3        /* /dens                     */
    vsqrtsd         %xmm3, %xmm3, %xmm3
    vmovsd          8(%rsi), %xmm4              /* velx                      */
    vandpd          %xmm11, %xmm4, %xmm4        /* |velx|                    */
    vaddsd          %xmm3, %xmm4, %xmm4
    vmulsd          %xmm15, %xmm4, %xmm4        /* rate                      */
    vmulsd          %xmm14, %xmm4, %xmm5        /* rate*cfl                  */
    vcmpsd          $14, %xmm13, %xmm5, %xmm6
    vblendvpd       %xmm6, %xmm4, %xmm12, %xmm12
    vblendvpd       %xmm6, %xmm5, %xmm13, %xmm13
    addq            $56, %rsi
    decq            %rdi
    jne             .Lloop1

.Lfinish:
    vxorpd          %xmm0, %xmm0, %xmm0
    vucomisd        %xmm0, %xmm12               /* maxrate vs 0.0            */
    je              .Lhuge
    vdivsd          %xmm12, %xmm14, %xmm0       /* cfl / maxrate             */
    vzeroupper
    ret

.Lhuge:
    vmovsd          .LCdblmax(%rip), %xmm0
    vzeroupper
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.LCone:
    .quad   0x3ff0000000000000              /* 1.0     */
.LCabs:
    .quad   0x7fffffffffffffff              /* |x| mask */
.LCdblmax:
    .quad   0x7fefffffffffffff              /* DBL_MAX */
    .section .note.GNU-stack,"",@progbits
