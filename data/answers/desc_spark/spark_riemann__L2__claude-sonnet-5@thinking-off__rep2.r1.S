/* spark_riemann: HLLC/HLLE Riemann solver
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * SysV AMD64:
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0 = tiny
 *   r9  = flux
 */

    .text
    .globl spark_riemann
    .type spark_riemann,@function

/* Stack frame layout (relative to rsp after prologue), all 8-byte slots:
 *   0   : tiny
 *   8   : rhoL   16: uL    24: vL   32: wL   40: pL   48: gammaL  56: epsL
 *   64  : rhoR   72: uR    80: vR   88: wR   96: pR   104:gammaR  112:epsR
 *   120 : cL     128: cR
 *   136 : SL     144: SR
 *   152 : qstar
 *   160 : NL     168: NR
 *   176 : DL     184: DR
 *   192 : pstar
 *   200 : EL     208: ER
 *   216 : FL[0..4]   (216,224,232,240,248)
 *   256 : FR[0..4]   (256,264,272,280,288)
 *   296 : UL[0..4]   (296,304,312,320,328)
 *   336 : UR[0..4]   (336,344,352,360,368)
 *   376 : UstarL[0..4] (376,384,392,400,408)
 *   416 : UstarR[0..4] (416,424,432,440,448)
 *   456 : half constant (0.5)
 * total needed: 464, round to 480 for alignment safety
 */
    .equ F_TINY,    0
    .equ F_RHOL,    8
    .equ F_UL,      16
    .equ F_VL,      24
    .equ F_WL,      32
    .equ F_PL,      40
    .equ F_GAMMAL,  48
    .equ F_EPSL,    56
    .equ F_RHOR,    64
    .equ F_UR,      72
    .equ F_VR,      80
    .equ F_WR,      88
    .equ F_PR,      96
    .equ F_GAMMAR,  104
    .equ F_EPSR,    112
    .equ F_CL,      120
    .equ F_CR,      128
    .equ F_SL,      136
    .equ F_SR,      144
    .equ F_QSTAR,   152
    .equ F_NL,      160
    .equ F_NR,      168
    .equ F_DL,      176
    .equ F_DR,      184
    .equ F_PSTAR,   192
    .equ F_EL,      200
    .equ F_ER,      208
    .equ F_FL,      216
    .equ F_FR,      256
    .equ F_UL5,     296
    .equ F_UR5,     336
    .equ F_USTARL,  376
    .equ F_USTARR,  416
    .equ F_HALF,    456
    .equ FRAME_SIZE, 480

spark_riemann:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FRAME_SIZE, %rsp

    /* save args in callee-saved regs */
    movq    %rdi, %r15          /* n */
    movq    %rsi, %r12          /* qm */
    movq    %rdx, %r13          /* qp */
    movq    %rcx, %r14          /* shock */
    movq    %r8,  %rbx          /* hybrid */
    movq    %r9,  %rbp          /* flux */
    movsd   %xmm0, F_TINY(%rsp)

    /* store 0.5 constant */
    mov     $0x3fe0000000000000, %rax
    mov     %rax, F_HALF(%rsp)

    xorq    %r10, %r10          /* f = 0 loop counter */

