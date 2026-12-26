/* spark_weno : WENO-Z face reconstruction
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * x86-64 System V ABI, AT&T syntax, GNU assembler, AVX/AVX2 (no AVX-512).
 *
 * q:     7 doubles per cell, cells -2 .. n+1  -> q[7*(i+2)+v], 56 bytes/cell
 * flat:  n doubles
 * qm/qp: 7 doubles per cell, cells 0 .. n-1    -> qm[7*i+v], qp[7*i+v]
 *
 * Every cell is processed as two 4-wide streams of variables:
 *   stream A : variables 0,1,2,3  (offset   0 of the cell)
 *   stream B : variables 3,4,5,6  (offset  24 of the cell)
 * The two streams overlap at variable 3 and compute it twice, with
 * bit-identical results (same inputs, same operation order).
 * All loads/stores stay inside the arrays for every legal n.
 */

        /* ---------------------------------------------------------------
         * weno_body qb,opb,omb
         *   qb  : pointer to the 7 values of cell i inside q
         *   opb : pointer to the 7 outputs of cell i inside qp
         *   omb : pointer to the 7 outputs of cell i inside qm
         * handles 4 variables at a time (the 4 doubles at qb+0..24).
         * --------------------------------------------------------------- */
        .macro  weno_body qb, opb, omb

        /* stencil values of the 4 variables: A=q_{i-2} .. E=q_{i+2} */
        vmovupd     -112(\qb), %ymm0            /* A */
        vmovupd      -56(\qb), %ymm1            /* B */
        vmovupd        0(\qb), %ymm2            /* C */
        vmovupd       56(\qb), %ymm3            /* D */
        vmovupd      112(\qb), %ymm4            /* E */

        /* beta1 = 13/12 (A-2B+C)^2 + 1/4 (A-4B+3C)^2 */
        vmulpd      .Ltwo(%rip), %ymm1, %ymm5
        vsubpd      %ymm5, %ymm0, %ymm5
        vaddpd      %ymm2, %ymm5, %ymm5
        vmulpd      %ymm5, %ymm5, %ymm5
        vmulpd      .Lc13_12(%rip), %ymm5, %ymm5
        vmulpd      .Lfour(%rip), %ymm1, %ymm6
        vsubpd      %ymm6, %ymm0, %ymm6
        vmulpd      .Lthree(%rip), %ymm2, %ymm7
        vaddpd      %ymm7, %ymm6, %ymm6
        vmulpd      %ymm6, %ymm6, %ymm6
        vmulpd      .Lc1_4(%rip), %ymm6, %ymm6
        vaddpd      %ymm6, %ymm5, %ymm8         /* ymm8 = beta1 */

        /* beta2 = 13/12 (B-2C+D)^2 + 1/4 (B-D)^2 */
        vmulpd      .Ltwo(%rip), %ymm2, %ymm5
        vsubpd      %ymm5, %ymm1, %ymm5
        vaddpd      %ymm3, %ymm5, %ymm5
        vmulpd      %ymm5, %ymm5, %ymm5
        vmulpd      .Lc13_12(%rip), %ymm5, %ymm5
        vsubpd      %ymm3, %ymm1, %ymm6
        vmulpd      %ymm6, %ymm6, %ymm6
        vmulpd      .Lc1_4(%rip), %ymm6, %ymm6
        vaddpd      %ymm6, %ymm5, %ymm9         /* ymm9 = beta2 */

        /* beta3 = 13/12 (C-2D+E)^2 + 1/4 (3C-4D+E)^2 */
        vmulpd      .Ltwo(%rip), %ymm3, %ymm5
        vsubpd      %ymm5, %ymm2, %ymm5
        vaddpd      %ymm4, %ymm5, %ymm5
        vmulpd      %ymm5, %ymm5, %ymm5
        vmulpd      .Lc13_12(%rip), %ymm5, %ymm5
        vmulpd      .Lthree(%rip), %ymm2, %ymm6
        vmulpd      .Lfour(%rip), %ymm3, %ymm7
        vsubpd      %ymm7, %ymm6, %ymm6
        vaddpd      %ymm4, %ymm6, %ymm6
        vmulpd      %ymm6, %ymm6, %ymm6
        vmulpd      .Lc1_4(%rip), %ymm6, %ymm6
        vaddpd      %ymm6, %ymm5, %ymm10        /* ymm10 = beta3 */

        /* tau5 = |beta1 - beta3| */
        vsubpd      %ymm10, %ymm8, %ymm5
        vandpd      .Labs(%rip), %ymm5, %ymm5   /* ymm5 = tau5 */

        /* t_k = tau5 / (beta_k + eps) */
        vaddpd      .Leps(%rip), %ymm8, %ymm6
        vdivpd      %ymm6, %ymm5, %ymm11        /* t1 */
        vaddpd      .Leps(%rip), %ymm9, %ymm6
        vdivpd      %ymm6, %ymm5, %ymm12        /* t2 */
        vaddpd      .Leps(%rip), %ymm10, %ymm6
        vdivpd      %ymm6, %ymm5, %ymm13        /* t3 */

        /* S+ = 0.1(1+t1) + 0.6(1+t2) + 0.3(1+t3)  (sum of the alphas) */
        vaddpd      .Lone(%rip), %ymm11, %ymm6
        vaddpd      .Lone(%rip), %ymm12, %ymm7
        vaddpd      .Lone(%rip), %ymm13, %ymm10
        vmulpd      .Lg1(%rip), %ymm6, %ymm5
        vmulpd      .Lg2(%rip), %ymm7, %ymm6
        vmulpd      .Lg3(%rip), %ymm10, %ymm7
        vaddpd      %ymm6, %ymm5, %ymm5
        vaddpd      %ymm7, %ymm5, %ymm8         /* ymm8 = S+ */

        /* S- = 0.3(1+t1) + 0.6(1+t2) + 0.1(1+t3) */
        vaddpd      .Lone(%rip), %ymm11, %ymm5
        vmulpd      .Lg3(%rip), %ymm5, %ymm5
        vaddpd      .Lone(%rip), %ymm12, %ymm6
        vmulpd      .Lg2(%rip), %ymm6, %ymm6
        vaddpd      .Lone(%rip), %ymm13, %ymm7
        vmulpd      .Lg1(%rip), %ymm7, %ymm7
        vaddpd      %ymm6, %ymm5, %ymm5
        vaddpd      %ymm7, %ymm5, %ymm9         /* ymm9 = S- */

        vxorpd      %ymm14, %ymm14, %ymm14      /* acc+ */
        vxorpd      %ymm15, %ymm15, %ymm15      /* acc- */

        /* ---------------- right face (P1) ---------------- */
        vmulpd      .Lc1_3(%rip), %ymm0, %ymm10
        vmulpd      .Lmn7_6(%rip), %ymm1, %ymm5
        vmulpd      .Lc11_6(%rip), %ymm2, %ymm6
        vaddpd      %ymm5, %ymm10, %ymm10
        vaddpd      %ymm6, %ymm10, %ymm10       /* P1 */
        vaddpd      .Lone(%rip), %ymm11, %ymm7
        vmulpd      .Lg1(%rip), %ymm7, %ymm7
        vdivpd      %ymm8, %ymm7, %ymm7         /* omega+_1 */
        vmulpd      %ymm7, %ymm10, %ymm10
        vaddpd      %ymm10, %ymm14, %ymm14

        /* ---------------- left face (M1) ----------------- */
        vmulpd      .Lmn1_6(%rip), %ymm0, %ymm10
        vmulpd      .Lc5_6(%rip), %ymm1, %ymm5
        vmulpd      .Lc1_3(%rip), %ymm2, %ymm6
        vaddpd      %ymm5, %ymm10, %ymm10
        vaddpd      %ymm6, %ymm10, %ymm10       /* M1 */
        vaddpd      .Lone(%rip), %ymm11, %ymm7
        vmulpd      .Lg3(%rip), %ymm7, %ymm7
        vdivpd      %ymm9, %ymm7, %ymm7         /* omega-_1 */
        vmulpd      %ymm7, %ymm10, %ymm10
        vaddpd      %ymm10, %ymm15, %ymm15

        /* ---------------- right face (P2) ---------------- */
        vmulpd      .Lmn1_6(%rip), %ymm1, %ymm10
        vmulpd      .Lc5_6(%rip), %ymm2, %ymm5
        vmulpd      .Lc1_3(%rip), %ymm3, %ymm6
        vaddpd      %ymm5, %ymm10, %ymm10
        vaddpd      %ymm6, %ymm10, %ymm10       /* P2 */
        vaddpd      .Lone(%rip), %ymm12, %ymm7
        vmulpd      .Lg2(%rip), %ymm7, %ymm7
        vdivpd      %ymm8, %ymm7, %ymm7         /* omega+_2 */
        vmulpd      %ymm7, %ymm10, %ymm10
        vaddpd      %ymm10, %ymm14, %ymm14

        /* ---------------- left face (M2) ----------------- */
        vmulpd      .Lc1_3(%rip), %ymm1, %ymm10
        vmulpd      .Lc5_6(%rip), %ymm2, %ymm5
        vmulpd      .Lmn1_6(%rip), %ymm3, %ymm6
        vaddpd      %ymm5, %ymm10, %ymm10
        vaddpd      %ymm6, %ymm10, %ymm10       /* M2 */
        vaddpd      .Lone(%rip), %ymm12, %ymm7
        vmulpd      .Lg2(%rip), %ymm7, %ymm7
        vdivpd      %ymm9, %ymm7, %ymm7         /* omega-_2 */
        vmulpd      %ymm7, %ymm10, %ymm10
        vaddpd      %ymm10, %ymm15, %ymm15

        /* ---------------- right face (P3) ---------------- */
        vmulpd      .Lc1_3(%rip), %ymm2, %ymm10
        vmulpd      .Lc5_6(%rip), %ymm3, %ymm5
        vmulpd      .Lmn1_6(%rip), %ymm4, %ymm6
        vaddpd      %ymm5, %ymm10, %ymm10
        vaddpd      %ymm6, %ymm10, %ymm10       /* P3 */
        vaddpd      .Lone(%rip), %ymm13, %ymm7
        vmulpd      .Lg3(%rip), %ymm7, %ymm7
        vdivpd      %ymm8, %ymm7, %ymm7         /* omega+_3 */
        vmulpd      %ymm7, %ymm10, %ymm10
        vaddpd      %ymm10, %ymm14, %ymm14

        /* ---------------- left face (M3) ----------------- */
        vmulpd      .Lc11_6(%rip), %ymm2, %ymm10
        vmulpd      .Lmn7_6(%rip), %ymm3, %ymm5
        vmulpd      .Lc1_3(%rip), %ymm4, %ymm6
        vaddpd      %ymm5, %ymm10, %ymm10
        vaddpd      %ymm6, %ymm10, %ymm10       /* M3 */
        vaddpd      .Lone(%rip), %ymm13, %ymm7
        vmulpd      .Lg1(%rip), %ymm7, %ymm7
        vdivpd      %ymm9, %ymm7, %ymm7         /* omega-_3 */
        vmulpd      %ymm7, %ymm10, %ymm10
        vaddpd      %ymm10, %ymm15, %ymm15

        /* u+ = f*acc+ + (1-f)*C ; u- = f*acc- + (1-f)*C */
        vbroadcastsd (%rdx), %ymm0              /* f  (A is dead now) */
        vmovupd     .Lone(%rip), %ymm1           /* 1.0 */
        vsubpd      %ymm0, %ymm1, %ymm1          /* 1-f */
        vmulpd      %ymm1, %ymm2, %ymm3          /* (1-f)*q_i (D dead) */
        vmulpd      %ymm0, %ymm14, %ymm14
        vaddpd      %ymm3, %ymm14, %ymm14        /* u+ */
        vmulpd      %ymm0, %ymm15, %ymm15
        vaddpd      %ymm3, %ymm15, %ymm15        /* u- */

        /* if ((u+ - q_i)*(q_i - u-) <= 0) then u+ = u- = q_i */
        vsubpd      %ymm2, %ymm14, %ymm5         /* u+ - q_i */
        vsubpd      %ymm15, %ymm2, %ymm6         /* q_i - u- */
        vmulpd      %ymm6, %ymm5, %ymm5
        vxorpd      %ymm7, %ymm7, %ymm7
        vcmppd      $0x12, %ymm7, %ymm5, %ymm5   /* mask: product <= 0 */
        vblendvpd   %ymm5, %ymm2, %ymm14, %ymm14
        vblendvpd   %ymm5, %ymm2, %ymm15, %ymm15

        vmovupd     %ymm14, 0(\opb)              /* qp : u+ */
        vmovupd     %ymm15, 0(\omb)              /* qm : u- */
        .endm
