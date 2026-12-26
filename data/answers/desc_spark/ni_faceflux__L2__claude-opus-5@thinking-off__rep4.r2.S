/* ni_faceflux: face fluxes for a compressible flow solver (WENO5 + HLLC/HLL) */

        .text

/* ---------------------------------------------------------------------------
   Stack frame layout.  After the prologue:

        pushq %rbp ; movq %rsp,%rbp
        pushq %rbx ; pushq %r12 ; pushq %r13 ; pushq %r14 ; pushq %r15
        subq  $S_FRAME, %rsp

   the saved callee-saved registers occupy  %rbp-8 .. %rbp-40, so all
   local slots must start at %rbp-48 or lower.
   --------------------------------------------------------------------------- */

        .set    S_N,        -48
        .set    S_Q,        -56
        .set    S_SHOCK,    -64
        .set    S_HYBRID,   -72
        .set    S_FLUX,     -80
        .set    S_TINY,     -88
        .set    S_SDENS,    -96
        .set    S_SPRES,    -104
        .set    S_CVISC,    -112

        .set    S_QPA,      -176      /* 7 doubles: Q+ of cell A = f-1 */
        .set    S_QMB,      -240      /* 7 doubles: Q- of cell B = f   */
        .set    S_QPC,      -304      /* 7 doubles: Q+ of current cell */

        .set    S_VL,       -368      /* 7 doubles: left  face state */
        .set    S_VR,       -432      /* 7 doubles: right face state */

        .set    S_FLF,      -480      /* 5 doubles F_L  */
        .set    S_FRF,      -528      /* 5 doubles F_R  */
        .set    S_UL,       -576      /* 5 doubles U_L  */
        .set    S_UR,       -624      /* 5 doubles U_R  */
        .set    S_USL,      -672      /* 5 doubles U*_L */
        .set    S_USR,      -720      /* 5 doubles U*_R */

        .set    S_SL,       -728
        .set    S_SR,       -736
        .set    S_QSTAR,    -744
        .set    S_PSTAR,    -752
        .set    S_EL,       -760
        .set    S_ER,       -768
        .set    S_CL,       -776
        .set    S_CR,       -784
        .set    S_FACE,     -792
        .set    S_HFLAG,    -800
        .set    S_ZERO,     -808
        .set    S_FC,       -816
        .set    S_CELL,     -824
        .set    S_TMP0,     -832
        .set    S_TMP1,     -840
        .set    S_TMP2,     -848
        .set    S_WANTM,    -856
        .set    S_DQP,      -864
        .set    S_DQM,      -872

        /* frame size measured from %rbp-40 (after the 5 pushes) down to
           %rbp-880, plus slack for the helper call chain.                */
        .set    S_FRAME,     1024

        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $S_FRAME, %rsp
        andq    $-32, %rsp

        /* save arguments */
        movq    %rdi, S_N(%rbp)
        movq    %rsi, S_Q(%rbp)
        movq    %rdx, S_SHOCK(%rbp)
        movq    %rcx, S_HYBRID(%rbp)
        movq    %r9,  S_FLUX(%rbp)
        vmovsd  %xmm0, S_TINY(%rbp)
        vmovsd  %xmm1, S_SDENS(%rbp)
        vmovsd  %xmm2, S_SPRES(%rbp)
        vmovsd  %xmm3, S_CVISC(%rbp)

        /* prime: Q+ of cell -1 -> S_QPA */
        movq    $-1, S_CELL(%rbp)
        movq    $0, S_WANTM(%rbp)
        call    .Lrecon_cell
        leaq    S_QPC(%rbp), %rsi
        leaq    S_QPA(%rbp), %rdi
        call    .Lcopy7

        xorq    %rbx, %rbx               /* f = 0 */

