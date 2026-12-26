/* ====================================================================
 *  spark_riemann
 *
 *  void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid,
 *                     double tiny, double *flux);
 *
 *  System V ABI:  rdi = n, rsi = qm, rdx = qp, rcx = shock,
 *                 r8  = hybrid, xmm0 = tiny, r9 = flux
 *
 *  Face f (0 <= f <= n) separates cells f-1 and f:
 *      left  state : qp[7*f + v]        (right-face state of cell f-1)
 *      right state : qm[7*(f+1) + v]    (left-face  state of cell f  )
 *      shock flags : shock[f] (cell f-1), shock[f+1] (cell f)
 *      output      : flux[5*f + v], v = 0..4
 *                    (mass, x-, y-, z-momentum, energy)
 *
 *  Cell state layout (7 doubles):
 *      0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *      4 pressure, 5 gamma, 6 internal energy per unit volume
 *
 *  U = (rho, rho*u, rho*v, rho*w, E),
 *  F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u),
 *  E = 0.5*rho*(u^2+v^2+w^2) + eint
 * ==================================================================== */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

spark_riemann:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $192, %rsp              /* working area (see below) */

        movq    %rdx, %r12              /* qp + 56*f      : left  states */
        leaq    56(%rsi), %r13          /* qm + 56*(f+1)  : right states */
        movq    %rcx, %r14              /* shock + f                       */
        movq    %r9,  %r15              /* flux + 40*f                     */
        leaq    1(%rdi), %rbx           /* n + 1 faces to do               */
        vmovapd %xmm0, %xmm15           /* tiny                            */

/*
 *  stack usage (192 bytes):
 *    0   .. 39   : left  conserved vector U_L   (5 doubles)
 *    40  .. 79   : left  physical   vector F_L
 *    80  .. 119  : right conserved vector U_R
 *    120 .. 159  : right physical   vector F_R
 *    160 : SL (left  Davis wave speed)
 *    168 : SR (right Davis wave speed)
 *    176 : scratch (SR*SL)
 *    184 : scratch (SR-SL)
 */
        .p2align 4