.Lface_loop:
    cmpq    %r15, %r10
    jg      .Lface_done

    /* left cell index = f-1 (qp), right cell index = f (qm)
       qp of cell (f-1): offset = 7*8*f from qp base
       qm of cell f:      offset = 7*8*(f+1) from qm base
       shock of cell f-1: index f;  shock of cell f: index f+1
    */
    movq    %r10, %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r9      /* left state ptr (qp) */

    movq    %r10, %rax
    incq    %rax
    imulq   $56, %rax, %rax
    leaq    (%r12,%rax), %r11     /* right state ptr (qm) */

    /* flux destination */
    movq    %r10, %rax
    imulq   $40, %rax, %rax
    leaq    (%rbp,%rax), %r8      /* flux ptr for this face */

    /* load left state */
    movsd   0(%r9), %xmm0
    movsd   8(%r9), %xmm1
    movsd   16(%r9), %xmm2
    movsd   24(%r9), %xmm3
    movsd   32(%r9), %xmm4
    movsd   40(%r9), %xmm5
    movsd   48(%r9), %xmm6
    movsd   %xmm0, F_RHOL(%rsp)
    movsd   %xmm1, F_UL(%rsp)
    movsd   %xmm2, F_VL(%rsp)
    movsd   %xmm3, F_WL(%rsp)
    movsd   %xmm4, F_PL(%rsp)
    movsd   %xmm5, F_GAMMAL(%rsp)
    movsd   %xmm6, F_EPSL(%rsp)

    /* load right state */
    movsd   0(%r11), %xmm0
    movsd   8(%r11), %xmm1
    movsd   16(%r11), %xmm2
    movsd   24(%r11), %xmm3
    movsd   32(%r11), %xmm4
    movsd   40(%r11), %xmm5
    movsd   48(%r11), %xmm6
    movsd   %xmm0, F_RHOR(%rsp)
    movsd   %xmm1, F_UR(%rsp)
    movsd   %xmm2, F_VR(%rsp)
    movsd   %xmm3, F_WR(%rsp)
    movsd   %xmm4, F_PR(%rsp)
    movsd   %xmm5, F_GAMMAR(%rsp)
    movsd   %xmm6, F_EPSR(%rsp)

    /* validity check:
       bad = (0<rhoL<tau) || (0<pL<tau) || (0<rhoR<tau) || (0<pR<tau)
    */
    movsd   F_TINY(%rsp), %xmm15
    xorpd   %xmm7, %xmm7
    xorl    %r9d, %r9d

    movsd   F_RHOL(%rsp), %xmm0
    ucomisd %xmm0, %xmm7         /* 0 vs rhoL */
    jae     1f
    ucomisd %xmm15, %xmm0        /* rhoL vs tiny */
    jae     1f
    movl    $1, %r9d
1:
    movsd   F_PL(%rsp), %xmm0
    ucomisd %xmm0, %xmm7
    jae     2f
    ucomisd %xmm15, %xmm0
    jae     2f
    movl    $1, %r9d
2:
    movsd   F_RHOR(%rsp), %xmm0
    ucomisd %xmm0, %xmm7
    jae     3f
    ucomisd %xmm15, %xmm0
    jae     3f
    movl    $1, %r9d
3:
    movsd   F_PR(%rsp), %xmm0
    ucomisd %xmm0, %xmm7
    jae     4f
    ucomisd %xmm15, %xmm0
    jae     4f
    movl    $1, %r9d
