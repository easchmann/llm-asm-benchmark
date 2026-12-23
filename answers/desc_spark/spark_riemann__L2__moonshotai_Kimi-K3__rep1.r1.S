/* ------------------------------------------------------------------
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * System V ABI:
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock,
 *   r8 = hybrid, xmm0 = tiny, r9 = flux
 *
 * For each face f (0..n):
 *   L state = qp cell f-1  -> qp + 56*f
 *   R state = qm cell f    -> qm + 56*(f+1)
 *   shock flags: shock[f] (cell f-1), shock[f+1] (cell f)
 *   output: flux + 40*f
 *
 * Register use inside the loop:
 *   r11 = &L state, rbx = &R state, r12 = &flux face, r10 = f
 *   xmm0 = tiny (preserved)
 *   xmm1..xmm5  = rho_L, u_L, v_L, w_L, p_L
 *   xmm8..xmm12 = rho_R, u_R, v_R, w_R, p_R
 *   xmm6,xmm7,xmm13,xmm14,xmm15 = scratch
 *
 * Stack slots (rsp-relative):
 *    0  S_L           8  S_R
 *   16  q*           24  p*
 *   32  N_L          40  N_R
 *   48  E_L          56  E_R
 *   64  U_L[0..4]   104  F_L[0..4]
 *  144  U_R[0..4]   184  F_R[0..4]
 * ------------------------------------------------------------------ */
    .text
    .globl  spark_riemann
    .type   spark_riemann, @function
spark_riemann:
    pushq   %rbx
    pushq   %r12
    subq    $232, %rsp

    movq    %rdx, %r11          /* L state pointer: qp + 56*f          */
    leaq    56(%rsi), %rbx      /* R state pointer: qm + 56*(f+1)      */
    movq    %r9,  %r12          /* output pointer:  flux + 40*f        */
    xorl    %r10d, %r10d        /* f = 0                               */

