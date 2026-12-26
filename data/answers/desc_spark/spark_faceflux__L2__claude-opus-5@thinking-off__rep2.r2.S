    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---------------------------------------------------------------
   void spark_faceflux(long n, const double *q, const long *shock,
                       long hybrid, double tiny, double smalldens,
                       double smallpres, double cvisc, double *flux)

   rdi=n  rsi=q  rdx=shock  rcx=hybrid  r8=flux
   xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
   ---------------------------------------------------------------- */

    .set L_N,        0
    .set L_Q,        8
    .set L_SHOCK,    16
    .set L_HYBRID,   24
    .set L_FLUX,     32
    .set L_TINY,     40
    .set L_SMALLD,   48
    .set L_SMALLP,   56
    .set L_CVISC,    64
    .set L_C,        72
    .set L_FLAT,     80
    .set L_HFLAG,    88
    .set L_SL,       96
    .set L_SR,       104
    .set L_QSTAR,    112
    .set L_PSTAR,    120
    .set L_CL,       128
    .set L_CR,       136
    .set L_EL,       144
    .set L_ER,       152
    .set L_NL,       160
    .set L_NR,       168
    .set L_RAWP,     176
    .set L_TMP,      184
    .set L_QP,       192
    .set L_QM,       256
    .set L_VL,       320
    .set L_VR,       384
    .set L_FL,       448
    .set L_FR,       512
    .set L_UL,       576
    .set L_UR,       640
    .set L_USL,      704
    .set L_USR,      768
    .set L_FRES,     832
    .set L_SIZE,     960

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $L_SIZE+32, %rsp
    mov     %rsp, %rbx
    add     $15, %rbx
    and     $-16, %rbx

    mov     %rdi, L_N(%rbx)
    mov     %rsi, L_Q(%rbx)
    mov     %rdx, L_SHOCK(%rbx)
    mov     %rcx, L_HYBRID(%rbx)
    mov     %r8,  L_FLUX(%rbx)
    vmovsd  %xmm0, L_TINY(%rbx)
    vmovsd  %xmm1, L_SMALLD(%rbx)
    vmovsd  %xmm2, L_SMALLP(%rbx)
    vmovsd  %xmm3, L_CVISC(%rbx)

/* Loop over cells C = -1 .. n */
    movq    $-1, L_C(%rbx)

.Lcellloop:
    mov     L_C(%rbx), %r15

/* ---------------- flattening f_C ---------------- */
    vmovsd  .LCone(%rip), %xmm0
    vmovsd  %xmm0, L_FLAT(%rbx)

    lea     -1(%r15), %r12           /* j = C-1 */
    mov     $3, %r13
.Lflatloop:
    lea     4(%r12), %rax
    imul    $56, %rax, %rax
    add     L_Q(%rbx), %rax
    mov     %rax, %r14               /* &q[cell j] */

    /* dp = |p_{j+1} - p_{j-1}| */
    vmovsd  32+56(%r14), %xmm2
    vsubsd  32-56(%r14), %xmm2, %xmm2
    vandpd  .LCabs(%rip), %xmm2, %xmm2

    /* b = dp / max(eta, |p_{j+2} - p_{j-2}|) */
    vmovsd  32+112(%r14), %xmm5
    vsubsd  32-112(%r14), %xmm5, %xmm5
    vandpd  .LCabs(%rip), %xmm5, %xmm5
    vmaxsd  .LCeta(%rip), %xmm5, %xmm5
    vdivsd  %xmm5, %xmm2, %xmm6      /* b_j */

    /* Z = dp / (gamma_j p_j) */
    vmovsd  32(%r14), %xmm7
    vmulsd  40(%r14), %xmm7, %xmm7
    vdivsd  %xmm7, %xmm2, %xmm8      /* Z_j */

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    vmovsd  .LC085(%rip), %xmm9
    vsubsd  %xmm6, %xmm9, %xmm9
    vmulsd  .LCinv010(%rip), %xmm9, %xmm9
    vminsd  .LCone(%rip), %xmm9, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vmaxsd  %xmm10, %xmm9, %xmm9     /* a_j */

    /* cand = max(a, min(1, (0.75 - Z)/0.50)) */
    vmovsd  .LC075(%rip), %xmm11
    vsubsd  %xmm8, %xmm11, %xmm11
    vmulsd  .LCinv050(%rip), %xmm11, %xmm11
    vminsd  .LCone(%rip), %xmm11, %xmm11
    vmaxsd  %xmm9, %xmm11, %xmm11

    /* f~ = cand if u_{j+1} < u_{j-1} else 1 */
    vmovsd  8+56(%r14), %xmm12       /* u_{j+1} */
    vmovsd  8-56(%r14), %xmm13       /* u_{j-1} */
    vmovsd  .LCone(%rip), %xmm0
    vcmpltsd %xmm13, %xmm12, %xmm14
    vblendvpd %xmm14, %xmm11, %xmm0, %xmm11

    vmovsd  L_FLAT(%rbx), %xmm0
    vminsd  %xmm11, %xmm0, %xmm0
    vmovsd  %xmm0, L_FLAT(%rbx)

    inc     %r12
    dec     %r13
    jnz     .Lflatloop

