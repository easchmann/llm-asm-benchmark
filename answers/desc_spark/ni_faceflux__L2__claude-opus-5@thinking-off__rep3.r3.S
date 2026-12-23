/* ni_faceflux - WENO5 reconstruction + HLLC/HLLE Riemann flux
   void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
                    double tiny, double smalldens, double smallpres,
                    double cvisc, double *flux)
   rdi=n rsi=q rdx=shock rcx=hybrid r8=flux
   xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
   x86-64 SysV, GNU as, AT&T syntax, SSE2 only.                        */

    .text
    .globl ni_faceflux
    .type  ni_faceflux,@function

/* ---- stack frame layout (all offsets from %rbx, which points to a
        1536-byte scratch block on the stack) ----------------------- */
    .set F_N,       0        /* n                                     */
    .set F_TINY,    8
    .set F_SDENS,  16
    .set F_SPRES,  24
    .set F_CVISC,  32
    .set F_HYB,    40
    .set F_SHOCK,  48
    .set F_FLUX,   56
    .set F_QBASE,  64
    .set F_IDX,    72        /* current cell index C                  */
    .set F_CPTR,   80        /* &q[7*(C+3)]                           */
    .set F_PPTR,   88        /* &q[7*(C+2)]  (cell C-1)               */
    .set F_FC,     96        /* flattening coefficient                */
    .set F_TMP0,  104
    .set F_PSHK,  112        /* shock flag of cell C-1                */
    .set F_SL,    120
    .set F_SR,    128
    .set F_QSTAR, 136
    .set F_PSTAR, 144
    .set F_NL,    152
    .set F_NR,    160

    .set F_QP,    192        /* 7 doubles: q+ of current cell         */
    .set F_QM,    256        /* 7 doubles: q- of current cell         */
    .set F_PREV,  320        /* 7 doubles: q+ of cell C-1             */
    .set F_VL,    384        /* 7 doubles                             */
    .set F_VR,    448        /* 7 doubles                             */
    .set F_FL,    512        /* 5 doubles                             */
    .set F_FR,    576
    .set F_UL,    640
    .set F_UR,    704
    .set F_USL,   768
    .set F_USR,   832
    .set F_RES,   896        /* 5 doubles: Riemann flux               */

    .set FRAMESZ, 1536

ni_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $FRAMESZ, %rsp
    andq  $-16, %rsp              /* align scratch block             */
    movq  %rsp, %rbx              /* %rbx = scratch base             */

    movq  %rdi, F_N(%rbx)
    movsd %xmm0, F_TINY(%rbx)
    movsd %xmm1, F_SDENS(%rbx)
    movsd %xmm2, F_SPRES(%rbx)
    movsd %xmm3, F_CVISC(%rbx)
    movq  %rcx, F_HYB(%rbx)
    movq  %rdx, F_SHOCK(%rbx)
    movq  %r8,  F_FLUX(%rbx)
    movq  %rsi, F_QBASE(%rbx)

    /* initialise "previous cell" slots to harmless values */
    movq  %rsi, F_PPTR(%rbx)
    movq  $0,   F_PSHK(%rbx)
    xorpd %xmm0, %xmm0
    xorl  %eax, %eax
.Linitprev:
    movsd %xmm0, F_PREV(%rbx,%rax,8)
    incq  %rax
    cmpq  $7, %rax
    jb    .Linitprev

    movq  $-1, %rax
    movq  %rax, F_IDX(%rbx)

/* =============== loop over cells C = -1 .. n ====================== */
.Lcellloop:
    movq  F_IDX(%rbx), %rax
    imulq $56, %rax, %rax
    addq  F_QBASE(%rbx), %rax
    addq  $168, %rax              /* &q[7*(C+3)] */
    movq  %rax, F_CPTR(%rbx)
    movq  %rax, %r12

/* ---------------- flattening coefficient f_C ---------------------- */
    movsd 88(%r12), %xmm0         /* p_{C+1} */
    subsd -24(%r12), %xmm0        /* p_{C-1} */
    andpd .LCabs(%rip), %xmm0     /* dp */
    movapd %xmm0, %xmm7           /* keep dp */

    movsd 144(%r12), %xmm1        /* p_{C+2} */
    subsd -80(%r12), %xmm1        /* p_{C-2} */
    andpd .LCabs(%rip), %xmm1
    maxsd .LCeta(%rip), %xmm1
    divsd %xmm1, %xmm0            /* b_C */

    movsd .LC085(%rip), %xmm2
    subsd %xmm0, %xmm2
    divsd .LC010(%rip), %xmm2
    minsd .LCone(%rip), %xmm2
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2            /* a_C */

    movsd 40(%r12), %xmm4         /* gamma_C */
    mulsd 32(%r12), %xmm4         /* * p_C */
    movapd %xmm7, %xmm5
    divsd %xmm4, %xmm5            /* Z_C */

    movsd .LCone(%rip), %xmm6     /* default f_C = 1 */
    movsd 64(%r12), %xmm1         /* u_{C+1} */
    comisd 8(%r12), %xmm1         /* u_{C+1} < u_C ? */
    jae   .Lflatdone
    movsd .LC075(%rip), %xmm6
    subsd %xmm5, %xmm6
    divsd .LC050(%rip), %xmm6
    minsd .LCone(%rip), %xmm6
    maxsd %xmm2, %xmm6
