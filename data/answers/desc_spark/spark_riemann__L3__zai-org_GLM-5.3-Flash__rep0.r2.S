/* spark_riemann: HLLC/HLLE approximate Riemann solver.
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux);
 *
 * Left state of face f  = qp[7*f+v]     (right face of cell f-1)
 * Right state of face f = qm[7*(f+1)+v] (left face of cell f)
 *
 * GNU assembler, AT&T syntax, x86-64 System V. SSE2 scalar only.
 */

    .text
    .p2align 4
    .globl spark_riemann
    .type  spark_riemann, @function

/* Stack frame layout (doubles, offsets from %rsp):
 *   0 SL      8 SR     16 qs     24 ps
 *  32 rhoL   40 uL     48 vL     56 wL     64 pL    72 EL    80 cL
 *  88 rhoR   96 uR    104 vR    112 wR    120 pR   128 ER   136 cR
 * 144..176 F_L0..F_L4      184..216 F_R0..F_R4
 * 224..256 U_L0..U_L4      264..296 U_R0..U_R4
 * 304 tiny   312 0.5
 */
spark_riemann:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    sub    $344, %rsp

    mov    %rdx, %r12               /* qp cursor : left  state of each face */
    lea    56(%rsi), %r13           /* qm cursor : right state of each face  */
                                    /* (right state is cell f, i.e. 7*(f+1)) */
    mov    %rcx, %r14               /* shock cursor                  */
    mov    %r9,  %rbx               /* flux cursor                   */
    lea    1(%rdi), %rdi            /* number of faces = n+1          */
    movsd  %xmm0, 304(%rsp)         /* tiny                           */
    mov    $0x3fe0000000000000, %rax/* 0.5                            */
    movq   %rax, %xmm0
    movsd  %xmm0, 312(%rsp)

