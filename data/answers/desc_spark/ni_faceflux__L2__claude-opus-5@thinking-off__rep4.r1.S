/* ni_faceflux: face fluxes for a compressible flow solver (WENO5 + HLLC/HLL) */

        .text

        .set    S_N,        -8
        .set    S_Q,        -16
        .set    S_SHOCK,    -24
        .set    S_HYBRID,   -32
        .set    S_FLUX,     -40
        .set    S_TINY,     -48
        .set    S_SDENS,    -56
        .set    S_SPRES,    -64
        .set    S_CVISC,    -72

        .set    S_QPA,      -136      /* 7 doubles: Q+ of cell A */
        .set    S_QMB,      -192      /* 7 doubles: Q- of cell B */
        .set    S_QPC,      -248      /* 7 doubles: Q+ of current cell */

        .set    S_VL,       -312      /* 7 doubles: left face state  */
        .set    S_VR,       -376      /* 7 doubles: right face state */

        .set    S_FLF,      -424      /* 5 doubles F_L */
        .set    S_FRF,      -472      /* 5 doubles F_R */
        .set    S_UL,       -512      /* 5 doubles U_L */
        .set    S_UR,       -552      /* 5 doubles U_R */
        .set    S_USL,      -592      /* 5 doubles U*_L */
        .set    S_USR,      -632      /* 5 doubles U*_R */

        .set    S_SL,       -640
        .set    S_SR,       -648
        .set    S_QSTAR,    -656
        .set    S_PSTAR,    -664
        .set    S_EL,       -672
        .set    S_ER,       -680
        .set    S_CL,       -688
        .set    S_CR,       -696
        .set    S_FACE,     -704
        .set    S_HFLAG,    -712
        .set    S_ZERO,     -720
        .set    S_FC,       -728
        .set    S_CELL,     -736
        .set    S_TMP0,     -744
        .set    S_TMP1,     -752
        .set    S_FRAME,     800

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

        /* prime: Q+ of cell -1 */
        movq    $-1, S_CELL(%rbp)
        leaq    S_QPC(%rbp), %r15
        leaq    S_QMB(%rbp), %r13
        xorl    %r14d, %r14d             /* want_minus = 0 */
        call    .Lrecon_cell

        leaq    S_QPC(%rbp), %rsi
        leaq    S_QPA(%rbp), %rdi
        call    .Lcopy7

        xorq    %rbx, %rbx               /* f = 0 */

.Lface_loop:
        movq    %rbx, S_FACE(%rbp)

        /* reconstruct cell f : both Q- and Q+ */
        movq    %rbx, S_CELL(%rbp)
        leaq    S_QMB(%rbp), %r13
        leaq    S_QPC(%rbp), %r15
        movl    $1, %r14d
        call    .Lrecon_cell

        /* V_L / V_R with floors */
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

        /* H flag: shock[f] | shock[f+1] */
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

        /* shift Q+ */
        leaq    S_QPC(%rbp), %rsi
        leaq    S_QPA(%rbp), %rdi
        call    .Lcopy7

        incq    %rbx
        cmpq    S_N(%rbp), %rbx
        jle     .Lface_loop

        addq    $S_FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* .Lcopy7 : copy 7 doubles rsi -> rdi */
.Lcopy7:
        movl    $7, %ecx
.Lcopy7l:
        vmovsd  (%rsi), %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jnz     .Lcopy7l
        ret

/* ===========================================================================
   .Lrecon_cell
     input: S_CELL(%rbp) = C,  %r15 = dest Q+,  %r14 = want_minus, %r13 = dest Q-
   =========================================================================== */