.Lflatdone:
    movsd %xmm6, F_FC(%rbx)

/* ---------------- WENO reconstruction, 7 variables ---------------- */
    xorl  %r13d, %r13d
.Lvarloop:
    leaq  (%r12,%r13,8), %r14

    movsd -112(%r14), %xmm8       /* q_{-2} */
    movsd -56(%r14),  %xmm9       /* q_{-1} */
    movsd (%r14),     %xmm10      /* q_0    */
    movsd 56(%r14),   %xmm11      /* q_{+1} */
    movsd 112(%r14),  %xmm12      /* q_{+2} */

    /* beta1 */
    movapd %xmm9, %xmm1
    addsd  %xmm1, %xmm1
    movapd %xmm8, %xmm0
    subsd  %xmm1, %xmm0
    addsd  %xmm10, %xmm0
    mulsd  %xmm0, %xmm0
    mulsd  .LC1312(%rip), %xmm0
    movapd %xmm9, %xmm2
    mulsd  .LC4(%rip), %xmm2
    movapd %xmm8, %xmm1
    subsd  %xmm2, %xmm1
    movapd %xmm10, %xmm2
    mulsd  .LC3(%rip), %xmm2
    addsd  %xmm2, %xmm1
    mulsd  %xmm1, %xmm1
    mulsd  .LC025(%rip), %xmm1
    addsd  %xmm1, %xmm0
    movapd %xmm0, %xmm13          /* beta1 */

    /* beta2 */
    movapd %xmm10, %xmm1
    addsd  %xmm1, %xmm1
    movapd %xmm9, %xmm0
    subsd  %xmm1, %xmm0
    addsd  %xmm11, %xmm0
    mulsd  %xmm0, %xmm0
    mulsd  .LC1312(%rip), %xmm0
    movapd %xmm9, %xmm1
    subsd  %xmm11, %xmm1
    mulsd  %xmm1, %xmm1
    mulsd  .LC025(%rip), %xmm1
    addsd  %xmm1, %xmm0
    movapd %xmm0, %xmm14          /* beta2 */

    /* beta3 */
    movapd %xmm11, %xmm1
    addsd  %xmm1, %xmm1
    movapd %xmm10, %xmm0
    subsd  %xmm1, %xmm0
    addsd  %xmm12, %xmm0
    mulsd  %xmm0, %xmm0
    mulsd  .LC1312(%rip), %xmm0
    movapd %xmm10, %xmm1
    mulsd  .LC3(%rip), %xmm1
    movapd %xmm11, %xmm2
    mulsd  .LC4(%rip), %xmm2
    subsd  %xmm2, %xmm1
    addsd  %xmm12, %xmm1
    mulsd  %xmm1, %xmm1
    mulsd  .LC025(%rip), %xmm1
    addsd  %xmm1, %xmm0
    movapd %xmm0, %xmm15          /* beta3 */

    /* tau5 = |beta1 - beta3| ; r_k = 1 + tau5/(beta_k + 1e-36) */
    movapd %xmm13, %xmm0
    subsd  %xmm15, %xmm0
    andpd  .LCabs(%rip), %xmm0    /* tau5 */

    movsd  .LCeps(%rip), %xmm1
    movapd %xmm13, %xmm2
    addsd  %xmm1, %xmm2
    movapd %xmm0, %xmm3
    divsd  %xmm2, %xmm3
    addsd  .LCone(%rip), %xmm3    /* r1 */
    movapd %xmm14, %xmm2
    addsd  %xmm1, %xmm2
    movapd %xmm0, %xmm4
    divsd  %xmm2, %xmm4
    addsd  .LCone(%rip), %xmm4    /* r2 */
    movapd %xmm15, %xmm2
    addsd  %xmm1, %xmm2
    movapd %xmm0, %xmm5
    divsd  %xmm2, %xmm5
    addsd  .LCone(%rip), %xmm5    /* r3 */

    /* ---- plus side: g = (0.1, 0.6, 0.3) ---- */
    movapd %xmm3, %xmm13
    mulsd  .LC01(%rip), %xmm13
    movapd %xmm4, %xmm14
    mulsd  .LC06(%rip), %xmm14
    movapd %xmm5, %xmm15
    mulsd  .LC03(%rip), %xmm15
    movapd %xmm13, %xmm6
    addsd  %xmm14, %xmm6
    addsd  %xmm15, %xmm6
    divsd  %xmm6, %xmm13
    divsd  %xmm6, %xmm14
    divsd  %xmm6, %xmm15

    /* P1 = 1/3 q-2 - 7/6 q-1 + 11/6 q0 */
    movapd %xmm8, %xmm7
    mulsd  .LC1_3(%rip), %xmm7
    movapd %xmm9, %xmm6
    mulsd  .LC7_6(%rip), %xmm6
    subsd  %xmm6, %xmm7
    movapd %xmm10, %xmm6
    mulsd  .LC11_6(%rip), %xmm6
    addsd  %xmm6, %xmm7
    mulsd  %xmm13, %xmm7
    /* P2 = -1/6 q-1 + 5/6 q0 + 1/3 q1 */
    movapd %xmm9, %xmm6
    mulsd  .LCm1_6(%rip), %xmm6
    movapd %xmm10, %xmm1
    mulsd  .LC5_6(%rip), %xmm1
    addsd  %xmm1, %xmm6
    movapd %xmm11, %xmm1
    mulsd  .LC1_3(%rip), %xmm1
    addsd  %xmm1, %xmm6
    mulsd  %xmm14, %xmm6
    addsd  %xmm6, %xmm7
    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movapd %xmm10, %xmm6
    mulsd  .LC1_3(%rip), %xmm6
    movapd %xmm11, %xmm1
    mulsd  .LC5_6(%rip), %xmm1
    addsd  %xmm1, %xmm6
    movapd %xmm12, %xmm1
    mulsd  .LCm1_6(%rip), %xmm1
    addsd  %xmm1, %xmm6
    mulsd  %xmm15, %xmm6
    addsd  %xmm6, %xmm7

    movsd  F_FC(%rbx), %xmm1
    mulsd  %xmm1, %xmm7
    movsd  .LCone(%rip), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm10, %xmm2
    addsd  %xmm2, %xmm7           /* q+ */
    movsd  %xmm7, F_TMP0(%rbx)

    /* ---- minus side: g = (0.3, 0.6, 0.1) ---- */
    movapd %xmm3, %xmm13
    mulsd  .LC03(%rip), %xmm13
    movapd %xmm4, %xmm14
    mulsd  .LC06(%rip), %xmm14
    movapd %xmm5, %xmm15
    mulsd  .LC01(%rip), %xmm15
    movapd %xmm13, %xmm6
    addsd  %xmm14, %xmm6
    addsd  %xmm15, %xmm6
    divsd  %xmm6, %xmm13
    divsd  %xmm6, %xmm14
    divsd  %xmm6, %xmm15

    /* M1 = -1/6 q-2 + 5/6 q-1 + 1/3 q0 */
    movapd %xmm8, %xmm7
    mulsd  .LCm1_6(%rip), %xmm7
    movapd %xmm9, %xmm6
    mulsd  .LC5_6(%rip), %xmm6
    addsd  %xmm6, %xmm7
    movapd %xmm10, %xmm6
    mulsd  .LC1_3(%rip), %xmm6
    addsd  %xmm6, %xmm7
    mulsd  %xmm13, %xmm7
    /* M2 = 1/3 q-1 + 5/6 q0 - 1/6 q1 */
    movapd %xmm9, %xmm6
    mulsd  .LC1_3(%rip), %xmm6
    movapd %xmm10, %xmm1
    mulsd  .LC5_6(%rip), %xmm1
    addsd  %xmm1, %xmm6
    movapd %xmm11, %xmm1
    mulsd  .LCm1_6(%rip), %xmm1
    addsd  %xmm1, %xmm6
    mulsd  %xmm14, %xmm6
    addsd  %xmm6, %xmm7
    /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
    movapd %xmm10, %xmm6
    mulsd  .LC11_6(%rip), %xmm6
    movapd %xmm11, %xmm1
    mulsd  .LC7_6(%rip), %xmm1
    subsd  %xmm1, %xmm6
    movapd %xmm12, %xmm1
    mulsd  .LC1_3(%rip), %xmm1
    addsd  %xmm1, %xmm6
    mulsd  %xmm15, %xmm6
    addsd  %xmm6, %xmm7

    movsd  F_FC(%rbx), %xmm1
    mulsd  %xmm1, %xmm7
    movsd  .LCone(%rip), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm10, %xmm2
    addsd  %xmm2, %xmm7           /* q- */

    /* monotonicity: (q+ - q0)(q0 - q-) <= 0 -> both q0 */
    movsd  F_TMP0(%rbx), %xmm3    /* q+ */
    movapd %xmm3, %xmm0
    subsd  %xmm10, %xmm0
    movapd %xmm10, %xmm1
    subsd  %xmm7, %xmm1
    mulsd  %xmm1, %xmm0
    xorpd  %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja     .Lmonok
    movapd %xmm10, %xmm3
    movapd %xmm10, %xmm7