4:
    testl   %r9d, %r9d
    jnz     .Lzero_flux

    /* cL = sqrt(gammaL*pL/rhoL) */
    movsd   F_GAMMAL(%rsp), %xmm0
    mulsd   F_PL(%rsp), %xmm0
    divsd   F_RHOL(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, F_CL(%rsp)

    /* cR = sqrt(gammaR*pR/rhoR) */
    movsd   F_GAMMAR(%rsp), %xmm0
    mulsd   F_PR(%rsp), %xmm0
    divsd   F_RHOR(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, F_CR(%rsp)

    /* SL = min(uL-cL, uR-cR) */
    movsd   F_UL(%rsp), %xmm0
    subsd   F_CL(%rsp), %xmm0
    movsd   F_UR(%rsp), %xmm1
    subsd   F_CR(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    minsd   %xmm1, %xmm2
    movsd   %xmm2, F_SL(%rsp)

    /* SR = max(uL+cL, uR+cR) */
    movsd   F_UL(%rsp), %xmm0
    addsd   F_CL(%rsp), %xmm0
    movsd   F_UR(%rsp), %xmm1
    addsd   F_CR(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, F_SR(%rsp)

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
    movsd   F_UL(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   F_VL(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   F_WL(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   F_RHOL(%rsp), %xmm0
    movsd   F_HALF(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   F_EPSL(%rsp), %xmm0
    movsd   %xmm0, F_EL(%rsp)

    /* ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + epsR */
    movsd   F_UR(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   F_VR(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   F_WR(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   F_RHOR(%rsp), %xmm0
    movsd   F_HALF(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   F_EPSR(%rsp), %xmm0
    movsd   %xmm0, F_ER(%rsp)

    /* tmpR = rhoR*(SR-uR); tmpL = rhoL*(SL-uL) */
    movsd   F_SR(%rsp), %xmm2
    subsd   F_UR(%rsp), %xmm2
    mulsd   F_RHOR(%rsp), %xmm2        /* tmpR in xmm2 */

    movsd   F_SL(%rsp), %xmm3
    subsd   F_UL(%rsp), %xmm3
    mulsd   F_RHOL(%rsp), %xmm3        /* tmpL in xmm3 */

    /* numerator = tmpR*uR - tmpL*uL + pL - pR */
    movsd   %xmm2, %xmm0
    mulsd   F_UR(%rsp), %xmm0
    movsd   %xmm3, %xmm1
    mulsd   F_UL(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   F_PL(%rsp), %xmm0
    subsd   F_PR(%rsp), %xmm0

    /* denominator = tmpR - tmpL */
    movsd   %xmm2, %xmm1
    subsd   %xmm3, %xmm1

    divsd   %xmm1, %xmm0
    movsd   %xmm0, F_QSTAR(%rsp)

    /* NL = SL-uL, NR = SR-uR */
    movsd   F_SL(%rsp), %xmm0
    subsd   F_UL(%rsp), %xmm0
    movsd   %xmm0, F_NL(%rsp)
    movsd   F_SR(%rsp), %xmm0
    subsd   F_UR(%rsp), %xmm0
    movsd   %xmm0, F_NR(%rsp)

    /* DL = SL-qstar, DR = SR-qstar */
    movsd   F_SL(%rsp), %xmm0
    subsd   F_QSTAR(%rsp), %xmm0
    movsd   %xmm0, F_DL(%rsp)
    movsd   F_SR(%rsp), %xmm0
    subsd   F_QSTAR(%rsp), %xmm0
    movsd   %xmm0, F_DR(%rsp)

    /* pstar = rhoL*NL*(qstar-uL) + pL */
    movsd   F_QSTAR(%rsp), %xmm0
    subsd   F_UL(%rsp), %xmm0
    mulsd   F_NL(%rsp), %xmm0
    mulsd   F_RHOL(%rsp), %xmm0
    addsd   F_PL(%rsp), %xmm0
    movsd   %xmm0, F_PSTAR(%rsp)

    /* FL = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd   F_RHOL(%rsp), %xmm0
    mulsd   F_UL(%rsp), %xmm0            /* rhoL*uL */
    movsd   %xmm0, F_FL(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_UL(%rsp), %xmm1
    addsd   F_PL(%rsp), %xmm1
    movsd   %xmm1, F_FL+8(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_VL(%rsp), %xmm1
    movsd   %xmm1, F_FL+16(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_WL(%rsp), %xmm1
    movsd   %xmm1, F_FL+24(%rsp)

    movsd   F_EL(%rsp), %xmm1
    addsd   F_PL(%rsp), %xmm1
    mulsd   F_UL(%rsp), %xmm1
    movsd   %xmm1, F_FL+32(%rsp)

    /* FR = (rhoR*uR, rhoR*uR*uR+pR, rhoR*uR*vR, rhoR*uR*wR, (ER+pR)*uR) */
    movsd   F_RHOR(%rsp), %xmm0
    mulsd   F_UR(%rsp), %xmm0
    movsd   %xmm0, F_FR(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_UR(%rsp), %xmm1
    addsd   F_PR(%rsp), %xmm1
    movsd   %xmm1, F_FR+8(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_VR(%rsp), %xmm1
    movsd   %xmm1, F_FR+16(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_WR(%rsp), %xmm1
    movsd   %xmm1, F_FR+24(%rsp)

    movsd   F_ER(%rsp), %xmm1
    addsd   F_PR(%rsp), %xmm1
    mulsd   F_UR(%rsp), %xmm1
    movsd   %xmm1, F_FR+32(%rsp)

    /* UL5 = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) */
    movsd   F_RHOL(%rsp), %xmm0
    movsd   %xmm0, F_UL5(%rsp)
    movsd   F_UL(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, F_UL5+8(%rsp)
    movsd   F_VL(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, F_UL5+16(%rsp)
    movsd   F_WL(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, F_UL5+24(%rsp)
    movsd   F_EL(%rsp), %xmm1
    movsd   %xmm1, F_UL5+32(%rsp)

    /* UR5 = (rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER) */
    movsd   F_RHOR(%rsp), %xmm0
    movsd   %xmm0, F_UR5(%rsp)
    movsd   F_UR(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, F_UR5+8(%rsp)
    movsd   F_VR(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, F_UR5+16(%rsp)
    movsd   F_WR(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, F_UR5+24(%rsp)
    movsd   F_ER(%rsp), %xmm1
    movsd   %xmm1, F_UR5+32(%rsp)

    /* UstarL = (rhoL*NL/DL, (rhoL*NL/DL)*qstar, rhoL*vL*NL/DL, rhoL*wL*NL/DL,
                 (EL*NL + pstar*qstar - pL*uL)/DL) */
    movsd   F_RHOL(%rsp), %xmm0
    mulsd   F_NL(%rsp), %xmm0
    divsd   F_DL(%rsp), %xmm0            /* rhoL*NL/DL */
    movsd   %xmm0, F_USTARL(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_QSTAR(%rsp), %xmm1
    movsd   %xmm1, F_USTARL+8(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_VL(%rsp), %xmm1
    movsd   %xmm1, F_USTARL+16(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_WL(%rsp), %xmm1
    movsd   %xmm1, F_USTARL+24(%rsp)

    movsd   F_EL(%rsp), %xmm1
    mulsd   F_NL(%rsp), %xmm1             /* EL*NL */
    movsd   F_PSTAR(%rsp), %xmm2
    mulsd   F_QSTAR(%rsp), %xmm2          /* pstar*qstar */
    addsd   %xmm2, %xmm1
    movsd   F_PL(%rsp), %xmm2
    mulsd   F_UL(%rsp), %xmm2             /* pL*uL */
    subsd   %xmm2, %xmm1
    divsd   F_DL(%rsp), %xmm1
    movsd   %xmm1, F_USTARL+32(%rsp)

    /* UstarR = (rhoR*NR/DR, (rhoR*NR/DR)*qstar, rhoR*vR*NR/DR, rhoR*wR*NR/DR,
                 (ER*NR + pstar*qstar - pR*uR)/DR) */
    movsd   F_RHOR(%rsp), %xmm0
    mulsd   F_NR(%rsp), %xmm0
    divsd   F_DR(%rsp), %xmm0
    movsd   %xmm0, F_USTARR(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_QSTAR(%rsp), %xmm1
    movsd   %xmm1, F_USTARR+8(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_VR(%rsp), %xmm1
    movsd   %xmm1, F_USTARR+16(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   F_WR(%rsp), %xmm1
    movsd   %xmm1, F_USTARR+24(%rsp)

    movsd   F_ER(%rsp), %xmm1
    mulsd   F_NR(%rsp), %xmm1
    movsd   F_PSTAR(%rsp), %xmm2
    mulsd   F_QSTAR(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   F_PR(%rsp), %xmm2
    mulsd   F_UR(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   F_DR(%rsp), %xmm1
    movsd   %xmm1, F_USTARR+32(%rsp)

    /* Decide hybrid/shock switch */
    xorl    %r9d, %r9d
    testq   %rbx, %rbx
    jz      .Lchoose_mode
    movq    %r10, %rax
    movq    (%r14,%rax,8), %rcx
    movq    %r10, %rax
    incq    %rax
    movq    (%r14,%rax,8), %rdx
    orq     %rdx, %rcx
    testq   %rcx, %rcx
    jz      .Lchoose_mode
    movl    $1, %r9d

.Lchoose_mode:
    movsd   F_SL(%rsp), %xmm0
    movsd   F_SR(%rsp), %xmm1
    xorpd   %xmm2, %xmm2

    testl   %r9d, %r9d
    jnz     .Ldo_hlle

    /* ---- HLLC ---- */
    ucomisd %xmm2, %xmm0              /* SL vs 0 */
    jae     .Luse_FL                  /* SL >= 0 */

    movsd   F_QSTAR(%rsp), %xmm3
    ucomisd %xmm2, %xmm3
    jae     .Luse_FstarL              /* qstar >= 0 */

    ucomisd %xmm2, %xmm1              /* SR vs 0 */
    jae     .Luse_FstarR              /* SR >= 0 */

    jmp     .Luse_FR

.Luse_FL:
    movsd   F_FL(%rsp), %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   F_FL+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   F_FL+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   F_FL+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   F_FL+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lface_next

.Luse_FR:
    movsd   F_FR(%rsp), %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   F_FR+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   F_FR+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   F_FR+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   F_FR+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lface_next

.Luse_FstarL:
    /* F = FL + SL*(UstarL - UL) */
    movsd   F_SL(%rsp), %xmm7
    movsd   F_USTARL(%rsp), %xmm0
    subsd   F_UL5(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FL(%rsp), %xmm0
    movsd   %xmm0, 0(%r8)

    movsd   F_USTARL+8(%rsp), %xmm0
    subsd   F_UL5+8(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FL+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)

    movsd   F_USTARL+16(%rsp), %xmm0
    subsd   F_UL5+16(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FL+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)

    movsd   F_USTARL+24(%rsp), %xmm0
    subsd   F_UL5+24(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FL+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)

    movsd   F_USTARL+32(%rsp), %xmm0
    subsd   F_UL5+32(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FL+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lface_next

.Luse_FstarR:
    /* F = FR + SR*(UstarR - UR) */
    movsd   F_SR(%rsp), %xmm7
    movsd   F_USTARR(%rsp), %xmm0
    subsd   F_UR5(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FR(%rsp), %xmm0
    movsd   %xmm0, 0(%r8)

    movsd   F_USTARR+8(%rsp), %xmm0
    subsd   F_UR5+8(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FR+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)

    movsd   F_USTARR+16(%rsp), %xmm0
    subsd   F_UR5+16(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FR+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)

    movsd   F_USTARR+24(%rsp), %xmm0
    subsd   F_UR5+24(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FR+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)

    movsd   F_USTARR+32(%rsp), %xmm0
    subsd   F_UR5+32(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   F_FR+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lface_next

.Ldo_hlle:
    /* F_HLLE:
       SL>0 -> FL
       SL<=0 && SR<0 -> FR
       else -> (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
    */
    ucomisd %xmm2, %xmm0              /* SL vs 0 */
    ja      .Luse_FL                  /* SL>0 */

    ucomisd %xmm2, %xmm1              /* SR vs 0 */
    jb      .Luse_FR                  /* SR<0 */

    /* general HLLE average */
    movsd   F_SL(%rsp), %xmm5
    movsd   F_SR(%rsp), %xmm6
    movsd   %xmm6, %xmm7
    subsd   %xmm5, %xmm7              /* SR-SL = denom */

    movsd   %xmm6, %xmm8
    mulsd   %xmm5, %xmm8               /* SR*SL */

    /* component 0 */
    movsd   F_UR5(%rsp), %xmm0
    subsd   F_UL5(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   F_FL(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   F_FR(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 0(%r8)

    /* component 1 */
    movsd   F_UR5+8(%rsp), %xmm0
    subsd   F_UL5+8(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   F_FL+8(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   F_FR+8(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 8(%r8)

    /* component 2 */
    movsd   F_UR5+16(%rsp), %xmm0
    subsd   F_UL5+16(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   F_FL+16(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   F_FR+16(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 16(%r8)

    /* component 3 */
    movsd   F_UR5+24(%rsp), %xmm0
    subsd   F_UL5+24(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   F_FL+24(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   F_FR+24(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 24(%r8)

    /* component 4 */
    movsd   F_UR5+32(%rsp), %xmm0
    subsd   F_UL5+32(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   F_FL+32(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   F_FR+32(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 32(%r8)

    jmp     .Lface_next

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   %xmm0, 8(%r8)
    movsd   %xmm0, 16(%r8)
    movsd   %xmm0, 24(%r8)
    movsd   %xmm0, 32(%r8)

.Lface_next:
    incq    %r10
    jmp     .Lface_loop

.Lface_done:
    add     $FRAME_SIZE, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann
