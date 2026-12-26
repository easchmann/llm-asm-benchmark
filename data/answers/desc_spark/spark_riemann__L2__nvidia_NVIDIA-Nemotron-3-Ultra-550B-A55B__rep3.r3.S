/* spark_riemann implementation using SSE2 (x86-64, System V ABI) */
/* Computes HLLC Riemann solver with HLLE switch for n faces. */

.section .text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp          /* stack frame for temporaries */

    /* Save arguments */
    movq    %rdi, %rbx           /* n */
    movq    %rsi, %r12           /* qm */
    movq    %rdx, %r13           /* qp */
    movq    %rcx, %r14           /* shock */
    movq    %r8, %r15            /* hybrid */
    movsd   %xmm0, TINY(%rbp)    /* tiny */
    movq    16(%rbp), %r10       /* flux (7th arg on stack) */

    /* Flux destination pointer, starts at flux base */
    movq    %r10, %r11           /* r11 = current flux pointer */

    /* Loop index f in %rax, from 0 to n */
    xorl    %eax, %eax
    jmp     .Lloop_check

.Lloop_body:
    /* ------------------------------------------------------------------
     * Address calculations
     * left state (cell f-1) from qp: base = qp + 56*f
     * right state (cell f)   from qm: base = qm + 56*(f+1)
     * ------------------------------------------------------------------ */
    movq    %rax, %r9
    imulq   $56, %r9, %r9
    addq    %r13, %r9                    /* r9 = left_base (qp) */

    leaq    1(%rax), %r8
    imulq   $56, %r8, %r8
    addq    %r12, %r8                    /* r8 = right_base (qm) */

    /* ------------------------------------------------------------------
     * Load left state (7 doubles) into stack slots
     * ------------------------------------------------------------------ */
    movsd   0(%r9), %xmm1
    movsd   %xmm1, RHO_L(%rbp)
    movsd   8(%r9), %xmm1
    movsd   %xmm1, U_L(%rbp)
    movsd   16(%r9), %xmm1
    movsd   %xmm1, V_L(%rbp)
    movsd   24(%r9), %xmm1
    movsd   %xmm1, W_L(%rbp)
    movsd   32(%r9), %xmm1
    movsd   %xmm1, P_L(%rbp)
    movsd   40(%r9), %xmm1
    movsd   %xmm1, GAMMA_L(%rbp)
    movsd   48(%r9), %xmm1
    movsd   %xmm1, EPS_L(%rbp)

    /* ------------------------------------------------------------------
     * Load right state (7 doubles) into stack slots
     * ------------------------------------------------------------------ */
    movsd   0(%r8), %xmm1
    movsd   %xmm1, RHO_R(%rbp)
    movsd   8(%r8), %xmm1
    movsd   %xmm1, U_R(%rbp)
    movsd   16(%r8), %xmm1
    movsd   %xmm1, V_R(%rbp)
    movsd   24(%r8), %xmm1
    movsd   %xmm1, W_R(%rbp)
    movsd   32(%r8), %xmm1
    movsd   %xmm1, P_R(%rbp)
    movsd   40(%r8), %xmm1
    movsd   %xmm1, GAMMA_R(%rbp)
    movsd   48(%r8), %xmm1
    movsd   %xmm1, EPS_R(%rbp)

    /* ------------------------------------------------------------------
     * Check tiny condition: if (0 < rho < tiny) or (0 < p < tiny) -> flux = 0
     * Since densities and pressures are positive, we only need to check < tiny.
     * ------------------------------------------------------------------ */
    movsd   TINY(%rbp), %xmm0            /* tiny */
    xorpd   %xmm1, %xmm1                 /* zero */
    movq    $0, %r8                      /* flag = 0 */

    /* rho_L < tiny? */
    movsd   RHO_L(%rbp), %xmm2
    ucomisd %xmm2, %xmm0                 /* compare rho - tiny */
    setb    %al                          /* set if rho < tiny (CF=1) */
    orq     %rax, %r8
    /* p_L < tiny? */
    movsd   P_L(%rbp), %xmm2
    ucomisd %xmm2, %xmm0
    setb    %al
    orq     %rax, %r8
    /* rho_R < tiny? */
    movsd   RHO_R(%rbp), %xmm2
    ucomisd %xmm2, %xmm0
    setb    %al
    orq     %rax, %r8
    /* p_R < tiny? */
    movsd   P_R(%rbp), %xmm2
    ucomisd %xmm2, %xmm0
    setb    %al
    orq     %rax, %r8

    testq   %r8, %r8
    jnz     .Lzero_flux

    /* ------------------------------------------------------------------
     * Compute sound speeds: c_L = sqrt(gamma_L * p_L / rho_L), c_R similarly
     * ------------------------------------------------------------------ */
    movsd   GAMMA_L(%rbp), %xmm1
    mulsd   P_L(%rbp), %xmm1
    divsd   RHO_L(%rbp), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, C_L(%rbp)

    movsd   GAMMA_R(%rbp), %xmm1
    mulsd   P_R(%rbp), %xmm1
    divsd   RHO_R(%rbp), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, C_R(%rbp)

    /* ------------------------------------------------------------------
     * S_L = min(u_L - c_L, u_R - c_R), S_R = max(u_L + c_L, u_R + c_R)
     * ------------------------------------------------------------------ */
    movsd   U_L(%rbp), %xmm1
    subsd   C_L(%rbp), %xmm1             /* u_L - c_L */
    movsd   U_R(%rbp), %xmm2
    subsd   C_R(%rbp), %xmm2             /* u_R - c_R */
    minsd   %xmm2, %xmm1
    movsd   %xmm1, S_L(%rbp)

    movsd   U_L(%rbp), %xmm1
    addsd   C_L(%rbp), %xmm1             /* u_L + c_L */
    movsd   U_R(%rbp), %xmm2
    addsd   C_R(%rbp), %xmm2             /* u_R + c_R */
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, S_R(%rbp)

    /* ------------------------------------------------------------------
     * E_s = 0.5 * rho_s * (u_s^2 + v_s^2 + w_s^2) + eps_s
     * ------------------------------------------------------------------ */
    /* Left */
    movsd   U_L(%rbp), %xmm1
    mulsd   %xmm1, %xmm1                 /* u_L^2 */
    movsd   V_L(%rbp), %xmm2
    mulsd   %xmm2, %xmm2                 /* v_L^2 */
    addsd   %xmm2, %xmm1
    movsd   W_L(%rbp), %xmm2
    mulsd   %xmm2, %xmm2                 /* w_L^2 */
    addsd   %xmm2, %xmm1
    mulsd   RHO_L(%rbp), %xmm1
    mulsd   .LC0(%rip), %xmm1            /* *0.5 */
    addsd   EPS_L(%rbp), %xmm1
    movsd   %xmm1, E_L(%rbp)

    /* Right */
    movsd   U_R(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   V_R(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   W_R(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   RHO_R(%rbp), %xmm1
    mulsd   .LC0(%rip), %xmm1
    addsd   EPS_R(%rbp), %xmm1
    movsd   %xmm1, E_R(%rbp)

    /* ------------------------------------------------------------------
     * U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
     * F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
     * ------------------------------------------------------------------ */
    /* U_L */
    movsd   RHO_L(%rbp), %xmm1
    movsd   %xmm1, U_L0(%rbp)
    mulsd   U_L(%rbp), %xmm1
    movsd   %xmm1, U_L1(%rbp)
    movsd   RHO_L(%rbp), %xmm1
    mulsd   V_L(%rbp), %xmm1
    movsd   %xmm1, U_L2(%rbp)
    movsd   RHO_L(%rbp), %xmm1
    mulsd   W_L(%rbp), %xmm1
    movsd   %xmm1, U_L3(%rbp)
    movsd   E_L(%rbp), %xmm1
    movsd   %xmm1, U_L4(%rbp)

    /* F_L */
    movsd   RHO_L(%rbp), %xmm1
    mulsd   U_L(%rbp), %xmm1
    movsd   %xmm1, F_L0(%rbp)            /* rho_L*u_L */
    movsd   %xmm1, %xmm2
    mulsd   U_L(%rbp), %xmm2
    addsd   P_L(%rbp), %xmm2
    movsd   %xmm2, F_L1(%rbp)            /* rho_L*u_L^2 + p_L */
    movsd   RHO_L(%rbp), %xmm2
    mulsd   U_L(%rbp), %xmm2
    mulsd   V_L(%rbp), %xmm2
    movsd   %xmm2, F_L2(%rbp)            /* rho_L*u_L*v_L */
    movsd   RHO_L(%rbp), %xmm2
    mulsd   U_L(%rbp), %xmm2
    mulsd   W_L(%rbp), %xmm2
    movsd   %xmm2, F_L3(%rbp)            /* rho_L*u_L*w_L */
    movsd   E_L(%rbp), %xmm2
    addsd   P_L(%rbp), %xmm2
    mulsd   U_L(%rbp), %xmm2
    movsd   %xmm2, F_L4(%rbp)            /* (E_L+p_L)*u_L */

    /* U_R */
    movsd   RHO_R(%rbp), %xmm1
    movsd   %xmm1, U_R0(%rbp)
    mulsd   U_R(%rbp), %xmm1
    movsd   %xmm1, U_R1(%rbp)
    movsd   RHO_R(%rbp), %xmm1
    mulsd   V_R(%rbp), %xmm1
    movsd   %xmm1, U_R2(%rbp)
    movsd   RHO_R(%rbp), %xmm1
    mulsd   W_R(%rbp), %xmm1
    movsd   %xmm1, U_R3(%rbp)
    movsd   E_R(%rbp), %xmm1
    movsd   %xmm1, U_R4(%rbp)

    /* F_R */
    movsd   RHO_R(%rbp), %xmm1
    mulsd   U_R(%rbp), %xmm1
    movsd   %xmm1, F_R0(%rbp)
    movsd   %xmm1, %xmm2
    mulsd   U_R(%rbp), %xmm2
    addsd   P_R(%rbp), %xmm2
    movsd   %xmm2, F_R1(%rbp)
    movsd   RHO_R(%rbp), %xmm2
    mulsd   U_R(%rbp), %xmm2
    mulsd   V_R(%rbp), %xmm2
    movsd   %xmm2, F_R2(%rbp)
    movsd   RHO_R(%rbp), %xmm2
    mulsd   U_R(%rbp), %xmm2
    mulsd   W_R(%rbp), %xmm2
    movsd   %xmm2, F_R3(%rbp)
    movsd   E_R(%rbp), %xmm2
    addsd   P_R(%rbp), %xmm2
    mulsd   U_R(%rbp), %xmm2
    movsd   %xmm2, F_R4(%rbp)

    /* ------------------------------------------------------------------
     * q* = (rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R) /
     *      (rho_R*(S_R - u_R) - rho_L*(S_L - u_L))
     * ------------------------------------------------------------------ */
    movsd   S_R(%rbp), %xmm1
    subsd   U_R(%rbp), %xmm1             /* S_R - u_R */
    movsd   %xmm1, N_R(%rbp)
    movsd   RHO_R(%rbp), %xmm2
    mulsd   %xmm1, %xmm2                 /* rho_R * N_R */
    movsd   %xmm2, %xmm3                 /* save denom part */
    mulsd   U_R(%rbp), %xmm2             /* rho_R * u_R * N_R */

    movsd   S_L(%rbp), %xmm1
    subsd   U_L(%rbp), %xmm1             /* S_L - u_L */
    movsd   %xmm1, N_L(%rbp)
    movsd   RHO_L(%rbp), %xmm4
    mulsd   %xmm1, %xmm4                 /* rho_L * N_L */
    subsd   %xmm4, %xmm3                 /* denominator = rho_R*N_R - rho_L*N_L */
    movsd   %xmm3, DENOM(%rbp)           /* save denominator */
    mulsd   U_L(%rbp), %xmm4             /* rho_L * u_L * N_L */
    subsd   %xmm4, %xmm2                 /* numerator part1 = rho_R*u_R*N_R - rho_L*u_L*N_L */

    movsd   P_L(%rbp), %xmm4
    subsd   P_R(%rbp), %xmm4             /* p_L - p_R */
    addsd   %xmm4, %xmm2                 /* numerator */

    divsd   %xmm3, %xmm2                 /* q* */
    movsd   %xmm2, QSTAR(%rbp)

    /* ------------------------------------------------------------------
     * D_L = S_L - q*, D_R = S_R - q*
     * p* = rho_L * N_L * (q* - u_L) + p_L
     * ------------------------------------------------------------------ */
    movsd   S_L(%rbp), %xmm1
    subsd   %xmm2, %xmm1                 /* S_L - q* */
    movsd   %xmm1, D_L(%rbp)

    movsd   S_R(%rbp), %xmm1
    subsd   %xmm2, %xmm1                 /* S_R - q* */
    movsd   %xmm1, D_R(%rbp)

    /* p* */
    movsd   QSTAR(%rbp), %xmm1
    subsd   U_L(%rbp), %xmm1             /* q* - u_L */
    mulsd   N_L(%rbp), %xmm1             /* N_L * (q* - u_L) */
    mulsd   RHO_L(%rbp), %xmm1           /* rho_L * N_L * (q* - u_L) */
    addsd   P_L(%rbp), %xmm1
    movsd   %xmm1, PSTAR(%rbp)

    /* ------------------------------------------------------------------
     * U*_L = (rho_L*N_L/D_L, (rho_L*N_L/D_L)*q*, rho_L*v_L*N_L/D_L,
     *         rho_L*w_L*N_L/D_L, (E_L*N_L + p**q* - p_L*u_L)/D_L)
     * ------------------------------------------------------------------ */
    movsd   RHO_L(%rbp), %xmm1
    mulsd   N_L(%rbp), %xmm1             /* rho_L * N_L */
    divsd   D_L(%rbp), %xmm1             /* rho_L*N_L/D_L */
    movsd   %xmm1, USTAR_L0(%rbp)
    mulsd   QSTAR(%rbp), %xmm1
    movsd   %xmm1, USTAR_L1(%rbp)

    movsd   RHO_L(%rbp), %xmm1
    mulsd   V_L(%rbp), %xmm1
    mulsd   N_L(%rbp), %xmm1
    divsd   D_L(%rbp), %xmm1
    movsd   %xmm1, USTAR_L2(%rbp)

    movsd   RHO_L(%rbp), %xmm1
    mulsd   W_L(%rbp), %xmm1
    mulsd   N_L(%rbp), %xmm1
    divsd   D_L(%rbp), %xmm1
    movsd   %xmm1, USTAR_L3(%rbp)

    movsd   E_L(%rbp), %xmm1
    mulsd   N_L(%rbp), %xmm1             /* E_L * N_L */
    movsd   PSTAR(%rbp), %xmm2
    mulsd   QSTAR(%rbp), %xmm2           /* p* * q* */
    addsd   %xmm2, %xmm1
    movsd   P_L(%rbp), %xmm2
    mulsd   U_L(%rbp), %xmm2             /* p_L * u_L */
    subsd   %xmm2, %xmm1
    divsd   D_L(%rbp), %xmm1
    movsd   %xmm1, USTAR_L4(%rbp)

    /* U*_R */
    movsd   RHO_R(%rbp), %xmm1
    mulsd   N_R(%rbp), %xmm1
    divsd   D_R(%rbp), %xmm1
    movsd   %xmm1, USTAR_R0(%rbp)
    mulsd   QSTAR(%rbp), %xmm1
    movsd   %xmm1, USTAR_R1(%rbp)

    movsd   RHO_R(%rbp), %xmm1
    mulsd   V_R(%rbp), %xmm1
    mulsd   N_R(%rbp), %xmm1
    divsd   D_R(%rbp), %xmm1
    movsd   %xmm1, USTAR_R2(%rbp)

    movsd   RHO_R(%rbp), %xmm1
    mulsd   W_R(%rbp), %xmm1
    mulsd   N_R(%rbp), %xmm1
    divsd   D_R(%rbp), %xmm1
    movsd   %xmm1, USTAR_R3(%rbp)

    movsd   E_R(%rbp), %xmm1
    mulsd   N_R(%rbp), %xmm1
    movsd   PSTAR(%rbp), %xmm2
    mulsd   QSTAR(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   P_R(%rbp), %xmm2
    mulsd   U_R(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   D_R(%rbp), %xmm1
    movsd   %xmm1, USTAR_R4(%rbp)

    /* ------------------------------------------------------------------
     * F_HLLC
     * if S_L >= 0: F = F_L
     * else if q* >= 0: F = F_L + S_L*(U*_L - U_L)
     * else if S_R >= 0: F = F_R + S_R*(U*_R - U_R)
     * else: F = F_R
     * ------------------------------------------------------------------ */
    /* We'll compute all three candidates and select with conditional moves. */
    /* Candidate 1: F_L */
    /* Candidate 2: F_L + S_L*(U*_L - U_L) */
    /* Candidate 3: F_R + S_R*(U*_R - U_R) */
    /* Candidate 4: F_R */

    /* First, check S_L >= 0 */
    movsd   S_L(%rbp), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jnb     .LHLLC_case1                 /* S_L >= 0 -> case 1 */

    /* S_L < 0, check q* >= 0 */
    movsd   QSTAR(%rbp), %xmm1
    ucomisd %xmm2, %xmm1
    jnb     .LHLLC_case2                 /* q* >= 0 -> case 2 */

    /* S_L < 0, q* < 0, check S_R >= 0 */
    movsd   S_R(%rbp), %xmm1
    ucomisd %xmm2, %xmm1
    jnb     .LHLLC_case3                 /* S_R >= 0 -> case 3 */

    /* else case 4: F_R */
    jmp     .LHLLC_case4

.LHLLC_case1:
    /* F = F_L */
    movsd   F_L0(%rbp), %xmm1
    movsd   %xmm1, F_HLLC0(%rbp)
    movsd   F_L1(%rbp), %xmm1
    movsd   %xmm1, F_HLLC1(%rbp)
    movsd   F_L2(%rbp), %xmm1
    movsd   %xmm1, F_HLLC2(%rbp)
    movsd   F_L3(%rbp), %xmm1
    movsd   %xmm1, F_HLLC3(%rbp)
    movsd   F_L4(%rbp), %xmm1
    movsd   %xmm1, F_HLLC4(%rbp)
    jmp     .LHLLC_done

.LHLLC_case2:
    /* F = F_L + S_L*(U*_L - U_L) */
    movsd   S_L(%rbp), %xmm7             /* S_L */
    /* component 0 */
    movsd   USTAR_L0(%rbp), %xmm1
    subsd   U_L0(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_L0(%rbp), %xmm1
    movsd   %xmm1, F_HLLC0(%rbp)
    /* component 1 */
    movsd   USTAR_L1(%rbp), %xmm1
    subsd   U_L1(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_L1(%rbp), %xmm1
    movsd   %xmm1, F_HLLC1(%rbp)
    /* component 2 */
    movsd   USTAR_L2(%rbp), %xmm1
    subsd   U_L2(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_L2(%rbp), %xmm1
    movsd   %xmm1, F_HLLC2(%rbp)
    /* component 3 */
    movsd   USTAR_L3(%rbp), %xmm1
    subsd   U_L3(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_L3(%rbp), %xmm1
    movsd   %xmm1, F_HLLC3(%rbp)
    /* component 4 */
    movsd   USTAR_L4(%rbp), %xmm1
    subsd   U_L4(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_L4(%rbp), %xmm1
    movsd   %xmm1, F_HLLC4(%rbp)
    jmp     .LHLLC_done

.LHLLC_case3:
    /* F = F_R + S_R*(U*_R - U_R) */
    movsd   S_R(%rbp), %xmm7             /* S_R */
    movsd   USTAR_R0(%rbp), %xmm1
    subsd   U_R0(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_R0(%rbp), %xmm1
    movsd   %xmm1, F_HLLC0(%rbp)
    movsd   USTAR_R1(%rbp), %xmm1
    subsd   U_R1(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_R1(%rbp), %xmm1
    movsd   %xmm1, F_HLLC1(%rbp)
    movsd   USTAR_R2(%rbp), %xmm1
    subsd   U_R2(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_R2(%rbp), %xmm1
    movsd   %xmm1, F_HLLC2(%rbp)
    movsd   USTAR_R3(%rbp), %xmm1
    subsd   U_R3(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_R3(%rbp), %xmm1
    movsd   %xmm1, F_HLLC3(%rbp)
    movsd   USTAR_R4(%rbp), %xmm1
    subsd   U_R4(%rbp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   F_R4(%rbp), %xmm1
    movsd   %xmm1, F_HLLC4(%rbp)
    jmp     .LHLLC_done

.LHLLC_case4:
    /* F = F_R */
    movsd   F_R0(%rbp), %xmm1
    movsd   %xmm1, F_HLLC0(%rbp)
    movsd   F_R1(%rbp), %xmm1
    movsd   %xmm1, F_HLLC1(%rbp)
    movsd   F_R2(%rbp), %xmm1
    movsd   %xmm1, F_HLLC2(%rbp)
    movsd   F_R3(%rbp), %xmm1
    movsd   %xmm1, F_HLLC3(%rbp)
    movsd   F_R4(%rbp), %xmm1
    movsd   %xmm1, F_HLLC4(%rbp)

.LHLLC_done:

    /* ------------------------------------------------------------------
     * F_HLLE
     * if S_L > 0: F = F_L
     * else if S_R < 0: F = F_R
     * else: F = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
     * ------------------------------------------------------------------ */
    movsd   S_L(%rbp), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    ja      .LHLLE_case1                 /* S_L > 0 */

    movsd   S_R(%rbp), %xmm1
    ucomisd %xmm1, %xmm2
    ja      .LHLLE_case2                 /* S_R < 0 */

    /* else: compute HLLE flux */
    /* denominator = S_R - S_L */
    movsd   S_R(%rbp), %xmm1
    subsd   S_L(%rbp), %xmm1
    movsd   %xmm1, DENOM(%rbp)

    movsd   S_R(%rbp), %xmm7
    movsd   S_L(%rbp), %xmm8
    mulsd   %xmm8, %xmm7                 /* S_R * S_L */

    /* component 0 */
    movsd   F_L0(%rbp), %xmm1
    mulsd   S_R(%rbp), %xmm1             /* S_R * F_L0 */
    movsd   F_R0(%rbp), %xmm2
    mulsd   S_L(%rbp), %xmm2             /* S_L * F_R0 */
    subsd   %xmm2, %xmm1
    movsd   U_R0(%rbp), %xmm2
    subsd   U_L0(%rbp), %xmm2
    mulsd   %xmm7, %xmm2                 /* S_R*S_L*(U_R0 - U_L0) */
    addsd   %xmm2, %xmm1
    divsd   DENOM(%rbp), %xmm1
    movsd   %xmm1, F_HLLE0(%rbp)

    /* component 1 */
    movsd   F_L1(%rbp), %xmm1
    mulsd   S_R(%rbp), %xmm1
    movsd   F_R1(%rbp), %xmm2
    mulsd   S_L(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   U_R1(%rbp), %xmm2
    subsd   U_L1(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    divsd   DENOM(%rbp), %xmm1
    movsd   %xmm1, F_HLLE1(%rbp)

    /* component 2 */
    movsd   F_L2(%rbp), %xmm1
    mulsd   S_R(%rbp), %xmm1
    movsd   F_R2(%rbp), %xmm2
    mulsd   S_L(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   U_R2(%rbp), %xmm2
    subsd   U_L2(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    divsd   DENOM(%rbp), %xmm1
    movsd   %xmm1, F_HLLE2(%rbp)

    /* component 3 */
    movsd   F_L3(%rbp), %xmm1
    mulsd   S_R(%rbp), %xmm1
    movsd   F_R3(%rbp), %xmm2
    mulsd   S_L(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   U_R3(%rbp), %xmm2
    subsd   U_L3(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    divsd   DENOM(%rbp), %xmm1
    movsd   %xmm1, F_HLLE3(%rbp)

    /* component 4 */
    movsd   F_L4(%rbp), %xmm1
    mulsd   S_R(%rbp), %xmm1
    movsd   F_R4(%rbp), %xmm2
    mulsd   S_L(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   U_R4(%rbp), %xmm2
    subsd   U_L4(%rbp), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    divsd   DENOM(%rbp), %xmm1
    movsd   %xmm1, F_HLLE4(%rbp)
    jmp     .LHLLE_done

.LHLLE_case1:
    /* F = F_L */
    movsd   F_L0(%rbp), %xmm1
    movsd   %xmm1, F_HLLE0(%rbp)
    movsd   F_L1(%rbp), %xmm1
    movsd   %xmm1, F_HLLE1(%rbp)
    movsd   F_L2(%rbp), %xmm1
    movsd   %xmm1, F_HLLE2(%rbp)
    movsd   F_L3(%rbp), %xmm1
    movsd   %xmm1, F_HLLE3(%rbp)
    movsd   F_L4(%rbp), %xmm1
    movsd   %xmm1, F_HLLE4(%rbp)
    jmp     .LHLLE_done

.LHLLE_case2:
    /* F = F_R */
    movsd   F_R0(%rbp), %xmm1
    movsd   %xmm1, F_HLLE0(%rbp)
    movsd   F_R1(%rbp), %xmm1
    movsd   %xmm1, F_HLLE1(%rbp)
    movsd   F_R2(%rbp), %xmm1
    movsd   %xmm1, F_HLLE2(%rbp)
    movsd   F_R3(%rbp), %xmm1
    movsd   %xmm1, F_HLLE3(%rbp)
    movsd   F_R4(%rbp), %xmm1
    movsd   %xmm1, F_HLLE4(%rbp)

.LHLLE_done:

    /* ------------------------------------------------------------------
     * Select final flux: if hybrid != 0 and (shock[f] != 0 or shock[f+1] != 0)
     *                     then F_HLLE else F_HLLC
     * ------------------------------------------------------------------ */
    testq   %r15, %r15                   /* hybrid */
    jz      .Luse_HLLC

    /* Check shock flags: shock[f] and shock[f+1] (each long, 8 bytes) */
    movq    (%r14, %rax, 8), %r8         /* shock[f] */
    movq    8(%r14, %rax, 8), %r9        /* shock[f+1] */
    testq   %r8, %r8
    jnz     .Luse_HLLE
    testq   %r9, %r9
    jnz     .Luse_HLLE

.Luse_HLLC:
    /* Use F_HLLC */
    movsd   F_HLLC0(%rbp), %xmm1
    movsd   %xmm1, FLUX0(%rbp)
    movsd   F_HLLC1(%rbp), %xmm1
    movsd   %xmm1, FLUX1(%rbp)
    movsd   F_HLLC2(%rbp), %xmm1
    movsd   %xmm1, FLUX2(%rbp)
    movsd   F_HLLC3(%rbp), %xmm1
    movsd   %xmm1, FLUX3(%rbp)
    movsd   F_HLLC4(%rbp), %xmm1
    movsd   %xmm1, FLUX4(%rbp)
    jmp     .Lstore_flux

.Luse_HLLE:
    /* Use F_HLLE */
    movsd   F_HLLE0(%rbp), %xmm1
    movsd   %xmm1, FLUX0(%rbp)
    movsd   F_HLLE1(%rbp), %xmm1
    movsd   %xmm1, FLUX1(%rbp)
    movsd   F_HLLE2(%rbp), %xmm1
    movsd   %xmm1, FLUX2(%rbp)
    movsd   F_HLLE3(%rbp), %xmm1
    movsd   %xmm1, FLUX3(%rbp)
    movsd   F_HLLE4(%rbp), %xmm1
    movsd   %xmm1, FLUX4(%rbp)
    jmp     .Lstore_flux

.Lzero_flux:
    /* Set flux to zero */
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, FLUX0(%rbp)
    movsd   %xmm1, FLUX1(%rbp)
    movsd   %xmm1, FLUX2(%rbp)
    movsd   %xmm1, FLUX3(%rbp)
    movsd   %xmm1, FLUX4(%rbp)

.Lstore_flux:
    /* Store flux to memory: flux + 40*f (5 doubles per face) */
    movsd   FLUX0(%rbp), %xmm1
    movsd   %xmm1, 0(%r11)
    movsd   FLUX1(%rbp), %xmm1
    movsd   %xmm1, 8(%r11)
    movsd   FLUX2(%rbp), %xmm1
    movsd   %xmm1, 16(%r11)
    movsd   FLUX3(%rbp), %xmm1
    movsd   %xmm1, 24(%r11)
    movsd   FLUX4(%rbp), %xmm1
    movsd   %xmm1, 32(%r11)

    /* Advance flux pointer by 40 bytes (5 doubles) */
    addq    $40, %r11

    incq    %rax
.Lloop_check:
    cmpq    %rbx, %rax
    jle     .Lloop_body

    /* Epilogue */
    addq    $1024, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_riemann, .-spark_riemann

.section .rodata
.align 8
.LC0:
    .long 0x00000000
    .long 0x3FE00000                     /* 0.5 in double */

/* Stack slot offsets (relative to %rbp) - adjusted to avoid saved registers */
/* Saved registers: %rbp at 0, rbx at -8, r12 at -16, r13 at -24, r14 at -32, r15 at -40 */
/* First available slot at -48 */
.set TINY, -48
.set RHO_L, -56
.set U_L, -64
.set V_L, -72
.set W_L, -80
.set P_L, -88
.set GAMMA_L, -96
.set EPS_L, -104
.set RHO_R, -112
.set U_R, -120
.set V_R, -128
.set W_R, -136
.set P_R, -144
.set GAMMA_R, -152
.set EPS_R, -160
.set C_L, -168
.set C_R, -176
.set S_L, -184
.set S_R, -192
.set E_L, -200
.set E_R, -208
.set U_L0, -216
.set U_L1, -224
.set U_L2, -232
.set U_L3, -240
.set U_L4, -248
.set F_L0, -256
.set F_L1, -264
.set F_L2, -272
.set F_L3, -280
.set F_L4, -288
.set U_R0, -296
.set U_R1, -304
.set U_R2, -312
.set U_R3, -320
.set U_R4, -328
.set F_R0, -336
.set F_R1, -344
.set F_R2, -352
.set F_R3, -360
.set F_R4, -368
.set QSTAR, -376
.set N_L, -384
.set N_R, -392
.set D_L, -400
.set D_R, -408
.set PSTAR, -416
.set DENOM, -424
.set USTAR_L0, -432
.set USTAR_L1, -440
.set USTAR_L2, -448
.set USTAR_L3, -456
.set USTAR_L4, -464
.set USTAR_R0, -472
.set USTAR_R1, -480
.set USTAR_R2, -488
.set USTAR_R3, -496
.set USTAR_R4, -504
.set F_HLLC0, -512
.set F_HLLC1, -520
.set F_HLLC2, -528
.set F_HLLC3, -536
.set F_HLLC4, -544
.set F_HLLE0, -552
.set F_HLLE1, -560
.set F_HLLE2, -568
.set F_HLLE3, -576
.set F_HLLE4, -584
.set FLUX0, -592
.set FLUX1, -600
.set FLUX2, -608
.set FLUX3, -616
.set FLUX4, -624
