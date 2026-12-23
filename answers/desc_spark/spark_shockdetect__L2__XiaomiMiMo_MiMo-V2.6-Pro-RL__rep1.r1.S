/*
 *  spark_shockdetect:  x86-64 (System V AMD64), GNU assembler, AT&T syntax
 *
 *      void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 *  Arguments
 *      rdi  = n      (n >= 1)
 *      rsi  = q      (n+2 cells: -1 .. n, 7 doubles per cell)
 *      xmm0 = tiny   (> 0)
 *      rdx  = shock  (n longs, output only, never overlaps q)
 *
 *  Cell j (j = -1 .. n) lives at q + 56*(j+1) and packs its 7 doubles as
 *          +0 rho   +8 u   +16 v   +24 w   +32 p   +40 gamma   +48 eint
 *
 *  Per cell   c_j = sqrt( gamma_j*p_j / max(rho_j, tiny) )
 *  Per cell i (0 <= i < n)
 *      D_i = 0.5*(u_{i+1} - u_{i-1})
 *      G_i = |0.5*(p_{i+1} - p_{i-1})|
 *      shock[i] = 1  <==>  G_i >= 0.5*min(p_{i-1},p_i,p_{i+1})
 *                           and  D_i <= -0.1*min(c_{i-1},c_i,c_{i+1})
 *
 *  The predicate D_i <= -t (t = 0.1*c_min >= 0) is evaluated bit-exactly as
 *      -D_i >= t   with   -D_i = 0.5*(u_{i-1} - u_{i+1}),
 *  so no sign mask is needed.
 *
 *  The AVX2 path processes 4 output cells at a time using the 6-cell window
 *  (cells b-1 .. b+4) that covers them; lane L of every vector corresponds to
 *  output i = b+L and therefore to neighbours (L, L+1, L+2) of the window.
 *  A scalar SSE2 tail (0..3 cells) finishes the job.  Every load stays inside
 *  the n+2 cell region of q.
 */

        .section        .rodata
        .align  32
.LC_half:       .double 0.5, 0.5, 0.5, 0.5
.LC_tenth:      .double 0.1, 0.1, 0.1, 0.1
.LC_ones:       .quad   1, 1, 1, 1
.LC_abs:        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
                .quad   0x7fffffffffffffff, 0x7fffffffffffffff

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

spark_shockdetect:
        /* immutable constants ----------------------------------------- */
        vbroadcastsd    %xmm0, %ymm14           /* ymm14 = tiny         */
        vmovupd         .LC_half(%rip), %ymm13  /* ymm13 = 0.5          */
        vmovupd         .LC_tenth(%rip), %ymm12 /* ymm12 = 0.1          */
        vmovupd         .LC_ones(%rip), %ymm11  /* ymm11 = {1,1,1,1}    */
        vmovupd         .LC_abs(%rip), %ymm15   /* ymm15 = |x| mask     */

        movq            %rsi, %r8               /* r8 -> cell (b-1)     */
        movq            %rdx, %r9               /* r9 -> &shock[b]      */

