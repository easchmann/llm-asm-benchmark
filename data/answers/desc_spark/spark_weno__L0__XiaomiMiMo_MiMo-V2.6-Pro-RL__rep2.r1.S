/*
 * spark_weno(long n, const double *q, const double *flat, double smalldens,
 *            double smallpres, double *qm, double *qp)
 *
 * WENO (JS, 5 point) reconstruction of the 7 primitive variables.
 *
 * Memory: q has n+4 cells (index -2 .. n+1), 7 doubles per cell,
 *         cell i starts at q + 56*(i+2) bytes, i.e. s0 (cell i-2) is at
 *         q + 56*i bytes.  flat[i] belongs to cell i.
 *         qm/qp hold 7 doubles per cell, cell i at byte offset 56*i.
 *
 * Strategy: the 7 variables of one cell are produced with two 256-bit
 * (4 double) vector passes:
 *    pass 0 (offset  0): variables 0,1,2,3
 *    pass 1 (offset 24): variables 3,4,5,6
 * Both passes stay inside one 56 byte cell (byte ranges 0..31 and 24..55),
 * so no store ever reaches outside of qm / qp.  Variable 3 is computed
 * twice (identically) and the last store simply wins.
 *
 * The density/pressure floors are applied to the *current* cell before any
 * pointer is advanced, and all loads (also the s4 of the last cell) stay
 * inside q.
 *
 * System V ABI: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 * rcx=qm, r8=qp.  No calls, no AVX-512.
 */

        .text
        .p2align 4
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Ldone

        subq    $16, %rsp
        vmovsd  %xmm0, (%rsp)           /* smalldens   */
        vmovsd  %xmm1, 8(%rsp)          /* smallpres   */

        movq    %rdi, %r9               /* cells left            */
        movq    %rsi, %r10              /* q   + 56*i (cell i-2) */
        movq    %rcx, %r11              /* qm  + 56*i            */
        movq    %r8,  %rax              /* qp  + 56*i            */
        movq    %rdx, %rdi              /* flat + i              */

.Lcell:
        vbroadcastsd (%rdi), %ymm5      /* f = flat[i]           */
        vbroadcastsd .Lone(%rip), %ymm6
        vsubpd  %ymm5, %ymm6, %ymm6     /* 1.0 - f               */

        xorl    %edx, %edx              /* var-block byte offset */
        movl    $2, %ecx                /* 2 blocks: 0..3, 3..6  */
