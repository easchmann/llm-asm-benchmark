/* ni_faceflux - x86-64 (SysV), AVX/AVX2, no FMA, no external calls */

    .text

/* ---------------- stack frame layout (relative to %rsp, 32B aligned) ------- */
    .equ S_TINY,   0
    .equ S_SMALLD, 8
    .equ S_SMALLP, 16
    .equ S_CVISC,  24
    .equ S_FLAT,   32
    .equ S_N,      40
    .equ S_Q,      48
    .equ S_SHOCK,  56
    .equ S_HYB,    64
    .equ S_FLUX,   72
    .equ S_TMP0,   80
    .equ S_TMP1,   88
    .equ S_TMP2,   96
    .equ S_TMP3,   104
    .equ S_TMP4,   112
    .equ S_TMP5,   120
    .equ S_SL,     128
    .equ S_SR,     136
    .equ S_QS,     144
    .equ S_PS,     152
    .equ S_NK,     160
    .equ S_DK,     168
    .equ S_SS,     176
    .equ S_NU,     184
    .equ W_R1,     192
    .equ W_R2,     224
    .equ W_R3,     256
    .equ W_L1,     288
    .equ W_L2,     320
    .equ W_L3,     352
    .equ A_UL,     384
    .equ A_UR,     448
    .equ A_FL,     512
    .equ A_FR,     576
    .equ A_F,      640
    .equ B_BUF1,   704
    .equ B_BUF2,   768
    .equ B_CURL,   832
    .equ FRAMESZ,  928