.Lvec_loop:
        cmpq            $4, %rdi
        jl              .Ltail

        /* ---- rho, u of window cells k = 0..3 ----------------------- */
        vmovupd         0(%r8), %ymm0           /* rho0 u0 v0 w0        */
        vmovupd         56(%r8), %ymm1
        vmovupd         112(%r8), %ymm2
        vmovupd         168(%r8), %ymm3
        vunpcklpd       %ymm1, %ymm0, %ymm6     /* rho0 rho1 v0 v1      */
        vunpckhpd       %ymm1, %ymm0, %ymm7     /* u0   u1   w0   w1    */
        vunpcklpd       %ymm3, %ymm2, %ymm8     /* rho2 rho3 v2 v3      */
        vunpckhpd       %ymm3, %ymm2, %ymm9     /* u2   u3   w2   w3    */
        vperm2f128      $0x20, %ymm8, %ymm6, %ymm0      /* rho k=0..3   */
        vperm2f128      $0x20, %ymm9, %ymm7, %ymm1      /* u   k=0..3   */

        /* ---- p, gamma of window cells k = 0..3 -------------------- */
        vmovupd         32(%r8), %xmm6          /* p0 g0                */
        vmovupd         88(%r8), %xmm7          /* p1 g1                */
        vmovupd         144(%r8), %xmm8         /* p2 g2                */
        vmovupd         200(%r8), %xmm9         /* p3 g3                */
        vunpcklpd       %xmm7, %xmm6, %xmm2     /* p0 p1                */
        vunpckhpd       %xmm7, %xmm6, %xmm3     /* g0 g1                */
        vunpcklpd       %xmm9, %xmm8, %xmm4     /* p2 p3                */
        vunpckhpd       %xmm9, %xmm8, %xmm5     /* g2 g3                */
        vinsertf128     $1, %xmm4, %ymm2, %ymm2         /* p    k=0..3  */
        vinsertf128     $1, %xmm5, %ymm3, %ymm3         /* gam  k=0..3  */

        /* ---- window cells k = 4 and 5 ----------------------------- */
        vmovupd         224(%r8), %ymm4         /* rho4 u4 v4 w4        */
        vmovupd         280(%r8), %ymm5         /* rho5 u5 v5 w5        */
        vunpcklpd       %ymm5, %ymm4, %ymm6     /* rho4 rho5 v4 v5      */
        vunpckhpd       %ymm5, %ymm4, %ymm7     /* u4   u5   w4   w5    */
        vmovupd         256(%r8), %xmm8         /* p4 g4                */
        vmovupd         312(%r8), %xmm9         /* p5 g5                */
        vunpcklpd       %xmm9, %xmm8, %xmm10    /* ymm10 = [p4 p5 0 0]  */
        vunpckhpd       %xmm9, %xmm8, %xmm8     /* ymm8  = [g4 g5 0 0]  */

        /* ---- sound speeds in cell space ---------------------------- */
        vmulpd          %ymm3, %ymm2, %ymm4     /* gamma*p      (0..3)  */
        vmaxpd          %ymm14, %ymm0, %ymm5    /* max(rho,tiny)        */
        vdivpd          %ymm5, %ymm4, %ymm4
        vsqrtpd         %ymm4, %ymm4            /* c k=0..3             */
        vmulpd          %ymm8, %ymm10, %ymm9    /* gamma*p      (4,5)   */
        vmaxpd          %ymm14, %ymm6, %ymm5
        vdivpd          %ymm5, %ymm9, %ymm9
        vsqrtpd         %ymm9, %ymm9            /* ymm9 = [c4 c5 0 0]   */
        /* now: ymm2 = p0..3  ymm1 = u0..3  ymm4 = c0..3               */
        /*      ymm10 = [p4 p5 * *]  ymm7 = [u4 u5 * *]  ymm9 = [c4 c5 0 0] */

        /* ---- neighbours: lane L -> (i-1, i, i+1) = (L, L+1, L+2) --- */
        vpermpd         $0xf9, %ymm2, %ymm3             /* [p1 p2 p3 p3] */
        vpermpd         $0x00, %ymm10, %ymm5            /* [p4 p4 p4 p4] */
        vblendpd        $0x8, %ymm5, %ymm3, %ymm3       /* p_i           */
        vpermpd         $0xfe, %ymm2, %ymm6             /* [p2 p3 p3 p3] */
        vpermpd         $0x4e, %ymm10, %ymm5            /* [ * *  p4 p5] */
        vblendpd        $0xc, %ymm5, %ymm6, %ymm6       /* p_{i+1}       */

        vpermpd         $0xf9, %ymm4, %ymm8             /* [c1 c2 c3 c3] */
        vpermpd         $0x00, %ymm9, %ymm5             /* [c4 c4 c4 c4] */
        vblendpd        $0x8, %ymm5, %ymm8, %ymm8       /* c_i           */
        vpermpd         $0xfe, %ymm4, %ymm0             /* [c2 c3 c3 c3] */
        vpermpd         $0x4e, %ymm9, %ymm5             /* [ * *  c4 c5] */
        vblendpd        $0xc, %ymm5, %ymm0, %ymm0       /* c_{i+1}       */

        vpermpd         $0xfe, %ymm1, %ymm5             /* [u2 u3 u3 u3] */
        vpermpd         $0x4e, %ymm7, %ymm10            /* [ * *  u4 u5] */
        vblendpd        $0xc, %ymm10, %ymm5, %ymm5      /* u_{i+1}       */
        /* ymm2 = p_{i-1}   ymm1 = u_{i-1}   ymm4 = c_{i-1}            */

        /* ---- E1 = 0.5 * p_min ------------------------------------- */
        vminpd          %ymm6, %ymm3, %ymm10            /* min(p_i,p_{i+1}) */
        vminpd          %ymm2, %ymm10, %ymm10           /* p_min            */
        vmulpd          %ymm13, %ymm10, %ymm10          /* E1               */

        /* ---- G = |0.5*(p_{i+1} - p_{i-1})| ------------------------ */
        vsubpd          %ymm2, %ymm6, %ymm7
        vmulpd          %ymm13, %ymm7, %ymm7
        vandpd          %ymm15, %ymm7, %ymm7            /* G                */

        /* ---- t = 0.1 * c_min -------------------------------------- */
        vminpd          %ymm0, %ymm8, %ymm9             /* min(c_i,c_{i+1}) */
        vminpd          %ymm4, %ymm9, %ymm9             /* c_min            */
        vmulpd          %ymm12, %ymm9, %ymm9            /* t                */

        /* ---- -D = 0.5*(u_{i-1} - u_{i+1}) ------------------------- */
        vsubpd          %ymm5, %ymm1, %ymm1
        vmulpd          %ymm13, %ymm1, %ymm1            /* -D               */

        /* ---- ( -D >= t )  &&  ( G >= E1 ) ------------------------- */
        vcmppd          $0x1d, %ymm9, %ymm1, %ymm1      /* GE_OQ            */
        vcmppd          $0x1d, %ymm10, %ymm7, %ymm7     /* GE_OQ            */
        vandpd          %ymm7, %ymm1, %ymm1
        vpand           %ymm11, %ymm1, %ymm1            /* 0 / 1 quads      */
        vmovdqu         %ymm1, (%r9)                    /* shock[b..b+3]    */

        addq            $224, %r8                       /* 4 cells * 56     */
        addq            $32, %r9                        /* 4 longs          */
        subq            $4, %rdi
        jmp             .Lvec_loop

        /* ================ scalar tail (0 .. 3 cells) ================= */