/* ---------------------------------------------------------------- */

        .text
        .p2align 4
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        /* rdi = n, rsi = q, rdx = flat,
           xmm0 = smalldens, xmm1 = smallpres,
           rcx = qm, r8 = qp */

        subq    $64, %rsp
        movsd   %xmm0, (%rsp)               /* smalldens */
        movsd   %xmm1, 8(%rsp)              /* smallpres  */
        movq    %rdi, 16(%rsp)              /* n          */
        movq    %rcx, 24(%rsp)              /* qm         */
        movq    %r8,  32(%rsp)              /* qp         */

        testq   %rdi, %rdi
        jle     .Ldone

        addq    $112, %rsi                  /* q + 56*(0+2) : cell 0 base */

        .p2align 4
.Lcell:
        weno_body %rsi, %r8, %rcx           /* variables 0..3 */
        leaq    24(%rsi), %r10
        leaq    24(%r8),  %r9
        leaq    24(%rcx), %r11
        weno_body %r10, %r9, %r11           /* variables 3..6 */

        addq    $56, %rsi                   /* next cell in q  */
        addq    $8,  %rdx                   /* next flat value */
        addq    $56, %rcx                   /* next cell in qm */
        addq    $56, %r8                    /* next cell in qp */
        subq    $1,  %rdi
        jne     .Lcell

        /* floors: rho <- max(smalldens,rho), p <- max(smallpres,p) */
        movq    24(%rsp), %rdi
        movq    32(%rsp), %rsi
        movq    16(%rsp), %rdx
        .p2align 4