.Lrecon_cell:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    S_CELL(%rbp), %rax
        addq    $3, %rax
        imulq   $56, %rax, %rax
        addq    S_Q(%rbp), %rax
        movq    %rax, %r12               /* &q[C][0] */

        /* ---- flattening ---- */
        vmovsd  56+32(%r12), %xmm0
        vsubsd  -56+32(%r12), %xmm0, %xmm0
        vandpd  .LCabs(%rip), %xmm0, %xmm0  /* dp */
        vmovsd  112+32(%r12), %xmm1
        vsubsd  -112+32(%r12), %xmm1, %xmm1
        vandpd  .LCabs(%rip), %xmm1, %xmm1
        vmaxsd  .LCeta(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2      /* b */

        vmovsd  40(%r12), %xmm3
        vmulsd  32(%r12), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm3      /* Z */

        vmovsd  .LC085(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vmulsd  .LCinv010(%rip), %xmm4, %xmm4
        vminsd  .LC1(%rip), %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4      /* a */

        vmovsd  56+8(%r12), %xmm6        /* u_{C+1} */
        vmovsd  8(%r12), %xmm7           /* u_C */
        vmovsd  .LC1(%rip), %xmm8
        vcomisd %xmm6, %xmm7
        jbe     .Lflat_done
        vmovsd  .LC075(%rip), %xmm9
        vsubsd  %xmm3, %xmm9, %xmm9
        vmulsd  .LCinv050(%rip), %xmm9, %xmm9
        vminsd  .LC1(%rip), %xmm9, %xmm9
        vmaxsd  %xmm4, %xmm9, %xmm8
.Lflat_done:
        vmovsd  %xmm8, S_FC(%rbp)

        /* ---- per-variable WENO ---- */
        xorl    %ebx, %ebx
.Lvar_loop:
        leaq    (%r12,%rbx,8), %rsi
        vmovsd  -112(%rsi), %xmm10       /* q_{-2} */
        vmovsd  -56(%rsi),  %xmm11       /* q_{-1} */
        vmovsd  (%rsi),     %xmm12       /* q_{0}  */
        vmovsd  56(%rsi),   %xmm13       /* q_{+1} */
        vmovsd  112(%rsi),  %xmm14       /* q_{+2} */

        /* beta1 */
        vaddsd  %xmm11, %xmm11, %xmm0    /* 2 qm1 */
        vsubsd  %xmm0,  %xmm10, %xmm1
        vaddsd  %xmm12, %xmm1, %xmm1     /* d1 */
        vaddsd  %xmm0,  %xmm0, %xmm2     /* 4 qm1 */
        vsubsd  %xmm2,  %xmm10, %xmm3
        vaddsd  %xmm12, %xmm12, %xmm4
        vaddsd  %xmm12, %xmm4, %xmm4     /* 3 q0 */
        vaddsd  %xmm4,  %xmm3, %xmm3     /* e1 */
        vmulsd  %xmm1, %xmm1, %xmm1
        vmulsd  .LC1312(%rip), %xmm1, %xmm1
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  .LC14(%rip), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, S_TMP0(%rbp)

        /* beta2 */
        vaddsd  %xmm12, %xmm12, %xmm0    /* 2 q0 */
        vsubsd  %xmm0,  %xmm11, %xmm2
        vaddsd  %xmm13, %xmm2, %xmm2     /* d2 */
        vsubsd  %xmm13, %xmm11, %xmm3    /* e2 */
        vmulsd  %xmm2, %xmm2, %xmm2
        vmulsd  .LC1312(%rip), %xmm2, %xmm2
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  .LC14(%rip), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, S_TMP1(%rbp)

        /* beta3 */
        vaddsd  %xmm13, %xmm13, %xmm0    /* 2 qp1 */
        vsubsd  %xmm0,  %xmm12, %xmm3
        vaddsd  %xmm14, %xmm3, %xmm3     /* d3 */
        vaddsd  %xmm0,  %xmm0, %xmm4     /* 4 qp1 */
        vaddsd  %xmm12, %xmm12, %xmm5
        vaddsd  %xmm12, %xmm5, %xmm5     /* 3 q0 */
        vsubsd  %xmm4,  %xmm5, %xmm5
        vaddsd  %xmm14, %xmm5, %xmm5     /* e3 */
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  .LC1312(%rip), %xmm3, %xmm3
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC14(%rip), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3      /* beta3 */

        vmovsd  S_TMP0(%rbp), %xmm1      /* beta1 */
        vmovsd  S_TMP1(%rbp), %xmm2      /* beta2 */

        /* tau5 */
        vsubsd  %xmm3, %xmm1, %xmm4
        vandpd  .LCabs(%rip), %xmm4, %xmm4

        /* r_k */
        vmovsd  .LCeps36(%rip), %xmm5
        vaddsd  %xmm5, %xmm1, %xmm6
        vdivsd  %xmm6, %xmm4, %xmm6
        vaddsd  .LC1(%rip), %xmm6, %xmm6     /* r1 */
        vaddsd  %xmm5, %xmm2, %xmm7
        vdivsd  %xmm7, %xmm4, %xmm7
        vaddsd  .LC1(%rip), %xmm7, %xmm7     /* r2 */
        vaddsd  %xmm5, %xmm3, %xmm8
        vdivsd  %xmm8, %xmm4, %xmm8
        vaddsd  .LC1(%rip), %xmm8, %xmm8     /* r3 */

        /* ---------- plus side ---------- */
        vmovsd  .LC01(%rip), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0          /* a1 */
        vmovsd  .LC06(%rip), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1          /* a2 */
        vmovsd  .LC03(%rip), %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2          /* a3 */
        vaddsd  %xmm1, %xmm0, %xmm9
        vaddsd  %xmm2, %xmm9, %xmm9          /* sum */

        /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
        vmovsd  .LC1_3(%rip), %xmm15
        vmulsd  %xmm10, %xmm15, %xmm15
        vmovsd  .LC7_6(%rip), %xmm3
        vmulsd  %xmm11, %xmm3, %xmm3
        vsubsd  %xmm3, %xmm15, %xmm15
        vmovsd  .LC11_6(%rip), %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm15, %xmm15
        vmulsd  %xmm0, %xmm15, %xmm15        /* a1*P1 */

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

        vdivsd  %xmm9, %xmm15, %xmm15
        vmovsd  S_FC(%rbp), %xmm3
        vsubsd  %xmm12, %xmm15, %xmm15
        vmulsd  %xmm3, %xmm15, %xmm15
        vaddsd  %xmm12, %xmm15, %xmm15       /* q+ */
        vmovsd  %xmm15, S_TMP0(%rbp)

        /* ---------- minus side ---------- */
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
        vmulsd  %xmm0, %xmm4, %xmm5          /* acc */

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
        vmovsd  S_FC(%rbp), %xmm3
        vsubsd  %xmm12, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm12, %xmm5, %xmm5         /* q- */

        /* monotonicity check */
        vmovsd  S_TMP0(%rbp), %xmm15
        vsubsd  %xmm12, %xmm15, %xmm0        /* q+ - q0 */
        vsubsd  %xmm5,  %xmm12, %xmm1        /* q0 - q- */
        vmulsd  %xmm1, %xmm0, %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm0
        ja      .Lmono_ok
        vmovapd %xmm12, %xmm15
        vmovapd %xmm12, %xmm5
.Lmono_ok:
        vmovsd  %xmm15, (%r15,%rbx,8)
        testl   %r14d, %r14d
        jz      .Lno_minus
        vmovsd  %xmm5, (%r13,%rbx,8)
.Lno_minus:
        incl    %ebx
        cmpl    $7, %ebx
        jl      .Lvar_loop

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

/* ===========================================================================
   .Lriemann : uses S_VL, S_VR, S_HFLAG; writes flux[5*f .. 5*f+4]
   =========================================================================== */
.Lriemann:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    S_FACE(%rbp), %rax
        imulq   $40, %rax, %rax
        addq    S_FLUX(%rbp), %rax
        movq    %rax, %r13               /* &flux[5f] */

        /* zero-flux test */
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

        cmpq    $0, S_ZERO(%rbp)
        je      .Lrie_go
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r13)
        vmovsd  %xmm0, 8(%r13)
        vmovsd  %xmm0, 16(%r13)
        vmovsd  %xmm0, 24(%r13)
        vmovsd  %xmm0, 32(%r13)
        jmp     .Lrie_ret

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

        /* S_L, S_R */
        vmovsd  S_VL+8(%rbp), %xmm2      /* uL */
        vmovsd  S_VR+8(%rbp), %xmm3      /* uR */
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

        /* ---- HLL ---- */
        vxorpd  %xmm6, %xmm6, %xmm6
        vmovsd  S_SL(%rbp), %xmm0
        vcomisd %xmm6, %xmm0
        ja      .Lhll_left               /* S_L > 0 */
        vmovsd  S_SR(%rbp), %xmm1
        vcomisd %xmm6, %xmm1
        jae     .Lhll_mid                /* S_R >= 0 */
        leaq    S_FRF(%rbp), %rsi
        movq    %r13, %rdi
        call    .Lcopy5
        jmp     .Lrie_ret
.Lhll_left:
        leaq    S_FLF(%rbp), %rsi
        movq    %r13, %rdi
        call    .Lcopy5
        jmp     .Lrie_ret
.Lhll_mid:
        vmovsd  S_SL(%rbp), %xmm8
        vmovsd  S_SR(%rbp), %xmm9
        vsubsd  %xmm8, %xmm9, %xmm10     /* SR-SL */
        vmulsd  %xmm8, %xmm9, %xmm11     /* SR*SL */
        xorl    %ebx, %ebx
.Lhll_lp:
        vmovsd  S_FLF(%rbp,%rbx,8), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  S_FRF(%rbp,%rbx,8), %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  S_UR(%rbp,%rbx,8), %xmm2
        vsubsd  S_UL(%rbp,%rbx,8), %xmm2, %xmm2
        vmulsd  %xmm11, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm10, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rbx,8)
        incl    %ebx
        cmpl    $5, %ebx
        jl      .Lhll_lp
        jmp     .Lrie_ret

