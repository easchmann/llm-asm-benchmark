    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---------------------------------------------------------------
   void spark_faceflux(long n, const double *q, const long *shock,
                       long hybrid, double tiny, double smalldens,
                       double smallpres, double cvisc, double *flux)

   rdi = n
   rsi = q      (base points at cell -4)
   rdx = shock  (base points at cell -1)
   rcx = hybrid
   xmm0 = tiny
   xmm1 = smalldens
   xmm2 = smallpres
   xmm3 = cvisc
   r8  = flux
   ---------------------------------------------------------------- */

/* Stack frame layout (rbp-relative, negative offsets) */
    .set S_N,        -8      /* n */
    .set S_Q,        -16     /* q base (cell -4) */
    .set S_SHOCK,    -24     /* shock base (cell -1) */
    .set S_HYBRID,   -32
    .set S_FLUX,     -40
    .set S_TINY,     -48
    .set S_SMALLD,   -56
    .set S_SMALLP,   -64
    .set S_CVISC,    -72
    .set S_C,        -80     /* current cell index C */
    .set S_F,        -88     /* current face index */
    .set S_QP,       -152    /* q+ of current cell, 7 doubles (56) */
    .set S_QM,       -216    /* q- of current cell, 7 doubles */
    .set S_VL,       -280    /* left face state, 7 doubles */
    .set S_VR,       -344    /* right face state, 7 doubles */
    .set S_FL,       -400    /* F_L 5 doubles */
    .set S_FR,       -448    /* F_R 5 doubles */
    .set S_UL,       -496    /* U_L 5 doubles */
    .set S_UR,       -544    /* U_R 5 doubles */
    .set S_USL,      -592    /* U*_L */
    .set S_USR,      -640    /* U*_R */
    .set S_FRES,     -688    /* result flux 5 doubles */
    .set S_TMP,      -752    /* scratch 8 doubles */
    .set S_FLAT,     -760    /* flattening f_C */
    .set S_HFLAG,    -768    /* H flag */
    .set S_SL,       -776
    .set S_SR,       -784
    .set S_QSTAR,    -792
    .set S_PSTAR,    -800
    .set S_FRAMESZ,  832

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $S_FRAMESZ, %rsp

    mov     %rdi, S_N(%rbp)
    mov     %rsi, S_Q(%rbp)
    mov     %rdx, S_SHOCK(%rbp)
    mov     %rcx, S_HYBRID(%rbp)
    mov     %r8,  S_FLUX(%rbp)
    vmovsd  %xmm0, S_TINY(%rbp)
    vmovsd  %xmm1, S_SMALLD(%rbp)
    vmovsd  %xmm2, S_SMALLP(%rbp)
    vmovsd  %xmm3, S_CVISC(%rbp)

/* ------------------------------------------------------------------
   Main loop over cells C = -1 .. n.
   For each C compute q+_C and q-_C.  After computing cell C (>=0),
   face C is between cell C-1 (left, uses q+ saved from previous
   iteration) and cell C (right, uses q-_C).
   ------------------------------------------------------------------ */

    movq    $-1, S_C(%rbp)

.Lcellloop:
    mov     S_C(%rbp), %rbx          /* C */

    /* ---- compute flattening f_C ---- */
    call_flat:
    /* inline: f_C = min over j=C-1,C,C+1 of ftilde_j  */
    vmovsd  .LCone(%rip), %xmm15     /* running min = 1.0 */
    vmovsd  %xmm15, S_FLAT(%rbp)

    lea     -1(%rbx), %r12           /* j = C-1 */
    mov     $3, %r13