.Lfloor:
        movsd   (%rdi), %xmm0
        maxsd   (%rsp), %xmm0
        movsd   %xmm0, (%rdi)               /* qm, rho */
        movsd   32(%rdi), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)             /* qm, p */
        movsd   (%rsi), %xmm0
        maxsd   (%rsp), %xmm0
        movsd   %xmm0, (%rsi)               /* qp, rho */
        movsd   32(%rsi), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 32(%rsi)             /* qp, p */
        addq    $56, %rdi
        addq    $56, %rsi
        subq    $1, %rdx
        jne     .Lfloor

.Ldone:
        addq    $64, %rsp
        ret
        .size   spark_weno, .-spark_weno

/* ----------------------------------------------------------------
 * constants (32 bytes each, 32-byte aligned for vmov*pd)
 * ---------------------------------------------------------------- */
        .section .rodata
        .p2align 5
.Lc1_3: .double 0.33333333333333331, 0.33333333333333331, 0.33333333333333331, 0.33333333333333331
        .p2align 5
.Lmn7_6:.double -1.1666666666666667, -1.1666666666666667, -1.1666666666666667, -1.1666666666666667
        .p2align 5
.Lc11_6:.double 1.8333333333333333, 1.8333333333333333, 1.8333333333333333, 1.8333333333333333
        .p2align 5