.Lface_loop:
        movq    %rbx, S_FACE(%rbp)

        /* reconstruct cell f : need both Q- (for V_R) and Q+ (for next face) */
        movq    %rbx, S_CELL(%rbp)
        movq    $1, S_WANTM(%rbp)
        call    .Lrecon_cell

        /* V_L = Q+_A , V_R = Q-_B , then floors */
        leaq    S_QPA(%rbp), %rsi
        leaq    S_VL(%rbp), %rdi
        call    .Lcopy7
        leaq    S_QMB(%rbp), %rsi
        leaq    S_VR(%rbp), %rdi
        call    .Lcopy7

        vmovsd  S_SDENS(%rbp), %xmm0
        vmovsd  S_VL+0(%rbp), %xmm1
        vmaxsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, S_VL+0(%rbp)
        vmovsd  S_VR+0(%rbp), %xmm1
        vmaxsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, S_VR+0(%rbp)

        vmovsd  S_SPRES(%rbp), %xmm0
        vmovsd  S_VL+32(%rbp), %xmm1
        vmaxsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, S_VL+32(%rbp)
        vmovsd  S_VR+32(%rbp), %xmm1
        vmaxsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, S_VR+32(%rbp)

        /* H flag: shock[(f-1)+1] | shock[f+1] = shock[f] | shock[f+1] */
        movq    S_SHOCK(%rbp), %rax
        movq    (%rax,%rbx,8), %rcx
        movq    8(%rax,%rbx,8), %rdx
        xorl    %r8d, %r8d
        testq   %rcx, %rcx
        jnz     .Lhset
        testq   %rdx, %rdx
        jz      .Lhdone
.Lhset:
        movl    $1, %r8d
.Lhdone:
        movq    %r8, S_HFLAG(%rbp)

        call    .Lriemann
        call    .Lviscosity

        /* shift: Q+ of cell f becomes Q+ of A for the next face */
        leaq    S_QPC(%rbp), %rsi
        leaq    S_QPA(%rbp), %rdi
        call    .Lcopy7

        incq    %rbx
        cmpq    S_N(%rbp), %rbx
        jle     .Lface_loop

        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ---------------------------------------------------------------------------
   .Lcopy7 : copy 7 doubles rsi -> rdi   (clobbers rax, rsi, rdi, xmm0)
   --------------------------------------------------------------------------- */
.Lcopy7:
        movl    $7, %eax
.Lcopy7l:
        vmovsd  (%rsi), %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %eax
        jnz     .Lcopy7l
        ret

/* ---------------------------------------------------------------------------
   .Lcopy5 : copy 5 doubles rsi -> rdi
   --------------------------------------------------------------------------- */
.Lcopy5:
        vmovsd  0(%rsi), %xmm0
        vmovsd  %xmm0, 0(%rdi)
        vmovsd  8(%rsi), %xmm0
        vmovsd  %xmm0, 8(%rdi)
        vmovsd  16(%rsi), %xmm0
        vmovsd  %xmm0, 16(%rdi)
        vmovsd  24(%rsi), %xmm0
        vmovsd  %xmm0, 24(%rdi)
        vmovsd  32(%rsi), %xmm0
        vmovsd  %xmm0, 32(%rdi)
        ret

/* ===========================================================================
   .Lrecon_cell
     input : S_CELL(%rbp) = C , S_WANTM(%rbp) != 0 -> also store Q-
     output: S_QPC[0..6] = Q+_C , S_QMB[0..6] = Q-_C (if wanted)
     clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, all xmm
   =========================================================================== */