/* ---- HLLC ---- */
.Lhllc:
        vxorpd  %xmm6, %xmm6, %xmm6
        vmovsd  S_SL(%rbp), %xmm0
        vcomisd %xmm6, %xmm0
        jb      .Lhllc_cont
        leaq    S_FLF(%rbp), %rsi
        movq    %r13, %rdi
        call    .Lcopy5
        jmp     .Lrie_ret

.Lhllc_cont:
        vmovsd  S_SL(%rbp), %xmm0
        vsubsd  S_VL+8(%rbp), %xmm0, %xmm0   /* NL */
        vmovsd  S_SR(%rbp), %xmm1
        vsubsd  S_VR+8(%rbp), %xmm1, %xmm1   /* NR */

        vmovsd  S_VR+0(%rbp), %xmm2           /* rhoR */
        vmovsd  S_VL+0(%rbp), %xmm3           /* rhoL */
        vmulsd  %xmm1, %xmm2, %xmm4           /* rhoR NR */
        vmulsd  %xmm0, %xmm3, %xmm5           /* rhoL NL */
        vmovapd %xmm4, %xmm8
        vmulsd  S_VR+8(%rbp), %xmm8, %xmm8    /* rhoR uR NR */
        vmovapd %xmm5, %xmm9
        vmulsd  S_VL+8(%rbp), %xmm9, %xmm9    /* rhoL uL NL */
        vsubsd  %xmm9, %xmm8, %xmm8
        vaddsd  S_VL+32(%rbp), %xmm8, %xmm8
        vsubsd  S_VR+32(%rbp), %xmm8, %xmm8
        vsubsd  %xmm5, %xmm4, %xmm10
        vdivsd  %xmm10, %xmm8, %xmm8          /* q* */
        vmovsd  %xmm8, S_QSTAR(%rbp)

        /* p* = rhoL NL (q* - uL) + pL */
        vmovapd %xmm8, %xmm11
        vsubsd  S_VL+8(%rbp), %xmm11, %xmm11
        vmulsd  %xmm5, %xmm11, %xmm11
        vaddsd  S_VL+32(%rbp), %xmm11, %xmm11
        vmovsd  %xmm11, S_PSTAR(%rbp)

        vxorpd  %xmm6, %xmm6, %xmm6
        vcomisd %xmm6, %xmm8
        jb      .Lhllc_right
        /* q* >= 0 */
        leaq    S_VL(%rbp), %rsi
        leaq    S_USL(%rbp), %rdi
        vmovsd  S_EL(%rbp), %xmm0
        vmovsd  S_SL(%rbp), %xmm1
        call    .Lustar
        vmovsd  S_SL(%rbp), %xmm8
        xorl    %ebx, %ebx
