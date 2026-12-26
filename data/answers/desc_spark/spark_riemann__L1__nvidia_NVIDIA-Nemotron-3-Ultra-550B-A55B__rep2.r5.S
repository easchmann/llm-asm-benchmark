/*
 * spark_riemann - Riemann solver for 3D Euler equations with HLLE/HLLC flux
 * x86-64 assembly, GNU assembler, AT&T syntax, System V ABI
 * Uses SSE2 scalar instructions (XMM registers)
 */
.section .text
.globl spark_riemann
.type spark_riemann, @function
spark_riemann:
    /* ---------- Prologue ---------- */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx            /* callee-saved: n */
    pushq   %r12            /* callee-saved: qm */
    pushq   %r13            /* callee-saved: qp */
    pushq   %r14            /* callee-saved: shock */
    pushq   %r15            /* callee-saved: hybrid */
    subq    $640, %rsp      /* local stack frame (16-byte aligned) */

    /* ---------- Save arguments ---------- */
    movq    %rdi, %rbx                /* rbx = n */
    movq    %rsi, %r12                /* r12 = qm */
    movq    %rdx, %r13                /* r13 = qp */
    movq    %rcx, %r14                /* r14 = shock */
    movq    %r8,  %r15                /* r15 = hybrid */
    movsd   %xmm0, 0(%rsp)            /* tiny */
    movq    16(%rbp), %rax            /* 7th arg: flux */
    movq    %rax, 8(%rsp)             /* flux base */
    movq    %rbx, 16(%rsp)            /* n */
    movq    %r12, 24(%rsp)            /* qm */
    movq    %r13, 32(%rsp)            /* qp */
    movq    %r14, 40(%rsp)            /* shock */
    movq    %r15, 48(%rsp)            /* hybrid */

    /* Face index f in r10, start at 0 */
    xorq    %r10, %r10

