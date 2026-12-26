/* ni_faceflux - WENO reconstruction + HLLC/HLLE Riemann flux, x86-64 SysV */

    .text
    .globl ni_faceflux
    .type  ni_faceflux,@function

#define S_N        -8
#define S_TINY     -16
#define S_SDENS    -24
#define S_SPRES    -32
#define S_CVISC    -40
#define S_HYB      -48
#define S_SHOCK    -56
#define S_FLUX     -64
#define S_QBASE    -72
#define S_IDX      -80
#define S_CPTR     -88
#define S_FC       -96
#define S_TMP0     -104
#define S_TMP1     -112
#define S_SL       -120
#define S_SR       -128
#define S_QSTAR    -136
#define S_PSTAR    -144
#define S_NL       -152
#define S_NR       -160

#define S_QP       -224      /* 7 doubles */
#define S_QM       -288      /* 7 doubles */
#define S_PREV     -352      /* 7 doubles: q+ of cell C-1 */
#define S_PSHK     -360
#define S_PPTR     -368

#define S_VL       -432      /* 7 doubles */
#define S_VR       -496      /* 7 doubles */
#define S_FL       -560      /* 5 doubles */
#define S_FR       -624
#define S_UL       -688
#define S_UR       -752
#define S_USL      -816
#define S_USR      -880
#define S_RES      -944      /* 5 doubles: final Riemann flux */

#define FRAMESZ    1024

ni_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $FRAMESZ, %rsp

    /* rdi=n rsi=q rdx=shock rcx=hybrid r8=flux
       xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc */
    movq  %rdi, S_N(%rbp)
    movsd %xmm0, S_TINY(%rbp)
    movsd %xmm1, S_SDENS(%rbp)
    movsd %xmm2, S_SPRES(%rbp)
    movsd %xmm3, S_CVISC(%rbp)
    movq  %rcx, S_HYB(%rbp)
    movq  %rdx, S_SHOCK(%rbp)
    movq  %r8,  S_FLUX(%rbp)
    movq  %rsi, S_QBASE(%rbp)

    movq  $-1, %rbx                 /* cell index C = -1 .. n */

.Lcellloop:
    movq  %rbx, S_IDX(%rbp)
    imulq $56, %rbx, %rax
    addq  S_QBASE(%rbp), %rax
    addq  $168, %rax                /* &q[7*(C+3)] */
    movq  %rax, S_CPTR(%rbp)
    movq  %rax, %r12

/* ---------------- flattening coefficient f_C ---------------- */
    movsd 88(%r12), %xmm0           /* p_{C+1} = 32+56  */
    subsd -24(%r12), %xmm0          /* p_{C-1} = 32-56  */
    andpd .LCabs(%rip), %xmm0       /* dp */
    movapd %xmm0, %xmm7             /* save dp */

    movsd 144(%r12), %xmm1          /* p_{C+2} = 32+112 */
    subsd -80(%r12), %xmm1          /* p_{C-2} = 32-112 */
    andpd .LCabs(%rip), %xmm1
    maxsd .LCeta(%rip), %xmm1
    divsd %xmm1, %xmm0              /* b_C */

    movsd .LC085(%rip), %xmm2
    subsd %xmm0, %xmm2
    divsd .LC010(%rip), %xmm2       /* /(0.85-0.75) */
    minsd .LCone(%rip), %xmm2
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2              /* a_C */

    movsd 40(%r12), %xmm4           /* gamma_C */
    mulsd 32(%r12), %xmm4           /* * p_C   */
    movapd %xmm7, %xmm5
    divsd %xmm4, %xmm5              /* Z_C */

    movsd .LCone(%rip), %xmm6       /* default f_C = 1 */
    movsd 64(%r12), %xmm1           /* u_{C+1} = 8+56 */
    comisd 8(%r12), %xmm1           /* u_{C+1} < u_C ? */
    jae   .Lflatdone
    movsd .LC075(%rip), %xmm6
    subsd %xmm5, %xmm6
    divsd .LC050(%rip), %xmm6       /* /(0.75-0.25) */
    minsd .LCone(%rip), %xmm6
    maxsd %xmm2, %xmm6