.Lface:
    /* ------------- tiny-threshold test (both sides) ------------- */
    movsd   (%r11), %xmm1       /* rho_L */
    comisd  %xmm0, %xmm1
    jb      .Lzero              /* rho_L < tiny */
    movsd   32(%r11), %xmm5     /* p_L   */
    comisd  %xmm0, %xmm5
    jb      .Lzero              /* p_L   < tiny */
    movsd   (%rbx), %xmm8       /* rho_R */
    comisd  %xmm0, %xmm8
    jb      .Lzero              /* rho_R < tiny */
    movsd   32(%rbx), %xmm12    /* p_R   */
    comisd  %xmm0, %xmm12
    jb      .Lzero              /* p_R   < tiny */

    movsd   8(%r11),  %xmm2     /* u_L     */
    movsd   16(%r11), %xmm3     /* v_L     */
    movsd   24(%r11), %xmm4     /* w_L     */
    movsd   40(%r11), %xmm6     /* gamma_L */
    movsd   8(%rbx),  %xmm9     /* u_R     */
    movsd   16(%rbx), %xmm10    /* v_R     */
    movsd   24(%rbx), %xmm11    /* w_R     */
    movsd   40(%rbx), %xmm13    /* gamma_R */

    /* ------------- E_L = 0.5*rho_L*|u_L|^2 + eps_L ------------- */
    movapd  %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm15
    movapd  %xmm4, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm15       /* |u_L|^2 */
    mulsd   %xmm1, %xmm15
    mulsd   .LC0(%rip), %xmm15
    addsd   48(%r11), %xmm15    /* + eps_L */
    movsd   %xmm15, 48(%rsp)    /* E_L */

    /* ------------- signal speeds S_L, S_R ------------- */
    movapd  %xmm6, %xmm15       /* c_L = sqrt(gamma_L*p_L/rho_L) */
    mulsd   %xmm5, %xmm15
    divsd   %xmm1, %xmm15
    sqrtsd  %xmm15, %xmm15
    movapd  %xmm2, %xmm7
    subsd   %xmm15, %xmm7       /* u_L - c_L */
    movapd  %xmm2, %xmm14
    addsd   %xmm15, %xmm14      /* u_L + c_L */

    movapd  %xmm13, %xmm15      /* c_R = sqrt(gamma_R*p_R/rho_R) */
    mulsd   %xmm12, %xmm15
    divsd   %xmm8, %xmm15
    sqrtsd  %xmm15, %xmm15
    movapd  %xmm9, %xmm6
    subsd   %xmm15, %xmm6       /* u_R - c_R */
    movapd  %xmm9, %xmm13
    addsd   %xmm15, %xmm13      /* u_R + c_R */

    minsd   %xmm6, %xmm7        /* S_L = min(u_L-c_L, u_R-c_R) */
    movsd   %xmm7, 0(%rsp)
    maxsd   %xmm13, %xmm14      /* S_R = max(u_L+c_L, u_R+c_R) */
    movsd   %xmm14, 8(%rsp)

    /* ------------- E_R = 0.5*rho_R*|u_R|^2 + eps_R ------------- */
    movapd  %xmm9, %xmm15
    mulsd   %xmm9, %xmm15
    movapd  %xmm10, %xmm7
    mulsd   %xmm10, %xmm7
    addsd   %xmm7, %xmm15
    movapd  %xmm11, %xmm7
    mulsd   %xmm11, %xmm7
    addsd   %xmm7, %xmm15       /* |u_R|^2 */
    mulsd   %xmm8, %xmm15
    mulsd   .LC0(%rip), %xmm15
    addsd   48(%rbx), %xmm15    /* + eps_R */
    movsd   %xmm15, 56(%rsp)    /* E_R */

    /* ------------- U_L and F_L ------------- */
    movapd  %xmm1, %xmm15
    mulsd   %xmm2, %xmm15       /* rho_L*u_L */
    movsd   %xmm1,  64(%rsp)    /* U_L0 = rho_L */
    movsd   %xmm15, 72(%rsp)    /* U_L1 = rho_L*u_L */
    movsd   %xmm15, 104(%rsp)   /* F_L0 = rho_L*u_L */
    movapd  %xmm1, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 80(%rsp)     /* U_L2 = rho_L*v_L */
    movapd  %xmm1, %xmm7
    mulsd   %xmm4, %xmm7
    movsd   %xmm7, 88(%rsp)     /* U_L3 = rho_L*w_L */
    movsd   48(%rsp), %xmm7
    movsd   %xmm7, 96(%rsp)     /* U_L4 = E_L */
    movapd  %xmm15, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, 112(%rsp)    /* F_L1 = rho_L*u_L^2 + p_L */
    movapd  %xmm15, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 120(%rsp)    /* F_L2 = rho_L*u_L*v_L */
    movapd  %xmm15, %xmm7
    mulsd   %xmm4, %xmm7
    movsd   %xmm7, 128(%rsp)    /* F_L3 = rho_L*u_L*w_L */
    movsd   48(%rsp), %xmm7
    addsd   %xmm5, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 136(%rsp)    /* F_L4 = (E_L+p_L)*u_L */

    /* ------------- U_R and F_R ------------- */
    movapd  %xmm8, %xmm15
    mulsd   %xmm9, %xmm15       /* rho_R*u_R */
    movsd   %xmm8,  144(%rsp)   /* U_R0 = rho_R */
    movsd   %xmm15, 152(%rsp)   /* U_R1 = rho_R*u_R */
    movsd   %xmm15, 184(%rsp)   /* F_R0 = rho_R*u_R */
    movapd  %xmm8, %xmm7
    mulsd   %xmm10, %xmm7
    movsd   %xmm7, 160(%rsp)    /* U_R2 = rho_R*v_R */
    movapd  %xmm8, %xmm7
    mulsd   %xmm11, %xmm7
    movsd   %xmm7, 168(%rsp)    /* U_R3 = rho_R*w_R */
    movsd   56(%rsp), %xmm7
    movsd   %xmm7, 176(%rsp)    /* U_R4 = E_R */
    movapd  %xmm15, %xmm7
    mulsd   %xmm9, %xmm7
    addsd   %xmm12, %xmm7
    movsd   %xmm7, 192(%rsp)    /* F_R1 = rho_R*u_R^2 + p_R */
    movapd  %xmm15, %xmm7
    mulsd   %xmm10, %xmm7
    movsd   %xmm7, 200(%rsp)    /* F_R2 = rho_R*u_R*v_R */
    movapd  %xmm15, %xmm7
    mulsd   %xmm11, %xmm7
    movsd   %xmm7, 208(%rsp)    /* F_R3 = rho_R*u_R*w_R */
    movsd   56(%rsp), %xmm7
    addsd   %xmm12, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, 216(%rsp)    /* F_R4 = (E_R+p_R)*u_R */

    /* ------------- choose solver ------------- */
    testq   %r8, %r8
    je      .Lhllc              /* hybrid == 0 -> pure HLLC */
    movq    (%rcx,%r10,8), %rax
    orq     8(%rcx,%r10,8), %rax
    jne     .Lhlle              /* shock flag set -> HLLE */