/* ------------------------------------------------------------------------- */
/* WENO reconstruction, 4 variables at byte offset \off inside the cell.     */
/* %rbx points at cell c.  Results: left -> B_CURL+\off(%rsp), right -> \off(%r15) */
/* ------------------------------------------------------------------------- */
.macro WENO off
    vmovupd \off-112(%rbx), %ymm0          /* s0 */
    vmovupd \off-56(%rbx),  %ymm1          /* s1 */
    vmovupd \off(%rbx),     %ymm2          /* s2 */
    vmovupd \off+56(%rbx),  %ymm3          /* s3 */
    vmovupd \off+112(%rbx), %ymm4          /* s4 */

    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    vmulpd  C2(%rip),  %ymm0, %ymm5
    vmulpd  C7(%rip),  %ymm1, %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmulpd  C11(%rip), %ymm2, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vdivpd  C6(%rip),  %ymm5, %ymm5
    vmovapd %ymm5, W_R1(%rsp)
    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    vmulpd  C5(%rip),  %ymm2, %ymm5
    vsubpd  %ymm1, %ymm5, %ymm5
    vmulpd  C2(%rip),  %ymm3, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vdivpd  C6(%rip),  %ymm5, %ymm5
    vmovapd %ymm5, W_R2(%rsp)
    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    vmulpd  C2(%rip),  %ymm2, %ymm5
    vmulpd  C5(%rip),  %ymm3, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm4, %ymm5, %ymm5
    vdivpd  C6(%rip),  %ymm5, %ymm5
    vmovapd %ymm5, W_R3(%rsp)
    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    vmulpd  C5(%rip),  %ymm1, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vmulpd  C2(%rip),  %ymm2, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vdivpd  C6(%rip),  %ymm5, %ymm5
    vmovapd %ymm5, W_L1(%rsp)
    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    vmulpd  C2(%rip),  %ymm1, %ymm5
    vmulpd  C5(%rip),  %ymm2, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm3, %ymm5, %ymm5
    vdivpd  C6(%rip),  %ymm5, %ymm5
    vmovapd %ymm5, W_L2(%rsp)
    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    vmulpd  C11(%rip), %ymm2, %ymm5
    vmulpd  C7(%rip),  %ymm3, %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmulpd  C2(%rip),  %ymm4, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vdivpd  C6(%rip),  %ymm5, %ymm5
    vmovapd %ymm5, W_L3(%rsp)

    /* b1 */
    vmulpd  C2(%rip), %ymm1, %ymm5
    vsubpd  %ymm5, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  C13_12(%rip), %ymm5, %ymm5
    vmulpd  C4(%rip), %ymm1, %ymm6
    vsubpd  %ymm6, %ymm0, %ymm6
    vmulpd  C3(%rip), %ymm2, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  C025(%rip), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm8
    /* b2 */
    vmulpd  C2(%rip), %ymm2, %ymm5
    vsubpd  %ymm5, %ymm1, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  C13_12(%rip), %ymm5, %ymm5
    vsubpd  %ymm3, %ymm1, %ymm6
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  C025(%rip), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm9
    /* b3 */
    vmulpd  C2(%rip), %ymm3, %ymm5
    vsubpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  C13_12(%rip), %ymm5, %ymm5
    vmulpd  C3(%rip), %ymm2, %ymm6
    vmulpd  C4(%rip), %ymm3, %ymm7
    vsubpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  C025(%rip), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm10

    /* tau = |b1-b3| */
    vsubpd  %ymm10, %ymm8, %ymm11
    vandpd  ABSMASK(%rip), %ymm11, %ymm11
    /* c1,c2,c3 */
    vaddpd  C1EM36(%rip), %ymm8, %ymm5
    vdivpd  %ymm5, %ymm11, %ymm5
    vaddpd  CONE(%rip), %ymm5, %ymm8
    vaddpd  C1EM36(%rip), %ymm9, %ymm5
    vdivpd  %ymm5, %ymm11, %ymm5
    vaddpd  CONE(%rip), %ymm5, %ymm9
    vaddpd  C1EM36(%rip), %ymm10, %ymm5
    vdivpd  %ymm5, %ymm11, %ymm5
    vaddpd  CONE(%rip), %ymm5, %ymm10

    /* right state */
    vmulpd  C01(%rip), %ymm8,  %ymm5
    vmulpd  C06(%rip), %ymm9,  %ymm6
    vmulpd  C03(%rip), %ymm10, %ymm7
    vaddpd  %ymm6, %ymm5, %ymm11
    vaddpd  %ymm7, %ymm11, %ymm11
    vdivpd  %ymm11, %ymm5, %ymm5
    vdivpd  %ymm11, %ymm6, %ymm6
    vdivpd  %ymm11, %ymm7, %ymm7
    vmulpd  W_R1(%rsp), %ymm5, %ymm5
    vmulpd  W_R2(%rsp), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  W_R3(%rsp), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm12
    /* left state */
    vmulpd  C03(%rip), %ymm8,  %ymm5
    vmulpd  C06(%rip), %ymm9,  %ymm6
    vmulpd  C01(%rip), %ymm10, %ymm7
    vaddpd  %ymm6, %ymm5, %ymm11
    vaddpd  %ymm7, %ymm11, %ymm11
    vdivpd  %ymm11, %ymm5, %ymm5
    vdivpd  %ymm11, %ymm6, %ymm6
    vdivpd  %ymm11, %ymm7, %ymm7
    vmulpd  W_L1(%rsp), %ymm5, %ymm5
    vmulpd  W_L2(%rsp), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  W_L3(%rsp), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm13

    /* flattening blend */
    vbroadcastsd S_FLAT(%rsp), %ymm14
    vmovapd CONE(%rip), %ymm15
    vsubpd  %ymm14, %ymm15, %ymm15          /* 1-flat */
    vmulpd  %ymm15, %ymm2, %ymm6            /* (1-flat)*s2 */
    vmulpd  %ymm14, %ymm13, %ymm13
    vaddpd  %ymm6, %ymm13, %ymm13           /* l */
    vmulpd  %ymm14, %ymm12, %ymm12
    vaddpd  %ymm6, %ymm12, %ymm12           /* r */

    /* monotonicity check */
    vsubpd  %ymm2,  %ymm12, %ymm5           /* r - s2 */
    vsubpd  %ymm13, %ymm2,  %ymm6           /* s2 - l */
    vmulpd  %ymm6,  %ymm5,  %ymm5
    vxorpd  %ymm7, %ymm7, %ymm7
    vcmppd  $1, %ymm5, %ymm7, %ymm7         /* 0 < prod */
    vblendvpd %ymm7, %ymm13, %ymm2, %ymm13
    vblendvpd %ymm7, %ymm12, %ymm2, %ymm12

    vmovupd %ymm13, B_CURL+\off(%rsp)
    vmovupd %ymm12, \off(%r15)