.Lface_loop:
    /* Loop while f <= n */
    cmpq    %rbx, %r10
    jg      .Lend_loop

    /* ---------- Compute base offsets ---------- */
    /* qp index for left state (cell f-1 right face): 7*f doubles = 56*f bytes */
    /* qm index for right state (cell f left face): 7*(f+1) doubles = 56*(f+1) bytes */
    movq    %r10, %rax
    imulq   $56, %rax, %rax           /* rax = 56*f */

    /* ---------- Load Left State (L) from qp + 56*f ---------- */
    movq    32(%rsp), %rdx            /* qp base */
    addq    %rax, %rdx
    movsd   (%rdx), %xmm0
    movsd   %xmm0, 64(%rsp)           /* rho_L */
    movsd   8(%rdx), %xmm0
    movsd   %xmm0, 72(%rsp)           /* u_L   */
    movsd   16(%rdx), %xmm0
    movsd   %xmm0, 80(%rsp)           /* v_L   */
    movsd   24(%rdx), %xmm0
    movsd   %xmm0, 88(%rsp)           /* w_L   */
    movsd   32(%rdx), %xmm0
    movsd   %xmm0, 96(%rsp)           /* p_L   */
    movsd   40(%rdx), %xmm0
    movsd   %xmm0, 104(%rsp)          /* gamma_L */
    movsd   48(%rdx), %xmm0
    movsd   %xmm0, 112(%rsp)          /* re_L  */

    /* ---------- Load Right State (R) from qm + 56*(f+1) ---------- */
    movq    24(%rsp), %rdx            /* qm base */
    leaq    56(%rdx,%rax), %rdx       /* qm + 56*(f+1) */
    movsd   (%rdx), %xmm0
    movsd   %xmm0, 120(%rsp)          /* rho_R */
    movsd   8(%rdx), %xmm0
    movsd   %xmm0, 128(%rsp)          /* u_R   */
    movsd   16(%rdx), %xmm0
    movsd   %xmm0, 136(%rsp)          /* v_R   */
    movsd   24(%rdx), %xmm0
    movsd   %xmm0, 144(%rsp)          /* w_R   */
    movsd   32(%rdx), %xmm0
    movsd   %xmm0, 152(%rsp)          /* p_R   */
    movsd   40(%rdx), %xmm0
    movsd   %xmm0, 160(%rsp)          /* gamma_R */
    movsd   48(%rdx), %xmm0
    movsd   %xmm0, 168(%rsp)          /* re_R  */

    /* ---------- Tiny check: if any of rho_L, rho_R, p_L, p_R in (0, tiny) -> zero flux ---------- */
    movsd   0(%rsp), %xmm0            /* tiny */
    xorpd   %xmm1, %xmm1              /* 0.0 */
    xorl    %eax, %eax                /* flag accumulator */

    /* Check rho_L (64) */
    movsd   64(%rsp), %xmm2
    ucomisd %xmm1, %xmm2              /* rho_L > 0? */
    seta    %al
    ucomisd %xmm2, %xmm0              /* rho_L < tiny? */
    seta    %cl
    andb    %cl, %al

    /* Check rho_R (120) */
    movsd   120(%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    seta    %cl
    ucomisd %xmm2, %xmm0
    seta    %dl
    andb    %dl, %cl
    orb     %cl, %al

    /* Check p_L (96) */
    movsd   96(%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    seta    %cl
    ucomisd %xmm2, %xmm0
    seta    %dl
    andb    %dl, %cl
    orb     %cl, %al

    /* Check p_R (152) */
    movsd   152(%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    seta    %cl
    ucomisd %xmm2, %xmm0
    seta    %dl
    andb    %dl, %cl
    orb     %cl, %al

    testb   %al, %al
    jnz     .Lzero_flux

    /* ---------- Sound speeds ---------- */
    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    movsd   104(%rsp), %xmm0          /* gamma_L */
    mulsd   96(%rsp), %xmm0           /* * p_L */
    divsd   64(%rsp), %xmm0           /* / rho_L */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 176(%rsp)          /* c_L */

    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    movsd   160(%rsp), %xmm0          /* gamma_R */
    mulsd   152(%rsp), %xmm0          /* * p_R */
    divsd   120(%rsp), %xmm0          /* / rho_R */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 184(%rsp)          /* c_R */

    /* ---------- SL = min(u_L - c_L, u_R - c_R) ---------- */
    movsd   72(%rsp), %xmm0           /* u_L */
    subsd   176(%rsp), %xmm0          /* u_L - c_L */
    movsd   128(%rsp), %xmm1          /* u_R */
    subsd   184(%rsp), %xmm1          /* u_R - c_R */
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 192(%rsp)          /* SL */

    /* ---------- SR = max(u_L + c_L, u_R + c_R) ---------- */
    movsd   72(%rsp), %xmm0           /* u_L */
    addsd   176(%rsp), %xmm0          /* u_L + c_L */
    movsd   128(%rsp), %xmm1          /* u_R */
    addsd   184(%rsp), %xmm1          /* u_R + c_R */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)          /* SR */

    /* Load constant 0.5 */
    movsd   .LChalf(%rip), %xmm15

    /* ---------- Total energies E_L, E_R ---------- */
    /* E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L */
    movsd   72(%rsp), %xmm0           /* u_L */
    mulsd   %xmm0, %xmm0              /* u_L^2 */
    movsd   80(%rsp), %xmm1           /* v_L */
    mulsd   %xmm1, %xmm1              /* v_L^2 */
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1           /* w_L */
    mulsd   %xmm1, %xmm1              /* w_L^2 */
    addsd   %xmm1, %xmm0
    mulsd   64(%rsp), %xmm0           /* * rho_L */
    mulsd   %xmm15, %xmm0             /* * 0.5 */
    addsd   112(%rsp), %xmm0          /* + re_L */
    movsd   %xmm0, 208(%rsp)          /* E_L */

    /* E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R */
    movsd   128(%rsp), %xmm0          /* u_R */
    mulsd   %xmm0, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   120(%rsp), %xmm0
    mulsd   %xmm15, %xmm0
    addsd   168(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)          /* E_R */

    /* ---------- Conserved variables U and Fluxes F for L and R ---------- */
    /* U = (rho, rho*u, rho*v, rho*w, E) */
    /* F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u) */

    /* ----- Left (U_L at 224-264, F_L at 272-312) ----- */
    movsd   64(%rsp), %xmm0           /* rho_L */
    movsd   %xmm0, 224(%rsp)          /* U_L[0] */
    mulsd   72(%rsp), %xmm0           /* rho_L * u_L */
    movsd   %xmm0, 232(%rsp)          /* U_L[1] */
    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)          /* U_L[2] */
    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)          /* U_L[3] */
    movsd   208(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)          /* U_L[4] = E_L */

    /* F_L[0] = rho_L * u_L */
    movsd   232(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)
    /* F_L[1] = rho_L * u_L^2 + p_L */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0              /* u_L^2 */
    mulsd   64(%rsp), %xmm0           /* rho_L * u_L^2 */
    addsd   96(%rsp), %xmm0           /* + p_L */
    movsd   %xmm0, 280(%rsp)
    /* F_L[2] = rho_L * u_L * v_L */
    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)
    /* F_L[3] = rho_L * u_L * w_L */
    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)
    /* F_L[4] = (E_L + p_L) * u_L */
    movsd   208(%rsp), %xmm0          /* E_L */
    addsd   96(%rsp), %xmm0           /* + p_L */
    mulsd   72(%rsp), %xmm0           /* * u_L */
    movsd   %xmm0, 304(%rsp)

    /* ----- Right (U_R at 312-352, F_R at 360-400) ----- */
    movsd   120(%rsp), %xmm0          /* rho_R */
    movsd   %xmm0, 312(%rsp)          /* U_R[0] */
    mulsd   128(%rsp), %xmm0
    movsd   %xmm0, 320(%rsp)          /* U_R[1] */
    movsd   120(%rsp), %xmm0
    mulsd   136(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)          /* U_R[2] */
    movsd   120(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)          /* U_R[3] */
    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)          /* U_R[4] = E_R */

    /* F_R[0] = rho_R * u_R */
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)
    /* F_R[1] = rho_R * u_R^2 + p_R */
    movsd   128(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   120(%rsp), %xmm0
    addsd   152(%rsp), %xmm0
    movsd   %xmm0, 368(%rsp)
    /* F_R[2] = rho_R * u_R * v_R */
    movsd   120(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    mulsd   136(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)
    /* F_R[3] = rho_R * u_R * w_R */
    movsd   120(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)
    /* F_R[4] = (E_R + p_R) * u_R */
    movsd   216(%rsp), %xmm0
    addsd   152(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)

    /* ---------- Hybrid / Shock check ---------- */
    /* hybrid != 0 && (shock[f] != 0 || shock[f+1] != 0) -> HLLE, else HLLC */
    movq    48(%rsp), %rax            /* hybrid */
    testq   %rax, %rax
    jz      .Lhllc                    /* hybrid == 0 -> HLLC */

    /* Load shock[f] and shock[f+1] (long, 8 bytes each) */
    movq    40(%rsp), %rdx            /* shock base */
    leaq    (%rdx,%r10,8), %rdx       /* shock + f */
    movq    (%rdx), %rax              /* shock[f] */
    movq    8(%rdx), %rcx             /* shock[f+1] */
    testq   %rax, %rax
    jnz     .Lhlle
    testq   %rcx, %rcx
    jz      .Lhllc                    /* both zero -> HLLC */

.Lhlle:
    /* ---------- HLLE Flux ---------- */
    /* if SL > 0: F = F_L */
    /* else if SR < 0: F = F_R */
    /* else: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    movsd   192(%rsp), %xmm0          /* SL */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lhlle_sl_pos             /* SL > 0 */

    movsd   200(%rsp), %xmm0          /* SR */
    ucomisd %xmm0, %xmm1
    jb      .Lhlle_sr_neg             /* SR < 0 */

    /* General case */
    movsd   200(%rsp), %xmm2          /* SR */
    movsd   192(%rsp), %xmm3          /* SL */
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4              /* xmm4 = SR - SL */
    movapd  %xmm2, %xmm5
    mulsd   %xmm3, %xmm5              /* xmm5 = SR*SL */

    /* Component 0 */
    movsd   272(%rsp), %xmm0          /* F_L[0] */
    mulsd   %xmm2, %xmm0              /* SR * F_L */
    movsd   360(%rsp), %xmm1          /* F_R[0] */
    mulsd   %xmm3, %xmm1              /* SL * F_R */
    subsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1          /* U_R[0] */
    subsd   224(%rsp), %xmm1          /* U_R - U_L */
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, 408(%rsp)          /* F[0] */

    /* Component 1 */
    movsd   280(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   368(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    movsd   320(%rsp), %xmm1
    subsd   232(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, 416(%rsp)

    /* Component 2 */
    movsd   288(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   376(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    movsd   328(%rsp), %xmm1
    subsd   240(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, 424(%rsp)

    /* Component 3 */
    movsd   296(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   384(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    movsd   336(%rsp), %xmm1
    subsd   248(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, 432(%rsp)

    /* Component 4 */
    movsd   304(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   392(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    subsd   256(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, 440(%rsp)

    jmp     .Lstore_flux

.Lhlle_sl_pos:
    /* F = F_L */
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 416(%rsp)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)
    jmp     .Lstore_flux

.Lhlle_sr_neg:
    /* F = F_R */
    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)
    movsd   368(%rsp), %xmm0
    movsd   %xmm0, 416(%rsp)
    movsd   376(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)
    movsd   384(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)
    movsd   392(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)
    jmp     .Lstore_flux

.Lhllc:
    /* ---------- HLLC Flux ---------- */
    /* if SL >= 0: F = F_L */
    movsd   192(%rsp), %xmm0          /* SL */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lhllc_sl_ge_0            /* SL >= 0 */

    /* Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L)) */
    movsd   200(%rsp), %xmm0          /* SR */
    subsd   128(%rsp), %xmm0          /* SR - u_R */
    movsd   120(%rsp), %xmm1          /* rho_R */
    mulsd   %xmm0, %xmm1              /* rho_R * (SR - u_R) */
    movsd   %xmm1, 448(%rsp)          /* denom part1 */

    movsd   192(%rsp), %xmm0          /* SL */
    subsd   72(%rsp), %xmm0           /* SL - u_L */
    movsd   64(%rsp), %xmm1           /* rho_L */
    mulsd   %xmm0, %xmm1              /* rho_L * (SL - u_L) */
    movsd   %xmm1, 456(%rsp)          /* denom part2 */

    movsd   448(%rsp), %xmm0
    subsd   456(%rsp), %xmm0          /* denom = rho_R*(SR-u_R) - rho_L*(SL-u_L) */
    movsd   %xmm0, 448(%rsp)          /* denom */

    /* numer = rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R */
    movsd   200(%rsp), %xmm0          /* SR */
    subsd   128(%rsp), %xmm0          /* SR - u_R */
    movsd   120(%rsp), %xmm1          /* rho_R */
    mulsd   128(%rsp), %xmm1          /* rho_R * u_R */
    mulsd   %xmm0, %xmm1              /* rho_R*u_R*(SR-u_R) */

    movsd   192(%rsp), %xmm0          /* SL */
    subsd   72(%rsp), %xmm0           /* SL - u_L */
    movsd   64(%rsp), %xmm2           /* rho_L */
    mulsd   72(%rsp), %xmm2           /* rho_L * u_L */
    mulsd   %xmm0, %xmm2              /* rho_L*u_L*(SL-u_L) */

    subsd   %xmm2, %xmm1              /* rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) */
    addsd   96(%rsp), %xmm1           /* + p_L */
    subsd   152(%rsp), %xmm1          /* - p_R */
    /* qs = numer / denom */
    divsd   448(%rsp), %xmm1
    movsd   %xmm1, 464(%rsp)          /* qs */

    /* ps = rho_L*(SL - u_L)*(qs - u_L) + p_L */
    movsd   192(%rsp), %xmm0          /* SL */
    subsd   72(%rsp), %xmm0           /* SL - u_L */
    movsd   64(%rsp), %xmm2           /* rho_L */
    mulsd   %xmm0, %xmm2              /* rho_L*(SL-u_L) */
    movsd   464(%rsp), %xmm0          /* qs */
    subsd   72(%rsp), %xmm0           /* qs - u_L */
    mulsd   %xmm0, %xmm2
    addsd   96(%rsp), %xmm2           /* + p_L */
    movsd   %xmm2, 472(%rsp)          /* ps */

    /* Determine K and S */
    /* if qs >= 0: K=L, S=SL */
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm1              /* compare qs (xmm1) with 0 */
    jae     .Lhllc_K_L                /* qs >= 0 */

    /* else if SR >= 0: K=R, S=SR */
    movsd   200(%rsp), %xmm0          /* SR */
    ucomisd %xmm1, %xmm0              /* compare 0 with SR */
    jae     .Lhllc_K_R                /* SR >= 0 */

    /* else: F = F_R */
    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)
    movsd   368(%rsp), %xmm0
    movsd   %xmm0, 416(%rsp)
    movsd   376(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)
    movsd   384(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)
    movsd   392(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)
    jmp     .Lstore_flux

.Lhllc_K_L:
    /* K = L, S = SL */
    movsd   192(%rsp), %xmm0          /* S = SL */
    movsd   %xmm0, 480(%rsp)          /* save S */
    /* Save u_K and p_K for star computation */
    movsd   72(%rsp), %xmm0           /* u_L */
    movsd   %xmm0, 488(%rsp)          /* u_K */
    movsd   96(%rsp), %xmm0           /* p_L */
    movsd   %xmm0, 496(%rsp)          /* p_K */
    /* Load L state into registers */
    movsd   64(%rsp), %xmm1           /* rho_K */
    movsd   72(%rsp), %xmm2           /* u_K   */
    movsd   80(%rsp), %xmm3           /* v_K   */
    movsd   88(%rsp), %xmm4           /* w_K   */
    movsd   96(%rsp), %xmm5           /* p_K   */
    movsd   208(%rsp), %xmm6          /* E_K   */
    movsd   272(%rsp), %xmm7          /* F_K[0] */
    movsd   280(%rsp), %xmm8          /* F_K[1] */
    movsd   288(%rsp), %xmm9          /* F_K[2] */
    movsd   296(%rsp), %xmm10         /* F_K[3] */
    movsd   304(%rsp), %xmm11         /* F_K[4] */
    movsd   224(%rsp), %xmm12         /* U_K[0] */
    movsd   232(%rsp), %xmm13         /* U_K[1] */
    movsd   240(%rsp), %xmm14         /* U_K[2] */
    /* U_K[3] at 248, U_K[4] at 256 */
    jmp     .Lhllc_compute_star

.Lhllc_K_R:
    /* K = R, S = SR */
    movsd   200(%rsp), %xmm0          /* S = SR */
    movsd   %xmm0, 480(%rsp)          /* save S */
    /* Save u_K and p_K for star computation */
    movsd   128(%rsp), %xmm0          /* u_R */
    movsd   %xmm0, 488(%rsp)          /* u_K */
    movsd   152(%rsp), %xmm0          /* p_R */
    movsd   %xmm0, 496(%rsp)          /* p_K */
    /* Load R state */
    movsd   120(%rsp), %xmm1          /* rho_K */
    movsd   128(%rsp), %xmm2          /* u_K   */
    movsd   136(%rsp), %xmm3          /* v_K   */
    movsd   144(%rsp), %xmm4          /* w_K   */
    movsd   152(%rsp), %xmm5          /* p_K   */
    movsd   216(%rsp), %xmm6          /* E_K   */
    movsd   360(%rsp), %xmm7          /* F_K[0] */
    movsd   368(%rsp), %xmm8          /* F_K[1] */
    movsd   376(%rsp), %xmm9          /* F_K[2] */
    movsd   384(%rsp), %xmm10         /* F_K[3] */
    movsd   392(%rsp), %xmm11         /* F_K[4] */
    movsd   312(%rsp), %xmm12         /* U_K[0] */
    movsd   320(%rsp), %xmm13         /* U_K[1] */
    movsd   328(%rsp), %xmm14         /* U_K[2] */
    /* U_K[3] at 336, U_K[4] at 344 */

.Lhllc_compute_star:
    /* Now xmm1=rho_K, xmm2=u_K, xmm3=v_K, xmm4=w_K, xmm5=p_K, xmm6=E_K */
    /* xmm7..xmm11 = F_K[0..4], xmm12..xmm14 = U_K[0..2] */
    /* S in [rsp+480], qs in [rsp+464], ps in [rsp+472], u_K in [rsp+488], p_K in [rsp+496] */
    movsd   480(%rsp), %xmm0          /* S */
    movsd   464(%rsp), %xmm15         /* qs */
    subsd   %xmm15, %xmm0             /* d = S - qs */
    movsd   %xmm0, 504(%rsp)          /* d */

    /* Us[0] = rho_K * (S - u_K) / d */
    movsd   480(%rsp), %xmm0          /* S */
    subsd   %xmm2, %xmm0              /* S - u_K */
    mulsd   %xmm1, %xmm0              /* rho_K * (S - u_K) */
    divsd   504(%rsp), %xmm0          /* / d */
    movsd   %xmm0, 512(%rsp)          /* Us[0] */

    /* Us[1] = Us[0] * qs */
    mulsd   464(%rsp), %xmm0
    movsd   %xmm0, 520(%rsp)          /* Us[1] */

    /* Us[2] = rho_K * v_K * (S - u_K) / d */
    movsd   480(%rsp), %xmm0
    subsd   %xmm2, %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   %xmm3, %xmm0
    divsd   504(%rsp), %xmm0
    movsd   %xmm0, 528(%rsp)          /* Us[2] */

    /* Us[3] = rho_K * w_K * (S - u_K) / d */
    movsd   480(%rsp), %xmm0
    subsd   %xmm2, %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    divsd   504(%rsp), %xmm0
    movsd   %xmm0, 536(%rsp)          /* Us[3] */

    /* Us[4] = E_K * (S - u_K) / d + (ps*qs - p_K*u_K) / d */
    movsd   480(%rsp), %xmm0
    subsd   %xmm2, %xmm0
    mulsd   %xmm6, %xmm0
    divsd   504(%rsp), %xmm0
    movsd   472(%rsp), %xmm1          /* ps */
    mulsd   464(%rsp), %xmm1          /* ps * qs */
    movsd   496(%rsp), %xmm2          /* p_K */
    mulsd   488(%rsp), %xmm2          /* p_K * u_K */
    subsd   %xmm2, %xmm1              /* ps*qs - p_K*u_K */
    divsd   504(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 544(%rsp)          /* Us[4] */

    /* F = F_K + S*(Us - U_K) */
    movsd   480(%rsp), %xmm0          /* S */

    /* Component 0 */
    movsd   512(%rsp), %xmm1          /* Us[0] */
    subsd   %xmm12, %xmm1             /* Us[0] - U_K[0] */
    mulsd   %xmm0, %xmm1
    addsd   %xmm7, %xmm1              /* + F_K[0] */
    movsd   %xmm1, 408(%rsp)          /* F[0] */

    /* Component 1 */
    movsd   520(%rsp), %xmm1          /* Us[1] */
    subsd   %xmm13, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1
    movsd   %xmm1, 416(%rsp)

    /* Component 2 */
    movsd   528(%rsp), %xmm1
    subsd   %xmm14, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm1, 424(%rsp)

    /* Component 3: U_K[3] at 248 or 336 */
    movsd   536(%rsp), %xmm1
    movsd   64(%rsp), %xmm2           /* rho_L */
    ucomisd %xmm1, %xmm2              /* compare rho_K with rho_L (xmm1 is rho_K) */
    je      .Lstar_K_is_L3
    movsd   336(%rsp), %xmm2          /* U_K[3] for R */
    jmp     .Lstar_comp3_done
.Lstar_K_is_L3:
    movsd   248(%rsp), %xmm2          /* U_K[3] for L */
.Lstar_comp3_done:
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm10, %xmm1
    movsd   %xmm1, 432(%rsp)

    /* Component 4: U_K[4] at 256 or 344 */
    movsd   544(%rsp), %xmm1
    movsd   64(%rsp), %xmm2           /* rho_L */
    ucomisd %xmm1, %xmm2              /* compare rho_K with rho_L */
    je      .Lstar_K_is_L4
    movsd   344(%rsp), %xmm2          /* U_K[4] for R */
    jmp     .Lstar_comp4_done
.Lstar_K_is_L4:
    movsd   256(%rsp), %xmm2          /* U_K[4] for L */
.Lstar_comp4_done:
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm11, %xmm1
    movsd   %xmm1, 440(%rsp)

    jmp     .Lstore_flux

.Lhllc_sl_ge_0:
    /* F = F_L */
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 416(%rsp)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)
    jmp     .Lstore_flux

.Lzero_flux:
    /* Zero flux */
    xorpd   %xmm0, %xmm0
    movq    8(%rsp), %rax             /* flux base */
    movq    %r10, %rdx
    imulq   $40, %rdx, %rdx           /* 40*f */
    addq    %rax, %rdx                /* flux + 40*f */
    movsd   %xmm0, (%rdx)
    movsd   %xmm0, 8(%rdx)
    movsd   %xmm0, 16(%rdx)
    movsd   %xmm0, 24(%rdx)
    movsd   %xmm0, 32(%rdx)

.Lnext_face:
    incq    %r10
    jmp     .Lface_loop

.Lstore_flux:
    /* Store flux from 408(%rsp) (5 doubles) to flux + 40*f */
    movq    8(%rsp), %rax             /* flux base */
    movq    %r10, %rdx
    imulq   $40, %rdx, %rdx           /* 40*f */
    addq    %rax, %rdx                /* flux + 40*f */
    movsd   408(%rsp), %xmm0
    movsd   %xmm0, (%rdx)
    movsd   416(%rsp), %xmm0
    movsd   %xmm0, 8(%rdx)
    movsd   424(%rsp), %xmm0
    movsd   %xmm0, 16(%rdx)
    movsd   432(%rsp), %xmm0
    movsd   %xmm0, 24(%rdx)
    movsd   440(%rsp), %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lnext_face

.Lend_loop:
    /* ---------- Epilogue ---------- */
    addq    $640, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.LChalf:
    .double 0.5

.size spark_riemann, .-spark_riemann