.Lmonok:
    leaq   F_QP(%rbx), %rax
    movsd  %xmm3, (%rax,%r13,8)
    leaq   F_QM(%rbx), %rax
    movsd  %xmm7, (%rax,%r13,8)

    incq   %r13
    cmpq   $7, %r13
    jb     .Lvarloop

/* ---------------- face flux at f = C (only for C >= 0) ------------ */
    movq   F_IDX(%rbx), %rax
    testq  %rax, %rax
    js     .Lnoface

    /* V_L = q+ of cell C-1 (PREV), V_R = q- of cell C */
    xorl   %eax, %eax
.Lcpv:
    leaq   F_PREV(%rbx), %rcx
    movsd  (%rcx,%rax,8), %xmm0
    leaq   F_VL(%rbx), %rcx
    movsd  %xmm0, (%rcx,%rax,8)
    leaq   F_QM(%rbx), %rcx
    movsd  (%rcx,%rax,8), %xmm0
    leaq   F_VR(%rbx), %rcx
    movsd  %xmm0, (%rcx,%rax,8)
    incq   %rax
    cmpq   $7, %rax
    jb     .Lcpv

    /* floors */
    movsd  F_SDENS(%rbx), %xmm0
    movsd  F_VL(%rbx), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, F_VL(%rbx)
    movsd  F_VR(%rbx), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, F_VR(%rbx)
    movsd  F_SPRES(%rbx), %xmm0
    movsd  F_VL+32(%rbx), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, F_VL+32(%rbx)
    movsd  F_VR+32(%rbx), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, F_VR+32(%rbx)

    /* zero-flux test: 0 < x < tiny for rho or p on either side */
    movsd  F_TINY(%rbx), %xmm15
    xorpd  %xmm14, %xmm14
    xorl   %r13d, %r13d

    movsd  F_VL(%rbx), %xmm0
    comisd %xmm14, %xmm0
    jbe    .Lt1
    comisd %xmm0, %xmm15
    jbe    .Lt1
    movl   $1, %r13d