.endm

/* ------------------------------------------------------------------------- */
/* conserved + physical flux of a face state at (\p); wave speeds -> SM,SP   */
/* ------------------------------------------------------------------------- */
.macro PRIMSTATE p, UO, FO, SM, SP
    vmovsd  (\p),   %xmm0                   /* rho */
    vmovsd  8(\p),  %xmm1                   /* u   */
    vmovsd  32(\p), %xmm2                   /* p   */
    vmovsd  40(\p), %xmm3                   /* gam */
    vmulsd  %xmm2, %xmm3, %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4
    vsqrtsd %xmm4, %xmm4, %xmm4             /* c */
    vsubsd  %xmm4, %xmm1, %xmm5
    vmovsd  %xmm5, \SM(%rsp)
    vaddsd  %xmm4, %xmm1, %xmm5
    vmovsd  %xmm5, \SP(%rsp)

    vmovupd (\p), %ymm6
    vblendpd $1, CONE(%rip), %ymm6, %ymm6   /* [1,u,v,w] */
    vbroadcastsd (\p), %ymm7
    vmulpd  %ymm7, %ymm6, %ymm6             /* U[0..3] */
    vmovapd %ymm6, \UO(%rsp)

    vmulsd  %xmm1, %xmm1, %xmm8
    vmovsd  16(\p), %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  24(\p), %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8             /* ke */
    vmulsd  CHALF(%rip), %xmm0, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vaddsd  48(\p), %xmm9, %xmm9            /* U[4] */
    vmovsd  %xmm9, \UO+32(%rsp)

    vbroadcastsd 8(\p), %ymm10
    vmulpd  %ymm10, %ymm6, %ymm6
    vbroadcastsd 32(\p), %ymm11
    vandpd  MASK1(%rip), %ymm11, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6
    vmovapd %ymm6, \FO(%rsp)
    vaddsd  %xmm2, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmovsd  %xmm9, \FO+32(%rsp)
.endm

/* ------------------------------------------------------------------------- */
    .globl ni_faceflux
    .type  ni_faceflux, @function
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $FRAMESZ, %rsp
    andq    $-32, %rsp

    movq    %rdi, S_N(%rsp)
    movq    %rsi, S_Q(%rsp)
    movq    %rdx, S_SHOCK(%rsp)
    movq    %rcx, S_HYB(%rsp)
    movq    %r8,  S_FLUX(%rsp)
    vmovsd  %xmm0, S_TINY(%rsp)
    vmovsd  %xmm1, S_SMALLD(%rsp)
    vmovsd  %xmm2, S_SMALLP(%rsp)
    vmovsd  %xmm3, S_CVISC(%rsp)

    leaq    112(%rsi), %rbx                 /* cell c = -1 */
    xorq    %r12, %r12                      /* i = 0 */
    movq    %r8, %r13
    subq    $40, %r13                       /* flux + 40*(i-1) */
    leaq    B_BUF1(%rsp), %r14
    leaq    B_BUF2(%rsp), %r15

/* ======================= main sweep ===================================== */
.Lloop:
    /* ---------- step 1: flattening coefficient of cell c ---------------- */
    vmovsd  88(%rbx), %xmm0
    vsubsd  -24(%rbx), %xmm0, %xmm0
    vandpd  ABSMASK(%rip), %xmm0, %xmm0     /* d1 */
    vmovsd  144(%rbx), %xmm1
    vsubsd  -80(%rbx), %xmm1, %xmm1
    vandpd  ABSMASK(%rip), %xmm1, %xmm1     /* d2 */
    vmaxsd  C1EM99(%rip), %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2             /* b */
    vmovsd  40(%rbx), %xmm3
    vmulsd  32(%rbx), %xmm3, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3             /* z */

    vmovsd  C085(%rip), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vdivsd  C010(%rip), %xmm4, %xmm4
    vminsd  CONE(%rip), %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4             /* a */

    vmovsd  CONE(%rip), %xmm6               /* g = 1 */
    vmovsd  64(%rbx), %xmm7                 /* u[c+1] */
    vcomisd 8(%rbx), %xmm7                  /* vs u[c] */
    jae     .Lflatdone
    vmovsd  C075(%rip), %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vdivsd  C050(%rip), %xmm6, %xmm6
    vminsd  CONE(%rip), %xmm6, %xmm6
    vmaxsd  %xmm4, %xmm6, %xmm6
