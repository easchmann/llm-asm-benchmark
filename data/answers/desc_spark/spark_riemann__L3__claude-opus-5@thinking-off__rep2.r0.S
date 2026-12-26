    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * Scalar SSE2 implementation, one face per loop iteration.
 */

/* ---------- stack slots (offsets from %rbp) ---------- */
#define S_TINY   -8(%rbp)
#define S_RHOL  -16(%rbp)
#define S_UL    -24(%rbp)
#define S_VL    -32(%rbp)
#define S_WL    -40(%rbp)
#define S_PL    -48(%rbp)
#define S_EL    -56(%rbp)
#define S_RHOR  -64(%rbp)
#define S_UR    -72(%rbp)
#define S_VR    -80(%rbp)
#define S_WR    -88(%rbp)
#define S_PR    -96(%rbp)
#define S_ER   -104(%rbp)
#define S_SL   -112(%rbp)
#define S_SR   -120(%rbp)
#define S_FL   -160(%rbp)      /* 5 doubles, ascending */
#define S_FR   -200(%rbp)      /* 5 doubles, ascending */
#define S_QS   -208(%rbp)
#define S_PS   -216(%rbp)
#define S_N    -224(%rbp)
#define S_SIDE -272(%rbp)      /* rho,u,v,w,p,E of selected side */

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $320, %rsp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movsd   %xmm0, S_TINY
    movq    %rdi, S_N
    movq    %rsi, %r12                  /* qm     */
    movq    %rdx, %r13                  /* qp     */
    movq    %rcx, %r14                  /* shock  */
    movq    %r9,  %r15                  /* flux   */
    movq    %r8,  %rbx                  /* hybrid */

    xorq    %r10, %r10                  /* f = 0 */