.Lt1:
    movsd  F_VL+32(%rbx), %xmm0
    comisd %xmm14, %xmm0
    jbe    .Lt2
    comisd %xmm0, %xmm15
    jbe    .Lt2
    movl   $1, %r13d
.Lt2:
    movsd  F_VR(%rbx), %xmm0
    comisd %xmm14, %xmm0
    jbe    .Lt3
    comisd %xmm0, %xmm15
    jbe    .Lt3
    movl   $1, %r13d
.Lt3:
    movsd  F_VR+32(%rbx), %xmm0
    comisd %xmm14, %xmm0
    jbe    .Lt4
    comisd %xmm0, %xmm15
    jbe    .Lt4
    movl   $1, %r13d
.Lt4:
    testl  %r13d, %r13d
    jnz    .Lzeroflux

    /* sound speeds, signal speeds */
    movsd  F_VL+40(%rbx), %xmm0
    mulsd  F_VL+32(%rbx), %xmm0
    divsd  F_VL(%rbx), %xmm0
    sqrtsd %xmm0, %xmm0           /* cL */
    movsd  F_VR+40(%rbx), %xmm1
    mulsd  F_VR+32(%rbx), %xmm1
    divsd  F_VR(%rbx), %xmm1
    sqrtsd %xmm1, %xmm1           /* cR */

    movsd  F_VL+8(%rbx), %xmm2    /* uL */
    movsd  F_VR+8(%rbx), %xmm3    /* uR */
    movapd %xmm2, %xmm4
    subsd  %xmm0, %xmm4
    movapd %xmm3, %xmm5
    subsd  %xmm1, %xmm5
    minsd  %xmm5, %xmm4
    movsd  %xmm4, F_SL(%rbx)
    movapd %xmm2, %xmm6
    addsd  %xmm0, %xmm6
    movapd %xmm3, %xmm7
    addsd  %xmm1, %xmm7
    maxsd  %xmm7, %xmm6
    movsd  %xmm6, F_SR(%rbx)

    /* U_L, F_L */
    movsd  F_VL(%rbx),    %xmm8
    movsd  F_VL+8(%rbx),  %xmm9
    movsd  F_VL+16(%rbx), %xmm10
    movsd  F_VL+24(%rbx), %xmm11
    movsd  F_VL+32(%rbx), %xmm12
    movapd %xmm9, %xmm0
    mulsd  %xmm0, %xmm0
    movapd %xmm10, %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movapd %xmm11, %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  %xmm8, %xmm0
    mulsd  .LC05(%rip), %xmm0
    addsd  F_VL+48(%rbx), %xmm0   /* E_L */
    movsd  %xmm8, F_UL(%rbx)
    movapd %xmm8, %xmm1
    mulsd  %xmm9, %xmm1           /* rho u */
    movsd  %xmm1, F_UL+8(%rbx)
    movapd %xmm8, %xmm2
    mulsd  %xmm10, %xmm2
    movsd  %xmm2, F_UL+16(%rbx)
    movapd %xmm8, %xmm2
    mulsd  %xmm11, %xmm2
    movsd  %xmm2, F_UL+24(%rbx)
    movsd  %xmm0, F_UL+32(%rbx)
    movsd  %xmm1, F_FL(%rbx)
    movapd %xmm1, %xmm4
    mulsd  %xmm9, %xmm4
    addsd  %xmm12, %xmm4
    movsd  %xmm4, F_FL+8(%rbx)
    movapd %xmm1, %xmm4
    mulsd  %xmm10, %xmm4
    movsd  %xmm4, F_FL+16(%rbx)
    movapd %xmm1, %xmm4
    mulsd  %xmm11, %xmm4
    movsd  %xmm4, F_FL+24(%rbx)
    movapd %xmm0, %xmm4
    addsd  %xmm12, %xmm4
    mulsd  %xmm9, %xmm4
    movsd  %xmm4, F_FL+32(%rbx)

    /* U_R, F_R */
    movsd  F_VR(%rbx),    %xmm8
    movsd  F_VR+8(%rbx),  %xmm9
    movsd  F_VR+16(%rbx), %xmm10
    movsd  F_VR+24(%rbx), %xmm11
    movsd  F_VR+32(%rbx), %xmm12
    movapd %xmm9, %xmm0
    mulsd  %xmm0, %xmm0
    movapd %xmm10, %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movapd %xmm11, %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  %xmm8, %xmm0
    mulsd  .LC05(%rip), %xmm0
    addsd  F_VR+48(%rbx), %xmm0   /* E_R */
    movsd  %xmm8, F_UR(%rbx)
    movapd %xmm8, %xmm1
    mulsd  %xmm9, %xmm1
    movsd  %xmm1, F_UR+8(%rbx)
    movapd %xmm8, %xmm2
    mulsd  %xmm10, %xmm2
    movsd  %xmm2, F_UR+16(%rbx)
    movapd %xmm8, %xmm2
    mulsd  %xmm11, %xmm2
    movsd  %xmm2, F_UR+24(%rbx)
    movsd  %xmm0, F_UR+32(%rbx)
    movsd  %xmm1, F_FR(%rbx)
    movapd %xmm1, %xmm4
    mulsd  %xmm9, %xmm4
    addsd  %xmm12, %xmm4
    movsd  %xmm4, F_FR+8(%rbx)
    movapd %xmm1, %xmm4
    mulsd  %xmm10, %xmm4
    movsd  %xmm4, F_FR+16(%rbx)
    movapd %xmm1, %xmm4
    mulsd  %xmm11, %xmm4
    movsd  %xmm4, F_FR+24(%rbx)
    movapd %xmm0, %xmm4
    addsd  %xmm12, %xmm4
    mulsd  %xmm9, %xmm4
    movsd  %xmm4, F_FR+32(%rbx)

    /* hybrid && (shock_A || shock_B) -> HLLE */
    movq   F_HYB(%rbx), %rax
    testq  %rax, %rax
    jz     .Lhllc
    movq   F_PSHK(%rbx), %rax     /* cell A = C-1 */
    testq  %rax, %rax
    jnz    .Lhlle
    movq   F_SHOCK(%rbx), %rax
    movq   F_IDX(%rbx), %rcx
    incq   %rcx                   /* shock[C+1] <-> cell B = C */
    movq   (%rax,%rcx,8), %rax
    testq  %rax, %rax
    jnz    .Lhlle

