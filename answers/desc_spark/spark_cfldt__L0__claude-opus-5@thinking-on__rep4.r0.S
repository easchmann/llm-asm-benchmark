/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * SysV AMD64:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * Layout: 7 doubles per cell: DENS,VELX,VELY,VELZ,PRES,GAMC,RHOE
 *   byte offsets inside a cell: DENS 0, VELX 8, PRES 32, GAMC 40
 *   cell stride = 56 bytes
 *
 * Uses AVX (128/256-bit) only -- no AVX2 gathers, no AVX-512.
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
        .p2align 4
spark_cfldt:
        /* inv = 1.0 / dx  -> xmm2, broadcast to ymm2 */
        vmovsd          .LCone(%rip), %xmm2
        vdivsd          %xmm0, %xmm2, %xmm2
        vmovddup        %xmm2, %xmm2                    /* [inv,inv]            */
        vinsertf128     $1, %xmm2, %ymm2, %ymm2         /* [inv,inv,inv,inv]    */

        /* absolute-value mask */
        vmovapd         .LCabsv(%rip), %ymm3

        /* accumulator (maxrate) = 0.0 */
        vxorpd          %xmm4, %xmm4, %xmm4

        movq            %rsi, %rax                      /* running pointer      */
        movq            %rdi, %rcx
        sarq            $2, %rcx                        /* blocks of 4 cells    */
        movq            %rdi, %rdx
        andq            $3, %rdx                        /* leftover cells       */
        testq           %rcx, %rcx
        jle             .Lhreduce

        .p2align 4
.Lvloop:
        /* ---- DENS / VELX pairs (offsets 0,56,112,168) ---- */
        vmovupd         0(%rax),   %xmm6                /* [d0,u0] */
        vmovupd         56(%rax),  %xmm7                /* [d1,u1] */
        vunpcklpd       %xmm7, %xmm6, %xmm8             /* [d0,d1] */
        vunpckhpd       %xmm7, %xmm6, %xmm9             /* [u0,u1] */
        vmovupd         112(%rax), %xmm6                /* [d2,u2] */
        vmovupd         168(%rax), %xmm7                /* [d3,u3] */
        vunpcklpd       %xmm7, %xmm6, %xmm10            /* [d2,d3] */
        vunpckhpd       %xmm7, %xmm6, %xmm11            /* [u2,u3] */
        vinsertf128     $1, %xmm10, %ymm8, %ymm8        /* dens x4 */
        vinsertf128     $1, %xmm11, %ymm9, %ymm9        /* velx x4 */

        /* ---- PRES / GAMC pairs (offsets 32,88,144,200) ---- */
        vmovupd         32(%rax),  %xmm6                /* [p0,g0] */
        vmovupd         88(%rax),  %xmm7                /* [p1,g1] */
        vunpcklpd       %xmm7, %xmm6, %xmm10            /* [p0,p1] */
        vunpckhpd       %xmm7, %xmm6, %xmm11            /* [g0,g1] */
        vmovupd         144(%rax), %xmm6                /* [p2,g2] */
        vmovupd         200(%rax), %xmm7                /* [p3,g3] */
        vunpcklpd       %xmm7, %xmm6, %xmm12            /* [p2,p3] */
        vunpckhpd       %xmm7, %xmm6, %xmm13            /* [g2,g3] */
        vinsertf128     $1, %xmm12, %ymm10, %ymm10      /* pres x4 */
        vinsertf128     $1, %xmm13, %ymm11, %ymm11      /* gamc x4 */

        /* rate = (|u| + sqrt(gamc*pres/dens)) * inv */
        vmulpd          %ymm10, %ymm11, %ymm10          /* gamc*pres            */
        vdivpd          %ymm8,  %ymm10, %ymm10          /* /dens                */
        vsqrtpd         %ymm10, %ymm10                  /* sound speed          */
        vandpd          %ymm3,  %ymm9,  %ymm9           /* |velx|               */
        vaddpd          %ymm10, %ymm9,  %ymm9
        vmulpd          %ymm2,  %ymm9,  %ymm9           /* * inv                */
        vmaxpd          %ymm9,  %ymm4,  %ymm4

        addq            $224, %rax                      /* 4 * 56               */
        decq            %rcx
        jne             .Lvloop

.Lhreduce:
        /* horizontal max of ymm4 -> xmm4 (scalar) */
        vextractf128    $1, %ymm4, %xmm5
        vmaxpd          %xmm5, %xmm4, %xmm4
        vunpckhpd       %xmm4, %xmm4, %xmm5
        vmaxsd          %xmm5, %xmm4, %xmm4

        testq           %rdx, %rdx
        jle             .Lfinish

        .p2align 4
.Ltloop:
        vmovsd          32(%rax), %xmm6                 /* pres                 */
        vmulsd          40(%rax), %xmm6, %xmm6          /* * gamc               */
        vdivsd          0(%rax),  %xmm6, %xmm6          /* / dens               */
        vsqrtsd         %xmm6, %xmm6, %xmm6
        vmovsd          8(%rax),  %xmm7                 /* velx                 */
        vandpd          %xmm3, %xmm7, %xmm7             /* |velx|               */
        vaddsd          %xmm6, %xmm7, %xmm7
        vmulsd          %xmm2, %xmm7, %xmm7             /* * inv                */
        vmaxsd          %xmm7, %xmm4, %xmm4

        addq            $56, %rax
        decq            %rdx
        jne             .Ltloop

.Lfinish:
        vxorpd          %xmm5, %xmm5, %xmm5
        vucomisd        %xmm5, %xmm4                    /* maxrate vs 0.0       */
        je              .Lzero
        vdivsd          %xmm4, %xmm1, %xmm0             /* cfl / maxrate        */
        vzeroupper
        ret

.Lzero:
        vmovsd          .LCdmax(%rip), %xmm0            /* DBL_MAX              */
        vzeroupper
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .p2align 5
.LCabsv:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LCone:
        .quad   0x3ff0000000000000              /* 1.0     */
.LCdmax:
        .quad   0x7fefffffffffffff              /* DBL_MAX */

        .section .note.GNU-stack,"",@progbits