.Lloop:
    /* ---- if any density/pressure lies in (0,tiny): flux = 0 ---- */
    movsd  304(%rsp), %xmm0         /* tiny */
    movsd  (%r12), %xmm1            /* rhoL */
    minsd  32(%r12), %xmm1          /* min(rhoL,pL) */
    movsd  (%r13), %xmm2            /* rhoR */
    minsd  32(%r13), %xmm2          /* min(rhoR,pR) */
    minsd  %xmm2, %xmm1
    comisd %xmm0, %xmm1
    jb     .Lzero                   /* min < tiny -> zero flux */

    /* ---- left state: right face of cell f-1, from qp ---- */
    movsd  (%r12), %xmm1
    movsd  %xmm1, 32(%rsp)          /* rhoL */
    movsd  8(%r12), %xmm1
    movsd  %xmm1, 40(%rsp)          /* uL  */
    movsd  16(%r12), %xmm1
    movsd  %xmm1, 48(%rsp)          /* vL  */
    movsd  24(%r12), %xmm1
    movsd  %xmm1, 56(%rsp)          /* wL  */
    movsd  32(%r12), %xmm1
    movsd  %xmm1, 64(%rsp)          /* pL  */
    movsd  40(%r12), %xmm2          /* gamma */
    mulsd  %xmm1, %xmm2             /* gamma*p */
    divsd  32(%rsp), %xmm2          /* /rho */
    sqrtsd %xmm2, %xmm2
    movsd  %xmm2, 80(%rsp)          /* cL */
    movsd  40(%rsp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  48(%rsp), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm0
    movsd  56(%rsp), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm0             /* u^2+v^2+w^2 */
    mulsd  32(%rsp), %xmm0          /* *rho */
    mulsd  312(%rsp), %xmm0         /* *0.5 */
    addsd  48(%r12), %xmm0          /* + internal energy */
    movsd  %xmm0, 72(%rsp)          /* EL */

    /* ---- right state: left face of cell f, from qm ---- */
    movsd  (%r13), %xmm1
    movsd  %xmm1, 88(%rsp)          /* rhoR */
    movsd  8(%r13), %xmm1
    movsd  %xmm1, 96(%rsp)          /* uR  */
    movsd  16(%r13), %xmm1
    movsd  %xmm1, 104(%rsp)         /* vR  */
    movsd  24(%r13), %xmm1
    movsd  %xmm1, 112(%rsp)         /* wR  */
    movsd  32(%r13), %xmm1
    movsd  %xmm1, 120(%rsp)         /* pR  */
    movsd  40(%r13), %xmm2          /* gamma */
    mulsd  %xmm1, %xmm2
    divsd  88(%rsp), %xmm2
    sqrtsd %xmm2, %xmm2
    movsd  %xmm2, 136(%rsp)         /* cR */
    movsd  96(%rsp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  104(%rsp), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm0
    movsd  112(%rsp), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm0
    mulsd  88(%rsp), %xmm0
    mulsd  312(%rsp), %xmm0
    addsd  48(%r13), %xmm0
    movsd  %xmm0, 128(%rsp)         /* ER */

    /* ---- Davis wave speeds: SL = min(u-c), SR = max(u+c) ---- */
    movsd  40(%rsp), %xmm1          /* uL */
    subsd  80(%rsp), %xmm1          /* uL - cL */
    movsd  96(%rsp), %xmm2          /* uR */
    subsd  136(%rsp), %xmm2         /* uR - cR */
    minsd  %xmm2, %xmm1
    movsd  %xmm1, (%rsp)            /* SL */
    movsd  40(%rsp), %xmm1
    addsd  80(%rsp), %xmm1          /* uL + cL */
    movsd  96(%rsp), %xmm2
    addsd  136(%rsp), %xmm2         /* uR + cR */
    maxsd  %xmm2, %xmm1
    movsd  %xmm1, 8(%rsp)           /* SR */

    /* ---- left conserved vector U_L and physical flux F_L ---- */
    movsd  32(%rsp), %xmm1          /* rhoL */
    movsd  %xmm1, 224(%rsp)         /* U_L0 = rho */
    mulsd  40(%rsp), %xmm1          /* rho*u */
    movsd  %xmm1, 232(%rsp)         /* U_L1 */
    movsd  %xmm1, 144(%rsp)         /* F_L0 */
    mulsd  40(%rsp), %xmm1          /* rho*u*u */
    addsd  64(%rsp), %xmm1          /* + p */
    movsd  %xmm1, 152(%rsp)         /* F_L1 */
    movsd  32(%rsp), %xmm1
    mulsd  48(%rsp), %xmm1          /* rho*v */
    movsd  %xmm1, 240(%rsp)         /* U_L2 */
    mulsd  40(%rsp), %xmm1          /* rho*v*u */
    movsd  %xmm1, 160(%rsp)         /* F_L2 */
    movsd  32(%rsp), %xmm1
    mulsd  56(%rsp), %xmm1          /* rho*w */
    movsd  %xmm1, 248(%rsp)         /* U_L3 */
    mulsd  40(%rsp), %xmm1
    movsd  %xmm1, 168(%rsp)         /* F_L3 */
    movsd  72(%rsp), %xmm1          /* E */
    addsd  64(%rsp), %xmm1          /* E+p */
    mulsd  40(%rsp), %xmm1          /* (E+p)*u */
    movsd  %xmm1, 176(%rsp)         /* F_L4 */
    movsd  72(%rsp), %xmm1
    movsd  %xmm1, 256(%rsp)         /* U_L4 = E */

    /* ---- right conserved vector U_R and physical flux F_R ---- */
    movsd  88(%rsp), %xmm1
    movsd  %xmm1, 264(%rsp)         /* U_R0 */
    mulsd  96(%rsp), %xmm1
    movsd  %xmm1, 272(%rsp)         /* U_R1 */
    movsd  %xmm1, 184(%rsp)         /* F_R0 */
    mulsd  96(%rsp), %xmm1
    addsd  120(%rsp), %xmm1
    movsd  %xmm1, 192(%rsp)         /* F_R1 */
    movsd  88(%rsp), %xmm1
    mulsd  104(%rsp), %xmm1
    movsd  %xmm1, 280(%rsp)         /* U_R2 */
    mulsd  96(%rsp), %xmm1
    movsd  %xmm1, 200(%rsp)         /* F_R2 */
    movsd  88(%rsp), %xmm1
    mulsd  112(%rsp), %xmm1
    movsd  %xmm1, 288(%rsp)         /* U_R3 */
    mulsd  96(%rsp), %xmm1
    movsd  %xmm1, 208(%rsp)         /* F_R3 */
    movsd  128(%rsp), %xmm1
    addsd  120(%rsp), %xmm1
    mulsd  96(%rsp), %xmm1
    movsd  %xmm1, 216(%rsp)         /* F_R4 */
    movsd  128(%rsp), %xmm1
    movsd  %xmm1, 296(%rsp)         /* U_R4 */

    /* ---- solver selection: hybrid && (shock[f-1] || shock[f]) -> HLLE ---- */
    test   %r8, %r8
    jz     .Lhllc
    mov    (%r14), %rax             /* shock flag of cell f-1 */
    or     8(%r14), %rax            /* shock flag of cell f   */
    jnz    .Lhlle

.Lhllc:
    xorps  %xmm6, %xmm6
    movsd  (%rsp), %xmm0            /* SL */
    comisd %xmm6, %xmm0
    jae    .LoutL                   /* SL >= 0 -> left physical flux */

    /* ---- contact speed qs and contact pressure ps ---- */
    movsd  88(%rsp), %xmm0
    mulsd  96(%rsp), %xmm0          /* rhoR*uR */
    movsd  8(%rsp), %xmm1           /* SR */
    subsd  96(%rsp), %xmm1          /* SR-uR */
    mulsd  %xmm1, %xmm0             /* rhoR*uR*(SR-uR) */
    movsd  32(%rsp), %xmm2
    mulsd  40(%rsp), %xmm2          /* rhoL*uL */
    movsd  (%rsp), %xmm3            /* SL */
    subsd  40(%rsp), %xmm3          /* SL-uL */
    mulsd  %xmm3, %xmm2             /* rhoL*uL*(SL-uL) */
    movsd  %xmm0, %xmm4
    subsd  %xmm2, %xmm4             /* A - B */
    addsd  64(%rsp), %xmm4          /* + pL */
    subsd  120(%rsp), %xmm4         /* - pR -> numerator */
    movsd  %xmm1, %xmm5
    mulsd  88(%rsp), %xmm5          /* rhoR*(SR-uR) */
    movsd  %xmm3, %xmm6
    mulsd  32(%rsp), %xmm6          /* rhoL*(SL-uL) */
    subsd  %xmm6, %xmm5             /* denominator */
    divsd  %xmm5, %xmm4             /* qs */
    movsd  %xmm4, 16(%rsp)
    movsd  %xmm4, %xmm0
    subsd  40(%rsp), %xmm0          /* qs-uL */
    mulsd  %xmm6, %xmm0             /* rhoL*(SL-uL)*(qs-uL) */
    addsd  64(%rsp), %xmm0          /* + pL -> ps */
    movsd  %xmm0, 24(%rsp)

    /* ---- qs >= 0 -> left star; qs < 0 & SR >= 0 -> right star; else F_R ---- */
    xorps  %xmm6, %xmm6
    movsd  16(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae    .LstarL
    movsd  8(%rsp), %xmm0           /* SR */
    comisd %xmm6, %xmm0
    jae    .LstarR
    jmp    .LoutR

.Lhlle:
    xorps  %xmm6, %xmm6
    movsd  (%rsp), %xmm0            /* SL */
    comisd %xmm6, %xmm0
    ja     .LoutL                   /* SL > 0 -> left physical flux */
    movsd  8(%rsp), %xmm0           /* SR */
    comisd %xmm6, %xmm0
    jb     .LoutR                   /* SR < 0 -> right physical flux */

    /* HLLE mix: (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL)
     * xmm15 = SR, xmm14 = SL, xmm13 = SR-SL, xmm12 = SR*SL */
    movsd  8(%rsp), %xmm15          /* SR */
    movsd  (%rsp), %xmm14           /* SL */
    movsd  %xmm15, %xmm13
    subsd  %xmm14, %xmm13           /* D = SR - SL */
    movsd  %xmm15, %xmm12
    mulsd  %xmm14, %xmm12           /* SR*SL */
    /* component 0 */
    movsd  144(%rsp), %xmm0         /* F_L0 */
    mulsd  %xmm15, %xmm0            /* SR*F_L0 */
    movsd  184(%rsp), %xmm1         /* F_R0 */
    mulsd  %xmm14, %xmm1            /* SL*F_R0 */
    subsd  %xmm1, %xmm0
    movsd  264(%rsp), %xmm1         /* U_R0 */
    subsd  224(%rsp), %xmm1         /* U_R0-U_L0 */
    mulsd  %xmm12, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm13, %xmm0
    movsd  %xmm0, (%rbx)
    /* component 1 */
    movsd  152(%rsp), %xmm0
    mulsd  %xmm15, %xmm0            /* SR*F_L1 */
    movsd  192(%rsp), %xmm1
    mulsd  %xmm14, %xmm1            /* SL*F_R1 */
    subsd  %xmm1, %xmm0
    movsd  272(%rsp), %xmm1
    subsd  232(%rsp), %xmm1
    mulsd  %xmm12, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm13, %xmm0
    movsd  %xmm0, 8(%rbx)
    /* component 2 */
    movsd  160(%rsp), %xmm0
    mulsd  %xmm15, %xmm0            /* SR*F_L2 */
    movsd  200(%rsp), %xmm1
    mulsd  %xmm14, %xmm1            /* SL*F_R2 */
    subsd  %xmm1, %xmm0
    movsd  280(%rsp), %xmm1
    subsd  240(%rsp), %xmm1
    mulsd  %xmm12, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm13, %xmm0
    movsd  %xmm0, 16(%rbx)
    /* component 3 */
    movsd  168(%rsp), %xmm0
    mulsd  %xmm15, %xmm0            /* SR*F_L3 */
    movsd  208(%rsp), %xmm1
    mulsd  %xmm14, %xmm1            /* SL*F_R3 */
    subsd  %xmm1, %xmm0
    movsd  288(%rsp), %xmm1
    subsd  248(%rsp), %xmm1
    mulsd  %xmm12, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm13, %xmm0
    movsd  %xmm0, 24(%rbx)
    /* component 4 */
    movsd  176(%rsp), %xmm0
    mulsd  %xmm15, %xmm0            /* SR*F_L4 */
    movsd  216(%rsp), %xmm1
    mulsd  %xmm14, %xmm1            /* SL*F_R4 */
    subsd  %xmm1, %xmm0
    movsd  296(%rsp), %xmm1
    subsd  256(%rsp), %xmm1
    mulsd  %xmm12, %xmm1
    addsd  %xmm1, %xmm0
    divsd  %xmm13, %xmm0
    movsd  %xmm0, 32(%rbx)
    jmp    .Ladv

.LstarL:
    /* left star state, S = SL */
    movsd  (%rsp), %xmm7            /* S */
    movsd  40(%rsp), %xmm8          /* uL */
    movsd  %xmm7, %xmm9
    subsd  %xmm8, %xmm9             /* S-u */
    movsd  %xmm7, %xmm10
    subsd  16(%rsp), %xmm10         /* S-qs */
    divsd  %xmm10, %xmm9            /* r */
    movsd  32(%rsp), %xmm11         /* rhoL */
    /* mass */
    movsd  %xmm11, %xmm0
    mulsd  %xmm9, %xmm0             /* rho*r */
    subsd  %xmm11, %xmm0            /* rho*r - rho */
    mulsd  %xmm7, %xmm0
    addsd  144(%rsp), %xmm0
    movsd  %xmm0, (%rbx)
    /* x-momentum */
    movsd  %xmm11, %xmm0
    mulsd  %xmm9, %xmm0             /* rho*r */
    mulsd  16(%rsp), %xmm0          /* rho*r*qs */
    movsd  %xmm11, %xmm1
    mulsd  40(%rsp), %xmm1          /* rho*u */
    subsd  %xmm1, %xmm0
    mulsd  %xmm7, %xmm0
    addsd  152(%rsp), %xmm0
    movsd  %xmm0, 8(%rbx)
    /* y-momentum */
    movsd  %xmm11, %xmm0
    mulsd  48(%rsp), %xmm0          /* rho*v */
    movsd  %xmm0, %xmm1
    mulsd  %xmm9, %xmm0             /* rho*v*r */
    subsd  %xmm1, %xmm0
    mulsd  %xmm7, %xmm0
    addsd  160(%rsp), %xmm0
    movsd  %xmm0, 16(%rbx)
    /* z-momentum */
    movsd  %xmm11, %xmm0
    mulsd  56(%rsp), %xmm0          /* rho*w */
    movsd  %xmm0, %xmm1
    mulsd  %xmm9, %xmm0
    subsd  %xmm1, %xmm0
    mulsd  %xmm7, %xmm0
    addsd  168(%rsp), %xmm0
    movsd  %xmm0, 24(%rbx)
    /* energy */
    movsd  72(%rsp), %xmm0          /* EL */
    mulsd  %xmm9, %xmm0             /* E*r */
    movsd  24(%rsp), %xmm1          /* ps */
    mulsd  16(%rsp), %xmm1          /* ps*qs */
    movsd  64(%rsp), %xmm2          /* pL */
    mulsd  40(%rsp), %xmm2          /* pL*uL */
    subsd  %xmm2, %xmm1
    divsd  %xmm10, %xmm1            /* /(S-qs) */
    addsd  %xmm1, %xmm0             /* star energy */
    subsd  72(%rsp), %xmm0          /* - E */
    mulsd  %xmm7, %xmm0
    addsd  176(%rsp), %xmm0         /* + F_L4 */
    movsd  %xmm0, 32(%rbx)
    jmp    .Ladv

.LstarR:
    /* right star state, S = SR (ps and qs as computed from the left basis) */
    movsd  8(%rsp), %xmm7           /* S */
    movsd  96(%rsp), %xmm8          /* uR */
    movsd  %xmm7, %xmm9
    subsd  %xmm8, %xmm9             /* S-u */
    movsd  %xmm7, %xmm10
    subsd  16(%rsp), %xmm10         /* S-qs */
    divsd  %xmm10, %xmm9            /* r */
    movsd  88(%rsp), %xmm11         /* rhoR */
    /* mass */
    movsd  %xmm11, %xmm0
    mulsd  %xmm9, %xmm0
    subsd  %xmm11, %xmm0
    mulsd  %xmm7, %xmm0
    addsd  184(%rsp), %xmm0
    movsd  %xmm0, (%rbx)
    /* x-momentum */
    movsd  %xmm11, %xmm0
    mulsd  %xmm9, %xmm0
    mulsd  16(%rsp), %xmm0
    movsd  %xmm11, %xmm1
    mulsd  96(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    mulsd  %xmm7, %xmm0
    addsd  192(%rsp), %xmm0
    movsd  %xmm0, 8(%rbx)
    /* y-momentum */
    movsd  %xmm11, %xmm0
    mulsd  104(%rsp), %xmm0
    movsd  %xmm0, %xmm1
    mulsd  %xmm9, %xmm0
    subsd  %xmm1, %xmm0
    mulsd  %xmm7, %xmm0
    addsd  200(%rsp), %xmm0
    movsd  %xmm0, 16(%rbx)
    /* z-momentum */
    movsd  %xmm11, %xmm0
    mulsd  112(%rsp), %xmm0
    movsd  %xmm0, %xmm1
    mulsd  %xmm9, %xmm0
    subsd  %xmm1, %xmm0
    mulsd  %xmm7, %xmm0
    addsd  208(%rsp), %xmm0
    movsd  %xmm0, 24(%rbx)
    /* energy */
    movsd  128(%rsp), %xmm0         /* ER */
    mulsd  %xmm9, %xmm0
    movsd  24(%rsp), %xmm1          /* ps */
    mulsd  16(%rsp), %xmm1          /* ps*qs */
    movsd  120(%rsp), %xmm2         /* pR */
    mulsd  96(%rsp), %xmm2          /* pR*uR */
    subsd  %xmm2, %xmm1
    divsd  %xmm10, %xmm1
    addsd  %xmm1, %xmm0
    subsd  128(%rsp), %xmm0
    mulsd  %xmm7, %xmm0
    addsd  216(%rsp), %xmm0         /* + F_R4 */
    movsd  %xmm0, 32(%rbx)
    jmp    .Ladv

.LoutL:
    movsd  144(%rsp), %xmm0
    movsd  %xmm0, (%rbx)
    movsd  152(%rsp), %xmm0
    movsd  %xmm0, 8(%rbx)
    movsd  160(%rsp), %xmm0
    movsd  %xmm0, 16(%rbx)
    movsd  168(%rsp), %xmm0
    movsd  %xmm0, 24(%rbx)
    movsd  176(%rsp), %xmm0
    movsd  %xmm0, 32(%rbx)
    jmp    .Ladv

.LoutR:
    movsd  184(%rsp), %xmm0
    movsd  %xmm0, (%rbx)
    movsd  192(%rsp), %xmm0
    movsd  %xmm0, 8(%rbx)
    movsd  200(%rsp), %xmm0
    movsd  %xmm0, 16(%rbx)
    movsd  208(%rsp), %xmm0
    movsd  %xmm0, 24(%rbx)
    movsd  216(%rsp), %xmm0
    movsd  %xmm0, 32(%rbx)
    jmp    .Ladv

.Lzero:
    xorps  %xmm3, %xmm3
    movups %xmm3, (%rbx)
    movups %xmm3, 16(%rbx)
    movsd  %xmm3, 32(%rbx)

.Ladv:
    add    $56, %r12
    add    $56, %r13
    add    $8,  %r14
    add    $40, %rbx
    dec    %rdi
    jnz    .Lloop

    add    $344, %rsp
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size spark_riemann, .-spark_riemann