/* ------------------------- HLLC ------------------------- */
.Lhllc:
    movsd  F_SL(%rbx), %xmm4
    movsd  F_SR(%rbx), %xmm6
    movsd  F_VL+8(%rbx), %xmm2    /* uL */
    movsd  F_VR+8(%rbx), %xmm3    /* uR */
    movapd %xmm4, %xmm0
    subsd  %xmm2, %xmm0           /* NL */
    movapd %xmm6, %xmm1
    subsd  %xmm3, %xmm1           /* NR */
    movsd  %xmm0, F_NL(%rbx)
    movsd  %xmm1, F_NR(%rbx)

    movsd  F_VR(%rbx), %xmm5
    mulsd  %xmm1, %xmm5           /* rhoR*NR */
    movsd  F_VL(%rbx), %xmm9
    mulsd  %xmm0, %xmm9           /* rhoL*NL */
    movapd %xmm5, %xmm10
    mulsd  %xmm3, %xmm10
    movapd %xmm9, %xmm11
    mulsd  %xmm2, %xmm11
    subsd  %xmm11, %xmm10
    addsd  F_VL+32(%rbx), %xmm10
    subsd  F_VR+32(%rbx), %xmm10
    movapd %xmm5, %xmm12
    subsd  %xmm9, %xmm12
    divsd  %xmm12, %xmm10         /* q* */
    movsd  %xmm10, F_QSTAR(%rbx)

    /* p* = rhoL NL (q* - uL) + pL */
    movapd %xmm10, %xmm0
    subsd  %xmm2, %xmm0
    mulsd  %xmm9, %xmm0
    addsd  F_VL+32(%rbx), %xmm0
    movsd  %xmm0, F_PSTAR(%rbx)

    /* U*_L */
    movsd  F_QSTAR(%rbx), %xmm15
    movsd  F_SL(%rbx), %xmm2
    subsd  %xmm15, %xmm2          /* DL */
    movsd  F_NL(%rbx), %xmm3
    movsd  F_VL(%rbx), %xmm5
    mulsd  %xmm3, %xmm5
    divsd  %xmm2, %xmm5           /* rhoL NL / DL */
    movsd  %xmm5, F_USL(%rbx)
    movapd %xmm5, %xmm7
    mulsd  %xmm15, %xmm7
    movsd  %xmm7, F_USL+8(%rbx)
    movapd %xmm5, %xmm7
    mulsd  F_VL+16(%rbx), %xmm7
    movsd  %xmm7, F_USL+16(%rbx)
    movapd %xmm5, %xmm7
    mulsd  F_VL+24(%rbx), %xmm7
    movsd  %xmm7, F_USL+24(%rbx)
    movsd  F_UL+32(%rbx), %xmm7
    mulsd  %xmm3, %xmm7           /* E_L NL */
    movsd  F_PSTAR(%rbx), %xmm8
    mulsd  %xmm15, %xmm8
    addsd  %xmm8, %xmm7
    movsd  F_VL+32(%rbx), %xmm8
    mulsd  F_VL+8(%rbx), %xmm8
    subsd  %xmm8, %xmm7
    divsd  %xmm2, %xmm7
    movsd  %xmm7, F_USL+32(%rbx)

    /* U*_R */
    movsd  F_SR(%rbx), %xmm2
    subsd  %xmm15, %xmm2          /* DR */
    movsd  F_NR(%rbx), %xmm3
    movsd  F_VR(%rbx), %xmm5
    mulsd  %xmm3, %xmm5
    divsd  %xmm2, %xmm5
    movsd  %xmm5, F_USR(%rbx)
    movapd %xmm5, %xmm7
    mulsd  %xmm15, %xmm7
    movsd  %xmm7, F_USR+8(%rbx)
    movapd %xmm5, %xmm7
    mulsd  F_VR+16(%rbx), %xmm7
    movsd  %xmm7, F_USR+16(%rbx)
    movapd %xmm5, %xmm7
    mulsd  F_VR+24(%rbx), %xmm7
    movsd  %xmm7, F_USR+24(%rbx)
    movsd  F_UR+32(%rbx), %xmm7
    mulsd  %xmm3, %xmm7
    movsd  F_PSTAR(%rbx), %xmm8
    mulsd  %xmm15, %xmm8
    addsd  %xmm8, %xmm7
    movsd  F_VR+32(%rbx), %xmm8
    mulsd  F_VR+8(%rbx), %xmm8
    subsd  %xmm8, %xmm7
    divsd  %xmm2, %xmm7
    movsd  %xmm7, F_USR+32(%rbx)

    /* branch selection */
    xorpd  %xmm0, %xmm0
    movsd  F_SL(%rbx), %xmm1
    comisd %xmm0, %xmm1
    jae    .Lres_FL               /* SL >= 0 */
    xorpd  %xmm0, %xmm0
    comisd %xmm0, %xmm15
    jae    .Lres_FLstar           /* q* >= 0 */
    xorpd  %xmm0, %xmm0
    movsd  F_SR(%rbx), %xmm1
    comisd %xmm0, %xmm1
    jae    .Lres_FRstar           /* SR >= 0 */
    jmp    .Lres_FR

