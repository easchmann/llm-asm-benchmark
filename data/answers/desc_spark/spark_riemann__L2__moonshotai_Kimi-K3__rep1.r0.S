```asm
/* ------------------------------------------------------------------
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * System V ABI:
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock,
 *   r8 = hybrid, xmm0 = tiny, r9 = flux
 *
 * Per face f (0..n):
 *   L = qp cell f-1  -> qp + 56*f
 *   R = qm cell f    -> qm + 56*(f+1)
 *   flags: shock[f] (cell f-1), shock[f+1] (cell f)
 *   out:   flux + 40*f
 *
 * Stack slots (rsp-relative):
 *   0   S_L            8   S_R
 *   16  q*            24   p*
 *   32  N_L           40   N_R
 *   48  E_L           56   E_R
 *   64  U_L[0..4]     104  F_L[0..4]
 *  144  U_R[0..4]     184  F_R[0..4]
 * ------------------------------------------------------------------ */
    .text
    .globl  spark_riemann
    .type   spark_riemann, @function
spark_riemann:
    pushq   %rbx
    pushq   %r12
    subq    $232, %rsp

    movq    %rdx, %r11          /* r11 -> L state (qp + 56*f)        */
    leaq    56(%rsi), %rbx      /* rbx -> R state (qm + 56*(f+1))    */
    movq    %r9,  %r12          /* r12 -> flux out  (flux + 40*f)    */
    xorl    %r10d, %r10d        /* f = 0                             */

.Lface:
    /* ---------------- load, tiny-threshold test ---------------- */
    movsd   (%r11), %xmm1       /* rho_L */
    comisd  %xmm0, %xmm1        /* rho_L < tiny ? */
    jb      .Lzero
    movsd   32(%r11), %xmm5     /* p_L */
    comisd  %xmm0, %xmm5
    jb      .Lzero
    movsd   (%rbx), %xmm8       /* rho_R */
    comisd  %xmm0, %xmm8
    jb      .Lzero
    movsd   32(%rbx), %xmm12    /* p_R */
    comisd  %xmm0, %xmm12
    jb      .Lzero

    movsd   8(%r11), %xmm2      /* u_L     */
    movsd   16(%r11), %xmm3     /* v_L     */
    movsd   24(%r11), %xmm4     /* w_L     */
    movsd   40(%r11), %xmm6     /* gamma_L */
    movsd   8(%rbx), %xmm9      /* u_R     */
    movsd   16(%rbx), %xmm10    /* v_R     */
    movsd   24(%rbx), %xmm11    /* w_R     */
    movsd   40(%rbx), %xmm13    /* gamma_R */

    /* -------- E_L = 0.5*rho_L*|u_L|^2 + eps_L -------- */
    movsd   %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm15
    movsd   %xmm4, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm15       /* |u_L|^2 */
    mulsd   %xmm1, %xmm15
    mulsd   .LC0(%rip), %xmm15
    addsd   48(%r11), %xmm15    /* + eps_L */
    movsd   %xmm15, 48(%rsp)    /* E_L */

    /* -------- S_L, S_R -------- */
    movsd   %xmm6, %xmm15       /* c_L = sqrt(gamma_L*p_L/rho_L) */
    mulsd   %xmm5, %xmm15
    divsd   %xmm1, %xmm15
    sqrtsd  %xmm15, %xmm15
    movsd   %xmm2, %xmm7
    subsd   %xmm15, %xmm7       /* t1 = u_L - c_L */
    movsd   %xmm2, %xmm14
    addsd   %xmm15, %xmm14      /* t2 = u_L + c_L */

    movsd   %xmm13, %xmm15      /* c_R = sqrt(gamma_R*p_R/rho_R) */
    mulsd   %xmm12, %xmm15
    divsd   %xmm8, %xmm15
    sqrtsd  %xmm15, %xmm15
    movsd   %xmm9, %xmm6
    subsd   %xmm15, %xmm6       /* t3 = u_R - c_R */
    movsd   %xmm9, %xmm13
    addsd   %xmm15, %xmm13      /* t4 = u_R + c_R */

    minsd   %xmm6, %xmm7        /* S_L = min(t1,t3) */
    movsd   %xmm7, 0(%rsp)
    maxsd   %xmm13, %xmm14      /* S_R = max(t2,t4) */
    movsd   %xmm14, 8(%rsp)

    /* -------- E_R = 0.5*rho_R*|u_R|^2 + eps_R -------- */
    movsd   %xmm9, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm10, %xmm7
    mulsd   %xmm10, %xmm7
    addsd   %xmm7, %xmm15
    movsd   %xmm11, %xmm7
    mulsd   %xmm11, %xmm7
    addsd   %xmm7, %xmm15       /* |u_R|^2 */
    mulsd   %xmm8, %xmm15
    mulsd   .LC0(%rip), %xmm15
    addsd   48(%rbx), %xmm15    /* + eps_R */
    movsd   %xmm15, 56(%rsp)    /* E_R */

    /* -------- U_L, F_L -------- */
    movsd   %xmm1, %xmm15
    mulsd   %xmm2, %xmm15       /* rho_L*u_L */
    movsd   %xmm1, 64(%rsp)     /* U_L0 */
    movsd   %xmm15, 72(%rsp)    /* U_L1 */
    movsd   %xmm15, 104(%rsp)   /* F_L0 */
    movsd   %xmm1, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 80(%rsp)     /* U_L2 = rho_L*v_L */
    movsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7
    movsd   %xmm7, 88(%rsp)     /* U_L3 = rho_L*w_L */
    movsd   48(%rsp), %xmm7
    movsd   %xmm7, 96(%rsp)     /* U_L4 = E_L */
    movsd   %xmm15, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, 112(%rsp)    /* F_L1 = rho_L*u_L^2 + p_L */
    movsd   %xmm15, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 120(%rsp)    /* F_L2 */
    movsd   %xmm15, %xmm7
    mulsd   %xmm4, %xmm7
    movsd   %xmm7, 128(%rsp)    /* F_L3 */
    movsd   48(%rsp), %xmm7
    addsd   %xmm5, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 136(%rsp)    /* F_L4 = (E_L+p_L)*u_L */

    /* -------- U_R, F_R -------- */
    movsd   %xmm8, %xmm15
    mulsd   %xmm9, %xmm15       /* rho_R*u_R */
    movsd   %xmm8, 144(%rsp)    /* U_R0 */
    movsd   %xmm15, 152(%rsp)   /* U_R1 */
    movsd   %xmm15, 184(%rsp)   /* F_R0 */
    movsd   %xmm8, %xmm7
    mulsd   %xmm10, %xmm7
    movsd   %xmm7, 160(%rsp)    /* U_R2 */
    movsd   %xmm8, %xmm7
    mulsd   %xmm11, %xmm7
    movsd   %xmm7, 168(%rsp)    /* U_R3 */
    movsd   56(%rsp), %xmm7
    movsd   %xmm7, 176(%rsp)    /* U_R4 = E_R */
    movsd   %xmm15, %xmm7
    mulsd   %xmm9, %xmm7
    addsd   %xmm12, %xmm7
    movsd   %xmm7, 192(%rsp)    /* F_R1 = rho_R*u_R^2 + p_R */
    movsd   %xmm15, %xmm7
    mulsd   %xmm10, %xmm7
    movsd   %xmm7, 200(%rsp)    /* F_R2 */
    movsd   %xmm15, %xmm7
    mulsd   %xmm11, %xmm7
    movsd   %xmm7, 208(%rsp)    /* F_R3 */
    movsd   56(%rsp), %xmm7
    addsd   %xmm12, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, 216(%rsp)    /* F_R4 = (E_R+p_R)*u_R */

    /* -------- choose solver -------- */
    testq   %r8, %r8
    je      .Lhllc              /* hybrid == 0 -> HLLC */
    movq    (%rcx,%r10,8), %rax
    orq     8(%rcx,%r10,8), %rax
    jne     .Lhlle              /* any shock flag -> HLLE */

/* ==================== HLLC ==================== */
.Lhllc:
    movsd   0(%rsp), %xmm13
    subsd   %xmm2, %xmm13       /* N_L = S_L - u_L */
    movsd   %xmm13, 32(%rsp)
    movsd   8(%rsp), %xmm15
    subsd   %xmm9, %xmm15       /* N_R = S_R - u_R */
    movsd   %xmm15, 40(%rsp)

    /* q* = num/den */
    movsd   152(%rsp), %xmm6    /* rho_R*u_R */
    mulsd   %xmm15, %xmm6       /* *N_R */
    movsd   72(%rsp), %xmm7     /* rho_L*u_L */
    mulsd   %xmm13, %xmm7       /* *N_L */
    subsd   %xmm7, %xmm6
    addsd   %xmm5, %xmm6        /* + p_L */
    subsd   %xmm12, %xmm6       /* - p_R : num */
    movsd   %xmm8, %xmm7
    mulsd   %xmm15, %xmm7       /* rho_R*N_R */
    movsd   %xmm1, %xmm14
    mulsd   %xmm13, %xmm14      /* rho_L*N_L */
    subsd   %xmm14, %xmm7       /* den */
    divsd   %xmm7, %xmm6        /* q* */
    movsd   %xmm6, 16(%rsp)

    /* p* = rho_L*N_L*(q*-u_L) + p_L */
    subsd   %xmm2, %xmm6
    mulsd   %xmm13, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 24(%rsp)

    /* region selection */
    xorpd   %xmm15, %xmm15
    movsd   0(%rsp), %xmm7
    comisd  %xmm15, %xmm7
    jae     .LcopyFL            /* S_L >= 0 */
    movsd   16(%rsp), %xmm7
    comisd  %xmm15, %xmm7
    jae     .LstarL             /* q* >= 0 */
    movsd   8(%rsp), %xmm7
    comisd  %xmm15, %xmm7
    jae     .LstarR             /* S_R >= 0 */
    jmp     .LcopyFR

    /* flux = F_L + S_L (U*_L - U_L) */
.LstarL:
    movsd   0(%rsp), %xmm13
    subsd   16(%rsp), %xmm13    /* D_L = S_L - q* */
    movsd   32(%rsp), %xmm14    /* N_L */
    movsd   0(%rsp), %xmm15     /* S_L */
    movsd   %xmm1, %xmm6
    mulsd   %xmm14, %xmm6
    divsd   %xmm13, %xmm6       /* us0 = rho_L*N_L/D_L */
    /* component 0 */
    movsd   %xmm6, %xmm7
    subsd   64(%rsp), %xmm7
    mulsd   %xmm15, %xmm7
    addsd   104(%rsp), %xmm7