/* ============================ HLLC ============================ */
.Lhllc:
    movsd   0(%rsp), %xmm13
    subsd   %xmm2, %xmm13       /* N_L = S_L - u_L */
    movsd   %xmm13, 32(%rsp)
    movsd   8(%rsp), %xmm15
    subsd   %xmm9, %xmm15       /* N_R = S_R - u_R */
    movsd   %xmm15, 40(%rsp)

    /* q* = (rho_R u_R N_R - rho_L u_L N_L + p_L - p_R)
     *      / (rho_R N_R - rho_L N_L)                        */
    movsd   152(%rsp), %xmm6    /* rho_R*u_R */
    mulsd   %xmm15, %xmm6
    movsd   72(%rsp), %xmm7     /* rho_L*u_L */
    mulsd   %xmm13, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm5, %xmm6        /* + p_L */
    subsd   %xmm12, %xmm6       /* - p_R : numerator */
    movapd  %xmm8, %xmm7
    mulsd   %xmm15, %xmm7       /* rho_R*N_R */
    movapd  %xmm1, %xmm14
    mulsd   %xmm13, %xmm14      /* rho_L*N_L */
    subsd   %xmm14, %xmm7       /* denominator */
    divsd   %xmm7, %xmm6        /* q* */
    movsd   %xmm6, 16(%rsp)

    /* p* = rho_L N_L (q* - u_L) + p_L */
    subsd   %xmm2, %xmm6        /* q* - u_L */
    mulsd   %xmm13, %xmm6       /* * N_L */
    mulsd   %xmm1, %xmm6        /* * rho_L */
    addsd   %xmm5, %xmm6        /* + p_L */
    movsd   %xmm6, 24(%rsp)

    /* region selection */
    xorpd   %xmm15, %xmm15
    movsd   0(%rsp), %xmm7
    comisd  %xmm15, %xmm7
    jae     .LcopyFL            /* S_L >= 0      -> F_L */
    movsd   16(%rsp), %xmm7
    comisd  %xmm15, %xmm7
    jae     .LstarL             /* q* >= 0       -> left star */
    movsd   8(%rsp), %xmm7
    comisd  %xmm15, %xmm7
    jae     .LstarR             /* S_R >= 0      -> right star */
    jmp     .LcopyFR            /* else          -> F_R */

    /* flux = F_L + S_L (U*_L - U_L) */