.Lflatdone:
    vminsd  CONE(%rip), %xmm6, %xmm6
    vmovsd  %xmm6, S_FLAT(%rsp)

    /* ---------- step 2: face states ------------------------------------ */
    WENO 0
    WENO 24

    vmovsd  S_SMALLD(%rsp), %xmm0
    vmovsd  S_SMALLP(%rsp), %xmm1
    vmovsd  B_CURL(%rsp), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, B_CURL(%rsp)
    vmovsd  B_CURL+32(%rsp), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, B_CURL+32(%rsp)
    vmovsd  (%r15), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15)
    vmovsd  32(%r15), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 32(%r15)

    testq   %r12, %r12
    jz      .Lnext

    /* ---------- step 3: Riemann flux for face f = i-1 ------------------ */
    leaq    B_CURL(%rsp), %rax              /* R state */
    vmovsd  (%r14), %xmm0
    vminsd  (%rax), %xmm0, %xmm0
    vminsd  32(%r14), %xmm0, %xmm0
    vminsd  32(%rax), %xmm0, %xmm0
    vcomisd S_TINY(%rsp), %xmm0
    jb      .Lzeroflux

    PRIMSTATE %r14, A_UL, A_FL, S_TMP0, S_TMP1
    PRIMSTATE %rax, A_UR, A_FR, S_TMP2, S_TMP3

    vmovsd  S_TMP0(%rsp), %xmm0
    vminsd  S_TMP2(%rsp), %xmm0, %xmm0      /* SL */
    vmovsd  %xmm0, S_SL(%rsp)
    vmovsd  S_TMP1(%rsp), %xmm1
    vmaxsd  S_TMP3(%rsp), %xmm1, %xmm1      /* SR */
    vmovsd  %xmm1, S_SR(%rsp)
    vxorpd  %xmm2, %xmm2, %xmm2

    cmpq    $0, S_HYB(%rsp)
    je      .Lhllc
    movq    S_SHOCK(%rsp), %r10
    movq    -8(%r10,%r12,8), %r11
    orq     (%r10,%r12,8), %r11
    jz      .Lhllc

    /* ---- HLL ---- */
    vcomisd %xmm2, %xmm0
    ja      .LcopyFL
    vcomisd %xmm2, %xmm1
    jb      .LcopyFR
    vmulsd  %xmm0, %xmm1, %xmm3             /* SR*SL */
    vmovsd  %xmm3, S_TMP4(%rsp)
    vsubsd  %xmm0, %xmm1, %xmm4             /* SR-SL */
    vmovsd  %xmm4, S_TMP5(%rsp)
    vbroadcastsd S_SR(%rsp), %ymm5
    vbroadcastsd S_SL(%rsp), %ymm6
    vbroadcastsd S_TMP4(%rsp), %ymm7
    vbroadcastsd S_TMP5(%rsp), %ymm8
    vmulpd  A_FL(%rsp), %ymm5, %ymm9
    vmulpd  A_FR(%rsp), %ymm6, %ymm10
    vsubpd  %ymm10, %ymm9, %ymm9
    vmovapd A_UR(%rsp), %ymm11
    vsubpd  A_UL(%rsp), %ymm11, %ymm11
    vmulpd  %ymm7, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm9, %ymm9
    vdivpd  %ymm8, %ymm9, %ymm9
    vmovapd %ymm9, A_F(%rsp)
    vmovsd  A_FL+32(%rsp), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmovsd  A_FR+32(%rsp), %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vmovsd  A_UR+32(%rsp), %xmm11
    vsubsd  A_UL+32(%rsp), %xmm11, %xmm11
    vmulsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9
    vdivsd  %xmm4, %xmm9, %xmm9
    vmovsd  %xmm9, A_F+32(%rsp)
    jmp     .Lvisc

    /* ---- HLLC ---- */