.Lloop:
    movq    %r10, %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r11           /* &qp[7*f]     : cell f-1 */
    leaq    56(%r12,%rax), %rdi         /* &qm[7*(f+1)] : cell f   */

    /* ---------------- left state ---------------- */
    movsd    0(%r11), %xmm1             /* rhoL */
    movsd    8(%r11), %xmm2             /* uL   */
    movsd   16(%r11), %xmm3             /* vL   */
    movsd   24(%r11), %xmm4             /* wL   */
    movsd   32(%r11), %xmm5             /* pL   */
    movsd   %xmm1, S_RHOL
    movsd   %xmm2, S_UL
    movsd   %xmm3, S_VL
    movsd   %xmm4, S_WL
    movsd   %xmm5, S_PL

    /* ---------------- right state ---------------- */
    movsd    0(%rdi), %xmm6             /* rhoR */
    movsd    8(%rdi), %xmm7             /* uR   */
    movsd   16(%rdi), %xmm8             /* vR   */
    movsd   24(%rdi), %xmm9             /* wR   */
    movsd   32(%rdi), %xmm10            /* pR   */
    movsd   %xmm6,  S_RHOR
    movsd   %xmm7,  S_UR
    movsd   %xmm8,  S_VR
    movsd   %xmm9,  S_WR
    movsd   %xmm10, S_PR

    /* ------- if min(rhoL,rhoR,pL,pR) < tiny -> zero flux ------- */
    movapd  %xmm1,  %xmm11
    minsd   %xmm6,  %xmm11
    minsd   %xmm5,  %xmm11
    minsd   %xmm10, %xmm11
    movsd   S_TINY, %xmm0
    ucomisd %xmm11, %xmm0               /* tiny > min ? */
    ja      .Lzero

    /* ---------------- sound speeds ---------------- */
    movsd   40(%r11), %xmm12            /* gammaL */
    mulsd   %xmm5,  %xmm12
    divsd   %xmm1,  %xmm12
    sqrtsd  %xmm12, %xmm12              /* cL */
    movsd   40(%rdi), %xmm13            /* gammaR */
    mulsd   %xmm10, %xmm13
    divsd   %xmm6,  %xmm13
    sqrtsd  %xmm13, %xmm13              /* cR */

    /* ---------------- total energies ---------------- */
    movapd  %xmm2,  %xmm14
    mulsd   %xmm14, %xmm14
    movapd  %xmm3,  %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm4,  %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm1,  %xmm14
    mulsd   .LChalf(%rip), %xmm14
    addsd   48(%r11), %xmm14
    movsd   %xmm14, S_EL                /* EL */

    movapd  %xmm7,  %xmm14
    mulsd   %xmm14, %xmm14
    movapd  %xmm8,  %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm9,  %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm6,  %xmm14
    mulsd   .LChalf(%rip), %xmm14
    addsd   48(%rdi), %xmm14
    movsd   %xmm14, S_ER                /* ER */

    /* ---------------- Davis wave speeds ---------------- */
    movapd  %xmm2,  %xmm14
    subsd   %xmm12, %xmm14              /* uL-cL */
    movapd  %xmm7,  %xmm15
    subsd   %xmm13, %xmm15              /* uR-cR */
    minsd   %xmm15, %xmm14
    movsd   %xmm14, S_SL
    movapd  %xmm2,  %xmm14
    addsd   %xmm12, %xmm14              /* uL+cL */
    movapd  %xmm7,  %xmm15
    addsd   %xmm13, %xmm15              /* uR+cR */
    maxsd   %xmm15, %xmm14
    movsd   %xmm14, S_SR

    /* ---------------- left physical flux ---------------- */
    movapd  %xmm1,  %xmm12
    mulsd   %xmm2,  %xmm12              /* rhoL*uL */
    movsd   %xmm12, S_FL+0
    movapd  %xmm12, %xmm14
    mulsd   %xmm2,  %xmm14
    addsd   %xmm5,  %xmm14
    movsd   %xmm14, S_FL+8
    movapd  %xmm12, %xmm14
    mulsd   %xmm3,  %xmm14
    movsd   %xmm14, S_FL+16
    movapd  %xmm12, %xmm14
    mulsd   %xmm4,  %xmm14
    movsd   %xmm14, S_FL+24
    movsd   S_EL,   %xmm14
    addsd   %xmm5,  %xmm14
    mulsd   %xmm2,  %xmm14
    movsd   %xmm14, S_FL+32

    /* ---------------- right physical flux ---------------- */
    movapd  %xmm6,  %xmm12
    mulsd   %xmm7,  %xmm12              /* rhoR*uR */
    movsd   %xmm12, S_FR+0
    movapd  %xmm12, %xmm14
    mulsd   %xmm7,  %xmm14
    addsd   %xmm10, %xmm14
    movsd   %xmm14, S_FR+8
    movapd  %xmm12, %xmm14
    mulsd   %xmm8,  %xmm14
    movsd   %xmm14, S_FR+16
    movapd  %xmm12, %xmm14
    mulsd   %xmm9,  %xmm14
    movsd   %xmm14, S_FR+24
    movsd   S_ER,   %xmm14
    addsd   %xmm10, %xmm14
    mulsd   %xmm7,  %xmm14
    movsd   %xmm14, S_FR+32

    /* ---------------- scheme selection ---------------- */
    testq   %rbx, %rbx
    je      .Lhllc
    movq     (%r14,%r10,8), %rax        /* shock[f]   -> cell f-1 */
    orq     8(%r14,%r10,8), %rax        /* shock[f+1] -> cell f   */
    jne     .Lhlle

/* =========================== HLLC =========================== */
.Lhllc:
    pxor    %xmm0, %xmm0
    movsd   S_SL,  %xmm1
    ucomisd %xmm0,  %xmm1
    jae     .Lout_left                  /* SL >= 0 */

    /* contact speed qs */
    movsd   S_RHOR, %xmm1
    movsd   S_SR,   %xmm2
    subsd   S_UR,   %xmm2               /* SR-uR */
    mulsd   %xmm2,  %xmm1               /* aR = rhoR*(SR-uR) */
    movapd  %xmm1,  %xmm4
    mulsd   S_UR,   %xmm4               /* aR*uR */

    movsd   S_RHOL, %xmm5
    movsd   S_SL,   %xmm6
    subsd   S_UL,   %xmm6               /* SL-uL */
    mulsd   %xmm6,  %xmm5               /* aL = rhoL*(SL-uL) */
    movapd  %xmm5,  %xmm8
    mulsd   S_UL,   %xmm8               /* aL*uL */

    subsd   %xmm8,  %xmm4
    addsd   S_PL,   %xmm4
    subsd   S_PR,   %xmm4               /* numerator */
    movapd  %xmm1,  %xmm9
    subsd   %xmm5,  %xmm9               /* aR - aL */
    divsd   %xmm9,  %xmm4               /* qs */
    movsd   %xmm4,  S_QS

    movapd  %xmm4,  %xmm10
    subsd   S_UL,   %xmm10
    mulsd   %xmm5,  %xmm10
    addsd   S_PL,   %xmm10              /* ps */
    movsd   %xmm10, S_PS

    pxor    %xmm0, %xmm0
    ucomisd %xmm0, %xmm4
    jb      .Lhllc_rside                /* qs < 0 */

    /* ----- left side, S = SL ----- */
    movsd   S_SL,   %xmm0
    movsd   S_RHOL, %xmm1
    movsd   %xmm1,  S_SIDE+0
    movsd   S_UL,   %xmm1
    movsd   %xmm1,  S_SIDE+8
    movsd   S_VL,   %xmm1
    movsd   %xmm1,  S_SIDE+16
    movsd   S_WL,   %xmm1
    movsd   %xmm1,  S_SIDE+24
    movsd   S_PL,   %xmm1
    movsd   %xmm1,  S_SIDE+32
    movsd   S_EL,   %xmm1
    movsd   %xmm1,  S_SIDE+40
    leaq    S_FL,   %rdi
    jmp     .Lstar