.LstarL:
    movsd   0(%rsp), %xmm13
    subsd   16(%rsp), %xmm13    /* D_L = S_L - q* */
    movsd   32(%rsp), %xmm14    /* N_L */
    movapd  %xmm1, %xmm6
    mulsd   %xmm14, %xmm6
    divsd   %xmm13, %xmm6       /* us0 = rho_L*N_L/D_L */
    /* component 0 */
    movapd  %xmm6, %xmm7
    subsd   64(%rsp), %xmm7
    mulsd   0(%rsp), %xmm7
    addsd   104(%rsp), %xmm7
    movsd   %xmm7, (%r12)
    /* component 1: us1 = us0*q* */
    movapd  %xmm6, %xmm7
    mulsd   16(%rsp), %xmm7
    subsd   72(%rsp), %xmm7
    mulsd   0(%rsp), %xmm7
    addsd   112(%rsp), %xmm7
    movsd   %xmm7, 8(%r12)
    /* component 2: us2 = rho_L*v_L*N_L/D_L */
    movsd   80(%rsp), %xmm7
    mulsd   %xmm14, %xmm7
    divsd   %xmm13, %xmm7
    subsd   80(%rsp), %xmm7
    mulsd   0(%rsp), %xmm7
    addsd   120(%rsp), %xmm7
    movsd   %xmm7, 16(%r12)
    /* component 3: us3 = rho_L*w_L*N_L/D_L */
    movsd   88(%rsp), %xmm7
    mulsd   %xmm14, %xmm7
    divsd   %xmm13, %xmm7
    subsd   88(%rsp), %xmm7
    mulsd   0(%rsp), %xmm7
    addsd   128(%rsp), %xmm7
    movsd   %xmm7, 24(%r12)
    /* component 4: us4 = (E_L*N_L + p*q* - p_L*u_L)/D_L */
    movsd   48(%rsp), %xmm7     /* E_L */
    mulsd   %xmm14, %xmm7       /* E_L*N_L */
    movsd   24(%rsp), %xmm15    /* p* */
    mulsd   16(%rsp), %xmm15    /* p* q* */
    addsd   %xmm15, %xmm7
    movapd  %xmm5, %xmm15
    mulsd   %xmm2, %xmm15       /* p_L*u_L */
    subsd   %xmm15, %xmm7
    divsd   %xmm13, %xmm7
    subsd   96(%rsp), %xmm7
    mulsd   0(%rsp), %xmm7
    addsd   136(%rsp), %xmm7
    movsd   %xmm7, 32(%r12)
    jmp     .Lnext

    /* flux = F_R + S_R (U*_R - U_R) */
.LstarR:
    movsd   8(%rsp), %xmm13
    subsd   16(%rsp), %xmm13    /* D_R = S_R - q* */
    movsd   40(%rsp), %xmm14    /* N_R */
    movapd  %xmm8, %xmm6
    mulsd   %xmm14, %xmm6
    divsd   %xmm13, %xmm6       /* us0 = rho_R*N_R/D_R */
    /* component 0 */
    movapd  %xmm6, %xmm7
    subsd   144(%rsp), %xmm7
    mulsd   8(%rsp), %xmm7
    addsd   184(%rsp), %xmm7
    movsd   %xmm7, (%r12)
    /* component 1: us1 = us0*q* */
    movapd  %xmm6, %xmm7
    mulsd   16(%rsp), %xmm7
    subsd   152(%rsp), %xmm7
    mulsd   8(%rsp), %xmm7
    addsd   192(%rsp), %xmm7
    movsd   %xmm7, 8(%r12)
    /* component 2: us2 = rho_R*v_R*N_R/D_R */
    movsd   160(%rsp), %xmm7
    mulsd   %xmm14, %xmm7
    divsd   %xmm13, %xmm7
    subsd   160(%rsp), %xmm7
    mulsd   8(%rsp), %xmm7
    addsd   200(%rsp), %xmm7
    movsd   %xmm7, 16(%r12)
    /* component 3: us3 = rho_R*w_R*N_R/D_R */
    movsd   168(%rsp), %xmm7
    mulsd   %xmm14, %xmm7
    divsd   %xmm13, %xmm7
    subsd   168(%rsp), %xmm7
    mulsd   8(%rsp), %xmm7
    addsd   208(%rsp), %xmm7
    movsd   %xmm7, 24(%r12)
    /* component 4: us4 = (E_R*N_R + p*q* - p_R*u_R)/D_R */
    movsd   56(%rsp), %xmm7     /* E_R */
    mulsd   %xmm14, %xmm7       /* E_R*N_R */
    movsd   24(%rsp), %xmm15    /* p* */
    mulsd   16(%rsp), %xmm15    /* p* q* */
    addsd   %xmm15, %xmm7
    movapd  %xmm12, %xmm15
    mulsd   %xmm9, %xmm15       /* p_R*u_R */
    subsd   %xmm15, %xmm7
    divsd   %xmm13, %xmm7
    subsd   176(%rsp), %xmm7
    mulsd   8(%rsp), %xmm7
    addsd   216(%rsp), %xmm7
    movsd   %xmm7, 32(%r12)
    jmp     .Lnext