.Lflatloop:
    /* pointer to cell j : q + 7*(j+4)*8 */
    lea     4(%r12), %rax
    imul    $56, %rax, %rax
    add     S_Q(%rbp), %rax
    mov     %rax, %r14               /* r14 = &q[cell j] */

    /* p_{j+1}, p_{j-1}, p_{j+2}, p_{j-2}, p_j  (offset 4 doubles = 32) */
    vmovsd  32+56(%r14), %xmm0       /* p_{j+1} */
    vmovsd  32-56(%r14), %xmm1       /* p_{j-1} */
    vsubsd  %xmm1, %xmm0, %xmm2
    vandpd  .LCabs(%rip), %xmm2, %xmm2   /* dp = |p_{j+1}-p_{j-1}| */

    vmovsd  32+112(%r14), %xmm3      /* p_{j+2} */
    vmovsd  32-112(%r14), %xmm4      /* p_{j-2} */
    vsubsd  %xmm4, %xmm3, %xmm5
    vandpd  .LCabs(%rip), %xmm5, %xmm5
    vmaxsd  .LCeta(%rip), %xmm5, %xmm5
    vdivsd  %xmm5, %xmm2, %xmm6      /* b_j */

    vmovsd  32(%r14), %xmm7          /* p_j */
    vmulsd  40(%r14), %xmm7, %xmm7   /* gamma_j * p_j */
    vdivsd  %xmm7, %xmm2, %xmm8      /* Z_j */

    /* a_j = max(0, min(1, (0.85-b)/0.10)) */
    vmovsd  .LC085(%rip), %xmm9
    vsubsd  %xmm6, %xmm9, %xmm9
    vdivsd  .LC010(%rip), %xmm9, %xmm9
    vminsd  .LCone(%rip), %xmm9, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vmaxsd  %xmm10, %xmm9, %xmm9     /* a_j */

    /* ftilde = max(a, min(1,(0.75-Z)/0.50))  if u_{j+1} < u_{j-1} else 1 */
    vmovsd  .LC075(%rip), %xmm11
    vsubsd  %xmm8, %xmm11, %xmm11
    vdivsd  .LC050(%rip), %xmm11, %xmm11
    vminsd  .LCone(%rip), %xmm11, %xmm11
    vmaxsd  %xmm9, %xmm11, %xmm11    /* candidate */

    vmovsd  8+56(%r14), %xmm12       /* u_{j+1} */
    vmovsd  8-56(%r14), %xmm13       /* u_{j-1} */
    vcmpltsd %xmm13, %xmm12, %xmm14  /* mask = u_{j+1} < u_{j-1} */
    vmovsd   .LCone(%rip), %xmm0
    vblendvpd %xmm14, %xmm11, %xmm0, %xmm11

    vmovsd  S_FLAT(%rbp), %xmm0
    vminsd  %xmm11, %xmm0, %xmm0
    vmovsd  %xmm0, S_FLAT(%rbp)

    inc     %r12
    dec     %r13
    jnz     .Lflatloop

/* ---- reconstruction of the 7 variables for cell C ---- */
    /* r14 = &q[cell C] */
    lea     4(%rbx), %rax
    imul    $56, %rax, %rax
    add     S_Q(%rbp), %rax
    mov     %rax, %r14

    xor     %r12, %r12               /* variable index v = 0..6 */
