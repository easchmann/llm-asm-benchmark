/* ni_faceflux: face fluxes for a compressible flow solver (WENO5 + HLLC/HLL) */

        .text

/* ---------------------------------------------------------------------------
   Stack frame layout (relative to %rbp)

   Arguments saved:
     -8   : n
     -16  : q
     -24  : shock
     -32  : hybrid
     -40  : flux
     -48  : tiny
     -56  : smalldens
     -64  : smallpres
     -72  : cvisc

   Per-cell reconstruction buffers (7 doubles each):
     -136 : qplus_A   (Q+ of cell A = f-1)   [-136 .. -81]
     -192 : qminus_B  (Q- of cell B = f)     [-192 .. -137]
     -248 : qplus_cur (Q+ of current cell C) [-248 .. -193]

   Riemann scratch:
     -256 : rhoL      -264 : uL      -272 : vL     -280 : wL
     -288 : pL        -296 : gL      -304 : epsL
     -312 : rhoR      -320 : uR      -328 : vR     -336 : wR
     -344 : pR        -352 : gR      -360 : epsR
     -368 : cL        -376 : cR
     -384 : SL        -392 : SR
     -400 : qstar     -408 : pstar
     -416 : EL        -424 : ER
     -480 : FL[5]     ( -480 .. -441 )
     -528 : FR[5]     ( -528 .. -489 )  (reuse: see offsets below)

   We lay out explicitly with symbolic offsets below.
   --------------------------------------------------------------------------- */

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
        .set    S_EL,        -672
        .set    S_ER,        -680
        .set    S_CL,        -688
        .set    S_CR,        -696
        .set    S_FACE,     -704      /* current face index f */
        .set    S_HFLAG,    -712      /* H flag */
        .set    S_ZERO,     -720      /* zero-riemann flag */
        .set    S_FC,       -728      /* flattening coefficient f_C */
        .set    S_CELL,     -736      /* current cell index for recon */
        .set    S_TMP0,     -744
        .set    S_TMP1,     -752
        .set    S_FRAME,     768

/* ===========================================================================
   Helper macro-free subroutines are implemented as local labels reached
   via `call` with a plain register return (we only use local calls, which
   is allowed since they are inside this function's own code).
   To strictly respect "do not call any other function" we only call labels
   defined in this file and belonging to ni_faceflux.
   =========================================================================== */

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
        movq    %rdi, S_N(%rbp)          /* n */
        movq    %rsi, S_Q(%rbp)          /* q */
        movq    %rdx, S_SHOCK(%rbp)      /* shock */
        movq    %rcx, S_HYBRID(%rbp)     /* hybrid */
        movq    %r9,  S_FLUX(%rbp)       /* flux */
        vmovsd  %xmm0, S_TINY(%rbp)
        vmovsd  %xmm1, S_SDENS(%rbp)
        vmovsd  %xmm2, S_SPRES(%rbp)
        vmovsd  %xmm3, S_CVISC(%rbp)

        /* ------------------------------------------------------------------
           Prime the pipeline: compute Q+ for cell -1 into S_QPA.
           Then loop f = 0..n:
              - compute Q-(cell f) and Q+(cell f)  [cell f in range -1..n]
              - V_L = S_QPA (Q+ of cell f-1), V_R = Q-(cell f)
              - solve, store flux[f]
              - S_QPA <- Q+(cell f)
           ------------------------------------------------------------------ */

        movq    $-1, S_CELL(%rbp)
        leaq    S_QPC(%rbp), %r15        /* dest for Q+ */
        xorl    %r14d, %r14d             /* want_minus = 0 */
        call    .Lrecon_cell
        /* copy S_QPC -> S_QPA */
        leaq    S_QPC(%rbp), %rsi
        leaq    S_QPA(%rbp), %rdi
        movl    $7, %ecx