.Lhllc:
    vcomisd %xmm2, %xmm0
    jae     .LcopyFL
    vcomisd %xmm2, %xmm1
    jb      .LcopyFR

    vmovsd  S_SL(%rsp), %xmm3
    vsubsd  8(%r14), %xmm3, %xmm3
    vmulsd  (%r14), %xmm3, %xmm3            /* lm */
    vmovsd  S_SR(%rsp), %xmm4
    vsubsd  8(%rax), %xmm4, %xmm4
    vmulsd  (%rax), %xmm4, %xmm4            /* rm */
    vmulsd  8(%rax), %xmm4, %xmm5
    vmulsd  8(%r14), %xmm3, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vaddsd  32(%r14), %xmm5, %xmm5
    vsubsd  32(%rax), %xmm5, %xmm5
    vsubsd  %xmm3, %xmm4, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm5             /* qs */
    vsubsd  8(%r14), %xmm5, %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  32(%r14), %xmm7, %xmm7          /* ps */
    vmovsd  %xmm5, S_QS(%rsp)
    vmovsd  %xmm7, S_PS(%rsp)

    vcomisd %xmm2, %xmm5
    jb      .LstarR
    movq    %r14, %rcx
    leaq    A_UL(%rsp), %rdi
    leaq    A_FL(%rsp), %rsi
    vmovsd  S_SL(%rsp), %xmm6
    jmp     .Lstarcommon
.LstarR:
    movq    %rax, %rcx
    leaq    A_UR(%rsp), %rdi
    leaq    A_FR(%rsp), %rsi
    vmovsd  S_SR(%rsp), %xmm6