.Lres_FL:
    xorl   %eax, %eax
.LcFL:
    movsd  F_FL(%rbx,%rax,8), %xmm0
    movsd  %xmm0, F_RES(%rbx,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcFL
    jmp    .Lhaveflux

.Lres_FR:
    xorl   %eax, %eax
.LcFR:
    movsd  F_FR(%rbx,%rax,8), %xmm0
    movsd  %xmm0, F_RES(%rbx,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcFR
    jmp    .Lhaveflux

.Lres_FLstar:
    movsd  F_SL(%rbx), %xmm3
    xorl   %eax, %eax
.LcFLs:
    movsd  F_USL(%rbx,%rax,8), %xmm0
    subsd  F_UL(%rbx,%rax,8), %xmm0
    mulsd  %xmm3, %xmm0
    addsd  F_FL(%rbx,%rax,8), %xmm0
    movsd  %xmm0, F_RES(%rbx,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcFLs
    jmp    .Lhaveflux

.Lres_FRstar:
    movsd  F_SR(%rbx), %xmm3
    xorl   %eax, %eax
.LcFRs:
    movsd  F_USR(%rbx,%rax,8), %xmm0
    subsd  F_UR(%rbx,%rax,8), %xmm0
    mulsd  %xmm3, %xmm0
    addsd  F_FR(%rbx,%rax,8), %xmm0
    movsd  %xmm0, F_RES(%rbx,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcFRs
    jmp    .Lhaveflux

/* ------------------------- HLLE ------------------------- */
.Lhlle:
    xorpd  %xmm0, %xmm0
    movsd  F_SL(%rbx), %xmm1
    comisd %xmm0, %xmm1
    ja     .Lres_FL               /* SL > 0 */
    xorpd  %xmm0, %xmm0
    movsd  F_SR(%rbx), %xmm1
    comisd %xmm1, %xmm0
    ja     .Lres_FR               /* SR < 0 */
    movsd  F_SL(%rbx), %xmm3
    movsd  F_SR(%rbx), %xmm4
    movapd %xmm4, %xmm5
    subsd  %xmm3, %xmm5           /* SR - SL */
    movapd %xmm4, %xmm6
    mulsd  %xmm3, %xmm6           /* SR*SL */
    xorl   %eax, %eax
.LcHL:
    movsd  F_FL(%rbx,%rax,8), %xmm0
    mulsd  %xmm4, %xmm0
    movsd  F_FR(%rbx,%rax,8), %xmm1
    mulsd  %xmm3, %xmm1
    subsd  %xmm1, %xmm0
    movsd  F_UR(%rbx,%rax,8), %xmm2
    subsd  F_UL(%rbx,%rax,8), %xmm2
    mulsd  %xmm6, %xmm2
    addsd  %xmm2, %xmm0
    divsd  %xmm5, %xmm0
    movsd  %xmm0, F_RES(%rbx,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcHL
    jmp    .Lhaveflux

/* ---------------- zero Riemann flux ---------------- */
.Lzeroflux:
    xorpd  %xmm0, %xmm0
    movsd  %xmm0, F_RES(%rbx)
    movsd  %xmm0, F_RES+8(%rbx)
    movsd  %xmm0, F_RES+16(%rbx)
    movsd  %xmm0, F_RES+24(%rbx)
    movsd  %xmm0, F_RES+32(%rbx)

/* ---------------- artificial viscosity + store ---------------- */
.Lhaveflux:
    movq   F_PPTR(%rbx), %r14     /* cell A = C-1 */
    movq   F_CPTR(%rbx), %r15     /* cell B = C   */

    movsd  8(%r14), %xmm13
    subsd  8(%r15), %xmm13        /* u_A - u_B */
    xorpd  %xmm0, %xmm0
    maxsd  %xmm0, %xmm13
    mulsd  F_CVISC(%rbx), %xmm13  /* nu */

    /* cell A conserved subset */
    movsd  0(%r14),  %xmm8
    movsd  8(%r14),  %xmm9
    movsd  16(%r14), %xmm10
    movsd  24(%r14), %xmm11
    movapd %xmm9, %xmm0
    mulsd  %xmm0, %xmm0
    movapd %xmm10, %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movapd %xmm11, %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  %xmm8, %xmm0
    mulsd  .LC05(%rip), %xmm0
    addsd  48(%r14), %xmm0        /* E^v_A */
    movapd %xmm0, %xmm12
    movapd %xmm8, %xmm14
    mulsd  %xmm9, %xmm14          /* rhoA uA */

    /* cell B conserved subset */
    movsd  0(%r15),  %xmm1
    movsd  8(%r15),  %xmm2
    movsd  16(%r15), %xmm3
    movsd  24(%r15), %xmm4
    movapd %xmm2, %xmm0
    mulsd  %xmm0, %xmm0
    movapd %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm0
    movapd %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm0
    mulsd  %xmm1, %xmm0
    mulsd  .LC05(%rip), %xmm0
    addsd  48(%r15), %xmm0        /* E^v_B */

    movapd %xmm8, %xmm5
    subsd  %xmm1, %xmm5
    mulsd  %xmm13, %xmm5          /* nu (rhoA - rhoB) */
    mulsd  %xmm2, %xmm1           /* rhoB uB */
    movapd %xmm14, %xmm7
    subsd  %xmm1, %xmm7
    mulsd  %xmm13, %xmm7          /* nu (momA - momB) */
    movapd %xmm12, %xmm6
    subsd  %xmm0, %xmm6
    mulsd  %xmm13, %xmm6          /* nu (EA - EB) */

    movsd  F_RES(%rbx),    %xmm0
    addsd  %xmm5, %xmm0
    movsd  F_RES+8(%rbx),  %xmm1
    addsd  %xmm7, %xmm1
    movsd  F_RES+16(%rbx), %xmm2
    movsd  F_RES+24(%rbx), %xmm3
    movsd  F_RES+32(%rbx), %xmm4
    addsd  %xmm6, %xmm4

    movq   F_FLUX(%rbx), %rax
    movq   F_IDX(%rbx), %rcx
    leaq   (%rcx,%rcx,4), %rcx    /* 5*C */
    leaq   (%rax,%rcx,8), %rax
    movsd  %xmm0, 0(%rax)
    movsd  %xmm1, 8(%rax)
    movsd  %xmm2, 16(%rax)
    movsd  %xmm3, 24(%rax)
    movsd  %xmm4, 32(%rax)

.Lnoface:
/* ---------------- shift current state into "previous" ------------- */
    xorl   %eax, %eax
.Lshift:
    leaq   F_QP(%rbx), %rcx
    movsd  (%rcx,%rax,8), %xmm0
    leaq   F_PREV(%rbx), %rcx
    movsd  %xmm0, (%rcx,%rax,8)
    incq   %rax
    cmpq   $7, %rax
    jb     .Lshift

    movq   F_SHOCK(%rbx), %rax
    movq   F_IDX(%rbx), %rcx
    incq   %rcx                   /* shock[C+1] = flag of cell C */
    movq   (%rax,%rcx,8), %rax
    movq   %rax, F_PSHK(%rbx)

    movq   F_CPTR(%rbx), %rax
    movq   %rax, F_PPTR(%rbx)

    movq   F_IDX(%rbx), %rax
    incq   %rax
    movq   %rax, F_IDX(%rbx)
    cmpq   F_N(%rbx), %rax
    jle    .Lcellloop

    leaq   -48(%rbp), %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret
    .size ni_faceflux,.-ni_faceflux

    .section .rodata
    .align 16
.LCabs:   .quad 0x7fffffffffffffff
          .quad 0x7fffffffffffffff
    .align 8
.LCeta:   .double 1e-99
.LCeps:   .double 1e-36
.LCone:   .double 1.0
.LC05:    .double 0.5
.LC025:   .double 0.25
.LC085:   .double 0.85
.LC075:   .double 0.75
.LC010:   .double 0.1
.LC050:   .double 0.5
.LC3:     .double 3.0
.LC4:     .double 4.0
.LC1312:  .double 1.0833333333333333
.LC01:    .double 0.1
.LC06:    .double 0.6
.LC03:    .double 0.3
.LC1_3:   .double 0.3333333333333333
.LC7_6:   .double 1.1666666666666667
.LC11_6:  .double 1.8333333333333333
.LCm1_6:  .double -0.16666666666666666
.LC5_6:   .double 0.8333333333333334

    .section .note.GNU-stack,"",@progbits