/* ---------------- reconstruction, 7 variables ---------------- */
    mov     L_C(%rbx), %r15
    lea     4(%r15), %rax
    imul    $56, %rax, %rax
    add     L_Q(%rbx), %rax
    mov     %rax, %r14               /* &q[cell C] */

    xor     %r12, %r12
.Lvarloop:
    mov     %r12, %rax
    shl     $3, %rax
    lea     (%r14,%rax), %r13

    vmovsd  -112(%r13), %xmm0        /* qm2 */
    vmovsd  -56(%r13),  %xmm1        /* qm1 */
    vmovsd  (%r13),     %xmm2        /* q0  */
    vmovsd  56(%r13),   %xmm3        /* qp1 */
    vmovsd  112(%r13),  %xmm4        /* qp2 */

    /* beta1 = 13/12 (qm2 - 2qm1 + q0)^2 + 1/4 (qm2 - 4qm1 + 3q0)^2 */
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmovsd  .LC4(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmovsd  .LC3(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC1_4(%rip),   %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8      /* beta1 */

    /* beta2 = 13/12 (qm1 - 2q0 + qp1)^2 + 1/4 (qm1 - qp1)^2 */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm1, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC1_4(%rip),   %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm9      /* beta2 */

    /* beta3 = 13/12 (q0 - 2qp1 + qp2)^2 + 1/4 (3q0 - 4qp1 + qp2)^2 */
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
    vandpd  .LCabs(%rip), %xmm11, %xmm11

    /* t_k = 1 + tau5/(beta_k + 1e-36) */
    vmovsd  .LCeps36(%rip), %xmm12
    vaddsd  %xmm12, %xmm8, %xmm5
    vdivsd  %xmm5, %xmm11, %xmm5
    vaddsd  .LCone(%rip), %xmm5, %xmm5      /* t1 */
    vaddsd  %xmm12, %xmm9, %xmm6
    vdivsd  %xmm6, %xmm11, %xmm6
    vaddsd  .LCone(%rip), %xmm6, %xmm6      /* t2 */
    vaddsd  %xmm12, %xmm10, %xmm7
    vdivsd  %xmm7, %xmm11, %xmm7
    vaddsd  .LCone(%rip), %xmm7, %xmm7      /* t3 */

    /* ---- plus side: g = (0.1, 0.6, 0.3) ---- */
    vmulsd  .LC01(%rip), %xmm5, %xmm8
    vmulsd  .LC06(%rip), %xmm6, %xmm9
    vmulsd  .LC03(%rip), %xmm7, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm12
    vaddsd  %xmm10, %xmm12, %xmm12          /* sum alpha+ */

    /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
    vmovsd  .LC1_3(%rip), %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  .LC7_6(%rip), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13
    vmovsd  .LC11_6(%rip), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  %xmm8, %xmm13, %xmm15

    /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1 */
    vmovsd  .LC5_6(%rip), %xmm13
    vmulsd  %xmm2, %xmm13, %xmm13
    vmovsd  .LC1_6(%rip), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13
    vmovsd  .LC1_3(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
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
    vsubsd  %xmm14, %xmm13, %xmm13
    vmulsd  %xmm10, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15

    vdivsd  %xmm12, %xmm15, %xmm15
    vmovsd  %xmm15, L_RAWP(%rbx)

    /* ---- minus side: g = (0.3, 0.6, 0.1) ---- */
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
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  %xmm8, %xmm13, %xmm15

    /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1 */
    vmovsd  .LC1_3(%rip), %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vmovsd  .LC5_6(%rip), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmovsd  .LC1_6(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13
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
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  %xmm10, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15

    vdivsd  %xmm12, %xmm15, %xmm14          /* raw minus */

    /* flattening blend */
    vmovsd  L_FLAT(%rbx), %xmm11
    vmovsd  .LCone(%rip), %xmm10
    vsubsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10           /* (1-f) q0 */

    vmovsd  L_RAWP(%rbx), %xmm15
    vmulsd  %xmm11, %xmm15, %xmm15
    vaddsd  %xmm10, %xmm15, %xmm15          /* q+ */

    vmulsd  %xmm11, %xmm14, %xmm14
    vaddsd  %xmm10, %xmm14, %xmm14          /* q- */

    /* if (q+ - q0)(q0 - q-) <= 0 -> both q0 */
    vsubsd  %xmm2, %xmm15, %xmm5
    vsubsd  %xmm14, %xmm2, %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vxorpd  %xmm7, %xmm7, %xmm7
    vcmpltsd %xmm5, %xmm7, %xmm5            /* mask: 0 < product */
    vblendvpd %xmm5, %xmm15, %xmm2, %xmm15
    vblendvpd %xmm5, %xmm14, %xmm2, %xmm14

    mov     %r12, %rax
    shl     $3, %rax
    lea     L_QP(%rbx), %rcx
    vmovsd  %xmm15, (%rcx,%rax)
    lea     L_QM(%rbx), %rcx
    vmovsd  %xmm14, (%rcx,%rax)

    inc     %r12
    cmp     $7, %r12
    jl      .Lvarloop

/* ---------------- face emission (only for C >= 0) ---------------- */
    mov     L_C(%rbx), %r15
    test    %r15, %r15
    js      .Lno_face

    /* V_R = q-_C */
    lea     L_QM(%rbx), %rsi
    lea     L_VR(%rbx), %rdi
    mov     $7, %rcx
.Lcpvr:
    mov     (%rsi), %rax
    mov     %rax, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lcpvr

    /* floors */
    vmovsd  L_SMALLD(%rbx), %xmm0
    vmovsd  L_SMALLP(%rbx), %xmm1
    vmovsd  L_VL+0(%rbx), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, L_VL+0(%rbx)
    vmovsd  L_VL+32(%rbx), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, L_VL+32(%rbx)
    vmovsd  L_VR+0(%rbx), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, L_VR+0(%rbx)
    vmovsd  L_VR+32(%rbx), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, L_VR+32(%rbx)

    /* H = shock[A+1] || shock[B+1]; base element 0 = cell -1 */
    mov     L_SHOCK(%rbx), %rax
    mov     (%rax,%r15,8), %r9
    mov     8(%rax,%r15,8), %r10
    or      %r10, %r9
    setne   %r9b
    movzbl  %r9b, %r9d
    mov     %r9, L_HFLAG(%rbx)

    /* degeneracy: (0 < x < tiny) for rho or p on either side */
    vmovsd  L_TINY(%rbx), %xmm15
    vxorpd  %xmm1, %xmm1, %xmm1
    xor     %r11d, %r11d

    vmovsd  L_VL+0(%rbx), %xmm0
    vcmpltsd %xmm0, %xmm1, %xmm2
    vcmpltsd %xmm15, %xmm0, %xmm3
    vandpd  %xmm3, %xmm2, %xmm2
    vmovmskpd %xmm2, %eax
    and     $1, %eax
    or      %eax, %r11d

    vmovsd  L_VL+32(%rbx), %xmm0
    vcmpltsd %xmm0, %xmm1, %xmm2
    vcmpltsd %xmm15, %xmm0, %xmm3
    vandpd  %xmm3, %xmm2, %xmm2
    vmovmskpd %xmm2, %eax
    and     $1, %eax
    or      %eax, %r11d

    vmovsd  L_VR+0(%rbx), %xmm0
    vcmpltsd %xmm0, %xmm1, %xmm2
    vcmpltsd %xmm15, %xmm0, %xmm3
    vandpd  %xmm3, %xmm2, %xmm2
    vmovmskpd %xmm2, %eax
    and     $1, %eax
    or      %eax, %r11d

    vmovsd  L_VR+32(%rbx), %xmm0
    vcmpltsd %xmm0, %xmm1, %xmm2
    vcmpltsd %xmm15, %xmm0, %xmm3
    vandpd  %xmm3, %xmm2, %xmm2
    vmovmskpd %xmm2, %eax
    and     $1, %eax
    or      %eax, %r11d

    /* F^R = 0 default */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, L_FRES+0(%rbx)
    vmovsd  %xmm0, L_FRES+8(%rbx)
    vmovsd  %xmm0, L_FRES+16(%rbx)
    vmovsd  %xmm0, L_FRES+24(%rbx)
    vmovsd  %xmm0, L_FRES+32(%rbx)

    test    %r11d, %r11d
    jnz     .Lviscosity

/* ---------------- sound speeds, S_L, S_R ---------------- */
    vmovsd  L_VL+40(%rbx), %xmm0
    vmulsd  L_VL+32(%rbx), %xmm0, %xmm0
    vdivsd  L_VL+0(%rbx), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, L_CL(%rbx)

    vmovsd  L_VR+40(%rbx), %xmm1
    vmulsd  L_VR+32(%rbx), %xmm1, %xmm1
    vdivsd  L_VR+0(%rbx), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, L_CR(%rbx)

    vmovsd  L_VL+8(%rbx), %xmm2
    vmovsd  L_VR+8(%rbx), %xmm3
    vsubsd  %xmm0, %xmm2, %xmm4
    vsubsd  %xmm1, %xmm3, %xmm5
    vminsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, L_SL(%rbx)
    vaddsd  %xmm0, %xmm2, %xmm6
    vaddsd  %xmm1, %xmm3, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, L_SR(%rbx)

/* ---------------- U_L, F_L ---------------- */
    lea     L_VL(%rbx), %rsi
    lea     L_UL(%rbx), %rdi
    lea     L_FL(%rbx), %rdx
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
    vaddsd  48(%rsi), %xmm4, %xmm4          /* E_L */
    vmovsd  %xmm3, 0(%rdi)
    vmulsd  %xmm3, %xmm0, %xmm6             /* rho u */
    vmovsd  %xmm6, 8(%rdi)
    vmulsd  %xmm3, %xmm1, %xmm7
    vmovsd  %xmm7, 16(%rdi)
    vmulsd  %xmm3, %xmm2, %xmm8
    vmovsd  %xmm8, 24(%rdi)
    vmovsd  %xmm4, 32(%rdi)
    vmovsd  %xmm6, 0(%rdx)
    vmulsd  %xmm0, %xmm6, %xmm9
    vaddsd  32(%rsi), %xmm9, %xmm9
    vmovsd  %xmm9, 8(%rdx)
    vmulsd  %xmm1, %xmm6, %xmm9
    vmovsd  %xmm9, 16(%rdx)
    vmulsd  %xmm2, %xmm6, %xmm9
    vmovsd  %xmm9, 24(%rdx)
    vaddsd  32(%rsi), %xmm4, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmovsd  %xmm9, 32(%rdx)
    vmovsd  %xmm4, L_EL(%rbx)

/* ---------------- U_R, F_R ---------------- */
    lea     L_VR(%rbx), %rsi
    lea     L_UR(%rbx), %rdi
    lea     L_FR(%rbx), %rdx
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
    vmulsd  %xmm3, %xmm1, %xmm7
    vmovsd  %xmm7, 16(%rdi)
    vmulsd  %xmm3, %xmm2, %xmm8
    vmovsd  %xmm8, 24(%rdi)
    vmovsd  %xmm4, 32(%rdi)
    vmovsd  %xmm6, 0(%rdx)
    vmulsd  %xmm0, %xmm6, %xmm9
    vaddsd  32(%rsi), %xmm9, %xmm9
    vmovsd  %xmm9, 8(%rdx)
    vmulsd  %xmm1, %xmm6, %xmm9
    vmovsd  %xmm9, 16(%rdx)
    vmulsd  %xmm2, %xmm6, %xmm9
    vmovsd  %xmm9, 24(%rdx)
    vaddsd  32(%rsi), %xmm4, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmovsd  %xmm9, 32(%rdx)
    vmovsd  %xmm4, L_ER(%rbx)

/* ---------------- hybrid HLL? ---------------- */
    mov     L_HYBRID(%rbx), %rax
    test    %rax, %rax
    jz      .Lhllc
    mov     L_HFLAG(%rbx), %rax
    test    %rax, %rax
    jz      .Lhllc

    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  L_SL(%rbx), %xmm0
    vcomisd %xmm1, %xmm0
    ja      .Lhll_takeL                     /* S_L > 0 */
    vmovsd  L_SR(%rbx), %xmm2
    vcomisd %xmm1, %xmm2
    jb      .Lhll_takeR                     /* S_R < 0 */

    vmovsd  L_SL(%rbx), %xmm10
    vmovsd  L_SR(%rbx), %xmm11
    vsubsd  %xmm10, %xmm11, %xmm12
    vmulsd  %xmm11, %xmm10, %xmm13
    xor     %rcx, %rcx
.Lhllmid:
    mov     %rcx, %rax
    shl     $3, %rax
    lea     L_FL(%rbx), %rsi
    vmovsd  (%rsi,%rax), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    lea     L_FR(%rbx), %rsi
    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    lea     L_UR(%rbx), %rsi
    vmovsd  (%rsi,%rax), %xmm2
    lea     L_UL(%rbx), %rsi
    vsubsd  (%rsi,%rax), %xmm2, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm12, %xmm0, %xmm0
    lea     L_FRES(%rbx), %rsi
    vmovsd  %xmm0, (%rsi,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .Lhllmid
    jmp     .Lviscosity

.Lhll_takeL:
    lea     L_FL(%rbx), %rsi
    jmp     .Lcopy5
.Lhll_takeR:
    lea     L_FR(%rbx), %rsi
.Lcopy5:
    lea     L_FRES(%rbx), %rdi
    mov     $5, %rcx
.Lc5:
    mov     (%rsi), %rax
    mov     %rax, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lc5
    jmp     .Lviscosity

/* ---------------- HLLC ---------------- */
.Lhllc:
    vmovsd  L_SL(%rbx), %xmm0
    vsubsd  L_VL+8(%rbx), %xmm0, %xmm0      /* N_L = S_L - u_L */
    vmovsd  %xmm0, L_NL(%rbx)
    vmovsd  L_SR(%rbx), %xmm1
    vsubsd  L_VR+8(%rbx), %xmm1, %xmm1      /* N_R = S_R - u_R */
    vmovsd  %xmm1, L_NR(%rbx)

    vmovsd  L_VR+0(%rbx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3             /* rhoR N_R */
    vmovsd  L_VL+0(%rbx), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm5             /* rhoL N_L */
    vsubsd  %xmm5, %xmm3, %xmm6             /* denom */

    vmovsd  L_VR+8(%rbx), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm8             /* rhoR uR N_R */
    vmovsd  L_VL+8(%rbx), %xmm9
    vmulsd  %xmm5, %xmm9, %xmm10            /* rhoL uL N_L */
    vsubsd  %xmm10, %xmm8, %xmm8
    vaddsd  L_VL+32(%rbx), %xmm8, %xmm8
    vsubsd  L_VR+32(%rbx), %xmm8, %xmm8
    vdivsd  %xmm6, %xmm8, %xmm8             /* q* */
    vmovsd  %xmm8, L_QSTAR(%rbx)

    /* p* = rhoL N_L (q* - uL) + pL */
    vsubsd  %xmm9, %xmm8, %xmm11
    vmulsd  %xmm5, %xmm11, %xmm11
    vaddsd  L_VL+32(%rbx), %xmm11, %xmm11
    vmovsd  %xmm11, L_PSTAR(%rbx)

    /* U*_L */
    lea     L_VL(%rbx), %rsi
    lea     L_USL(%rbx), %rdi
    vmovsd  L_SL(%rbx), %xmm0
    vmovsd  L_NL(%rbx), %xmm1
    vmovsd  L_EL(%rbx), %xmm2
    vmovsd  L_QSTAR(%rbx), %xmm3
    vsubsd  %xmm3, %xmm0, %xmm4             /* D_L */
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm6
    vdivsd  %xmm4, %xmm6, %xmm6             /* rho N / D */
    vmovsd  %xmm6, 0(%rdi)
    vmulsd  %xmm3, %xmm6, %xmm7
    vmovsd  %xmm7, 8(%rdi)
    vmovsd  16(%rsi), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vmovsd  %xmm8, 16(%rdi)
    vmovsd  24(%rsi), %xmm9
    vmulsd  %xmm6, %xmm9, %xmm9
    vmovsd  %xmm9, 24(%rdi)
    vmulsd  %xmm1, %xmm2, %xmm10            /* E N */
    vmovsd  L_PSTAR(%rbx), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11           /* p* q* */
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  32(%rsi), %xmm12
    vmulsd  8(%rsi), %xmm12, %xmm12         /* p u */
    vsubsd  %xmm12, %xmm10, %xmm10
    vdivsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rdi)

    /* U*_R */
    lea     L_VR(%rbx), %rsi
    lea     L_USR(%rbx), %rdi
    vmovsd  L_SR(%rbx), %xmm0
    vmovsd  L_NR(%rbx), %xmm1
    vmovsd  L_ER(%rbx), %xmm2
    vmovsd  L_QSTAR(%rbx), %xmm3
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
    vmovsd  L_PSTAR(%rbx), %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  32(%rsi), %xmm12
    vmulsd  8(%rsi), %xmm12, %xmm12
    vsubsd  %xmm12, %xmm10, %xmm10
    vdivsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rdi)

    /* wave selection */
    vxorpd  %xmm15, %xmm15, %xmm15
    vmovsd  L_SL(%rbx), %xmm0
    vcomisd %xmm15, %xmm0
    jae     .Lhllc_FL                       /* S_L >= 0 */
    vmovsd  L_QSTAR(%rbx), %xmm1
    vcomisd %xmm15, %xmm1
    jae     .Lhllc_starL                    /* q* >= 0 */
    vmovsd  L_SR(%rbx), %xmm2
    vcomisd %xmm15, %xmm2
    jae     .Lhllc_starR                    /* S_R >= 0 */
    lea     L_FR(%rbx), %rsi
    jmp     .Lcopy5b

.Lhllc_FL:
    lea     L_FL(%rbx), %rsi
.Lcopy5b:
    lea     L_FRES(%rbx), %rdi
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
    vmovsd  L_SL(%rbx), %xmm10
    xor     %rcx, %rcx
.LstL:
    mov     %rcx, %rax
    shl     $3, %rax
    lea     L_USL(%rbx), %rsi
    vmovsd  (%rsi,%rax), %xmm0
    lea     L_UL(%rbx), %rsi
    vsubsd  (%rsi,%rax), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    lea     L_FL(%rbx), %rsi
    vaddsd  (%rsi,%rax), %xmm0, %xmm0
    lea     L_FRES(%rbx), %rsi
    vmovsd  %xmm0, (%rsi,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .LstL
    jmp     .Lviscosity

.Lhllc_starR:
    vmovsd  L_SR(%rbx), %xmm10
    xor     %rcx, %rcx
.LstR:
    mov     %rcx, %rax
    shl     $3, %rax
    lea     L_USR(%rbx), %rsi
    vmovsd  (%rsi,%rax), %xmm0
    lea     L_UR(%rbx), %rsi
    vsubsd  (%rsi,%rax), %xmm0, %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    lea     L_FR(%rbx), %rsi
    vaddsd  (%rsi,%rax), %xmm0, %xmm0
    lea     L_FRES(%rbx), %rsi
    vmovsd  %xmm0, (%rsi,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .LstR

/* ---------------- artificial viscosity ---------------- */
.Lviscosity:
    mov     L_C(%rbx), %r15
    lea     3(%r15), %rax                   /* (C-1)+4 */
    imul    $56, %rax, %rax
    add     L_Q(%rbx), %rax
    mov     %rax, %r12                      /* cell A = C-1 */
    lea     56(%rax), %r13                  /* cell B = C   */

    /* nu = cvisc * max(uA - uB, 0) */
    vmovsd  8(%r12), %xmm0
    vsubsd  8(%r13), %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmulsd  L_CVISC(%rbx), %xmm0, %xmm14    /* nu */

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
    vaddsd  48(%r12), %xmm5, %xmm5          /* E_A */

    /* E_B */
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
    vaddsd  48(%r13), %xmm8, %xmm8          /* E_B */

    /* comp 0: rho_A - rho_B */
    vmovsd  (%r12), %xmm0
    vsubsd  (%r13), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  L_FRES+0(%rbx), %xmm0, %xmm0
    vmovsd  %xmm0, L_FRES+0(%rbx)

    /* comp 1: rho_A u_A - rho_B u_B */
    vmovsd  (%r12), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r13), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  L_FRES+8(%rbx), %xmm0, %xmm0
    vmovsd  %xmm0, L_FRES+8(%rbx)

    /* comps 2,3: no viscosity (W has three entries) */

    /* comp 4: E_A - E_B */
    vsubsd  %xmm8, %xmm5, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  L_FRES+32(%rbx), %xmm0, %xmm0
    vmovsd  %xmm0, L_FRES+32(%rbx)

    /* store flux[5*C .. 5*C+4] */
    mov     L_C(%rbx), %rax
    imul    $40, %rax, %rax
    add     L_FLUX(%rbx), %rax
    vmovsd  L_FRES+0(%rbx), %xmm0
    vmovsd  %xmm0, 0(%rax)
    vmovsd  L_FRES+8(%rbx), %xmm0
    vmovsd  %xmm0, 8(%rax)
    vmovsd  L_FRES+16(%rbx), %xmm0
    vmovsd  %xmm0, 16(%rax)
    vmovsd  L_FRES+24(%rbx), %xmm0
    vmovsd  %xmm0, 24(%rax)
    vmovsd  L_FRES+32(%rbx), %xmm0
    vmovsd  %xmm0, 32(%rax)

.Lno_face:
    /* stash q+_C as left state for the next face */
    lea     L_QP(%rbx), %rsi
    lea     L_VL(%rbx), %rdi
    mov     $7, %rcx
.Lcpvl:
    mov     (%rsi), %rax
    mov     %rax, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lcpvl

    mov     L_C(%rbx), %rax
    inc     %rax
    mov     %rax, L_C(%rbx)
    cmp     L_N(%rbx), %rax
    jle     .Lcellloop

    lea     -40(%rbp), %rsp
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
.LC13_12:  .double 1.0833333333333333
.LC1_4:    .double 0.25
.LC1_3:    .double 0.3333333333333333
.LC1_6:    .double 0.16666666666666666
.LC5_6:    .double 0.8333333333333334
.LC7_6:    .double 1.1666666666666667
.LC11_6:   .double 1.8333333333333333
.LC01:     .double 0.1
.LC03:     .double 0.3
.LC06:     .double 0.6
.LC085:    .double 0.85
.LC075:    .double 0.75
.LCinv010: .double 10.0
.LCinv050: .double 2.0
.LCeta:    .double 1e-99
.LCeps36:  .double 1e-36
    .section .note.GNU-stack,"",@progbits