.Lhllc_rside:
    movsd   S_SR,  %xmm0
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lout_right                 /* SR < 0 */

    /* ----- right side, S = SR ----- */
    movsd   S_RHOR, %xmm1
    movsd   %xmm1,  S_SIDE+0
    movsd   S_UR,   %xmm1
    movsd   %xmm1,  S_SIDE+8
    movsd   S_VR,   %xmm1
    movsd   %xmm1,  S_SIDE+16
    movsd   S_WR,   %xmm1
    movsd   %xmm1,  S_SIDE+24
    movsd   S_PR,   %xmm1
    movsd   %xmm1,  S_SIDE+32
    movsd   S_ER,   %xmm1
    movsd   %xmm1,  S_SIDE+40
    leaq    S_FR,   %rdi

.Lstar:
    /* xmm0 = S ; rdi -> chosen physical flux ; S_SIDE = rho,u,v,w,p,E */
    leaq    S_SIDE, %r11
    movsd    0(%r11), %xmm1             /* rho */
    movsd    8(%r11), %xmm2             /* u   */
    movsd   16(%r11), %xmm3             /* v   */
    movsd   24(%r11), %xmm4             /* w   */
    movsd   32(%r11), %xmm5             /* p   */
    movsd   40(%r11), %xmm6             /* E   */

    movsd   S_QS,  %xmm7                /* qs */
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8                /* S - qs */
    movapd  %xmm0, %xmm9
    subsd   %xmm2, %xmm9
    divsd   %xmm8, %xmm9                /* r = (S-u)/(S-qs) */

    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax         /* &flux[5*f] */

    /* mass */
    movapd  %xmm1,  %xmm10
    mulsd   %xmm9,  %xmm10              /* rho*r */
    movapd  %xmm10, %xmm11
    subsd   %xmm1,  %xmm11
    mulsd   %xmm0,  %xmm11
    addsd    0(%rdi), %xmm11
    movsd   %xmm11,  0(%rax)

    /* x-momentum */
    movapd  %xmm10, %xmm11
    mulsd   %xmm7,  %xmm11              /* rho*r*qs */
    movapd  %xmm1,  %xmm12
    mulsd   %xmm2,  %xmm12              /* rho*u */
    subsd   %xmm12, %xmm11
    mulsd   %xmm0,  %xmm11
    addsd    8(%rdi), %xmm11
    movsd   %xmm11,  8(%rax)

    /* y-momentum */
    movapd  %xmm1,  %xmm12
    mulsd   %xmm3,  %xmm12              /* rho*v */
    movapd  %xmm12, %xmm11
    mulsd   %xmm9,  %xmm11              /* rho*v*r */
    subsd   %xmm12, %xmm11
    mulsd   %xmm0,  %xmm11
    addsd   16(%rdi), %xmm11
    movsd   %xmm11, 16(%rax)

    /* z-momentum */
    movapd  %xmm1,  %xmm12
    mulsd   %xmm4,  %xmm12              /* rho*w */
    movapd  %xmm12, %xmm11
    mulsd   %xmm9,  %xmm11
    subsd   %xmm12, %xmm11
    mulsd   %xmm0,  %xmm11
    addsd   24(%rdi), %xmm11
    movsd   %xmm11, 24(%rax)

    /* energy */
    movapd  %xmm6,  %xmm11
    mulsd   %xmm9,  %xmm11              /* E*r */
    movsd   S_PS,   %xmm12
    mulsd   %xmm7,  %xmm12              /* ps*qs */
    movapd  %xmm5,  %xmm13
    mulsd   %xmm2,  %xmm13              /* p*u */
    subsd   %xmm13, %xmm12
    divsd   %xmm8,  %xmm12              /* /(S-qs) */
    addsd   %xmm12, %xmm11              /* star4 */
    subsd   %xmm6,  %xmm11              /* - E */
    mulsd   %xmm0,  %xmm11
    addsd   32(%rdi), %xmm11
    movsd   %xmm11, 32(%rax)
    jmp     .Lnext