.Lhllc_l_lp:
        vmovsd  S_USL(%rbp,%rbx,8), %xmm0
        vsubsd  S_UL(%rbp,%rbx,8), %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  S_FLF(%rbp,%rbx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rbx,8)
        incl    %ebx
        cmpl    $5, %ebx
        jl      .Lhllc_l_lp
        jmp     .Lrie_ret

.Lhllc_right:
        vxorpd  %xmm6, %xmm6, %xmm6
        vmovsd  S_SR(%rbp), %xmm0
        vcomisd %xmm6, %xmm0
        jae     .Lhllc_rstar
        leaq    S_FRF(%rbp), %rsi
        movq    %r13, %rdi
        call    .Lcopy5
        jmp     .Lrie_ret
.Lhllc_rstar:
        leaq    S_VR(%rbp), %rsi
        leaq    S_USR(%rbp), %rdi
        vmovsd  S_ER(%rbp), %xmm0
        vmovsd  S_SR(%rbp), %xmm1
        call    .Lustar
        vmovsd  S_SR(%rbp), %xmm8
        xorl    %ebx, %ebx
.Lhllc_r_lp:
        vmovsd  S_USR(%rbp,%rbx,8), %xmm0
        vsubsd  S_UR(%rbp,%rbx,8), %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  S_FRF(%rbp,%rbx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rbx,8)
        incl    %ebx
        cmpl    $5, %ebx
        jl      .Lhllc_r_lp