/* ============================ HLLE ============================ */
.Lhlle:
    xorpd   %xmm15, %xmm15
    movsd   0(%rsp), %xmm7      /* S_L */
    comisd  %xmm15, %xmm7
    ja      .LcopyFL            /* S_L > 0  -> F_L */
    movsd   8(%rsp), %xmm7      /* S_R */
    comisd  %xmm15, %xmm7
    jb      .LcopyFR            /* S_R < 0  -> F_R */

    /* flux = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movsd   8(%rsp), %xmm13     /* S_R */
    movsd   0(%rsp), %xmm14     /* S_L */
    movapd  %xmm13, %xmm6
    subsd   %xmm14, %xmm6       /* denom = S_R - S_L */
    movapd  %xmm13, %xmm15
    mulsd   %xmm14, %xmm15      /* S_R*S_L */
    xorl    %eax, %eax          /* byte offset k = 0,8,...,32 */
.Lhlle_k:
    movsd   104(%rsp,%rax,1), %xmm7 /* F_L[k] */
    mulsd   %xmm13, %xmm7           /* S_R*F_L[k] */
    movsd   184(%rsp,%rax,1), %xmm9 /* F_R[k] */
    mulsd   %xmm14, %xmm9           /* S_L*F_R[k] */
    subsd   %xmm9, %xmm7
    movsd   144(%rsp,%rax,1), %xmm9 /* U_R[k] */
    subsd   64(%rsp,%rax,1), %xmm9  /* U_R[k]-U_L[k] */
    mulsd   %xmm15, %xmm9           /* * S_R*S_L */
    addsd   %xmm9, %xmm7
    divsd   %xmm6, %xmm7
    movsd   %xmm7, (%r12,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lhlle_k
    jmp     .Lnext

/* ===================== copy / zero helpers ===================== */
.LcopyFL:
    movupd  104(%rsp), %xmm7
    movupd  %xmm7, (%r12)
    movupd  120(%rsp), %xmm7
    movupd  %xmm7, 16(%r12)
    movsd   136(%rsp), %xmm7
    movsd   %xmm7, 32(%r12)
    jmp     .Lnext

.LcopyFR:
    movupd  184(%rsp), %xmm7
    movupd  %xmm7, (%r12)
    movupd  200(%rsp), %xmm7
    movupd  %xmm7, 16(%r12)
    movsd   216(%rsp), %xmm7
    movsd   %xmm7, 32(%r12)
    jmp     .Lnext

.Lzero:
    xorpd   %xmm7, %xmm7
    movsd   %xmm7, (%r12)
    movsd   %xmm7, 8(%r12)
    movsd   %xmm7, 16(%r12)
    movsd   %xmm7, 24(%r12)
    movsd   %xmm7, 32(%r12)

/* ===================== loop advance ===================== */
.Lnext:
    addq    $56, %r11           /* next L state */
    addq    $56, %rbx           /* next R state */
    addq    $40, %r12           /* next flux face */
    incq    %r10
    cmpq    %rdi, %r10
    jbe     .Lface              /* f <= n */

    addq    $232, %rsp
    popq    %r12
    popq    %rbx
    ret
    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LC0:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