.Ltail:
        testq           %rdi, %rdi
        jz              .Ldone

.Lscalar:
        /* r8 -> cell i-1,  r9 -> &shock[i]                          */
        movsd           32(%r8), %xmm1                  /* p_{i-1}       */
        movsd           88(%r8), %xmm2                  /* p_i           */
        movsd           144(%r8), %xmm3                 /* p_{i+1}       */
        movsd           40(%r8), %xmm4                  /* gamma_{i-1}   */
        movsd           96(%r8), %xmm5                  /* gamma_i       */
        movsd           152(%r8), %xmm6                 /* gamma_{i+1}   */
        movsd           0(%r8), %xmm7                   /* rho_{i-1}     */
        movsd           56(%r8), %xmm8                  /* rho_i         */
        movsd           112(%r8), %xmm9                 /* rho_{i+1}     */
        maxsd           %xmm14, %xmm7
        maxsd           %xmm14, %xmm8
        maxsd           %xmm14, %xmm9
        mulsd           %xmm1, %xmm4                    /* gamma*p       */
        mulsd           %xmm2, %xmm5
        mulsd           %xmm3, %xmm6
        divsd           %xmm7, %xmm4                    /* / max(rho,tiny) */
        divsd           %xmm8, %xmm5
        divsd           %xmm9, %xmm6
        sqrtsd          %xmm4, %xmm4                    /* c_{i-1}       */
        sqrtsd          %xmm5, %xmm5                    /* c_i           */
        sqrtsd          %xmm6, %xmm6                    /* c_{i+1}       */
        movsd           %xmm4, %xmm10
        minsd           %xmm5, %xmm10
        minsd           %xmm6, %xmm10                   /* c_min         */
        movsd           %xmm1, %xmm11
        minsd           %xmm2, %xmm11
        minsd           %xmm3, %xmm11                   /* p_min         */

        /* -D = 0.5*(u_{i-1} - u_{i+1})   t = 0.1*c_min               */
        movsd           8(%r8), %xmm0                   /* u_{i-1}       */
        subsd           120(%r8), %xmm0                 /* u_{i-1}-u_{i+1} */
        mulsd           %xmm13, %xmm0                   /* -D            */
        mulsd           %xmm12, %xmm10                  /* t             */
        ucomisd         %xmm10, %xmm0                   /* -D ? t        */
        jc              .Lstore_zero                    /* -D < t  -> 0  */

        /* G = |0.5*(p_{i+1} - p_{i-1})|   E1 = 0.5*p_min             */
        movsd           144(%r8), %xmm0
        subsd           32(%r8), %xmm0
        mulsd           %xmm13, %xmm0
        andpd           %xmm15, %xmm0                   /* G             */
        mulsd           %xmm13, %xmm11                  /* E1            */
        ucomisd         %xmm11, %xmm0                   /* G ? E1        */
        setnb           %al                             /* G >= E1       */
        movzbl          %al, %eax
        movq            %rax, (%r9)
        jmp             .Lnext

.Lstore_zero:
        movq            $0, (%r9)

.Lnext:
        addq            $56, %r8
        addq            $8, %r9
        decq            %rdi
        jnz             .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   spark_shockdetect, .-spark_shockdetect
        .section        .note.GNU-stack,"",@progbits