.Lcp0:
        vmovsd  (%rsi), %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jnz     .Lcp0

        xorq    %rbx, %rbx               /* f = 0 */

.Lface_loop:
        movq    %rbx, S_FACE(%rbp)

        /* --- reconstruct cell f : both Q- and Q+ --- */
        movq    %rbx, S_CELL(%rbp)
        leaq    S_QMB(%rbp), %r13        /* dest for Q- */
        leaq    S_QPC(%rbp), %r15        /* dest for Q+ */
        movl    $1, %r14d                /* want_minus = 1 */
        call    .Lrecon_cell

        /* --- build V_L / V_R with floors --- */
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

        /* --- H flag: shock[f-1+1] | shock[f+1]  = shock[f] | shock[f+1] --- */
        movq    S_SHOCK(%rbp), %rax
        movq    (%rax,%rbx,8), %rcx      /* shock[f]   -> cell f-1 */
        movq    8(%rax,%rbx,8), %rdx     /* shock[f+1] -> cell f   */
        xorl    %r8d, %r8d
        testq   %rcx, %rcx
        jnz     .Lhset
        testq   %rdx, %rdx
        jz      .Lhdone
.Lhset:
        movl    $1, %r8d
.Lhdone:
        movq    %r8, S_HFLAG(%rbp)

        /* --- Riemann solve --> flux[5f..] --- */
        call    .Lriemann

        /* --- artificial viscosity from unreconstructed cells A=f-1,B=f --- */
        call    .Lviscosity

        /* --- shift Q+ --- */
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

/* ===========================================================================
   .Lcopy7 : copy 7 doubles from %rsi to %rdi (clobbers rsi,rdi,rcx,xmm0)
   =========================================================================== */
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
     input: S_CELL(%rbp) = C (cell index, -1 <= C <= n)
            %r15 = destination for Q+ (7 doubles)
            %r14 = 1 if Q- also wanted, then %r13 = destination for Q-
     Computes flattening f_C, then WENO reconstruction of all 7 variables.
     Clobbers: rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11,r12, xmm0-15
   =========================================================================== */