.Lloop:

        /* ---------------- left state: qp[7*f + v] ---------------- */
        vmovsd  0(%r12), %xmm0          /* rhoL */
        vmovsd  8(%r12), %xmm1          /* uL   */
        vmovsd  16(%r12), %xmm2         /* vL   */
        vmovsd  24(%r12), %xmm3         /* wL   */
        vmovsd  32(%r12), %xmm4         /* pL   */

        vucomisd %xmm15, %xmm0          /* 0 < rhoL < tiny  ->  zero flux */
        jb      .Lzero
        vucomisd %xmm15, %xmm4          /* 0 < pL   < tiny  ->  zero flux */
        jb      .Lzero

        /* EL = eL + 0.5*rhoL*(uL^2+vL^2+wL^2) */
        vmulsd  %xmm1, %xmm1, %xmm5     /* uL^2 */
        vmulsd  %xmm2, %xmm2, %xmm6     /* vL^2 */
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm6     /* wL^2 */
        vaddsd  %xmm6, %xmm5, %xmm5     /* sum of squares */
        vmulsd  %xmm0, %xmm5, %xmm5
        vmulsd  .Lhalf(%rip), %xmm5, %xmm5
        vaddsd  48(%r12), %xmm5, %xmm5  /* EL */

        /* aL = sqrt(gammaL*pL/rhoL) */
        vmovsd  40(%r12), %xmm6         /* gamL */
        vmulsd  %xmm4, %xmm6, %xmm6     /* gamL*pL */
        vdivsd  %xmm0, %xmm6, %xmm6
        vsqrtsd %xmm6, %xmm6, %xmm14    /* aL */

        /* U_L = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) */
        vmovsd  %xmm0, 0(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm6     /* rhoL*uL */
        vmovsd  %xmm6, 8(%rsp)
        vmulsd  %xmm2, %xmm0, %xmm7     /* rhoL*vL */
        vmovsd  %xmm7, 16(%rsp)
        vmulsd  %xmm3, %xmm0, %xmm8     /* rhoL*wL */
        vmovsd  %xmm8, 24(%rsp)
        vmovsd  %xmm5, 32(%rsp)

        /* F_L = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
        vmovsd  %xmm6, 40(%rsp)
        vmulsd  %xmm1, %xmm6, %xmm9     /* rhoL*uL*uL */
        vaddsd  %xmm4, %xmm9, %xmm9     /* + pL */
        vmovsd  %xmm9, 48(%rsp)
        vmulsd  %xmm2, %xmm6, %xmm9     /* rhoL*uL*vL */
        vmovsd  %xmm9, 56(%rsp)
        vmulsd  %xmm3, %xmm6, %xmm9     /* rhoL*uL*wL */
        vmovsd  %xmm9, 64(%rsp)
        vaddsd  %xmm4, %xmm5, %xmm5     /* EL + pL */
        vmulsd  %xmm1, %xmm5, %xmm5     /* (EL+pL)*uL */
        vmovsd  %xmm5, 72(%rsp)

        /* ---------------- right state: qm[7*(f+1)+v] ---------------- */
        vmovsd  0(%r13), %xmm0          /* rhoR */
        vmovsd  8(%r13), %xmm1          /* uR   */
        vmovsd  16(%r13), %xmm2         /* vR   */
        vmovsd  24(%r13), %xmm3         /* wR   */
        vmovsd  32(%r13), %xmm4         /* pR   */

        vucomisd %xmm15, %xmm0
        jb      .Lzero
        vucomisd %xmm15, %xmm4
        jb      .Lzero

        /* ER = eR + 0.5*rhoR*(uR^2+vR^2+wR^2) */
        vmulsd  %xmm1, %xmm1, %xmm5
        vmulsd  %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vmulsd  .Lhalf(%rip), %xmm5, %xmm5
        vaddsd  48(%r13), %xmm5, %xmm5  /* ER */

        /* aR = sqrt(gammaR*pR/rhoR) */
        vmovsd  40(%r13), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vdivsd  %xmm0, %xmm6, %xmm6
        vsqrtsd %xmm6, %xmm6, %xmm13    /* aR */

        /* U_R = (rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER) */
        vmovsd  %xmm0, 80(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm6
        vmovsd  %xmm6, 88(%rsp)
        vmulsd  %xmm2, %xmm0, %xmm7
        vmovsd  %xmm7, 96(%rsp)
        vmulsd  %xmm3, %xmm0, %xmm8
        vmovsd  %xmm8, 104(%rsp)
        vmovsd  %xmm5, 112(%rsp)

        /* F_R */
        vmovsd  %xmm6, 120(%rsp)
        vmulsd  %xmm1, %xmm6, %xmm9
        vaddsd  %xmm4, %xmm9, %xmm9
        vmovsd  %xmm9, 128(%rsp)
        vmulsd  %xmm2, %xmm6, %xmm9
        vmovsd  %xmm9, 136(%rsp)
        vmulsd  %xmm3, %xmm6, %xmm9
        vmovsd  %xmm9, 144(%rsp)
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, 152(%rsp)

        /* ---- Davis wave-speed estimates ---- */
        vmovsd  8(%r12), %xmm0          /* uL */
        vsubsd  %xmm14, %xmm0, %xmm0    /* uL - aL */
        vmovsd  8(%r13), %xmm1          /* uR */
        vsubsd  %xmm13, %xmm1, %xmm1    /* uR - aR */
        vminsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm2, 160(%rsp)        /* SL */

        vmovsd  8(%r12), %xmm0
        vaddsd  %xmm14, %xmm0, %xmm0    /* uL + aL */
        vmovsd  8(%r13), %xmm1
        vaddsd  %xmm13, %xmm1, %xmm1    /* uR + aR */
        vmaxsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm2, 168(%rsp)        /* SR */

        /* ---- hybrid / shock-flag selection ---- */
        testq   %r8, %r8
        jz      .Lhllc                  /* hybrid == 0 -> HLLC */
        movq    (%r14), %rax            /* shock[f]   (cell f-1) */
        orq     8(%r14), %rax           /* shock[f+1] (cell f  ) */
        jnz     .Lhlle                  /* shocked cell -> HLLE  */

        /* ======================= HLLC solver ======================= */
.Lhllc:
        vmovsd  160(%rsp), %xmm0        /* SL */
        vcomisd .Lc0(%rip), %xmm0
        jae     .LcopyFL                /* SL >= 0 : left physical flux */

        /* contact speed and contact pressure */
        vmovsd  160(%rsp), %xmm0        /* SL */
        vmovsd  168(%rsp), %xmm1        /* SR */
        vmovsd  8(%r12), %xmm2          /* uL */
        vmovsd  8(%r13), %xmm3          /* uR */
        vsubsd  %xmm2, %xmm0, %xmm0     /* SL - uL */
        vsubsd  %xmm3, %xmm1, %xmm1     /* SR - uR */
        vmovsd  0(%r12), %xmm4          /* rhoL */
        vmovsd  0(%r13), %xmm5          /* rhoR */

        /* den = rhoR*(SR-uR) - rhoL*(SL-uL) */
        vmulsd  %xmm1, %xmm5, %xmm6
        vmulsd  %xmm0, %xmm4, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6     /* den */

        /* num = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
        vmulsd  %xmm3, %xmm5, %xmm7     /* rhoR*uR */
        vmulsd  %xmm1, %xmm7, %xmm7     /* rhoR*uR*(SR-uR) */
        vmulsd  %xmm2, %xmm4, %xmm8     /* rhoL*uL */
        vmulsd  %xmm0, %xmm8, %xmm8     /* rhoL*uL*(SL-uL) */
        vsubsd  %xmm8, %xmm7, %xmm7
        vsubsd  32(%r13), %xmm7, %xmm7  /* - pR */
        vaddsd  32(%r12), %xmm7, %xmm7  /* + pL */
        vdivsd  %xmm6, %xmm7, %xmm7     /* qs */

        /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
        vsubsd  %xmm2, %xmm7, %xmm8     /* qs - uL */
        vmulsd  %xmm4, %xmm8, %xmm8
        vmulsd  %xmm0, %xmm8, %xmm8
        vaddsd  32(%r12), %xmm8, %xmm8  /* ps */

        /* side / wave-speed selection */
        vcomisd .Lc0(%rip), %xmm7
        jae     .Lstar_left             /* qs >= 0 */
        vmovsd  168(%rsp), %xmm0
        vcomisd .Lc0(%rip), %xmm0
        jae     .Lstar_right            /* SR >= 0 */
        jmp     .LcopyFR                /* SR < 0 */

.Lstar_left:
        movq    %r12, %rax              /* left primitive state */
        xorl    %ecx, %ecx              /* stack base of U_L    */
        vmovsd  160(%rsp), %xmm0        /* S = SL */
        jmp     .Lstar

.Lstar_right:
        movq    %r13, %rax              /* right primitive state */
        movl    $80, %ecx               /* stack base of U_R     */
        vmovsd  168(%rsp), %xmm0        /* S = SR */

        /*
         *  On entry to .Lstar:
         *     xmm0 = S, xmm7 = qs, xmm8 = ps
         *     rax  = state pointer of the chosen side
         *     rcx  = 0 (left) or 80 (right)
         *  U is at rcx(%rsp), F at 40+rcx(%rsp)
         */
.Lstar:
        vsubsd  %xmm7, %xmm0, %xmm1     /* d = S - qs */
        vmovsd  8(%rax), %xmm2          /* u */
        vsubsd  %xmm2, %xmm0, %xmm2     /* S - u */
        vdivsd  %xmm1, %xmm2, %xmm2     /* r = (S-u)/d */

        /* star state */
        vmovsd  0(%rax), %xmm3          /* rho */
        vmulsd  %xmm2, %xmm3, %xmm3     /* star0 = rho*r */
        vmulsd  %xmm7, %xmm3, %xmm4     /* star1 = rho*r*qs */
        vmovsd  16(%rax), %xmm5         /* v */
        vmulsd  0(%rax), %xmm5, %xmm5   /* rho*v */
        vmulsd  %xmm2, %xmm5, %xmm5     /* star2 */
        vmovsd  24(%rax), %xmm6         /* w */
        vmulsd  0(%rax), %xmm6, %xmm6   /* rho*w */
        vmulsd  %xmm2, %xmm6, %xmm6     /* star3 */

        vmulsd  %xmm7, %xmm8, %xmm9     /* ps*qs */
        vmovsd  32(%rax), %xmm10        /* p */
        vmulsd  8(%rax), %xmm10, %xmm10 /* p*u */
        vsubsd  %xmm10, %xmm9, %xmm9    /* ps*qs - p*u */
        vdivsd  %xmm1, %xmm9, %xmm9     /* /d */
        vmovsd  32(%rsp,%rcx,1), %xmm10 /* E */
        vmulsd  %xmm2, %xmm10, %xmm10   /* E*r */
        vaddsd  %xmm9, %xmm10, %xmm10   /* star4 */

        /* flux = F + S*(star - U) */
        vsubsd  (%rsp,%rcx,1), %xmm3, %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  40(%rsp,%rcx,1), %xmm3, %xmm3
        vmovsd  %xmm3, (%r15)

        vsubsd  8(%rsp,%rcx,1), %xmm4, %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vaddsd  48(%rsp,%rcx,1), %xmm4, %xmm4
        vmovsd  %xmm4, 8(%r15)

        vsubsd  16(%rsp,%rcx,1), %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  56(%rsp,%rcx,1), %xmm5, %xmm5
        vmovsd  %xmm5, 16(%r15)

        vsubsd  24(%rsp,%rcx,1), %xmm6, %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vaddsd  64(%rsp,%rcx,1), %xmm6, %xmm6
        vmovsd  %xmm6, 24(%r15)

        vsubsd  32(%rsp,%rcx,1), %xmm10, %xmm10
        vmulsd  %xmm0, %xmm10, %xmm10
        vaddsd  72(%rsp,%rcx,1), %xmm10, %xmm10
        vmovsd  %xmm10, 32(%r15)
        jmp     .Lnext

        /* ======================= HLLE solver ======================= */
.Lhlle:
        vmovsd  160(%rsp), %xmm0        /* SL */
        vcomisd .Lc0(%rip), %xmm0
        ja      .LcopyFL                /* SL > 0  -> left flux  */
        vmovsd  168(%rsp), %xmm1        /* SR */
        vcomisd .Lc0(%rip), %xmm1
        jb      .LcopyFR                /* SR < 0  -> right flux */

        /* (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL) */
        vsubsd  %xmm0, %xmm1, %xmm2     /* SR - SL */
        vmulsd  %xmm0, %xmm1, %xmm3     /* SR*SL   */
        vmovsd  %xmm3, 176(%rsp)
        vmovsd  %xmm2, 184(%rsp)

        vbroadcastsd 168(%rsp), %ymm4   /* SR      */
        vbroadcastsd 160(%rsp), %ymm5   /* SL      */
        vbroadcastsd 176(%rsp), %ymm6   /* SR*SL   */
        vbroadcastsd 184(%rsp), %ymm2   /* SR-SL   */

        vmovupd 40(%rsp), %ymm7         /* F_L[0..3] */
        vmovupd 120(%rsp), %ymm8        /* F_R[0..3] */
        vmovupd 80(%rsp), %ymm9         /* U_R[0..3] */
        vmovupd 0(%rsp), %ymm10         /* U_L[0..3] */
        vmulpd  %ymm4, %ymm7, %ymm7     /* SR*F_L */
        vmulpd  %ymm5, %ymm8, %ymm8     /* SL*F_R */
        vsubpd  %ymm8, %ymm7, %ymm7
        vsubpd  %ymm10, %ymm9, %ymm9    /* U_R - U_L */
        vmulpd  %ymm6, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm7, %ymm7
        vdivpd  %ymm2, %ymm7, %ymm7
        vmovupd %ymm7, (%r15)

        /* 5th component */
        vmovsd  72(%rsp), %xmm5         /* F_L[4] */
        vmulsd  168(%rsp), %xmm5, %xmm5 /* SR*F_L[4] */
        vmovsd  152(%rsp), %xmm6        /* F_R[4] */
        vmulsd  160(%rsp), %xmm6, %xmm6 /* SL*F_R[4] */
        vsubsd  %xmm6, %xmm5, %xmm5
        vmovsd  112(%rsp), %xmm6        /* U_R[4] */
        vsubsd  32(%rsp), %xmm6, %xmm6  /* U_R[4]-U_L[4] */
        vmulsd  176(%rsp), %xmm6, %xmm6 /* SR*SL*(...) */
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  184(%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, 32(%r15)
        jmp     .Lnext

        /* ---------------- direct copies ---------------- */
.LcopyFL:
        vmovupd 40(%rsp), %ymm0
        vmovupd %ymm0, (%r15)
        vmovsd  72(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r15)
        jmp     .Lnext

.LcopyFR:
        vmovupd 120(%rsp), %ymm0
        vmovupd %ymm0, (%r15)
        vmovsd  152(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r15)
        jmp     .Lnext

        /* ---------------- degenerate states: zero flux ---------------- */
.Lzero:
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r15)
        vmovsd  %xmm0, 32(%r15)

        /* ---------------- next face ---------------- */
.Lnext:
        addq    $56, %r12
        addq    $56, %r13
        addq    $8, %r14
        addq    $40, %r15
        decq    %rbx
        jnz     .Lloop

        vzeroupper
        addq    $192, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5
.Lc0:
        .double 0.0