/* =========================== HLLE =========================== */
.Lhlle:
    pxor    %xmm0, %xmm0
    movsd   S_SL, %xmm1
    ucomisd %xmm0, %xmm1
    ja      .Lout_left                  /* SL > 0 */
    movsd   S_SR, %xmm2
    ucomisd %xmm0, %xmm2
    jb      .Lout_right                 /* SR < 0 */

    movapd  %xmm1, %xmm3                /* SL */
    movapd  %xmm2, %xmm4                /* SR */
    movapd  %xmm4, %xmm5
    subsd   %xmm3, %xmm5                /* SR-SL */
    movapd  %xmm4, %xmm6
    mulsd   %xmm3, %xmm6                /* SR*SL */

    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax         /* &flux[5*f] */

    movsd   S_RHOL, %xmm10
    movsd   S_RHOR, %xmm11

    /* mass */
    movapd  %xmm11, %xmm7
    subsd   %xmm10, %xmm7
    mulsd   %xmm6,  %xmm7
    movsd   S_FL+0, %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   S_FR+0, %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7,  0(%rax)

    /* x-momentum */
    movapd  %xmm11, %xmm7
    mulsd   S_UR,   %xmm7
    movapd  %xmm10, %xmm8
    mulsd   S_UL,   %xmm8
    subsd   %xmm8,  %xmm7
    mulsd   %xmm6,  %xmm7
    movsd   S_FL+8, %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   S_FR+8, %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7,  8(%rax)

    /* y-momentum */
    movapd  %xmm11, %xmm7
    mulsd   S_VR,   %xmm7
    movapd  %xmm10, %xmm8
    mulsd   S_VL,   %xmm8
    subsd   %xmm8,  %xmm7
    mulsd   %xmm6,  %xmm7
    movsd   S_FL+16, %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   S_FR+16, %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7, 16(%rax)

    /* z-momentum */
    movapd  %xmm11, %xmm7
    mulsd   S_WR,   %xmm7
    movapd  %xmm10, %xmm8
    mulsd   S_WL,   %xmm8
    subsd   %xmm8,  %xmm7
    mulsd   %xmm6,  %xmm7
    movsd   S_FL+24, %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   S_FR+24, %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7, 24(%rax)

    /* energy */
    movsd   S_ER, %xmm7
    subsd   S_EL, %xmm7
    mulsd   %xmm6, %xmm7
    movsd   S_FL+32, %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   S_FR+32, %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7, 32(%rax)
    jmp     .Lnext

/* ---------------- store left physical flux ---------------- */
.Lout_left:
    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax
    movsd   S_FL+0,  %xmm1
    movsd   %xmm1,  0(%rax)
    movsd   S_FL+8,  %xmm1
    movsd   %xmm1,  8(%rax)
    movsd   S_FL+16, %xmm1
    movsd   %xmm1, 16(%rax)
    movsd   S_FL+24, %xmm1
    movsd   %xmm1, 24(%rax)
    movsd   S_FL+32, %xmm1
    movsd   %xmm1, 32(%rax)
    jmp     .Lnext

/* ---------------- store right physical flux ---------------- */
.Lout_right:
    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax
    movsd   S_FR+0,  %xmm1
    movsd   %xmm1,  0(%rax)
    movsd   S_FR+8,  %xmm1
    movsd   %xmm1,  8(%rax)
    movsd   S_FR+16, %xmm1
    movsd   %xmm1, 16(%rax)
    movsd   S_FR+24, %xmm1
    movsd   %xmm1, 24(%rax)
    movsd   S_FR+32, %xmm1
    movsd   %xmm1, 32(%rax)
    jmp     .Lnext

/* ---------------- zero flux ---------------- */
.Lzero:
    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax
    pxor    %xmm1, %xmm1
    movsd   %xmm1,  0(%rax)
    movsd   %xmm1,  8(%rax)
    movsd   %xmm1, 16(%rax)
    movsd   %xmm1, 24(%rax)
    movsd   %xmm1, 32(%rax)

.Lnext:
    incq    %r10
    cmpq    S_N, %r10
    jle     .Lloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