.Lmn1_6:.double -0.16666666666666666, -0.16666666666666666, -0.16666666666666666, -0.16666666666666666
        .p2align 5
.Lc5_6: .double 0.8333333333333334, 0.8333333333333334, 0.8333333333333334, 0.8333333333333334
        .p2align 5
.Lc13_12:.double 1.0833333333333333, 1.0833333333333333, 1.0833333333333333, 1.0833333333333333
        .p2align 5
.Lc1_4: .double 0.25, 0.25, 0.25, 0.25
        .p2align 5
.Ltwo:  .double 2.0, 2.0, 2.0, 2.0
        .p2align 5
.Lthree:.double 3.0, 3.0, 3.0, 3.0
        .p2align 5
.Lfour: .double 4.0, 4.0, 4.0, 4.0
        .p2align 5
.Lone:  .double 1.0, 1.0, 1.0, 1.0
        .p2align 5
.Leps:  .double 1e-36, 1e-36, 1e-36, 1e-36
        .p2align 5
.Lg1:   .double 0.1, 0.1, 0.1, 0.1
        .p2align 5
.Lg2:   .double 0.6, 0.6, 0.6, 0.6
        .p2align 5
.Lg3:   .double 0.3, 0.3, 0.3, 0.3
        .p2align 5
.Labs:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