.Lrie_ret:
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

/* .Lchk_tiny : if 0 < xmm0 < xmm7 set S_ZERO = 1 ; xmm6 = 0 */
.Lchk_tiny:
        vcomisd %xmm6, %xmm0
        jbe     .Lchk_done
        vcomisd %xmm7, %xmm0
        jae     .Lchk_done
        movq    $1, S_ZERO(%rbp)
.Lchk_done:
        ret

/* .Lenergy : rsi = state -> xmm0 = 0.5 rho |u|^2 + eps */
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
        vmovsd  (%rsi), %xmm1            /* rho */
        vmovsd  8(%rsi), %xmm2           /* u */
        vmulsd  %xmm2, %xmm1, %xmm3      /* rho u */
        vmovsd  %xmm3, 0(%rdi)
        vmulsd  %xmm2, %xmm3, %xmm4      /* rho u u */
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
        vmovsd  S_QSTAR(%rbp), %xmm2     /* q* */
        vmovapd %xmm1, %xmm3
        vsubsd  8(%rsi), %xmm3, %xmm3    /* N */
        vsubsd  %xmm2, %xmm1, %xmm4      /* D */
        vmovsd  (%rsi), %xmm5            /* rho */
        vmulsd  %xmm3, %xmm5, %xmm6      /* rho N */
        vdivsd  %xmm4, %xmm6, %xmm6      /* k */
        vmovsd  %xmm6, 0(%rdi)
        vmulsd  %xmm2, %xmm6, %xmm7
        vmovsd  %xmm7, 8(%rdi)
        vmovapd %xmm6, %xmm7
        vmulsd  16(%rsi), %xmm7, %xmm7
        vmovsd  %xmm7, 16(%rdi)
        vmovapd %xmm6, %xmm7
        vmulsd  24(%rsi), %xmm7, %xmm7
        vmovsd  %xmm7, 24(%rdi)
        vmulsd  %xmm3, %xmm0, %xmm7      /* E N */
        vmovsd  S_PSTAR(%rbp), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8      /* p* q* */
        vaddsd  %xmm8, %xmm7, %xmm7
        vmovsd  32(%rsi), %xmm8
        vmulsd  8(%rsi), %xmm8, %xmm8    /* p u */
        vsubsd  %xmm8, %xmm7, %xmm7
        vdivsd  %xmm4, %xmm7, %xmm7
        vmovsd  %xmm7, 32(%rdi)
        ret