.Lrecon_cell:
        push    %rbx
        push    %r13
        push    %r14
        push    %r15

        /* base pointer of cell C: q + 7*(C+3)*8 */
        movq    S_CELL(%rbp), %rax
        addq    $3, %rax
        imulq   $56, %rax, %rax
        addq    S_Q(%rbp), %rax
        movq    %rax, %r12               /* r12 = &q[cell C][0] */

        /* ---- flattening ----
           dp   = |p_{C+1} - p_{C-1}|
           dp2  = |p_{C+2} - p_{C-2}|
           b    = dp / max(eta, dp2)
           Z    = dp / (gamma_C * p_C)
           a    = max(0, min(1,(0.85-b)/0.10))
           if u_{C+1} < u_C: f = max(a, min(1,(0.75-Z)/0.50))
           else            : f = 1
        */
        vmovsd  56+32(%r12), %xmm0       /* p_{C+1} */
        vsubsd  -56+32(%r12), %xmm0, %xmm0 /* - p_{C-1} */
        vandpd  .LCabs(%rip), %xmm0, %xmm0  /* dp */
        vmovsd  112+32(%r12), %xmm1      /* p_{C+2} */
        vsubsd  -112+32(%r12), %xmm1, %xmm1
        vandpd  .LCabs(%rip), %xmm1, %xmm1 /* dp2 */
        vmaxsd  .LCeta(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2      /* b */

        vmovsd  40(%r12), %xmm3          /* gamma_C */
        vmulsd  32(%r12), %xmm3, %xmm3   /* gamma*p */
        vdivsd  %xmm3, %xmm0, %xmm3      /* Z */

        /* a = clamp((0.85-b)/0.10, 0, 1) */
        vmovsd  .LC085(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vmulsd  .LCinv010(%rip), %xmm4, %xmm4
        vminsd  .LC1(%rip), %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4      /* a */

        /* u_{C+1} < u_C ? */
        vmovsd  56+8(%r12), %xmm6        /* u_{C+1} */
        vmovsd  8(%r12), %xmm7           /* u_C     */
        vmovsd  .LC1(%rip), %xmm8        /* default f = 1 */
        vcomisd %xmm6, %xmm7             /* compare u_C vs u_{C+1} */
        jbe     .Lflat_done              /* if !(u_C > u_{C+1}) -> f = 1 */
        /* also handle NaN safely: jbe covers unordered -> f=1 */
        vmovsd  .LC075(%rip), %xmm9
        vsubsd  %xmm3, %xmm9, %xmm9
        vmulsd  .LCinv050(%rip), %xmm9, %xmm9
        vminsd  .LC1(%rip), %xmm9, %xmm9
        vmaxsd  %xmm4, %xmm9, %xmm8      /* f = max(a, ...) */
.Lflat_done:
        vmovsd  %xmm8, S_FC(%rbp)

        /* ---- per-variable WENO ---- */
        xorl    %ebx, %ebx               /* v = 0..6 */
.Lvar_loop:
        /* load stencil: qm2,qm1,q0,qp1,qp2 */
        leaq    (%r12,%rbx,8), %rsi      /* &q[C][v] */
        vmovsd  -112(%rsi), %xmm10       /* q_{-2} */
        vmovsd  -56(%rsi),  %xmm11       /* q_{-1} */
        vmovsd  (%rsi),     %xmm12       /* q_{0}  */
        vmovsd  56(%rsi),   %xmm13       /* q_{+1} */
        vmovsd  112(%rsi),  %xmm14       /* q_{+2} */

        /* --- smoothness indicators --- */
        /* d1 = qm2 - 2 qm1 + q0 */
        vmovsd  %xmm11, %xmm0
        vaddsd  %xmm11, %xmm0, %xmm0     /* 2 qm1 */
        vmovsd  %xmm10, %xmm1
        vsubsd  %xmm0,  %xmm1, %xmm1
        vaddsd  %xmm12, %xmm1, %xmm1     /* d1 */
        /* e1 = qm2 - 4 qm1 + 3 q0 */
        vmovsd  %xmm0, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2      /* 4 qm1 */
        vmovsd  %xmm10, %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm12, %xmm4
        vaddsd  %xmm12, %xmm4, %xmm4
        vaddsd  %xmm12, %xmm4, %xmm4     /* 3 q0 */
        vaddsd  %xmm4,  %xmm3, %xmm3     /* e1 */
        vmulsd  %xmm1, %xmm1, %xmm1
        vmulsd  .LC1312(%rip), %xmm1, %xmm1
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  .LC14(%rip), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1      /* beta1 -> xmm1 */
        vmovsd  %xmm1, S_TMP0(%rbp)

        /* d2 = qm1 - 2 q0 + qp1 ; e2 = qm1 - qp1 */
        vmovsd  %xmm12, %xmm0
        vaddsd  %xmm12, %xmm0, %xmm0     /* 2 q0 */
        vmovsd  %xmm11, %xmm2
        vsubsd  %xmm0,  %xmm2, %xmm2
        vaddsd  %xmm13, %xmm2, %xmm2     /* d2 */
        vmovsd  %xmm11, %xmm3
        vsubsd  %xmm13, %xmm3, %xmm3     /* e2 */
        vmulsd  %xmm2, %xmm2, %xmm2
        vmulsd  .LC1312(%rip), %xmm2, %xmm2
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  .LC14(%rip), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2      /* beta2 -> xmm2 */
        vmovsd  %xmm2, S_TMP1(%rbp)

        /* d3 = q0 - 2 qp1 + qp2 ; e3 = 3 q0 - 4 qp1 + qp2 */
        vmovsd  %xmm13, %xmm0
        vaddsd  %xmm13, %xmm0, %xmm0     /* 2 qp1 */
        vmovsd  %xmm12, %xmm3
        vsubsd  %xmm0,  %xmm3, %xmm3
        vaddsd  %xmm14, %xmm3, %xmm3     /* d3 */
        vmovsd  %xmm0,  %xmm4
        vaddsd  %xmm0,  %xmm4, %xmm4     /* 4 qp1 */
        vmovsd  %xmm12, %xmm5
        vaddsd  %xmm12, %xmm5, %xmm5
        vaddsd  %xmm12, %xmm5, %xmm5     /* 3 q0 */
        vsubsd  %xmm4,  %xmm5, %xmm5
        vaddsd  %xmm14, %xmm5, %xmm5     /* e3 */
        vmulsd  %xmm3, %xmm3, %xmm3
        vmulsd  .LC1312(%rip), %xmm3, %xmm3
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC14(%rip), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3      /* beta3 -> xmm3 */

        vmovsd  S_TMP0(%rbp), %xmm1      /* beta1 */
        vmovsd  S_TMP1(%rbp), %xmm2      /* beta2 */

        /* tau5 = |beta1 - beta3| */
        vmovsd  %xmm1, %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vandpd  .LCabs(%rip), %xmm4, %xmm4   /* tau5 -> xmm4 */

        /* r_k = 1 + tau5/(beta_k + 1e-36) */
        vmovsd  .LCeps36(%rip), %xmm5
        vmovsd  %xmm1, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vdivsd  %xmm6, %xmm4, %xmm6
        vaddsd  .LC1(%rip), %xmm6, %xmm6     /* r1 */
        vmovsd  %xmm2, %xmm7
        vaddsd  %xmm5, %xmm7, %xmm7
        vdivsd  %xmm7, %xmm4, %xmm7
        vaddsd  .LC1(%rip), %xmm7, %xmm7     /* r2 */
        vmovsd  %xmm3, %xmm8
        vaddsd  %xmm5, %xmm8, %xmm8
        vdivsd  %xmm8, %xmm4, %xmm8
        vaddsd  .LC1(%rip), %xmm8, %xmm8     /* r3 */

        /* ---------- plus side ---------- */
        /* alpha = (0.1, 0.6, 0.3) * r */
        vmovsd  .LC01(%rip), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0          /* a1 */
        vmovsd  .LC06(%rip), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1          /* a2 */
        vmovsd  .LC03(%rip), %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2          /* a3 */
        vmovsd  %xmm0, %xmm9
        vaddsd  %xmm1, %xmm9, %xmm9
        vaddsd  %xmm2, %xmm9, %xmm9          /* sum */

        /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
        vmovsd  .LC1_3(%rip), %xmm15
        vmulsd  %xmm10, %xmm15, %xmm15
        vmovsd  .LC7_6(%rip), %xmm3
        vmulsd  %xmm11, %xmm3, %xmm3
        vsubsd  %xmm3, %xmm15, %xmm15
        vmovsd  .LC11_6(%rip), %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm15, %xmm15        /* P1 */
        vmulsd  %xmm0, %xmm15, %xmm15        /* a1*P1 */

        /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1 */
        vmovsd  .LC1_6(%rip), %xmm3
        vmulsd  %xmm11, %xmm3, %xmm3
        vmovsd  .LC5_6(%rip), %xmm4
        vmulsd  %xmm12, %xmm4, %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vmovsd  .LC1_3(%rip), %xmm3
        vmulsd  %xmm13, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4          /* P2 */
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
        vsubsd  %xmm4, %xmm3, %xmm3          /* P3 */
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm15, %xmm15

        vdivsd  %xmm9, %xmm15, %xmm15        /* sum omega+ P */
        /* apply flattening: f*W + (1-f)*q0 */
        vmovsd  S_FC(%rbp), %xmm3
        vsubsd  %xmm12, %xmm15, %xmm15       /* W - q0 */
        vmulsd  %xmm3, %xmm15, %xmm15
        vaddsd  %xmm12, %xmm15, %xmm15       /* q+ */
        vmovsd  %xmm15, S_TMP0(%rbp)

        /* ---------- minus side ---------- */
        vmovsd  .LC03(%rip), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0          /* a1 */
        vmovsd  .LC06(%rip), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1          /* a2 */
        vmovsd  .LC01(%rip), %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2          /* a3 */
        vmovsd  %xmm0, %xmm9
        vaddsd  %xmm1, %xmm9, %xmm9
        vaddsd  %xmm2, %xmm9, %xmm9

        /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
        vmovsd  .LC1_6(%rip), %xmm3
        vmulsd  %xmm10, %xmm3, %xmm3
        vmovsd  .LC5_6(%rip), %xmm4
        vmulsd  %xmm11, %xmm4, %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vmovsd  .LC1_3(%rip), %xmm3
        vmulsd  %xmm12, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4          /* M1 */
        vmulsd  %xmm0, %xmm4, %xmm5          /* acc */

        /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1 */
        vmovsd  .LC1_3(%rip), %xmm3
        vmulsd  %xmm11, %xmm3, %xmm3
        vmovsd  .LC5_6(%rip), %xmm4
        vmulsd  %xmm12, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  .LC1_6(%rip), %xmm4
        vmulsd  %xmm13, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3          /* M2 */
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
        vaddsd  %xmm4, %xmm3, %xmm3          /* M3 */
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5

        vdivsd  %xmm9, %xmm5, %xmm5
        vmovsd  S_FC(%rbp), %xmm3
        vsubsd  %xmm12, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm12, %xmm5, %xmm5         /* q- */

        /* monotonicity check: (q+ - q0)*(q0 - q-) <= 0 -> both = q0 */
        vmovsd  S_TMP0(%rbp), %xmm15
        vmovsd  %xmm15, %xmm0
        vsubsd  %xmm12, %xmm0, %xmm0         /* q+ - q0 */
        vmovsd  %xmm12, %xmm1
        vsubsd  %xmm5,  %xmm1, %xmm1         /* q0 - q- */
        vmulsd  %xmm1, %xmm0, %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm0
        ja      .Lmono_ok
        /* <= 0, or unordered -> clamp */
        vmovsd  %xmm12, %xmm15
        vmovsd  %xmm12, %xmm5
.Lmono_ok:
        /* store */
        movq    S_FRAME+32(%rsp), %rax      /* placeholder, not used */
        vmovsd  %xmm15, (%r15,%rbx,8)
        testl   %r14d, %r14d
        jz      .Lno_minus
        vmovsd  %xmm5, (%r13,%rbx,8)
.Lno_minus:
        incl    %ebx
        cmpl    $7, %ebx
        jl      .Lvar_loop

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %rbx
        ret

/* ===========================================================================
   .Lriemann : uses S_VL, S_VR, S_HFLAG; writes flux[5*f .. 5*f+4]
   =========================================================================== */
.Lriemann:
        push    %rbx
        push    %r12
        push    %r13

        /* destination pointer */
        movq    S_FACE(%rbp), %rax
        imulq   $40, %rax, %rax
        addq    S_FLUX(%rbp), %rax
        movq    %rax, %r13               /* r13 = &flux[5f] */

        /* zero-flux test:
           (0 < rho < tau) or (0 < p < tau) on either side */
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
        /* zero Riemann flux */
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r13)
        vmovsd  %xmm0, 8(%r13)
        vmovsd  %xmm0, 16(%r13)
        vmovsd  %xmm0, 24(%r13)
        vmovsd  %xmm0, 32(%r13)
        jmp     .Lrie_ret

.Lrie_go:
        /* c_L, c_R */
        vmovsd  S_VL+40(%rbp), %xmm0     /* gamma_L */
        vmulsd  S_VL+32(%rbp), %xmm0, %xmm0
        vdivsd  S_VL+0(%rbp),  %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, S_CL(%rbp)
        vmovsd  S_VR+40(%rbp), %xmm1
        vmulsd  S_VR+32(%rbp), %xmm1, %xmm1
        vdivsd  S_VR+0(%rbp),  %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, S_CR(%rbp)

        /* S_L = min(uL-cL, uR-cR), S_R = max(uL+cL, uR+cR) */
        vmovsd  S_VL+8(%rbp), %xmm2      /* uL */
        vmovsd  S_VR+8(%rbp), %xmm3      /* uR */
        vmovsd  %xmm2, %xmm4
        vsubsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm3, %xmm5
        vsubsd  %xmm1, %xmm5, %xmm5
        vminsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, S_SL(%rbp)
        vmovsd  %xmm2, %xmm4
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm3, %xmm5
        vaddsd  %xmm1, %xmm5, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, S_SR(%rbp)

        /* E_L, E_R */
        leaq    S_VL(%rbp), %rsi
        call    .Lenergy                  /* xmm0 = E */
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

        /* hybrid HLL branch? */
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
        /* S_R < 0 -> F_R */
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
        /* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
        vmovsd  S_SL(%rbp), %xmm8
        vmovsd  S_SR(%rbp), %xmm9
        vmovsd  %xmm9, %xmm10
        vsubsd  %xmm8, %xmm10, %xmm10    /* SR-SL */
        vmovsd  %xmm9, %xmm11
        vmulsd  %xmm8, %xmm11, %xmm11    /* SR*SL */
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
        /* if S_L >= 0 -> F_L */
        vxorpd  %xmm6, %xmm6, %xmm6
        vmovsd  S_SL(%rbp), %xmm0
        vcomisd %xmm6, %xmm0
        jb      .Lhllc_cont
        leaq    S_FLF(%rbp), %rsi
        movq    %r13, %rdi
        call    .Lcopy5
        jmp     .Lrie_ret

.Lhllc_cont:
        /* N_L = S_L - u_L, N_R = S_R - u_R */
        vmovsd  S_SL(%rbp), %xmm0
        vsubsd  S_VL+8(%rbp), %xmm0, %xmm0   /* NL */
        vmovsd  S_SR(%rbp), %xmm1
        vsubsd  S_VR+8(%rbp), %xmm1, %xmm1   /* NR */

        /* q* = (rhoR uR NR - rhoL uL NL + pL - pR)/(rhoR NR - rhoL NL) */
        vmovsd  S_VR+0(%rbp), %xmm2           /* rhoR */
        vmovsd  S_VL+0(%rbp), %xmm3           /* rhoL */
        vmovsd  %xmm2, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4           /* rhoR NR */
        vmovsd  %xmm3, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5           /* rhoL NL */
        vmovsd  %xmm4, %xmm8
        vmulsd  S_VR+8(%rbp), %xmm8, %xmm8    /* rhoR uR NR */
        vmovsd  %xmm5, %xmm9
        vmulsd  S_VL+8(%rbp), %xmm9, %xmm9    /* rhoL uL NL */
        vsubsd  %xmm9, %xmm8, %xmm8
        vaddsd  S_VL+32(%rbp), %xmm8, %xmm8
        vsubsd  S_VR+32(%rbp), %xmm8, %xmm8   /* numerator */
        vmovsd  %xmm4, %xmm10
        vsubsd  %xmm5, %xmm10, %xmm10         /* denominator */
        vdivsd  %xmm10, %xmm8, %xmm8          /* q* */
        vmovsd  %xmm8, S_QSTAR(%rbp)

        /* p* = rhoL NL (q* - uL) + pL */
        vmovsd  %xmm8, %xmm11
        vsubsd  S_VL+8(%rbp), %xmm11, %xmm11
        vmulsd  %xmm5, %xmm11, %xmm11
        vaddsd  S_VL+32(%rbp), %xmm11, %xmm11
        vmovsd  %xmm11, S_PSTAR(%rbp)

        /* decide branch */
        vxorpd  %xmm6, %xmm6, %xmm6
        vcomisd %xmm6, %xmm8
        jb      .Lhllc_right
        /* q* >= 0 : F_L + S_L (U*_L - U_L) */
        leaq    S_VL(%rbp), %rsi
        leaq    S_USL(%rbp), %rdi
        vmovsd  S_EL(%rbp), %xmm0
        vmovsd  S_SL(%rbp), %xmm1
        call    .Lustar
        /* combine */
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
        /* q* < 0 : if S_R >= 0 -> F_R + S_R (U*_R - U_R), else F_R */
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
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

/* ---------------------------------------------------------------------------
   .Lchk_tiny : if 0 < xmm0 < xmm7 (tiny) set S_ZERO = 1
   xmm6 must be zero.  Clobbers flags only.
   --------------------------------------------------------------------------- */
.Lchk_tiny:
        vcomisd %xmm6, %xmm0
        jbe     .Lchk_done               /* not > 0 (or NaN) */
        vcomisd %xmm7, %xmm0
        jae     .Lchk_done               /* not < tiny */
        movq    $1, S_ZERO(%rbp)
.Lchk_done:
        ret

/* ---------------------------------------------------------------------------
   .Lenergy : rsi = state (7 doubles) -> xmm0 = 0.5 rho |u|^2 + eps
   --------------------------------------------------------------------------- */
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

/* ---------------------------------------------------------------------------
   .Lcons : rsi = state, rdi = dest(5), xmm0 = E
            U = (rho, rho u, rho v, rho w, E)
   --------------------------------------------------------------------------- */
.Lcons:
        vmovsd  (%rsi), %xmm1            /* rho */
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

/* ---------------------------------------------------------------------------
   .Lphysflux : rsi = state, rdi = dest(5), xmm0 = E
     F = (rho u, rho u u + p, rho u v, rho u w, (E+p) u)
   --------------------------------------------------------------------------- */
.Lphysflux:
        vmovsd  (%rsi), %xmm1            /* rho */
        vmovsd  8(%rsi), %xmm2           /* u */
        vmovsd  %xmm1, %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3      /* rho u */
        vmovsd  %xmm3, 0(%rdi)
        vmovsd  %xmm3, %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4      /* rho u u */
        vaddsd  32(%rsi), %xmm4, %xmm4
        vmovsd  %xmm4, 8(%rdi)
        vmovsd  %xmm3, %xmm4
        vmulsd  16(%rsi), %xmm4, %xmm4
        vmovsd  %xmm4, 16(%rdi)
        vmovsd  %xmm3, %xmm4
        vmulsd  24(%rsi), %xmm4, %xmm4
        vmovsd  %xmm4, 24(%rdi)
        vmovsd  %xmm0, %xmm4
        vaddsd  32(%rsi), %xmm4, %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, 32(%rdi)
        ret

/* ---------------------------------------------------------------------------
   .Lustar : rsi = state, rdi = dest(5), xmm0 = E_s, xmm1 = S_s
     N = S - u ; D = S - q* ; k = rho N / D
     U* = (k, k q*, rho v N / D, rho w N / D, (E N + p* q* - p u)/D)
   --------------------------------------------------------------------------- */
.Lustar:
        vmovsd  S_QSTAR(%rbp), %xmm2     /* q* */
        vmovsd  %xmm1, %xmm3
        vsubsd  8(%rsi), %xmm3, %xmm3    /* N */
        vmovsd  %xmm1, %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4      /* D */
        vmovsd  (%rsi), %xmm5            /* rho */
        vmovsd  %xmm5, %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6      /* rho N */
        vdivsd  %xmm4, %xmm6, %xmm6      /* k = rho N / D */
        vmovsd  %xmm6, 0(%rdi)
        vmovsd  %xmm6, %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7
        vmovsd  %xmm7, 8(%rdi)
        vmovsd  %xmm6, %xmm7
        vmulsd  16(%rsi), %xmm7, %xmm7   /* k * v = rho v N / D */
        vmovsd  %xmm7, 16(%rdi)
        vmovsd  %xmm6, %xmm7
        vmulsd  24(%rsi), %xmm7, %xmm7
        vmovsd  %xmm7, 24(%rdi)
        /* energy */
        vmovsd  %xmm0, %xmm7
        vmulsd  %xmm3, %xmm7, %xmm7      /* E N */
        vmovsd  S_PSTAR(%rbp), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8      /* p* q* */
        vaddsd  %xmm8, %xmm7, %xmm7
        vmovsd  32(%rsi), %xmm8          /* p */
        vmulsd  8(%rsi), %xmm8, %xmm8    /* p u */
        vsubsd  %xmm8, %xmm7, %xmm7
        vdivsd  %xmm4, %xmm7, %xmm7
        vmovsd  %xmm7, 32(%rdi)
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
   .Lviscosity : add nu*(W_A - W_B) to flux[5f] where A = cell f-1, B = cell f
                 nu = cvisc * max(u_A - u_B, 0)
   =========================================================================== */
.Lviscosity:
        push    %rbx
        push    %r12
        push    %r13

        movq    S_FACE(%rbp), %rbx
        movq    S_FLUX(%rbp), %rax
        movq    %rbx, %rcx
        imulq   $40, %rcx, %rcx
        addq    %rcx, %rax
        movq    %rax, %r13                /* &flux[5f] */

        /* cell A = f-1 : index in q is (f-1+3) = f+2 */
        movq    S_Q(%rbp), %rax
        movq    %rbx, %rcx
        addq    $2, %rcx
        imulq   $56, %rcx, %rcx
        leaq    (%rax,%rcx), %r12         /* &q[A] */
        leaq    56(%r12), %rax
        movq    %rax, %rcx                /* &q[B] */

        /* nu */
        vmovsd  8(%r12), %xmm0            /* u_A */
        vsubsd  8(%rcx), %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  S_CVISC(%rbp), %xmm0, %xmm0  /* nu */

        /* W_A */
        movq    %rcx, S_TMP1(%rbp)
        vmovsd  %xmm0, S_TMP0(%rbp)

        movq    %r12, %rsi
        call    .Lenergy                  /* E^v_A */
        vmovsd  %xmm0, %xmm10             /* E_A */
        movq    S_TMP1(%rbp), %rcx
        movq    %rcx, %rsi
        call    .Lenergy
        vmovsd  %xmm0, %xmm11             /* E_B */

        vmovsd  S_TMP0(%rbp), %xmm12      /* nu */
        movq    S_TMP1(%rbp), %rcx

        /* mass: rho_A - rho_B */
        vmovsd  (%r12), %xmm0
        vsubsd  (%rcx), %xmm0, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vaddsd  0(%r13), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r13)

        /* x-mom: rho_A u_A - rho_B u_B */
        vmovsd  (%r12), %xmm0
        vmulsd  8(%r12), %xmm0, %xmm0
        vmovsd  (%rcx), %xmm1
        vmulsd  8(%rcx), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vaddsd  8(%r13), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r13)

        /* y-mom and z-mom: W has only (rho, rho u, E) -> others unchanged */

        /* energy: E_A - E_B */
        vmovsd  %xmm10, %xmm0
        vsubsd  %xmm11, %xmm0, %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vaddsd  32(%r13), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r13)

        pop     %r13
        pop     %r12
        pop     %rbx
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
        .double 10.0            /* 1/(0.85-0.75) */
.LCinv050:
        .double 2.0             /* 1/(0.75-0.25) */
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