.Lvarloop:
    mov     %r12, %rax
    shl     $3, %rax                 /* v*8 */
    lea     (%r14,%rax), %r13        /* &q[cell C][v] */

    vmovsd  -112(%r13), %xmm0        /* qm2 */
    vmovsd  -56(%r13),  %xmm1        /* qm1 */
    vmovsd  (%r13),     %xmm2        /* q0  */
    vmovsd  56(%r13),   %xmm3        /* qp1 */
    vmovsd  112(%r13),  %xmm4        /* qp2 */

    /* ---- beta's ---- */
    /* d1 = qm2 - 2 qm1 + q0 ; e1 = qm2 - 4 qm1 + 3 q0 */
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5      /* d1 */
    vmulsd  %xmm5, %xmm5, %xmm5      /* d1^2 */

    vmovsd  .LC4(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6      /* 4 qm1 */
    vsubsd  %xmm6, %xmm0, %xmm6
    vmovsd  .LC3(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6      /* e1 */
    vmulsd  %xmm6, %xmm6, %xmm6

    vmulsd  .LC13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC1_4(%rip),   %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8      /* beta1 */

    /* d2 = qm1 - 2 q0 + qp1 ; e2 = qm1 - qp1 */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm1, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC1_4(%rip),   %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm9      /* beta2 */

    /* d3 = q0 - 2 qp1 + qp2 ; e3 = 3 q0 - 4 qp1 + qp2 */
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmovsd  .LC3(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  .LC4(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC1_4(%rip),   %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm10     /* beta3 */

    /* tau5 = |beta1 - beta3| */
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  .LCabs(%rip), %xmm11, %xmm11   /* tau5 */

    /* t_k = 1 + tau5/(beta_k + 1e-36) */
    vmovsd  .LCeps36(%rip), %xmm12
    vaddsd  %xmm12, %xmm8, %xmm5
    vdivsd  %xmm5, %xmm11, %xmm5
    vaddsd  .LCone(%rip), %xmm5, %xmm5     /* t1 */
    vaddsd  %xmm12, %xmm9, %xmm6
    vdivsd  %xmm6, %xmm11, %xmm6
    vaddsd  .LCone(%rip), %xmm6, %xmm6     /* t2 */
    vaddsd  %xmm12, %xmm10, %xmm7
    vdivsd  %xmm7, %xmm11, %xmm7
    vaddsd  .LCone(%rip), %xmm7, %xmm7     /* t3 */

    /* ---- plus side: g = (0.1,0.6,0.3) ---- */
    vmulsd  .LC01(%rip), %xmm5, %xmm8      /* a1 */
    vmulsd  .LC06(%rip), %xmm6, %xmm9      /* a2 */
    vmulsd  .LC03(%rip), %xmm7, %xmm10     /* a3 */
    vaddsd  %xmm9, %xmm8, %xmm12
    vaddsd  %xmm10, %xmm12, %xmm12         /* sum */

    /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
    vmovsd  .LC1_3(%rip), %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  .LC7_6(%rip), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13
    vmovsd  .LC11_6(%rip), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13         /* P1 */
    vmulsd  %xmm8, %xmm13, %xmm15          /* a1*P1 */

    /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1 */
    vmovsd  .LC5_6(%rip), %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vmovsd  .LC1_6(%rip), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13
    vmovsd  .LC1_3(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13         /* P2 */
    vmulsd  %xmm9, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15

    /* P3 = 1/3 q0 + 5/6 qp1 - 1/6 qp2 */
    vmovsd  .LC1_3(%rip), %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vmovsd  .LC5_6(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmovsd  .LC1_6(%rip), %xmm14
    vmulsd  %xmm4, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13         /* P3 */
    vmulsd  %xmm10, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15

    vdivsd  %xmm12, %xmm15, %xmm15         /* weighted plus value */
    vmovsd  %xmm15, S_TMP(%rbp)            /* save raw plus */

    /* ---- minus side: g = (0.3,0.6,0.1) ---- */
    vmulsd  .LC03(%rip), %xmm5, %xmm8
    vmulsd  .LC06(%rip), %xmm6, %xmm9
    vmulsd  .LC01(%rip), %xmm7, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm12
    vaddsd  %xmm10, %xmm12, %xmm12

    /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
    vmovsd  .LC5_6(%rip), %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vmovsd  .LC1_6(%rip), %xmm14
    vmulsd  %xmm0, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13
    vmovsd  .LC1_3(%rip), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13         /* M1 */
    vmulsd  %xmm8, %xmm13, %xmm15

    /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1 */
    vmovsd  .LC1_3(%rip), %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vmovsd  .LC5_6(%rip), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmovsd  .LC1_6(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13         /* M2 */
    vmulsd  %xmm9, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15

    /* M3 = 11/6 q0 - 7/6 qp1 + 1/3 qp2 */
    vmovsd  .LC11_6(%rip), %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vmovsd  .LC7_6(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13
    vmovsd  .LC1_3(%rip), %xmm14
    vmulsd  %xmm4, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13         /* M3 */
    vmulsd  %xmm10, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15

    vdivsd  %xmm12, %xmm15, %xmm14         /* weighted minus value */

    /* ---- apply flattening ---- */
    vmovsd  S_FLAT(%rbp), %xmm11
    vmovsd  .LCone(%rip), %xmm10
    vsubsd  %xmm11, %xmm10, %xmm10         /* 1 - f */
    vmulsd  %xmm2, %xmm10, %xmm10          /* (1-f) q0 */

    vmovsd  S_TMP(%rbp), %xmm15
    vmulsd  %xmm11, %xmm15, %xmm15
    vaddsd  %xmm10, %xmm15, %xmm15         /* qplus */

    vmulsd  %xmm11, %xmm14, %xmm14
    vaddsd  %xmm10, %xmm14, %xmm14         /* qminus */

    /* monotonicity: if (qp - q0)*(q0 - qm) <= 0 -> both q0 */
    vsubsd  %xmm2, %xmm15, %xmm5
    vsubsd  %xmm14, %xmm2, %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vxorpd  %xmm7, %xmm7, %xmm7
    vcmpnlesd %xmm7, %xmm5, %xmm5          /* mask: product > 0 -> keep */
    vblendvpd %xmm5, %xmm15, %xmm2, %xmm15
    vblendvpd %xmm5, %xmm14, %xmm2, %xmm14

    /* store */
    mov     %r12, %rax
    shl     $3, %rax
    lea     S_QP(%rbp), %rcx
    vmovsd  %xmm15, (%rcx,%rax)
    lea     S_QM(%rbp), %rcx
    vmovsd  %xmm14, (%rcx,%rax)

    inc     %r12
    cmp     $7, %r12
    jl      .Lvarloop

/* ------------------------------------------------------------------
   If C >= 0, we can now emit face f = C using:
      V_L = saved q+ of cell C-1 (in S_VL, stashed last iteration)
      V_R = q-_C  (S_QM)
   ------------------------------------------------------------------ */
    mov     S_C(%rbp), %rbx
    test    %rbx, %rbx
    js      .Lno_face

    /* copy q- into VR */
    lea     S_QM(%rbp), %rsi
    lea     S_VR(%rbp), %rdi
    mov     $7, %rcx
.Lcpvr:
    mov     (%rsi), %rax
    mov     %rax, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lcpvr

    call_face:
    /* ---- clamp densities / pressures ---- */
    vmovsd  S_SMALLD(%rbp), %xmm0
    vmovsd  S_SMALLP(%rbp), %xmm1
    vmovsd  S_VL+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, S_VL+0(%rbp)
    vmovsd  S_VL+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, S_VL+32(%rbp)
    vmovsd  S_VR+0(%rbp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, S_VR+0(%rbp)
    vmovsd  S_VR+32(%rbp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, S_VR+32(%rbp)

    /* ---- H flag: shock[A+1] or shock[B+1], A = C-1, B = C ---- */
    /* shock base corresponds to index i=-1 at element 0, so cell i -> shock[i+1] */
    mov     S_SHOCK(%rbp), %rax
    mov     S_C(%rbp), %rcx          /* C = B */
    mov     (%rax,%rcx,8), %r9       /* shock[B+1] -> element index C+1 ... careful */
    /* element for cell i is index i+1; base pointer points at element 0 (cell -1).
       cell B = C -> element C+1 ; cell A = C-1 -> element C */
    mov     8(%rax,%rcx,8), %r9      /* element C+1 : cell C */
    mov     (%rax,%rcx,8), %r10      /* element C   : cell C-1 */
    or      %r10, %r9
    setne   %r9b
    movzbl  %r9b, %r9d
    mov     %r9, S_HFLAG(%rbp)

    /* ---- Riemann validity test ---- */
    /* if (0 < rho < tiny) or (0 < p < tiny) for either side -> zero flux */
    vmovsd  S_TINY(%rbp), %xmm15
    xor     %r11d, %r11d             /* r11 = 1 means degenerate */

    vmovsd  S_VL+0(%rbp), %xmm0
    call_chk_l_rho:
    vxorpd  %xmm1, %xmm1, %xmm1
    vcmpltsd %xmm0, %xmm1, %xmm2     /* 0 < rho */
    vcmpltsd %xmm15, %xmm0, %xmm3    /* rho < tiny */
    vandpd  %xmm3, %xmm2, %xmm2
    vmovmskpd %xmm2, %eax
    and     $1, %eax
    or      %eax, %r11d

    vmovsd  S_VL+32(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcmpltsd %xmm0, %xmm1, %xmm2
    vcmpltsd %xmm15, %xmm0, %xmm3
    vandpd  %xmm3, %xmm2, %xmm2
    vmovmskpd %xmm2, %eax
    and     $1, %eax
    or      %eax, %r11d

    vmovsd  S_VR+0(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcmpltsd %xmm0, %xmm1, %xmm2
    vcmpltsd %xmm15, %xmm0, %xmm3
    vandpd  %xmm3, %xmm2, %xmm2
    vmovmskpd %xmm2, %eax
    and     $1, %eax
    or      %eax, %r11d

    vmovsd  S_VR+32(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcmpltsd %xmm0, %xmm1, %xmm2
    vcmpltsd %xmm15, %xmm0, %xmm3
    vandpd  %xmm3, %xmm2, %xmm2
    vmovmskpd %xmm2, %eax
    and     $1, %eax
    or      %eax, %r11d

    /* zero the result accumulator */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, S_FRES+0(%rbp)
    vmovsd  %xmm0, S_FRES+8(%rbp)
    vmovsd  %xmm0, S_FRES+16(%rbp)
    vmovsd  %xmm0, S_FRES+24(%rbp)
    vmovsd  %xmm0, S_FRES+32(%rbp)

    test    %r11d, %r11d
    jnz     .Lviscosity

/* ================= full Riemann solve ================= */
    /* a^2 = gamma p / rho ; c = sqrt */
    vmovsd  S_VL+40(%rbp), %xmm0
    vmulsd  S_VL+32(%rbp), %xmm0, %xmm0
    vdivsd  S_VL+0(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0            /* cL */
    vmovsd  %xmm0, S_TMP+0(%rbp)

    vmovsd  S_VR+40(%rbp), %xmm1
    vmulsd  S_VR+32(%rbp), %xmm1, %xmm1
    vdivsd  S_VR+0(%rbp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1            /* cR */
    vmovsd  %xmm1, S_TMP+8(%rbp)

    /* S_L = min(uL - cL, uR - cR) ; S_R = max(uL + cL, uR + cR) */
    vmovsd  S_VL+8(%rbp), %xmm2            /* uL */
    vmovsd  S_VR+8(%rbp), %xmm3            /* uR */
    vsubsd  %xmm0, %xmm2, %xmm4
    vsubsd  %xmm1, %xmm3, %xmm5
    vminsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, S_SL(%rbp)
    vaddsd  %xmm0, %xmm2, %xmm6
    vaddsd  %xmm1, %xmm3, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, S_SR(%rbp)

    /* ---- U_L, F_L ---- */
    lea     S_VL(%rbp), %rsi
    lea     S_UL(%rbp), %rdi
    lea     S_FL(%rbp), %rdx
    call_build_L:
    /* E = 0.5 rho (u^2+v^2+w^2) + eps */
    vmovsd  8(%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm4
    vmovsd  16(%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  24(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rsi), %xmm3                  /* rho */
    vmulsd  %xmm3, %xmm4, %xmm4
    vmulsd  .LChalf(%rip), %xmm4, %xmm4
    vaddsd  48(%rsi), %xmm4, %xmm4         /* E */
    /* U = (rho, rho u, E)  -> store in slots 0,1,4 ; 2,3 unused but set 0 */
    vmovsd  %xmm3, 0(%rdi)
    vmulsd  %xmm3, %xmm0, %xmm6            /* rho u */
    vmovsd  %xmm6, 8(%rdi)
    vxorpd  %xmm7, %xmm7, %xmm7
    vmovsd  %xmm7, 16(%rdi)
    vmovsd  %xmm7, 24(%rdi)
    vmovsd  %xmm4, 32(%rdi)
    /* F = (rho u, rho u u + p, rho u v, rho u w, (E+p) u) */
    vmovsd  %xmm6, 0(%rdx)
    vmulsd  %xmm0, %xmm6, %xmm8
    vaddsd  32(%rsi), %xmm8, %xmm8
    vmovsd  %xmm8, 8(%rdx)
    vmulsd  %xmm1, %xmm6, %xmm9
    vmovsd  %xmm9, 16(%rdx)
    vmulsd  %xmm2, %xmm6, %xmm9
    vmovsd  %xmm9, 24(%rdx)
    vaddsd  32(%rsi), %xmm4, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmovsd  %xmm9, 32(%rdx)
    vmovsd  %xmm4, S_TMP+16(%rbp)          /* E_L */

    lea     S_VR(%rbp), %rsi
    lea     S_UR(%rbp), %rdi
    lea     S_FR(%rbp), %rdx
    /* same block for R */
    vmovsd  8(%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm4
    vmovsd  16(%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  24(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm3, %xmm4, %xmm4
    vmulsd  .LChalf(%rip), %xmm4, %xmm4
    vaddsd  48(%rsi), %xmm4, %xmm4
    vmovsd  %xmm3, 0(%rdi)
    vmulsd  %xmm3, %xmm0, %xmm6
    vmovsd  %xmm6, 8(%rdi)
    vxorpd  %xmm7, %xmm7, %xmm7
    vmovsd  %xmm7, 16(%rdi)
    vmovsd  %xmm7, 24(%rdi)
    vmovsd  %xmm4, 32(%rdi)
    vmovsd  %xmm6, 0(%rdx)
    vmulsd  %xmm0, %xmm6, %xmm8
    vaddsd  32(%rsi), %xmm8, %xmm8
    vmovsd  %xmm8, 8(%rdx)
    vmulsd  %xmm1, %xmm6, %xmm9
    vmovsd  %xmm9, 16(%rdx)
    vmulsd  %xmm2, %xmm6, %xmm9
    vmovsd  %xmm9, 24(%rdx)
    vaddsd  32(%rsi), %xmm4, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmovsd  %xmm9, 32(%rdx)
    vmovsd  %xmm4, S_TMP+24(%rbp)          /* E_R */

    /* ---- hybrid HLL branch ---- */
    mov     S_HYBRID(%rbp), %rax
    test    %rax, %rax
    jz      .Lhllc
    mov     S_HFLAG(%rbp), %rax
    test    %rax, %rax
    jz      .Lhllc

    /* HLL */
    vmovsd  S_SL(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    ja      .Lhll_takeL                    /* S_L > 0 */
    vmovsd  S_SR(%rbp), %xmm2
    vcomisd %xmm1, %xmm2
    jb      .Lhll_takeR                    /* S_R < 0 */

    /* middle: (SR FL - SL FR + SR SL (UR - UL)) / (SR - SL) */
    vmovsd  S_SL(%rbp), %xmm10
    vmovsd  S_SR(%rbp), %xmm11
    vsubsd  %xmm10, %xmm11, %xmm12         /* SR - SL */
    vmulsd  %xmm11, %xmm10, %xmm13         /* SR*SL */
    xor     %rcx, %rcx
.Lhllmid:
    mov     %rcx, %rax
    shl     $3, %rax
    lea     S_FL(%rbp), %rsi
    vmovsd  (%rsi,%rax), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    lea     S_FR(%rbp), %rsi
    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    lea     S_UR(%rbp), %rsi
    vmovsd  (%rsi,%rax), %xmm2
    lea     S_UL(%rbp), %rsi
    vsubsd  (%rsi,%rax), %xmm2, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm12, %xmm0, %xmm0
    lea     S_FRES(%rbp), %rsi
    vmovsd  %xmm0, (%rsi,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .Lhllmid
    jmp     .Lviscosity

.Lhll_takeL:
    lea     S_FL(%rbp), %rsi
    jmp     .Lcopy5
.Lhll_takeR:
    lea     S_FR(%rbp), %rsi
.Lcopy5:
    lea     S_FRES(%rbp), %rdi
    mov     $5, %rcx
.Lc5:
    mov     (%rsi), %rax
    mov     %rax, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lc5
    jmp     .Lviscosity

/* ---- HLLC ---- */
.Lhllc:
    /* N_L = S_L - u_L ; N_R = S_R - u_R */
    vmovsd  S_SL(%rbp), %xmm0
    vsubsd  S_VL+8(%rbp), %xmm0, %xmm0     /* N_L */
    vmovsd  %xmm0, S_TMP+32(%rbp)
    vmovsd  S_SR(%rbp), %xmm1
    vsubsd  S_VR+8(%rbp), %xmm1, %xmm1     /* N_R */
    vmovsd  %xmm1, S_TMP+40(%rbp)

    /* q* numerator/denominator */
    vmovsd  S_VR+0(%rbp), %xmm2            /* rhoR */
    vmulsd  %xmm1, %xmm2, %xmm3            /* rhoR N_R */
    vmovsd  S_VL+0(%rbp), %xmm4            /* rhoL */
    vmulsd  %xmm0, %xmm4, %xmm5            /* rhoL N_L */
    vsubsd  %xmm5, %xmm3, %xmm6            /* denom */

    vmovsd  S_VR+8(%rbp), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm8            /* rhoR uR N_R */
    vmovsd  S_VL+8(%rbp), %xmm9
    vmulsd  %xmm5, %xmm9, %xmm10           /* rhoL uL N_L */
    vsubsd  %xmm10, %xmm8, %xmm8
    vaddsd  S_VL+32(%rbp), %xmm8, %xmm8
    vsubsd  S_VR+32(%rbp), %xmm8, %xmm8    /* numer */
    vdivsd  %xmm6, %xmm8, %xmm8            /* q* */
    vmovsd  %xmm8, S_QSTAR(%rbp)

    /* p* = rhoL N_L (q* - uL) + pL */
    vsubsd  %xmm9, %xmm8, %xmm11
    vmulsd  %xmm5, %xmm11, %xmm11
    vaddsd  S_VL+32(%rbp), %xmm11, %xmm11
    vmovsd  %xmm11, S_PSTAR(%rbp)

    /* U*_L */
    lea     S_VL(%rbp), %rsi
    lea     S_USL(%rbp), %rdi
    vmovsd  S_SL(%rbp), %xmm0
    vmovsd  S_TMP+32(%rbp), %xmm1           /* N_L */
    vmovsd  S_TMP+16(%rbp), %xmm2           /* E_L */
    call_ustar_L:
    vmovsd  S_QSTAR(%rbp), %xmm3
    vsubsd  %xmm3, %xmm0, %xmm4              /* D = S - q* */
    vmovsd  (%rsi), %xmm5                    /* rho */
    vmulsd  %xmm1, %xmm5, %xmm6              /* rho N */
    vdivsd  %xmm4, %xmm6, %xmm6              /* rho N / D */
    vmovsd  %xmm6, 0(%rdi)
    vmulsd  %xmm3, %xmm6, %xmm7
    vmovsd  %xmm7, 8(%rdi)
    vmovsd  16(%rsi), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vmovsd  %xmm8, 16(%rdi)
    vmovsd  24(%rsi), %xmm9
    vmulsd  %xmm6, %xmm9, %xmm9
    vmovsd  %xmm9, 24(%rdi)
    /* (E N + p* q* - p u)/D */
    vmulsd  %xmm1, %xmm2, %xmm10
    vmovsd  S_PSTAR(%rbp), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  32(%rsi), %xmm12
    vmulsd  8(%rsi), %xmm12, %xmm12
    vsubsd  %xmm12, %xmm10, %xmm10
    vdivsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rdi)

    /* U*_R */
    lea     S_VR(%rbp), %rsi
    lea     S_USR(%rbp), %rdi
    vmovsd  S_SR(%rbp), %xmm0
    vmovsd  S_TMP+40(%rbp), %xmm1
    vmovsd  S_TMP+24(%rbp), %xmm2
    vmovsd  S_QSTAR(%rbp), %xmm3
    vsubsd  %xmm3, %xmm0, %xmm4
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm6
    vdivsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, 0(%rdi)
    vmulsd  %xmm3, %xmm6, %xmm7
    vmovsd  %xmm7, 8(%rdi)
    vmovsd  16(%rsi), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vmovsd  %xmm8, 16(%rdi)
    vmovsd  24(%rsi), %xmm9
    vmulsd  %xmm6, %xmm9, %xmm9
    vmovsd  %xmm9, 24(%rdi)
    vmulsd  %xmm1, %xmm2, %xmm10
    vmovsd  S_PSTAR(%rbp), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  32(%rsi), %xmm12
    vmulsd  8(%rsi), %xmm12, %xmm12
    vsubsd  %xmm12, %xmm10, %xmm10
    vdivsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rdi)

    /* branch selection */
    vxorpd  %xmm15, %xmm15, %xmm15
    vmovsd  S_SL(%rbp), %xmm0
    vcomisd %xmm15, %xmm0
    jae     .Lhllc_FL                       /* S_L >= 0 */
    vmovsd  S_QSTAR(%rbp), %xmm1
    vcomisd %xmm15, %xmm1
    jae     .Lhllc_starL                    /* q* >= 0 */
    vmovsd  S_SR(%rbp), %xmm2
    vcomisd %xmm15, %xmm2
    jae     .Lhllc_starR
    /* else F_R */
    lea     S_FR(%rbp), %rsi
    jmp     .Lcopy5b

.Lhllc_FL:
    lea     S_FL(%rbp), %rsi
.Lcopy5b:
    lea     S_FRES(%rbp), %rdi
    mov     $5, %rcx
.Lc5b:
    mov     (%rsi), %rax
    mov     %rax, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lc5b
    jmp     .Lviscosity

.Lhllc_starL:
    /* F_L + S_L (U*_L - U_L) */
    vmovsd  S_SL(%rbp), %xmm10
    xor     %rcx, %rcx
.LstL:
    mov     %rcx, %rax
    shl     $3, %rax
    lea     S_USL(%rbp), %rsi
    vmovsd  (%rsi,%rax), %xmm0
    lea     S_UL(%rbp), %rsi
    vsubsd  (%rsi,%rax), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    lea     S_FL(%rbp), %rsi
    vaddsd  (%rsi,%rax), %xmm0, %xmm0
    lea     S_FRES(%rbp), %rsi
    vmovsd  %xmm0, (%rsi,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .LstL
    jmp     .Lviscosity

.Lhllc_starR:
    vmovsd  S_SR(%rbp), %xmm10
    xor     %rcx, %rcx
.LstR:
    mov     %rcx, %rax
    shl     $3, %rax
    lea     S_USR(%rbp), %rsi
    vmovsd  (%rsi,%rax), %xmm0
    lea     S_UR(%rbp), %rsi
    vsubsd  (%rsi,%rax), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    lea     S_FR(%rbp), %rsi
    vaddsd  (%rsi,%rax), %xmm0, %xmm0
    lea     S_FRES(%rbp), %rsi
    vmovsd  %xmm0, (%rsi,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .LstR

/* ================= artificial viscosity ================= */
.Lviscosity:
    /* cells A = C-1, B = C (unreconstructed) */
    mov     S_C(%rbp), %rbx
    lea     3(%rbx), %rax            /* (C-1)+4 */
    imul    $56, %rax, %rax
    add     S_Q(%rbp), %rax
    mov     %rax, %r12               /* &cell A */
    lea     56(%rax), %r13           /* &cell B */

    /* nu = cvisc * max(uA - uB, 0) */
    vmovsd  8(%r12), %xmm0
    vsubsd  8(%r13), %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmulsd  S_CVISC(%rbp), %xmm0, %xmm14   /* nu */

    /* W_A - W_B for (rho, rho u, E) -> components 0,1,4 */
    /* E_A */
    vmovsd  8(%r12), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm5
    vmovsd  16(%r12), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  24(%r12), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  (%r12), %xmm5, %xmm5
    vmulsd  .LChalf(%rip), %xmm5, %xmm5
    vaddsd  48(%r12), %xmm5, %xmm5         /* E_A */

    vmovsd  8(%r13), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm8
    vmovsd  16(%r13), %xmm9
    vmulsd  %xmm9, %xmm9, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8
    vmovsd  24(%r13), %xmm11
    vmulsd  %xmm11, %xmm11, %xmm10
    vaddsd  %xmm10, %xmm8, %xmm8
    vmulsd  (%r13), %xmm8, %xmm8
    vmulsd  .LChalf(%rip), %xmm8, %xmm8
    vaddsd  48(%r13), %xmm8, %xmm8         /* E_B */

    /* component 0 : rho_A - rho_B */
    vmovsd  (%r12), %xmm0
    vsubsd  (%r13), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  S_FRES+0(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, S_FRES+0(%rbp)

    /* component 1 : rho_A u_A - rho_B u_B */
    vmovsd  (%r12), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r13), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  S_FRES+8(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, S_FRES+8(%rbp)

    /* components 2,3 : W has only 3 entries -> no contribution */

    /* component 4 : E_A - E_B */
    vsubsd  %xmm8, %xmm5, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  S_FRES+32(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, S_FRES+32(%rbp)

    /* ---- store to flux[5*f .. 5*f+4], f = C ---- */
    mov     S_C(%rbp), %rax
    imul    $40, %rax, %rax
    add     S_FLUX(%rbp), %rax
    vmovsd  S_FRES+0(%rbp), %xmm0
    vmovsd  %xmm0, 0(%rax)
    vmovsd  S_FRES+8(%rbp), %xmm0
    vmovsd  %xmm0, 8(%rax)
    vmovsd  S_FRES+16(%rbp), %xmm0
    vmovsd  %xmm0, 16(%rax)
    vmovsd  S_FRES+24(%rbp), %xmm0
    vmovsd  %xmm0, 24(%rax)
    vmovsd  S_FRES+32(%rbp), %xmm0
    vmovsd  %xmm0, 32(%rax)

.Lno_face:
    /* stash q+_C into VL for the next face */
    lea     S_QP(%rbp), %rsi
    lea     S_VL(%rbp), %rdi
    mov     $7, %rcx
.Lcpvl:
    mov     (%rsi), %rax
    mov     %rax, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lcpvl

    mov     S_C(%rbp), %rax
    inc     %rax
    mov     %rax, S_C(%rbp)
    cmp     S_N(%rbp), %rax
    jle     .Lcellloop

    add     $S_FRAMESZ, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.LCabs:    .quad 0x7fffffffffffffff
           .quad 0x7fffffffffffffff
    .align 8
.LCone:    .double 1.0
.LChalf:   .double 0.5
.LC3:      .double 3.0
.LC4:      .double 4.0
.LC13_12:  .double 1.0833333333333333333333333333333333
.LC1_4:    .double 0.25
.LC1_3:    .double 0.33333333333333333333333333333333333
.LC1_6:    .double 0.16666666666666666666666666666666667
.LC5_6:    .double 0.83333333333333333333333333333333333
.LC7_6:    .double 1.1666666666666666666666666666666667
.LC11_6:   .double 1.8333333333333333333333333333333333
.LC01:     .double 0.1
.LC03:     .double 0.3
.LC06:     .double 0.6
.LC085:    .double 0.85
.LC075:    .double 0.75
.LC010:    .double 0.1
.LC050:    .double 0.5
.LCeta:    .double 1e-99
.LCeps36:  .double 1e-36
    .section .note.GNU-stack,"",@progbits