/* .Lcopy5 : copy 5 doubles rsi -> rdi */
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
   .Lviscosity : add nu*(W_A - W_B) to flux[5f], A = cell f-1, B = cell f
   =========================================================================== */
.Lviscosity:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    S_FACE(%rbp), %rbx
        movq    S_FLUX(%rbp), %rax
        movq    %rbx, %rcx
        imulq   $40, %rcx, %rcx
        addq    %rcx, %rax
        movq    %rax, %r13                /* &flux[5f] */

        /* cell A = f-1 -> q index (f+2) */
        movq    S_Q(%rbp), %rax
        movq    %rbx, %rcx
        addq    $2, %rcx
        imulq   $56, %rcx, %rcx
        leaq    (%rax,%rcx), %r12         /* &q[A] */
        leaq    56(%r12), %rcx            /* &q[B] */
        movq    %rcx, S_TMP1(%rbp)

        /* nu = cvisc * max(u_A - u_B, 0) */
        vmovsd  8(%r12), %xmm0
        vsubsd  8(%rcx), %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  S_CVISC(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, S_TMP0(%rbp)

        movq    %r12, %rsi
        call    .Lenergy
        vmovapd %xmm0, %xmm10             /* E_A */
        movq    S_TMP1(%rbp), %rsi
        call    .Lenergy
        vmovapd %xmm0, %xmm11             /* E_B */

        vmovsd  S_TMP0(%rbp), %xmm12      /* nu */
        movq    S_TMP1(%rbp), %rcx

        /* mass */
        vmovsd  (%r12), %xmm0
        vsubsd  (%rcx), %xmm0, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vaddsd  0(%r13), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r13)

        /* x-momentum */
        vmovsd  (%r12), %xmm0
        vmulsd  8(%r12), %xmm0, %xmm0
        vmovsd  (%rcx), %xmm1
        vmulsd  8(%rcx), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vaddsd  8(%r13), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r13)

        /* energy */
        vsubsd  %xmm11, %xmm10, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vaddsd  32(%r13), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r13)

        popq    %r13
        popq    %r12
        popq    %rbx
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
.LCinv010:
        .double 10.0
.LCinv050:
        .double 2.0
.LC1312:
        .double 1.0833333333333333333333333333333333
.LC14:
        .double 0.25
.LC01:
        .double 0.1
.LC03:
        .double 0.3
.LC06:
        .double 0.6
.LC1_3:
        .double 0.33333333333333333333333333333333333
.LC1_6:
        .double 0.16666666666666666666666666666666667
.LC5_6:
        .double 0.83333333333333333333333333333333333
.LC7_6:
        .double 1.1666666666666666666666666666666667
.LC11_6:
        .double 1.8333333333333333333333333333333333

        .section .note.GNU-stack,"",@progbits