.Lseg:
        vmovupd (%r10,%rdx),    %ymm0   /* s0 */
        vmovupd 56(%r10,%rdx),  %ymm1   /* s1 */
        vmovupd 112(%r10,%rdx), %ymm2   /* s2 */
        vmovupd 168(%r10,%rdx), %ymm3   /* s3 */
        vmovupd 224(%r10,%rdx), %ymm4   /* s4 */

        /* ---------------- beta 1 ---------------- */
        vbroadcastsd .Ltwo(%rip), %ymm7
        vmulpd  %ymm1, %ymm7, %ymm7             /* 2*s1            */
        vsubpd  %ymm7, %ymm0, %ymm7             /* s0 - 2*s1       */
        vaddpd  %ymm2, %ymm7, %ymm7             /* t               */
        vmulpd  %ymm7, %ymm7, %ymm7             /* t*t             */
        vbroadcastsd .Lc1312(%rip), %ymm8
        vmulpd  %ymm8, %ymm7, %ymm7             /* 13/12 * t^2     */
        vbroadcastsd .Lfour(%rip), %ymm8
        vmulpd  %ymm1, %ymm8, %ymm8             /* 4*s1            */
        vsubpd  %ymm8, %ymm0, %ymm8             /* s0 - 4*s1       */
        vbroadcastsd .Lthree(%rip), %ymm12
        vmulpd  %ymm2, %ymm12, %ymm12           /* 3*s2            */
        vaddpd  %ymm12, %ymm8, %ymm8            /* u               */
        vmulpd  %ymm8, %ymm8, %ymm8             /* u*u             */
        vbroadcastsd .Lc025(%rip), %ymm12
        vmulpd  %ymm12, %ymm8, %ymm8            /* 0.25*u^2        */
        vaddpd  %ymm8, %ymm7, %ymm9             /* beta1           */

        /* ---------------- beta 2 ---------------- */
        vbroadcastsd .Ltwo(%rip), %ymm7
        vmulpd  %ymm2, %ymm7, %ymm7             /* 2*s2            */
        vsubpd  %ymm7, %ymm1, %ymm7             /* s1 - 2*s2       */
        vaddpd  %ymm3, %ymm7, %ymm7             /* t               */
        vmulpd  %ymm7, %ymm7, %ymm7
        vbroadcastsd .Lc1312(%rip), %ymm8
        vmulpd  %ymm8, %ymm7, %ymm7
        vsubpd  %ymm3, %ymm1, %ymm8             /* s1 - s3         */
        vmulpd  %ymm8, %ymm8, %ymm8
        vbroadcastsd .Lc025(%rip), %ymm12
        vmulpd  %ymm12, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm10            /* beta2           */

        /* ---------------- beta 3 ---------------- */
        vbroadcastsd .Ltwo(%rip), %ymm7
        vmulpd  %ymm3, %ymm7, %ymm7             /* 2*s3            */
        vsubpd  %ymm7, %ymm2, %ymm7             /* s2 - 2*s3       */
        vaddpd  %ymm4, %ymm7, %ymm7             /* t               */
        vmulpd  %ymm7, %ymm7, %ymm7
        vbroadcastsd .Lc1312(%rip), %ymm8
        vmulpd  %ymm8, %ymm7, %ymm7
        vbroadcastsd .Lthree(%rip), %ymm8
        vmulpd  %ymm2, %ymm8, %ymm8             /* 3*s2            */
        vbroadcastsd .Lfour(%rip), %ymm12
        vmulpd  %ymm3, %ymm12, %ymm12           /* 4*s3            */
        vsubpd  %ymm12, %ymm8, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8             /* u               */
        vmulpd  %ymm8, %ymm8, %ymm8
        vbroadcastsd .Lc025(%rip), %ymm12
        vmulpd  %ymm12, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm11            /* beta3           */

        /* ------------- tau and betas ------------- */
        vsubpd  %ymm11, %ymm9, %ymm12           /* beta1 - beta3  */
        vandpd  .Labsmask(%rip), %ymm12, %ymm12 /* tau = |.|      */
        vbroadcastsd .Leps(%rip), %ymm13
        vaddpd  %ymm13, %ymm9,  %ymm7           /* b1 + eps       */
        vaddpd  %ymm13, %ymm10, %ymm8           /* b2 + eps       */
        vaddpd  %ymm13, %ymm11, %ymm15          /* b3 + eps       */
        vdivpd  %ymm7,  %ymm12, %ymm7           /* tau/(b1+eps)   */
        vdivpd  %ymm8,  %ymm12, %ymm8           /* tau/(b2+eps)   */
        vdivpd  %ymm15, %ymm12, %ymm15          /* tau/(b3+eps)   */
        vbroadcastsd .Lone(%rip), %ymm14
        vaddpd  %ymm14, %ymm7,  %ymm9           /* b1 = 1 + ...   */
        vaddpd  %ymm14, %ymm8,  %ymm10          /* b2 = 1 + ...   */
        vaddpd  %ymm14, %ymm15, %ymm11          /* b3 = 1 + ...   */

        /* ================= up ==================== */
        vbroadcastsd .Lc01(%rip), %ymm7
        vbroadcastsd .Lc06(%rip), %ymm8
        vbroadcastsd .Lc03(%rip), %ymm12
        vmulpd  %ymm9,  %ymm7,  %ymm7           /* a1 = .1*b1     */
        vmulpd  %ymm10, %ymm8,  %ymm8           /* a2 = .6*b2     */
        vmulpd  %ymm11, %ymm12, %ymm12          /* a3 = .3*b3     */
        vaddpd  %ymm8,  %ymm7,  %ymm13          /* a1+a2          */
        vaddpd  %ymm12, %ymm13, %ymm13          /* sum            */
        vdivpd  %ymm13, %ymm14, %ymm13          /* inv = 1/sum    */
        vmulpd  %ymm7,  %ymm13, %ymm7           /* w1 = inv*a1    */
        vmulpd  %ymm8,  %ymm13, %ymm8           /* w2 = inv*a2    */
        vmulpd  %ymm12, %ymm13, %ymm12          /* w3 = inv*a3    */

        vbroadcastsd .Lc26(%rip), %ymm13
        vmulpd  %ymm0, %ymm13, %ymm13           /* 2/6 * s0       */
        vbroadcastsd .Lcn76(%rip), %ymm15
        vmulpd  %ymm1, %ymm15, %ymm15           /* -7/6 * s1      */
        vaddpd  %ymm15, %ymm13, %ymm13
        vbroadcastsd .Lc116(%rip), %ymm15
        vmulpd  %ymm2, %ymm15, %ymm15           /* 11/6 * s2      */
        vaddpd  %ymm15, %ymm13, %ymm13          /* P1             */
        vmulpd  %ymm7,  %ymm13, %ymm13          /* term1          */

        vbroadcastsd .Lcn16(%rip), %ymm15
        vmulpd  %ymm1, %ymm15, %ymm15           /* -1/6 * s1      */
        vbroadcastsd .Lc56(%rip), %ymm7
        vmulpd  %ymm2, %ymm7, %ymm7             /* 5/6 * s2       */
        vaddpd  %ymm7, %ymm15, %ymm15
        vbroadcastsd .Lc26(%rip), %ymm7
        vmulpd  %ymm3, %ymm7, %ymm7             /* 2/6 * s3       */
        vaddpd  %ymm7, %ymm15, %ymm15           /* P2             */
        vmulpd  %ymm8,  %ymm15, %ymm15          /* term2          */

        vbroadcastsd .Lc26(%rip), %ymm7
        vmulpd  %ymm2, %ymm7, %ymm7             /* 2/6 * s2       */
        vbroadcastsd .Lc56(%rip), %ymm8
        vmulpd  %ymm3, %ymm8, %ymm8             /* 5/6 * s3       */
        vaddpd  %ymm8, %ymm7, %ymm7
        vbroadcastsd .Lcn16(%rip), %ymm8
        vmulpd  %ymm4, %ymm8, %ymm8             /* -1/6 * s4      */
        vaddpd  %ymm8, %ymm7, %ymm7             /* P3             */
        vmulpd  %ymm12, %ymm7, %ymm7            /* term3          */

        vaddpd  %ymm15, %ymm13, %ymm13          /* t1 + t2        */
        vaddpd  %ymm7,  %ymm13, %ymm13          /* + t3           */

        vmulpd  %ymm5, %ymm13, %ymm13           /* f * up         */
        vmulpd  %ymm6, %ymm2, %ymm7             /* (1-f)*s2       */
        vaddpd  %ymm7, %ymm13, %ymm13           /* up             */

        /* ================= um ==================== */
        vbroadcastsd .Lc03(%rip), %ymm7
        vbroadcastsd .Lc06(%rip), %ymm8
        vbroadcastsd .Lc01(%rip), %ymm12
        vmulpd  %ymm9,  %ymm7,  %ymm7           /* a1 = .3*b1     */
        vmulpd  %ymm10, %ymm8,  %ymm8           /* a2 = .6*b2     */
        vmulpd  %ymm11, %ymm12, %ymm12          /* a3 = .1*b3     */
        vaddpd  %ymm8,  %ymm7,  %ymm15
        vaddpd  %ymm12, %ymm15, %ymm15          /* sum            */
        vdivpd  %ymm15, %ymm14, %ymm15          /* inv            */
        vmulpd  %ymm7,  %ymm15, %ymm7           /* w1             */
        vmulpd  %ymm8,  %ymm15, %ymm8           /* w2             */
        vmulpd  %ymm12, %ymm15, %ymm12          /* w3             */

        vbroadcastsd .Lcn16(%rip), %ymm15
        vmulpd  %ymm0, %ymm15, %ymm15           /* -1/6 * s0      */
        vbroadcastsd .Lc56(%rip), %ymm9
        vmulpd  %ymm1, %ymm9, %ymm9             /* 5/6 * s1       */
        vaddpd  %ymm9, %ymm15, %ymm15
        vbroadcastsd .Lc26(%rip), %ymm9
        vmulpd  %ymm2, %ymm9, %ymm9             /* 2/6 * s2       */
        vaddpd  %ymm9, %ymm15, %ymm15           /* Q1             */
        vmulpd  %ymm7,  %ymm15, %ymm15          /* term1          */

        vbroadcastsd .Lc26(%rip), %ymm11
        vmulpd  %ymm1, %ymm11, %ymm11           /* 2/6 * s1       */
        vbroadcastsd .Lc56(%rip), %ymm7
        vmulpd  %ymm2, %ymm7, %ymm7             /* 5/6 * s2       */
        vaddpd  %ymm7, %ymm11, %ymm11
        vbroadcastsd .Lcn16(%rip), %ymm7
        vmulpd  %ymm3, %ymm7, %ymm7             /* -1/6 * s3      */
        vaddpd  %ymm7, %ymm11, %ymm11           /* Q2             */
        vmulpd  %ymm8,  %ymm11, %ymm11          /* term2          */

        vbroadcastsd .Lc116(%rip), %ymm7
        vmulpd  %ymm2, %ymm7, %ymm7             /* 11/6 * s2      */
        vbroadcastsd .Lcn76(%rip), %ymm8
        vmulpd  %ymm3, %ymm8, %ymm8             /* -7/6 * s3      */
        vaddpd  %ymm8, %ymm7, %ymm7
        vbroadcastsd .Lc26(%rip), %ymm8
        vmulpd  %ymm4, %ymm8, %ymm8             /* 2/6 * s4       */
        vaddpd  %ymm8, %ymm7, %ymm7             /* Q3             */
        vmulpd  %ymm12, %ymm7, %ymm7            /* term3          */

        vaddpd  %ymm11, %ymm15, %ymm15
        vaddpd  %ymm7,  %ymm15, %ymm15          /* um raw         */

        vmulpd  %ymm5, %ymm15, %ymm15           /* f * um         */
        vmulpd  %ymm6, %ymm2, %ymm7             /* (1-f)*s2       */
        vaddpd  %ymm7, %ymm15, %ymm15           /* um             */

        /* ---------- monotonicity clamp ---------- */
        vsubpd  %ymm2, %ymm13, %ymm7            /* up - s2        */
        vsubpd  %ymm15, %ymm2, %ymm8            /* s2 - um        */
        vmulpd  %ymm8, %ymm7, %ymm7             /* product        */
        vxorpd  %ymm8, %ymm8, %ymm8
        vcmppd  $0x12, %ymm8, %ymm7, %ymm7      /* product <= 0 ? */
        vblendvpd %ymm7, %ymm2, %ymm13, %ymm13  /* up  = s2       */
        vblendvpd %ymm7, %ymm2, %ymm15, %ymm15  /* um  = s2       */

        vmovupd %ymm13, (%rax,%rdx)             /* qp[var..var+3] */
        vmovupd %ymm15, (%r11,%rdx)             /* qm[var..var+3] */

        movl    $24, %edx                       /* next var block */
        decl    %ecx
        jnz     .Lseg

        /* ---- density / pressure floors of the CURRENT cell
               (pointers still point at cell i, so only locations inside
               qm / qp are touched) ---- */

        /* qp[DENS]  */
        vmovsd  (%rax), %xmm2
        vmovsd  (%rsp), %xmm3
        vcmpsd  $0x11, %xmm3, %xmm2, %xmm4      /* qp[DENS] < smalldens ?  */
        vblendvpd %xmm4, %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)

        /* qp[PRES]  */
        vmovsd  32(%rax), %xmm2
        vmovsd  8(%rsp), %xmm3
        vcmpsd  $0x11, %xmm3, %xmm2, %xmm4      /* qp[PRES] < smallpres ?  */
        vblendvpd %xmm4, %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%rax)

        /* qm[DENS]  */
        vmovsd  (%r11), %xmm2
        vmovsd  (%rsp), %xmm3
        vcmpsd  $0x11, %xmm3, %xmm2, %xmm4
        vblendvpd %xmm4, %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11)

        /* qm[PRES]  */
        vmovsd  32(%r11), %xmm2
        vmovsd  8(%rsp), %xmm3
        vcmpsd  $0x11, %xmm3, %xmm2, %xmm4
        vblendvpd %xmm4, %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r11)

        /* advance everything for the next cell */
        addq    $56, %r10                       /* next cell (q)  */
        addq    $56, %r11                       /* next cell (qm) */
        addq    $56, %rax                       /* next cell (qp) */
        addq    $8,  %rdi                       /* next flat[i]   */

        decq    %r9
        jnz     .Lcell

        vzeroupper
        addq    $16, %rsp
.Ldone:
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata

        .balign 8
.Lone:   .double 1.0
.Ltwo:   .double 2.0
.Lthree: .double 3.0
.Lfour:  .double 4.0
.Lc1312: .double 1.0833333333333333     /* 13.0/12.0  (correctly rounded) */
.Lc025:  .double 0.25
.Lc01:   .double 0.1
.Lc06:   .double 0.6
.Lc03:   .double 0.3
.Lc26:   .double 0.3333333333333333     /* 2.0/6.0                        */
.Lcn16:  .double -0.16666666666666666   /* -1.0/6.0                       */
.Lc56:   .double 0.8333333333333334     /* 5.0/6.0                        */
.Lcn76:  .double -1.1666666666666667    /* -7.0/6.0                       */
.Lc116:  .double 1.8333333333333333     /* 11.0/6.0                       */
.Leps:   .double 1e-36

        .balign 32
.Labsmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