.Lrecon_cell:
        /* &q[C][0] : q + 56*(C+3) */
        movq    S_CELL(%rbp), %rax
        addq    $3, %rax
        imulq   $56, %rax, %rax
        addq    S_Q(%rbp), %rax
        movq    %rax, %r10               /* r10 = base of cell C */

        /* ---------------- flattening ---------------- */
        vmovsd  56+32(%r10), %xmm0       /* p_{C+1} */
        vsubsd  -56+32(%r10), %xmm0, %xmm0
        vandpd  .LCabs(%rip), %xmm0, %xmm0      /* dp */

        vmovsd  112+32(%r10), %xmm1      /* p_{C+2} */
        vsubsd  -112+32(%r10), %xmm1, %xmm1
        vandpd  .LCabs(%rip), %xmm1, %xmm1
        vmaxsd  .LCeta(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2      /* b */

        vmovsd  40(%r10), %xmm3          /* gamma */
        vmulsd  32(%r10), %xmm3, %xmm3   /* gamma*p */
        vdivsd  %xmm3, %xmm0, %xmm3      /* Z */

        vmovsd  .LC085(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vmulsd  .LC10(%rip), %xmm4, %xmm4       /* /(0.85-0.75) */
        vminsd  .LC1(%rip), %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4             /* a */

        vmovsd  .LC1(%rip), %xmm8               /* default f = 1 */
        vmovsd  56+8(%r10), %xmm6               /* u_{C+1} */
        vmovsd  8(%r10), %xmm7                  /* u_C */
        vcomisd %xmm6, %xmm7                    /* u_C ? u_{C+1} */
        jbe     .Lflat_done                     /* not (u_{C+1} < u_C) */
        vmovsd  .LC075(%rip), %xmm9
        vsubsd  %xmm3, %xmm9, %xmm9
        vmulsd  .LC2(%rip), %xmm9, %xmm9        /* /(0.75-0.25) */
        vminsd  .LC1(%rip), %xmm9, %xmm9
        vmaxsd  %xmm4, %xmm9, %xmm8
.Lflat_done:
        vmovsd  %xmm8, S_FC(%rbp)

        /* ---------------- per-variable WENO5 ---------------- */
        xorl    %r11d, %r11d                    /* variable index v */
.Lvar_loop:
        leaq    (%r10,%r11,8), %rsi
        vmovsd  -112(%rsi), %xmm10              /* q_{-2} */
        vmovsd  -56(%rsi),  %xmm11              /* q_{-1} */
        vmovsd  (%rsi),     %xmm12              /* q_{ 0} */
        vmovsd  56(%rsi),   %xmm13              /* q_{+1} */
        vmovsd  112(%rsi),  %xmm14              /* q_{+2} */

        /* beta1 = 13/12 (qm2 - 2qm1 + q0)^2 + 1/4 (qm2 - 4qm1 + 3q0)^2 */
        vaddsd  %xmm11, %xmm11, %xmm0           /* 2 qm1 */
        vsubsd  %xmm0,  %xmm10, %xmm1
        vaddsd  %xmm12, %xmm1, %xmm1
        vaddsd  %xmm0,  %xmm0, %xmm2            /* 4 qm1 */
        vsubsd  %xmm2,  %xmm10, %xmm3
        vaddsd  %xmm12, %xmm12, %xmm4
        vaddsd  %xmm12, %xmm4, %xmm4            /* 3 q0 */
        vaddsd  %xmm4,  %xmm3, %xmm3
        vmulsd  %xmm1, %xmm1, %xmm1
        vmulsd  .LC1312(%rip), %xmm1, %xmm1
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  .LC14(%rip), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, S_TMP0(%rbp)             /* beta1 */

        /* beta2 = 13/12 (qm1 - 2q0 + qp1)^2 + 1/4 (qm1 - qp1)^2 */
        vaddsd  %xmm12, %xmm12, %xmm0           /* 2 q0 */
        vsubsd  %xmm0,  %xmm11, %xmm2
        vaddsd  %xmm13, %xmm2, %xmm2
        vsubsd  %xmm13, %xmm11, %xmm3
        vmulsd  %xmm2, %xmm2, %xmm2
        vmulsd  .LC1312(%rip), %xmm2, %xmm2
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  .LC14(%rip), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, S_TMP1(%rbp)             /* beta2 */

        /* beta3 = 13/12 (q0 - 2qp1 + qp2)^2 + 1/4 (3q0 - 4qp1 + qp2)^2 */
        vaddsd  %xmm13, %xmm13, %xmm0           /* 2 qp1 */
        vsubsd  %xmm0,  %xmm12, %xmm3
        vaddsd  %xmm14, %xmm3, %xmm3
        vaddsd  %xmm0,  %xmm0, %xmm4            /* 4 qp1 */
        vaddsd  %xmm12, %xmm12, %xmm5
        vaddsd  %xmm12, %xmm5, %xmm5            /* 3 q0 */
        vsubsd  %xmm4,  %xmm5, %xmm5
        vaddsd  %xmm14, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  .LC1312(%rip), %xmm3, %xmm3
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC14(%rip), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3             /* beta3 */

        vmovsd  S_TMP0(%rbp), %xmm1             /* beta1 */
        vmovsd  S_TMP1(%rbp), %xmm2             /* beta2 */

        /* tau5 = |beta1 - beta3| */
        vsubsd  %xmm3, %xmm1, %xmm4
        vandpd  .LCabs(%rip), %xmm4, %xmm4

        /* r_k = 1 + tau5/(beta_k + 1e-36) */
        vmovsd  .LCeps36(%rip), %xmm5
        vaddsd  %xmm5, %xmm1, %xmm6
        vdivsd  %xmm6, %xmm4, %xmm6
        vaddsd  .LC1(%rip), %xmm6, %xmm6        /* r1 */
        vaddsd  %xmm5, %xmm2, %xmm7
        vdivsd  %xmm7, %xmm4, %xmm7
        vaddsd  .LC1(%rip), %xmm7, %xmm7        /* r2 */
        vaddsd  %xmm5, %xmm3, %xmm8
        vdivsd  %xmm8, %xmm4, %xmm8
        vaddsd  .LC1(%rip), %xmm8, %xmm8        /* r3 */

        /* ---------- plus side: g = (0.1, 0.6, 0.3) ---------- */
        vmovsd  .LC01(%rip), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0             /* alpha1 */
        vmovsd  .LC06(%rip), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1             /* alpha2 */
        vmovsd  .LC03(%rip), %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2             /* alpha3 */
        vaddsd  %xmm1, %xmm0, %xmm9
        vaddsd  %xmm2, %xmm9, %xmm9             /* sum */

        /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
        vmovsd  .LC1_3(%rip), %xmm15
        vmulsd  %xmm10, %xmm15, %xmm15
        vmovsd  .LC7_6(%rip), %xmm3
        vmulsd  %xmm11, %xmm3, %xmm3
        vsubsd  %xmm3, %xmm15, %xmm15
        vmovsd  .LC11_6(%rip), %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm15, %xmm15
        vmulsd  %xmm0, %xmm15, %xmm15

        /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1 */
        vmovsd  .LC1_6(%rip), %xmm3
        vmulsd  %xmm11, %xmm3, %xmm3
        vmovsd  .LC5_6(%rip), %xmm4
        vmulsd  %xmm12, %xmm4, %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vmovsd  .LC1_3(%rip), %xmm3
        vmulsd  %xmm13, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm15, %xmm15

        /* P3 = 1/3 q0 + 5/6 qp1 - 1/6 qp2 */
        vmovsd  .LC1_3(%rip), %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vmovsd  .LC5_6(%rip), %xmm4
        vmulsd  %xmm13, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  .LC1_6(%rip), %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm15, %xmm15

        vdivsd  %xmm9, %xmm15, %xmm15           /* sum_k omega+_k P_k */
        vsubsd  %xmm12, %xmm15, %xmm15
        vmulsd  S_FC(%rbp), %xmm15, %xmm15
        vaddsd  %xmm12, %xmm15, %xmm15          /* q+ */
        vmovsd  %xmm15, S_DQP(%rbp)

        /* ---------- minus side: g = (0.3, 0.6, 0.1) ---------- */
        vmovsd  .LC03(%rip), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  .LC06(%rip), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vmovsd  .LC01(%rip), %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm0, %xmm9
        vaddsd  %xmm2, %xmm9, %xmm9

        /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
        vmovsd  .LC1_6(%rip), %xmm3
        vmulsd  %xmm10, %xmm3, %xmm3
        vmovsd  .LC5_6(%rip), %xmm4
        vmulsd  %xmm11, %xmm4, %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vmovsd  .LC1_3(%rip), %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4
        vmulsd  %xmm0, %xmm4, %xmm5

        /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1 */
        vmovsd  .LC1_3(%rip), %xmm3
        vmulsd  %xmm11, %xmm3, %xmm3
        vmovsd  .LC5_6(%rip), %xmm4
        vmulsd  %xmm12, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  .LC1_6(%rip), %xmm4
        vmulsd  %xmm13, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5

        /* M3 = 11/6 q0 - 7/6 qp1 + 1/3 qp2 */
        vmovsd  .LC11_6(%rip), %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vmovsd  .LC7_6(%rip), %xmm4
        vmulsd  %xmm13, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3
        vmovsd  .LC1_3(%rip), %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5

        vdivsd  %xmm9, %xmm5, %xmm5
        vsubsd  %xmm12, %xmm5, %xmm5
        vmulsd  S_FC(%rbp), %xmm5, %xmm5
        vaddsd  %xmm12, %xmm5, %xmm5            /* q- */

        /* monotonicity: if (q+ - q0)(q0 - q-) <= 0 -> both = q0 */
        vmovsd  S_DQP(%rbp), %xmm15
        vsubsd  %xmm12, %xmm15, %xmm0
        vsubsd  %xmm5,  %xmm12, %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm0
        ja      .Lmono_ok
        vmovapd %xmm12, %xmm15
        vmovapd %xmm12, %xmm5
.Lmono_ok:
        leaq    S_QPC(%rbp), %rdx
        vmovsd  %xmm15, (%rdx,%r11,8)
        cmpq    $0, S_WANTM(%rbp)
        je      .Lno_minus
        leaq    S_QMB(%rbp), %rdx
        vmovsd  %xmm5, (%rdx,%r11,8)
.Lno_minus:
        incl    %r11d
        cmpl    $7, %r11d
        jl      .Lvar_loop
        ret

/* ===========================================================================
   .Lriemann : uses S_VL, S_VR, S_HFLAG, S_FACE ; writes flux[5f .. 5f+4]
   =========================================================================== */
.Lriemann:
        movq    S_FACE(%rbp), %rax
        imulq   $40, %rax, %rax
        addq    S_FLUX(%rbp), %rax
        movq    %rax, S_TMP2(%rbp)       /* &flux[5f] */

        /* ---- zero-flux test: 0 < x < tiny for rho/p of either side ---- */
        movq    $0, S_ZERO(%rbp)
        vmovsd  S_TINY(%rbp), %xmm7
        vxorpd  %xmm6, %xmm6, %xmm6

        vmovsd  S_VL+0(%rbp), %xmm0
        call    .Lchk_tiny
        vmovsd  S_VL+32(%rbp), %xmm0
        call    .Lchk_tiny
        vmovsd  S_VR+0(%rbp), %xmm0
        call    .Lchk_tiny
        vmovsd  S_VR+32(%rbp), %xmm0
        call    .Lchk_tiny

        movq    S_TMP2(%rbp), %r10
        cmpq    $0, S_ZERO(%rbp)
        je      .Lrie_go
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r10)
        vmovsd  %xmm0, 8(%r10)
        vmovsd  %xmm0, 16(%r10)
        vmovsd  %xmm0, 24(%r10)
        vmovsd  %xmm0, 32(%r10)
        ret

.Lrie_go:
        /* c_L, c_R */
        vmovsd  S_VL+40(%rbp), %xmm0
        vmulsd  S_VL+32(%rbp), %xmm0, %xmm0
        vdivsd  S_VL+0(%rbp),  %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, S_CL(%rbp)
        vmovsd  S_VR+40(%rbp), %xmm1
        vmulsd  S_VR+32(%rbp), %xmm1, %xmm1
        vdivsd  S_VR+0(%rbp),  %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, S_CR(%rbp)

        /* S_L = min(uL-cL, uR-cR) , S_R = max(uL+cL, uR+cR) */
        vmovsd  S_VL+8(%rbp), %xmm2
        vmovsd  S_VR+8(%rbp), %xmm3
        vsubsd  %xmm0, %xmm2, %xmm4
        vsubsd  %xmm1, %xmm3, %xmm5
        vminsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, S_SL(%rbp)
        vaddsd  %xmm0, %xmm2, %xmm4
        vaddsd  %xmm1, %xmm3, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, S_SR(%rbp)

        /* E_L, E_R */
        leaq    S_VL(%rbp), %rsi
        call    .Lenergy
        vmovsd  %xmm0, S_EL(%rbp)
        leaq    S_VR(%rbp), %rsi
        call    .Lenergy
        vmovsd  %xmm0, S_ER(%rbp)

        /* U_L, U_R */
        leaq    S_VL(%rbp), %rsi
        leaq    S_UL(%rbp), %rdi
        vmovsd  S_EL(%rbp), %xmm0
        call    .Lcons
        leaq    S_VR(%rbp), %rsi
        leaq    S_UR(%rbp), %rdi
        vmovsd  S_ER(%rbp), %xmm0
        call    .Lcons

        /* F_L, F_R */
        leaq    S_VL(%rbp), %rsi
        leaq    S_FLF(%rbp), %rdi
        vmovsd  S_EL(%rbp), %xmm0
        call    .Lphysflux
        leaq    S_VR(%rbp), %rsi
        leaq    S_FRF(%rbp), %rdi
        vmovsd  S_ER(%rbp), %xmm0
        call    .Lphysflux

        cmpq    $0, S_HYBRID(%rbp)
        je      .Lhllc
        cmpq    $0, S_HFLAG(%rbp)
        je      .Lhllc

        /* ---------------- HLL branch ---------------- */
        vxorpd  %xmm6, %xmm6, %xmm6
        vmovsd  S_SL(%rbp), %xmm0
        vcomisd %xmm6, %xmm0
        ja      .Lhll_left                      /* S_L > 0 */
        vmovsd  S_SR(%rbp), %xmm1
        vcomisd %xmm6, %xmm1
        jae     .Lhll_mid                       /* S_R >= 0 */
        leaq    S_FRF(%rbp), %rsi
        movq    S_TMP2(%rbp), %rdi
        call    .Lcopy5
        ret
.Lhll_left:
        leaq    S_FLF(%rbp), %rsi
        movq    S_TMP2(%rbp), %rdi
        call    .Lcopy5
        ret
.Lhll_mid:
        movq    S_TMP2(%rbp), %r10
        vmovsd  S_SL(%rbp), %xmm8
        vmovsd  S_SR(%rbp), %xmm9
        vsubsd  %xmm8, %xmm9, %xmm10            /* SR - SL */
        vmulsd  %xmm8, %xmm9, %xmm11            /* SR * SL */
        xorl    %eax, %eax
.Lhll_lp:
        leaq    S_FLF(%rbp), %rdx
        vmovsd  (%rdx,%rax,8), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        leaq    S_FRF(%rbp), %rdx
        vmovsd  (%rdx,%rax,8), %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        leaq    S_UR(%rbp), %rdx
        vmovsd  (%rdx,%rax,8), %xmm2
        leaq    S_UL(%rbp), %rdx
        vsubsd  (%rdx,%rax,8), %xmm2, %xmm2
        vmulsd  %xmm11, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm10, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jl      .Lhll_lp
        ret

/* ---------------- HLLC branch ---------------- */
.Lhllc:
        vxorpd  %xmm6, %xmm6, %xmm6
        vmovsd  S_SL(%rbp), %xmm0
        vcomisd %xmm6, %xmm0
        jb      .Lhllc_cont                     /* S_L < 0 */
        leaq    S_FLF(%rbp), %rsi
        movq    S_TMP2(%rbp), %rdi
        call    .Lcopy5
        ret

.Lhllc_cont:
        /* N_L = S_L - u_L , N_R = S_R - u_R */
        vmovsd  S_SL(%rbp), %xmm0
        vsubsd  S_VL+8(%rbp), %xmm0, %xmm0      /* NL */
        vmovsd  S_SR(%rbp), %xmm1
        vsubsd  S_VR+8(%rbp), %xmm1, %xmm1      /* NR */

        vmovsd  S_VR+0(%rbp), %xmm2             /* rhoR */
        vmovsd  S_VL+0(%rbp), %xmm3             /* rhoL */
        vmulsd  %xmm1, %xmm2, %xmm4             /* rhoR*NR */
        vmulsd  %xmm0, %xmm3, %xmm5             /* rhoL*NL */
        vmovapd %xmm4, %xmm8
        vmulsd  S_VR+8(%rbp), %xmm8, %xmm8      /* rhoR*uR*NR */
        vmovapd %xmm5, %xmm9
        vmulsd  S_VL+8(%rbp), %xmm9, %xmm9      /* rhoL*uL*NL */
        vsubsd  %xmm9, %xmm8, %xmm8
        vaddsd  S_VL+32(%rbp), %xmm8, %xmm8
        vsubsd  S_VR+32(%rbp), %xmm8, %xmm8
        vsubsd  %xmm5, %xmm4, %xmm10
        vdivsd  %xmm10, %xmm8, %xmm8            /* q* */
        vmovsd  %xmm8, S_QSTAR(%rbp)

        /* p* = rhoL*NL*(q* - uL) + pL */
        vmovapd %xmm8, %xmm11
        vsubsd  S_VL+8(%rbp), %xmm11, %xmm11
        vmulsd  %xmm5, %xmm11, %xmm11
        vaddsd  S_VL+32(%rbp), %xmm11, %xmm11
        vmovsd  %xmm11, S_PSTAR(%rbp)

        vxorpd  %xmm6, %xmm6, %xmm6
        vcomisd %xmm6, %xmm8
        jb      .Lhllc_right                    /* q* < 0 */

        /* q* >= 0 : F_L + S_L (U*_L - U_L) */
        leaq    S_VL(%rbp), %rsi
        leaq    S_USL(%rbp), %rdi
        vmovsd  S_EL(%rbp), %xmm0
        vmovsd  S_SL(%rbp), %xmm1
        call    .Lustar
        movq    S_TMP2(%rbp), %r10
        vmovsd  S_SL(%rbp), %xmm8
        xorl    %eax, %eax
.Lhllc_l_lp:
        leaq    S_USL(%rbp), %rdx
        vmovsd  (%rdx,%rax,8), %xmm0
        leaq    S_UL(%rbp), %rdx
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        leaq    S_FLF(%rbp), %rdx
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jl      .Lhllc_l_lp
        ret

.Lhllc_right:
        vxorpd  %xmm6, %xmm6, %xmm6
        vmovsd  S_SR(%rbp), %xmm0
        vcomisd %xmm6, %xmm0
        jae     .Lhllc_rstar                    /* S_R >= 0 */
        leaq    S_FRF(%rbp), %rsi
        movq    S_TMP2(%rbp), %rdi
        call    .Lcopy5
        ret
.Lhllc_rstar:
        leaq    S_VR(%rbp), %rsi
        leaq    S_USR(%rbp), %rdi
        vmovsd  S_ER(%rbp), %xmm0
        vmovsd  S_SR(%rbp), %xmm1
        call    .Lustar
        movq    S_TMP2(%rbp), %r10
        vmovsd  S_SR(%rbp), %xmm8
        xorl    %eax, %eax
.Lhllc_r_lp:
        leaq    S_USR(%rbp), %rdx
        vmovsd  (%rdx,%rax,8), %xmm0
        leaq    S_UR(%rbp), %rdx
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        leaq    S_FRF(%rbp), %rdx
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jl      .Lhllc_r_lp
        ret

/* .Lchk_tiny : if 0 < xmm0 < xmm7 then S_ZERO = 1 ; xmm6 must be 0 */
.Lchk_tiny:
        vcomisd %xmm6, %xmm0
        jbe     .Lchk_done
        vcomisd %xmm7, %xmm0
        jae     .Lchk_done
        movq    $1, S_ZERO(%rbp)
.Lchk_done:
        ret

/* .Lenergy : rsi = state(7) -> xmm0 = 0.5*rho*|u|^2 + eps   (clobbers xmm0,xmm1) */
.Lenergy:
        vmovsd  8(%rsi), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vmovsd  16(%rsi), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  24(%rsi), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  (%rsi), %xmm0, %xmm0
        vmulsd  .LChalf(%rip), %xmm0, %xmm0
        vaddsd  48(%rsi), %xmm0, %xmm0
        ret

/* .Lcons : rsi = state, rdi = dest(5), xmm0 = E */
.Lcons:
        vmovsd  (%rsi), %xmm1
        vmovsd  %xmm1, 0(%rdi)
        vmovsd  8(%rsi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 8(%rdi)
        vmovsd  16(%rsi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 16(%rdi)
        vmovsd  24(%rsi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 24(%rdi)
        vmovsd  %xmm0, 32(%rdi)
        ret

/* .Lphysflux : rsi = state, rdi = dest(5), xmm0 = E */
.Lphysflux:
        vmovsd  (%rsi), %xmm1                   /* rho */
        vmovsd  8(%rsi), %xmm2                  /* u */
        vmulsd  %xmm2, %xmm1, %xmm3             /* rho u */
        vmovsd  %xmm3, 0(%rdi)
        vmulsd  %xmm2, %xmm3, %xmm4             /* rho u u */
        vaddsd  32(%rsi), %xmm4, %xmm4
        vmovsd  %xmm4, 8(%rdi)
        vmovapd %xmm3, %xmm4
        vmulsd  16(%rsi), %xmm4, %xmm4
        vmovsd  %xmm4, 16(%rdi)
        vmovapd %xmm3, %xmm4
        vmulsd  24(%rsi), %xmm4, %xmm4
        vmovsd  %xmm4, 24(%rdi)
        vmovapd %xmm0, %xmm4
        vaddsd  32(%rsi), %xmm4, %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, 32(%rdi)
        ret

/* .Lustar : rsi = state, rdi = dest(5), xmm0 = E_s, xmm1 = S_s */
.Lustar:
        vmovsd  S_QSTAR(%rbp), %xmm2            /* q* */
        vmovapd %xmm1, %xmm3
        vsubsd  8(%rsi), %xmm3, %xmm3           /* N = S - u */
        vsubsd  %xmm2, %xmm1, %xmm4             /* D = S - q* */
        vmovsd  (%rsi), %xmm5                   /* rho */
        vmulsd  %xmm3, %xmm5, %xmm6             /* rho N */
        vdivsd  %xmm4, %xmm6, %xmm6             /* rho N / D */
        vmovsd  %xmm6, 0(%rdi)
        vmulsd  %xmm2, %xmm6, %xmm7
        vmovsd  %xmm7, 8(%rdi)
        vmovapd %xmm6, %xmm7
        vmulsd  16(%rsi), %xmm7, %xmm7
        vmovsd  %xmm7, 16(%rdi)
        vmovapd %xmm6, %xmm7
        vmulsd  24(%rsi), %xmm7, %xmm7
        vmovsd  %xmm7, 24(%rdi)
        vmulsd  %xmm3, %xmm0, %xmm7             /* E N */
        vmovsd  S_PSTAR(%rbp), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8             /* p* q* */
        vaddsd  %xmm8, %xmm7, %xmm7
        vmovsd  32(%rsi), %xmm8
        vmulsd  8(%rsi), %xmm8, %xmm8           /* p u */
        vsubsd  %xmm8, %xmm7, %xmm7
        vdivsd  %xmm4, %xmm7, %xmm7
        vmovsd  %xmm7, 32(%rdi)
        ret

/* ===========================================================================
   .Lviscosity : flux += nu*(W_A - W_B) , A = cell f-1 , B = cell f
   =========================================================================== */
.Lviscosity:
        movq    S_FACE(%rbp), %rax
        imulq   $40, %rax, %rdx
        addq    S_FLUX(%rbp), %rdx
        movq    %rdx, S_TMP2(%rbp)              /* &flux[5f] */

        /* cell A = f-1 -> q + 56*((f-1)+3) = q + 56*(f+2) */
        movq    S_FACE(%rbp), %rax
        addq    $2, %rax
        imulq   $56, %rax, %rax
        addq    S_Q(%rbp), %rax
        movq    %rax, S_TMP0(%rbp)              /* &q[A] */
        addq    $56, %rax
        movq    %rax, S_TMP1(%rbp)              /* &q[B] */

        /* nu = cvisc * max(u_A - u_B, 0) */
        movq    S_TMP0(%rbp), %rsi
        movq    S_TMP1(%rbp), %rdi
        vmovsd  8(%rsi), %xmm0
        vsubsd  8(%rdi), %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  S_CVISC(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, S_DQP(%rbp)              /* nu */

        movq    S_TMP0(%rbp), %rsi
        call    .Lenergy
        vmovsd  %xmm0, S_DQM(%rbp)              /* E_A */
        movq    S_TMP1(%rbp), %rsi
        call    .Lenergy                        /* xmm0 = E_B */

        movq    S_TMP0(%rbp), %rsi              /* A */
        movq    S_TMP1(%rbp), %rdi              /* B */
        movq    S_TMP2(%rbp), %r10              /* &flux */
        vmovsd  S_DQP(%rbp), %xmm12             /* nu */

        /* energy: nu*(E_A - E_B) */
        vmovsd  S_DQM(%rbp), %xmm3
        vsubsd  %xmm0, %xmm3, %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vaddsd  32(%r10), %xmm3, %xmm3
        vmovsd  %xmm3, 32(%r10)

        /* mass: nu*(rho_A - rho_B) */
        vmovsd  (%rsi), %xmm0
        vsubsd  (%rdi), %xmm0, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vaddsd  0(%r10), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r10)

        /* x-momentum: nu*(rho_A u_A - rho_B u_B) */
        vmovsd  (%rsi), %xmm0
        vmulsd  8(%rsi), %xmm0, %xmm0
        vmovsd  (%rdi), %xmm1
        vmulsd  8(%rdi), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vaddsd  8(%r10), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r10)

        ret

        .size   ni_faceflux, .-ni_faceflux

/* ===========================================================================
   Constants
   =========================================================================== */
        .section .rodata
        .align  16
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.LCeta:
        .double 1e-99
.LCeps36:
        .double 1e-36
.LC1:
        .double 1.0
.LChalf:
        .double 0.5
.LC085:
        .double 0.85
.LC075:
        .double 0.75
.LC10:
        .double 10.0
.LC2:
        .double 2.0
.LC1312:
        .double 1.08333333333333333333333333333333333
.LC14:
        .double 0.25
.LC01:
        .double 0.1
.LC03:
        .double 0.3
.LC06:
        .double 0.6
.LC1_3:
        .double 0.333333333333333333333333333333333333
.LC1_6:
        .double 0.166666666666666666666666666666666667
.LC5_6:
        .double 0.833333333333333333333333333333333333
.LC7_6:
        .double 1.16666666666666666666666666666666667
.LC11_6:
        .double 1.83333333333333333333333333333333333

        .section .note.GNU-stack,"",@progbits