.Lflatdone:
    movsd %xmm6, S_FC(%rbp)

/* ---------------- WENO reconstruction, 7 variables ---------------- */
    xorl  %r13d, %r13d
.Lvarloop:
    leaq  (%r12,%r13,8), %r14

    movsd -112(%r14), %xmm8         /* q_{-2} */
    movsd -56(%r14),  %xmm9         /* q_{-1} */
    movsd (%r14),     %xmm10        /* q_0    */
    movsd 56(%r14),   %xmm11        /* q_{+1} */
    movsd 112(%r14),  %xmm12        /* q_{+2} */

    /* beta1 = 13/12 (q-2 - 2 q-1 + q0)^2 + 1/4 (q-2 - 4 q-1 + 3 q0)^2 */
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
    movapd %xmm0, %xmm13

    /* beta2 = 13/12 (q-1 - 2 q0 + q1)^2 + 1/4 (q-1 - q1)^2 */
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
    movapd %xmm0, %xmm14

    /* beta3 = 13/12 (q0 - 2 q1 + q2)^2 + 1/4 (3 q0 - 4 q1 + q2)^2 */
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
    movapd %xmm0, %xmm15

    /* tau5 and r_k = 1 + tau5/(beta_k + 1e-36) */
    movapd %xmm13, %xmm0
    subsd  %xmm15, %xmm0
    andpd  .LCabs(%rip), %xmm0      /* tau5 */

    movsd  .LCeps(%rip), %xmm1
    movapd %xmm13, %xmm2
    addsd  %xmm1, %xmm2
    movapd %xmm0, %xmm3
    divsd  %xmm2, %xmm3
    addsd  .LCone(%rip), %xmm3      /* r1 */
    movapd %xmm14, %xmm2
    addsd  %xmm1, %xmm2
    movapd %xmm0, %xmm4
    divsd  %xmm2, %xmm4
    addsd  .LCone(%rip), %xmm4      /* r2 */
    movapd %xmm15, %xmm2
    addsd  %xmm1, %xmm2
    movapd %xmm0, %xmm5
    divsd  %xmm2, %xmm5
    addsd  .LCone(%rip), %xmm5      /* r3 */

    /* ---- plus side ---- */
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

    movsd  S_FC(%rbp), %xmm1
    mulsd  %xmm1, %xmm7
    movsd  .LCone(%rip), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm10, %xmm2
    addsd  %xmm2, %xmm7             /* q+ */
    movsd  %xmm7, S_TMP0(%rbp)

    /* ---- minus side ---- */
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

    movsd  S_FC(%rbp), %xmm1
    mulsd  %xmm1, %xmm7
    movsd  .LCone(%rip), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm10, %xmm2
    addsd  %xmm2, %xmm7             /* q- in xmm7 */

    /* monotonicity check: (q+ - q0)(q0 - q-) <= 0  ->  both = q0 */
    movsd  S_TMP0(%rbp), %xmm3      /* q+ */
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
    movsd  %xmm3, S_QP(%rbp,%r13,8)
    movsd  %xmm7, S_QM(%rbp,%r13,8)

    incq   %r13
    cmpq   $7, %r13
    jb     .Lvarloop

/* ---------------- face flux at f = C (only for C >= 0) ------------- */
    movq   S_IDX(%rbp), %rbx
    testq  %rbx, %rbx
    js     .Lnoface

    xorl   %eax, %eax