.Lstarcommon:
    vsubsd  8(%rcx), %xmm6, %xmm8           /* nk */
    vsubsd  %xmm5, %xmm6, %xmm9             /* dk */
    vmovsd  %xmm8, S_NK(%rsp)
    vmovsd  %xmm9, S_DK(%rsp)
    vmovsd  %xmm6, S_SS(%rsp)
    vbroadcastsd S_NK(%rsp), %ymm10
    vbroadcastsd S_DK(%rsp), %ymm11
    vmovapd (%rdi), %ymm12
    vmulpd  %ymm10, %ymm12, %ymm13
    vdivpd  %ymm11, %ymm13, %ymm13
    vmulsd  %xmm5, %xmm13, %xmm14           /* Us1 = Us0*qs */
    vunpcklpd %xmm14, %xmm13, %xmm15
    vblendpd $0x2, %ymm15, %ymm13, %ymm13
    vmovsd  32(%rdi), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  S_PS(%rsp), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  32(%rcx), %xmm1
    vmulsd  8(%rcx), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm9, %xmm0, %xmm0             /* Us4 */
    vsubpd  %ymm12, %ymm13, %ymm13
    vbroadcastsd S_SS(%rsp), %ymm10
    vmulpd  %ymm10, %ymm13, %ymm13
    vaddpd  (%rsi), %ymm13, %ymm13
    vmovapd %ymm13, A_F(%rsp)
    vsubsd  32(%rdi), %xmm0, %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vaddsd  32(%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, A_F+32(%rsp)
    jmp     .Lvisc

.LcopyFL:
    vmovapd A_FL(%rsp), %ymm0
    vmovapd %ymm0, A_F(%rsp)
    vmovsd  A_FL+32(%rsp), %xmm0
    vmovsd  %xmm0, A_F+32(%rsp)
    jmp     .Lvisc
.LcopyFR:
    vmovapd A_FR(%rsp), %ymm0
    vmovapd %ymm0, A_F(%rsp)
    vmovsd  A_FR+32(%rsp), %xmm0
    vmovsd  %xmm0, A_F+32(%rsp)
    jmp     .Lvisc
.Lzeroflux:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovapd %ymm0, A_F(%rsp)
    vmovsd  %xmm0, A_F+32(%rsp)

    /* ---------- step 4: artificial viscosity --------------------------- */
.Lvisc:
    vmovsd  S_CVISC(%rsp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je      .Lstoreflux

    vmovsd  -48(%rbx), %xmm2                /* u_A */
    vsubsd  8(%rbx), %xmm2, %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2             /* nu */
    vmovsd  %xmm2, S_NU(%rsp)

    vmovupd -56(%rbx), %ymm3
    vblendpd $1, CONE(%rip), %ymm3, %ymm3
    vbroadcastsd -56(%rbx), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3             /* C_A[0..3] */
    vmovupd (%rbx), %ymm5
    vblendpd $1, CONE(%rip), %ymm5, %ymm5
    vbroadcastsd (%rbx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5             /* C_B[0..3] */
    vsubpd  %ymm5, %ymm3, %ymm3
    vbroadcastsd S_NU(%rsp), %ymm7
    vmulpd  %ymm7, %ymm3, %ymm3
    vaddpd  A_F(%rsp), %ymm3, %ymm3
    vmovapd %ymm3, A_F(%rsp)

    vmovsd  -48(%rbx), %xmm8
    vmulsd  %xmm8, %xmm8, %xmm9
    vmovsd  -40(%rbx), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  -32(%rbx), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  -56(%rbx), %xmm11
    vmulsd  CHALF(%rip), %xmm11, %xmm11
    vmulsd  %xmm9, %xmm11, %xmm11
    vaddsd  -8(%rbx), %xmm11, %xmm11        /* C_A[4] */
    vmovsd  8(%rbx), %xmm8
    vmulsd  %xmm8, %xmm8, %xmm9
    vmovsd  16(%rbx), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  24(%rbx), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  (%rbx), %xmm12
    vmulsd  CHALF(%rip), %xmm12, %xmm12
    vmulsd  %xmm9, %xmm12, %xmm12
    vaddsd  48(%rbx), %xmm12, %xmm12        /* C_B[4] */
    vsubsd  %xmm12, %xmm11, %xmm11
    vmulsd  S_NU(%rsp), %xmm11, %xmm11
    vaddsd  A_F+32(%rsp), %xmm11, %xmm11
    vmovsd  %xmm11, A_F+32(%rsp)

.Lstoreflux:
    vmovapd A_F(%rsp), %ymm0
    vmovupd %ymm0, (%r13)
    vmovsd  A_F+32(%rsp), %xmm1
    vmovsd  %xmm1, 32(%r13)

.Lnext:
    xchgq   %r14, %r15
    addq    $56, %rbx
    addq    $40, %r13
    incq    %r12
    movq    S_N(%rsp), %rax
    addq    $2, %rax
    cmpq    %rax, %r12
    jl      .Lloop

    vzeroupper
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   ni_faceflux, .-ni_faceflux

/* ------------------------------- constants ------------------------------- */
    .section .rodata
    .balign 32
CONE:    .double 1.0, 1.0, 1.0, 1.0
C2:      .double 2.0, 2.0, 2.0, 2.0
C3:      .double 3.0, 3.0, 3.0, 3.0
C4:      .double 4.0, 4.0, 4.0, 4.0
C5:      .double 5.0, 5.0, 5.0, 5.0
C6:      .double 6.0, 6.0, 6.0, 6.0
C7:      .double 7.0, 7.0, 7.0, 7.0
C11:     .double 11.0, 11.0, 11.0, 11.0
C13_12:  .double 1.08333333333333333333, 1.08333333333333333333
         .double 1.08333333333333333333, 1.08333333333333333333
C025:    .double 0.25, 0.25, 0.25, 0.25
C01:     .double 0.1, 0.1, 0.1, 0.1
C06:     .double 0.6, 0.6, 0.6, 0.6
C03:     .double 0.3, 0.3, 0.3, 0.3
C1EM36:  .double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
ABSMASK: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
         .quad 0x7fffffffffffffff, 0x7fffffffffffffff
MASK1:   .quad 0, -1, 0, 0
CHALF:   .double 0.5
C085:    .double 0.85
C010:    .double 0.10
C075:    .double 0.75
C050:    .double 0.50
C1EM99:  .double 1.0e-99
    .section .note.GNU-stack,"",@progbits