.Lcpv:
    movsd  S_PREV(%rbp,%rax,8), %xmm0
    movsd  %xmm0, S_VL(%rbp,%rax,8)
    movsd  S_QM(%rbp,%rax,8), %xmm0
    movsd  %xmm0, S_VR(%rbp,%rax,8)
    incq   %rax
    cmpq   $7, %rax
    jb     .Lcpv

    /* density / pressure floors */
    movsd  S_SDENS(%rbp), %xmm0
    movsd  S_VL+0(%rbp), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, S_VL+0(%rbp)
    movsd  S_VR+0(%rbp), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, S_VR+0(%rbp)
    movsd  S_SPRES(%rbp), %xmm0
    movsd  S_VL+32(%rbp), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, S_VL+32(%rbp)
    movsd  S_VR+32(%rbp), %xmm1
    maxsd  %xmm0, %xmm1
    movsd  %xmm1, S_VR+32(%rbp)

    /* zero-flux test: (0 < x < tiny) for rho or p on either side */
    movsd  S_TINY(%rbp), %xmm15
    xorpd  %xmm14, %xmm14
    xorl   %r13d, %r13d

    movsd  S_VL+0(%rbp), %xmm0
    comisd %xmm14, %xmm0
    jbe    .Lt1
    comisd %xmm0, %xmm15
    jbe    .Lt1
    movl   $1, %r13d
.Lt1:
    movsd  S_VL+32(%rbp), %xmm0
    comisd %xmm14, %xmm0
    jbe    .Lt2
    comisd %xmm0, %xmm15
    jbe    .Lt2
    movl   $1, %r13d
.Lt2:
    movsd  S_VR+0(%rbp), %xmm0
    comisd %xmm14, %xmm0
    jbe    .Lt3
    comisd %xmm0, %xmm15
    jbe    .Lt3
    movl   $1, %r13d
.Lt3:
    movsd  S_VR+32(%rbp), %xmm0
    comisd %xmm14, %xmm0
    jbe    .Lt4
    comisd %xmm0, %xmm15
    jbe    .Lt4
    movl   $1, %r13d
.Lt4:
    testl  %r13d, %r13d
    jnz    .Lzeroflux

    /* sound speeds and signal speeds */
    movsd  S_VL+40(%rbp), %xmm0
    mulsd  S_VL+32(%rbp), %xmm0
    divsd  S_VL+0(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0             /* cL */
    movsd  S_VR+40(%rbp), %xmm1
    mulsd  S_VR+32(%rbp), %xmm1
    divsd  S_VR+0(%rbp), %xmm1
    sqrtsd %xmm1, %xmm1             /* cR */

    movsd  S_VL+8(%rbp), %xmm2      /* uL */
    movsd  S_VR+8(%rbp), %xmm3      /* uR */
    movapd %xmm2, %xmm4
    subsd  %xmm0, %xmm4
    movapd %xmm3, %xmm5
    subsd  %xmm1, %xmm5
    minsd  %xmm5, %xmm4
    movsd  %xmm4, S_SL(%rbp)
    movapd %xmm2, %xmm6
    addsd  %xmm0, %xmm6
    movapd %xmm3, %xmm7
    addsd  %xmm1, %xmm7
    maxsd  %xmm7, %xmm6
    movsd  %xmm6, S_SR(%rbp)

    /* U_L, F_L */
    movsd  S_VL+0(%rbp),  %xmm8
    movsd  S_VL+8(%rbp),  %xmm9
    movsd  S_VL+16(%rbp), %xmm10
    movsd  S_VL+24(%rbp), %xmm11
    movsd  S_VL+32(%rbp), %xmm12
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
    addsd  S_VL+48(%rbp), %xmm0     /* E_L */
    movsd  %xmm8, S_UL+0(%rbp)
    movapd %xmm8, %xmm1
    mulsd  %xmm9, %xmm1             /* rho u */
    movsd  %xmm1, S_UL+8(%rbp)
    movapd %xmm8, %xmm2
    mulsd  %xmm10, %xmm2
    movsd  %xmm2, S_UL+16(%rbp)
    movapd %xmm8, %xmm2
    mulsd  %xmm11, %xmm2
    movsd  %xmm2, S_UL+24(%rbp)
    movsd  %xmm0, S_UL+32(%rbp)
    movsd  %xmm1, S_FL+0(%rbp)
    movapd %xmm1, %xmm4
    mulsd  %xmm9, %xmm4
    addsd  %xmm12, %xmm4
    movsd  %xmm4, S_FL+8(%rbp)
    movapd %xmm1, %xmm4
    mulsd  %xmm10, %xmm4
    movsd  %xmm4, S_FL+16(%rbp)
    movapd %xmm1, %xmm4
    mulsd  %xmm11, %xmm4
    movsd  %xmm4, S_FL+24(%rbp)
    movapd %xmm0, %xmm4
    addsd  %xmm12, %xmm4
    mulsd  %xmm9, %xmm4
    movsd  %xmm4, S_FL+32(%rbp)

    /* U_R, F_R */
    movsd  S_VR+0(%rbp),  %xmm8
    movsd  S_VR+8(%rbp),  %xmm9
    movsd  S_VR+16(%rbp), %xmm10
    movsd  S_VR+24(%rbp), %xmm11
    movsd  S_VR+32(%rbp), %xmm12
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
    addsd  S_VR+48(%rbp), %xmm0     /* E_R */
    movsd  %xmm8, S_UR+0(%rbp)
    movapd %xmm8, %xmm1
    mulsd  %xmm9, %xmm1
    movsd  %xmm1, S_UR+8(%rbp)
    movapd %xmm8, %xmm2
    mulsd  %xmm10, %xmm2
    movsd  %xmm2, S_UR+16(%rbp)
    movapd %xmm8, %xmm2
    mulsd  %xmm11, %xmm2
    movsd  %xmm2, S_UR+24(%rbp)
    movsd  %xmm0, S_UR+32(%rbp)
    movsd  %xmm1, S_FR+0(%rbp)
    movapd %xmm1, %xmm4
    mulsd  %xmm9, %xmm4
    addsd  %xmm12, %xmm4
    movsd  %xmm4, S_FR+8(%rbp)
    movapd %xmm1, %xmm4
    mulsd  %xmm10, %xmm4
    movsd  %xmm4, S_FR+16(%rbp)
    movapd %xmm1, %xmm4
    mulsd  %xmm11, %xmm4
    movsd  %xmm4, S_FR+24(%rbp)
    movapd %xmm0, %xmm4
    addsd  %xmm12, %xmm4
    mulsd  %xmm9, %xmm4
    movsd  %xmm4, S_FR+32(%rbp)

    /* hybrid + shock -> HLLE */
    movq   S_HYB(%rbp), %rax
    testq  %rax, %rax
    jz     .Lhllc
    movq   S_PSHK(%rbp), %rax       /* shock flag of cell A = C-1 */
    testq  %rax, %rax
    jnz    .Lhlle
    movq   S_SHOCK(%rbp), %rax
    movq   S_IDX(%rbp), %rcx
    incq   %rcx                     /* shock[C+1] = flag of cell B = C */
    movq   (%rax,%rcx,8), %rax
    testq  %rax, %rax
    jnz    .Lhlle

/* ------------------------- HLLC ------------------------- */
.Lhllc:
    movsd  S_SL(%rbp), %xmm4
    movsd  S_SR(%rbp), %xmm6
    movsd  S_VL+8(%rbp), %xmm2      /* uL */
    movsd  S_VR+8(%rbp), %xmm3      /* uR */
    movapd %xmm4, %xmm0
    subsd  %xmm2, %xmm0             /* NL = SL - uL */
    movapd %xmm6, %xmm1
    subsd  %xmm3, %xmm1             /* NR = SR - uR */
    movsd  %xmm0, S_NL(%rbp)
    movsd  %xmm1, S_NR(%rbp)

    movsd  S_VR+0(%rbp), %xmm5
    mulsd  %xmm1, %xmm5             /* rhoR*NR */
    movsd  S_VL+0(%rbp), %xmm9
    mulsd  %xmm0, %xmm9             /* rhoL*NL */
    movapd %xmm5, %xmm10
    mulsd  %xmm3, %xmm10
    movapd %xmm9, %xmm11
    mulsd  %xmm2, %xmm11
    subsd  %xmm11, %xmm10
    addsd  S_VL+32(%rbp), %xmm10
    subsd  S_VR+32(%rbp), %xmm10
    movapd %xmm5, %xmm12
    subsd  %xmm9, %xmm12
    divsd  %xmm12, %xmm10           /* qstar */
    movsd  %xmm10, S_QSTAR(%rbp)

    /* pstar = rhoL*NL*(qstar - uL) + pL */
    movapd %xmm10, %xmm0
    subsd  %xmm2, %xmm0
    mulsd  %xmm9, %xmm0
    addsd  S_VL+32(%rbp), %xmm0
    movsd  %xmm0, S_PSTAR(%rbp)

    /* U*_L */
    movsd  S_QSTAR(%rbp), %xmm15
    movsd  S_SL(%rbp), %xmm2
    subsd  %xmm15, %xmm2            /* DL */
    movsd  S_NL(%rbp), %xmm3
    movsd  S_VL+0(%rbp), %xmm5
    mulsd  %xmm3, %xmm5
    divsd  %xmm2, %xmm5             /* rhoL NL / DL */
    movsd  %xmm5, S_USL+0(%rbp)
    movapd %xmm5, %xmm7
    mulsd  %xmm15, %xmm7
    movsd  %xmm7, S_USL+8(%rbp)
    movapd %xmm5, %xmm7
    mulsd  S_VL+16(%rbp), %xmm7
    movsd  %xmm7, S_USL+16(%rbp)
    movapd %xmm5, %xmm7
    mulsd  S_VL+24(%rbp), %xmm7
    movsd  %xmm7, S_USL+24(%rbp)
    movsd  S_UL+32(%rbp), %xmm7
    mulsd  %xmm3, %xmm7             /* E_L*NL */
    movsd  S_PSTAR(%rbp), %xmm8
    mulsd  %xmm15, %xmm8
    addsd  %xmm8, %xmm7
    movsd  S_VL+32(%rbp), %xmm8
    mulsd  S_VL+8(%rbp), %xmm8
    subsd  %xmm8, %xmm7
    divsd  %xmm2, %xmm7
    movsd  %xmm7, S_USL+32(%rbp)

    /* U*_R */
    movsd  S_SR(%rbp), %xmm2
    subsd  %xmm15, %xmm2            /* DR */
    movsd  S_NR(%rbp), %xmm3
    movsd  S_VR+0(%rbp), %xmm5
    mulsd  %xmm3, %xmm5
    divsd  %xmm2, %xmm5
    movsd  %xmm5, S_USR+0(%rbp)
    movapd %xmm5, %xmm7
    mulsd  %xmm15, %xmm7
    movsd  %xmm7, S_USR+8(%rbp)
    movapd %xmm5, %xmm7
    mulsd  S_VR+16(%rbp), %xmm7
    movsd  %xmm7, S_USR+16(%rbp)
    movapd %xmm5, %xmm7
    mulsd  S_VR+24(%rbp), %xmm7
    movsd  %xmm7, S_USR+24(%rbp)
    movsd  S_UR+32(%rbp), %xmm7
    mulsd  %xmm3, %xmm7
    movsd  S_PSTAR(%rbp), %xmm8
    mulsd  %xmm15, %xmm8
    addsd  %xmm8, %xmm7
    movsd  S_VR+32(%rbp), %xmm8
    mulsd  S_VR+8(%rbp), %xmm8
    subsd  %xmm8, %xmm7
    divsd  %xmm2, %xmm7
    movsd  %xmm7, S_USR+32(%rbp)

    /* branch selection */
    xorpd  %xmm0, %xmm0
    movsd  S_SL(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jae    .Lres_FL                 /* SL >= 0 */
    xorpd  %xmm0, %xmm0
    comisd %xmm0, %xmm15
    jae    .Lres_FLstar             /* qstar >= 0 */
    xorpd  %xmm0, %xmm0
    movsd  S_SR(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jae    .Lres_FRstar             /* SR >= 0 */
    jmp    .Lres_FR

.Lres_FL:
    xorl   %eax, %eax
.LcFL:
    movsd  S_FL(%rbp,%rax,8), %xmm0
    movsd  %xmm0, S_RES(%rbp,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcFL
    jmp    .Lhaveflux

.Lres_FR:
    xorl   %eax, %eax
.LcFR:
    movsd  S_FR(%rbp,%rax,8), %xmm0
    movsd  %xmm0, S_RES(%rbp,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcFR
    jmp    .Lhaveflux

.Lres_FLstar:
    movsd  S_SL(%rbp), %xmm3
    xorl   %eax, %eax
.LcFLs:
    movsd  S_USL(%rbp,%rax,8), %xmm0
    subsd  S_UL(%rbp,%rax,8), %xmm0
    mulsd  %xmm3, %xmm0
    addsd  S_FL(%rbp,%rax,8), %xmm0
    movsd  %xmm0, S_RES(%rbp,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcFLs
    jmp    .Lhaveflux

.Lres_FRstar:
    movsd  S_SR(%rbp), %xmm3
    xorl   %eax, %eax
.LcFRs:
    movsd  S_USR(%rbp,%rax,8), %xmm0
    subsd  S_UR(%rbp,%rax,8), %xmm0
    mulsd  %xmm3, %xmm0
    addsd  S_FR(%rbp,%rax,8), %xmm0
    movsd  %xmm0, S_RES(%rbp,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcFRs
    jmp    .Lhaveflux

/* ------------------------- HLLE ------------------------- */
.Lhlle:
    xorpd  %xmm0, %xmm0
    movsd  S_SL(%rbp), %xmm1
    comisd %xmm0, %xmm1
    ja     .Lres_FL                 /* SL > 0 */
    xorpd  %xmm0, %xmm0
    movsd  S_SR(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja     .Lres_FR                 /* SR < 0 */
    movsd  S_SL(%rbp), %xmm3
    movsd  S_SR(%rbp), %xmm4
    movapd %xmm4, %xmm5
    subsd  %xmm3, %xmm5             /* SR - SL */
    movapd %xmm4, %xmm6
    mulsd  %xmm3, %xmm6             /* SR*SL */
    xorl   %eax, %eax
.LcHL:
    movsd  S_FL(%rbp,%rax,8), %xmm0
    mulsd  %xmm4, %xmm0
    movsd  S_FR(%rbp,%rax,8), %xmm1
    mulsd  %xmm3, %xmm1
    subsd  %xmm1, %xmm0
    movsd  S_UR(%rbp,%rax,8), %xmm2
    subsd  S_UL(%rbp,%rax,8), %xmm2
    mulsd  %xmm6, %xmm2
    addsd  %xmm2, %xmm0
    divsd  %xmm5, %xmm0
    movsd  %xmm0, S_RES(%rbp,%rax,8)
    incq   %rax
    cmpq   $5, %rax
    jb     .LcHL
    jmp    .Lhaveflux

/* ---------------- zero Riemann flux ---------------- */
.Lzeroflux:
    xorpd  %xmm0, %xmm0
    movsd  %xmm0, S_RES+0(%rbp)
    movsd  %xmm0, S_RES+8(%rbp)
    movsd  %xmm0, S_RES+16(%rbp)
    movsd  %xmm0, S_RES+24(%rbp)
    movsd  %xmm0, S_RES+32(%rbp)

/* ---------------- artificial viscosity + store ---------------- */
.Lhaveflux:
    movq   S_PPTR(%rbp), %r14       /* cell A = C-1 */
    movq   S_CPTR(%rbp), %r15       /* cell B = C   */

    movsd  8(%r14), %xmm13
    subsd  8(%r15), %xmm13          /* u_A - u_B */
    xorpd  %xmm0, %xmm0
    maxsd  %xmm0, %xmm13
    mulsd  S_CVISC(%rbp), %xmm13    /* nu */

    /* cell A */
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
    addsd  48(%r14), %xmm0          /* E^v_A */
    movapd %xmm0, %xmm12            /* EA */
    movapd %xmm8, %xmm14
    mulsd  %xmm9, %xmm14            /* rhoA uA */

    /* cell B */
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
    addsd  48(%r15), %xmm0          /* E^v_B */

    movapd %xmm8, %xmm5
    subsd  %xmm1, %xmm5
    mulsd  %xmm13, %xmm5            /* nu*(rhoA-rhoB) */
    mulsd  %xmm2, %xmm1             /* rhoB uB */
    movapd %xmm14, %xmm7
    subsd  %xmm1, %xmm7
    mulsd  %xmm13, %xmm7            /* nu*(momA-momB) */
    movapd %xmm12, %xmm6
    subsd  %xmm0, %xmm6
    mulsd  %xmm13, %xmm6            /* nu*(EA-EB) */

    movsd  S_RES+0(%rbp),  %xmm0
    addsd  %xmm5, %xmm0
    movsd  S_RES+8(%rbp),  %xmm1
    addsd  %xmm7, %xmm1
    movsd  S_RES+16(%rbp), %xmm2
    movsd  S_RES+24(%rbp), %xmm3
    movsd  S_RES+32(%rbp), %xmm4
    addsd  %xmm6, %xmm4

    movq   S_FLUX(%rbp), %rax
    movq   S_IDX(%rbp), %rcx
    leaq   (%rcx,%rcx,4), %rcx      /* 5*C */
    leaq   (%rax,%rcx,8), %rax
    movsd  %xmm0, 0(%rax)
    movsd  %xmm1, 8(%rax)
    movsd  %xmm2, 16(%rax)
    movsd  %xmm3, 24(%rax)
    movsd  %xmm4, 32(%rax)

.Lnoface:
/* ---------------- shift state to "previous" ---------------- */
    xorl   %eax, %eax
.Lshift:
    movsd  S_QP(%rbp,%rax,8), %xmm0
    movsd  %xmm0, S_PREV(%rbp,%rax,8)
    incq   %rax
    cmpq   $7, %rax
    jb     .Lshift

    movq   S_SHOCK(%rbp), %rax
    movq   S_IDX(%rbp), %rcx
    incq   %rcx
    movq   (%rax,%rcx,8), %rax      /* shock[C+1] = flag of cell C */
    movq   %rax, S_PSHK(%rbp)

    movq   S_CPTR(%rbp), %rax
    movq   %rax, S_PPTR(%rbp)

    movq   S_IDX(%rbp), %rbx
    incq   %rbx
    cmpq   S_N(%rbp), %rbx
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
.LC010:   .double 0.10000000000000000555
.LC050:   .double 0.5
.LC2:     .double 2.0
.LC3:     .double 3.0
.LC4:     .double 4.0
.LC1312:  .double 1.08333333333333333333333333
.LC01:    .double 0.1
.LC06:    .double 0.6
.LC03:    .double 0.3
.LC1_3:   .double 0.333333333333333333333333
.LC7_6:   .double 1.16666666666666666666666
.LC11_6:  .double 1.83333333333333333333333
.LCm1_6:  .double -0.1666666666666666666666
.LC5_6:   .double 0.83333333333333333333333

    .section .note.GNU-stack,"",@progbits
