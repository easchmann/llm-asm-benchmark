/* spark_riemann.S - x86-64 assembly implementation */

.section .rodata
.align 8
.LC_half: .double 0.5

.section .text
.globl spark_riemann
.type spark_riemann, @function
spark_riemann:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save callee-saved XMM registers (XMM6-XMM15) */
    subq    $160, %rsp
    movaps  %xmm6,  0(%rsp)
    movaps  %xmm7,  16(%rsp)
    movaps  %xmm8,  32(%rsp)
    movaps  %xmm9,  48(%rsp)
    movaps  %xmm10, 64(%rsp)
    movaps  %xmm11, 80(%rsp)
    movaps  %xmm12, 96(%rsp)
    movaps  %xmm13, 112(%rsp)
    movaps  %xmm14, 128(%rsp)
    movaps  %xmm15, 144(%rsp)

    /* Stack frame for temporaries (320 bytes, 16-byte aligned) */
    subq    $320, %rsp

    /* Arguments:
       RDI = n, RSI = qm, RDX = qp, RCX = shock, R8 = hybrid, XMM0 = tiny, R9 = flux */

    /* Initialize pointers and loop counter */
    movq    %rdi, %rbp            /* rbp = n */
    incq    %rbp                  /* rbp = n+1 (number of faces) */
    movq    %rdx, %r10            /* r10 = qp_ptr (left states, cell -1) */
    leaq    56(%rsi), %r11        /* r11 = qm_ptr (right states, cell 0) */
    movq    %rcx, %r12            /* r12 = shock_ptr (points to shock[f]) */
    movq    %r9, %r13             /* r13 = flux_ptr */
    movq    %r8, %rbx             /* rbx = hybrid */
    movsd   %xmm0, 0(%rsp)        /* store tiny at offset 0 */
    xorpd   %xmm15, %xmm15        /* zero constant */

    /* Main loop over faces f = 0 .. n */
.face_loop:
    testq   %rbp, %rbp
    jz      .loop_done
    decq    %rbp

    /* Load left state (qp of cell f-1) from %r10 */
    movsd   0(%r10), %xmm0        /* rho_L */
    movsd   8(%r10), %xmm1        /* u_L */
    movsd   16(%r10), %xmm2       /* v_L */
    movsd   24(%r10), %xmm3       /* w_L */
    movsd   32(%r10), %xmm4       /* p_L */
    movsd   40(%r10), %xmm5       /* gamma_L */
    movsd   48(%r10), %xmm6       /* re_L */

    /* Load right state (qm of cell f) from %r11 */
    movsd   0(%r11), %xmm7        /* rho_R */
    movsd   8(%r11), %xmm8        /* u_R */
    movsd   16(%r11), %xmm9       /* v_R */
    movsd   24(%r11), %xmm10      /* w_R */
    movsd   32(%r11), %xmm11      /* p_R */
    movsd   40(%r11), %xmm12      /* gamma_R */
    movsd   48(%r11), %xmm13      /* re_R */

    /* Tiny check: if any of rho_L, rho_R, p_L, p_R in (0, tiny) -> zero flux */
    movsd   0(%rsp), %xmm14       /* load tiny */
    ucomisd %xmm15, %xmm0         /* 0 < rho_L? */
    jbe     1f
    ucomisd %xmm14, %xmm0         /* rho_L < tiny? */
    jb      .tiny_fail
1:
    ucomisd %xmm15, %xmm7         /* 0 < rho_R? */
    jbe     2f
    ucomisd %xmm14, %xmm7         /* rho_R < tiny? */
    jb      .tiny_fail
2:
    ucomisd %xmm15, %xmm4         /* 0 < p_L? */
    jbe     3f
    ucomisd %xmm14, %xmm4         /* p_L < tiny? */
    jb      .tiny_fail
3:
    ucomisd %xmm15, %xmm11        /* 0 < p_R? */
    jbe     4f
    ucomisd %xmm14, %xmm11        /* p_R < tiny? */
    jb      .tiny_fail
4:

    /* Compute c_L = sqrt(gamma_L * p_L / rho_L) */
    movapd  %xmm5, %xmm14         /* gamma_L */
    mulsd   %xmm4, %xmm14         /* gamma_L * p_L */
    divsd   %xmm0, %xmm14         /* / rho_L */
    sqrtsd  %xmm14, %xmm14        /* c_L */
    movsd   %xmm14, 8(%rsp)       /* save c_L */

    /* Compute c_R = sqrt(gamma_R * p_R / rho_R) */
    movapd  %xmm12, %xmm14        /* gamma_R */
    mulsd   %xmm11, %xmm14        /* gamma_R * p_R */
    divsd   %xmm7, %xmm14         /* / rho_R */
    sqrtsd  %xmm14, %xmm14        /* c_R */
    movsd   %xmm14, 16(%rsp)      /* save c_R */

    /* Compute SL = min(u_L - c_L, u_R - c_R) */
    movsd   8(%rsp), %xmm14       /* c_L */
    movapd  %xmm1, %xmm13         /* u_L */
    subsd   %xmm14, %xmm13        /* u_L - c_L */
    movsd   16(%rsp), %xmm14      /* c_R */
    movapd  %xmm8, %xmm12         /* u_R */
    subsd   %xmm14, %xmm12        /* u_R - c_R */
    minsd   %xmm12, %xmm13        /* SL */
    movsd   %xmm13, 24(%rsp)      /* save SL */

    /* Compute SR = max(u_L + c_L, u_R + c_R) */
    movsd   8(%rsp), %xmm14       /* c_L */
    movapd  %xmm1, %xmm12         /* u_L */
    addsd   %xmm14, %xmm12        /* u_L + c_L */
    movsd   16(%rsp), %xmm14      /* c_R */
    movapd  %xmm8, %xmm11         /* u_R */
    addsd   %xmm14, %xmm11        /* u_R + c_R */
    maxsd   %xmm11, %xmm12        /* SR */
    movsd   %xmm12, 32(%rsp)      /* save SR */

    /* Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L */
    movapd  %xmm1, %xmm14
    mulsd   %xmm14, %xmm14        /* u_L^2 */
    movapd  %xmm2, %xmm13
    mulsd   %xmm13, %xmm13        /* v_L^2 */
    addsd   %xmm13, %xmm14
    movapd  %xmm3, %xmm13
    mulsd   %xmm13, %xmm13        /* w_L^2 */
    addsd   %xmm13, %xmm14
    mulsd   %xmm0, %xmm14         /* rho_L * sum */
    mulsd   .LC_half(%rip), %xmm14 /* * 0.5 */
    addsd   %xmm6, %xmm14         /* + re_L -> E_L */

    /* Store U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) at offset 40 */
    movsd   %xmm0, 40(%rsp)                   /* U_L[0] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, 48(%rsp)                  /* U_L[1] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm13, 56(%rsp)                  /* U_L[2] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   %xmm13, 64(%rsp)                  /* U_L[3] */
    movsd   %xmm14, 72(%rsp)                  /* U_L[4] */

    /* Store F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) at offset 80 */
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, 80(%rsp)                  /* F_L[0] */
    movapd  %xmm1, %xmm13
    mulsd   %xmm13, %xmm13                    /* u_L^2 */
    mulsd   %xmm0, %xmm13                     /* rho_L*u_L^2 */
    addsd   %xmm4, %xmm13                     /* + p_L */
    movsd   %xmm13, 88(%rsp)                  /* F_L[1] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm13, 96(%rsp)                  /* F_L[2] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   %xmm13, 104(%rsp)                 /* F_L[3] */
    movapd  %xmm14, %xmm13                    /* E_L */
    addsd   %xmm4, %xmm13                     /* E_L + p_L */
    mulsd   %xmm1, %xmm13                     /* * u_L */
    movsd   %xmm13, 112(%rsp)                 /* F_L[4] */

    /* Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R */
    movapd  %xmm8, %xmm14
    mulsd   %xmm14, %xmm14        /* u_R^2 */
    movapd  %xmm9, %xmm13
    mulsd   %xmm13, %xmm13        /* v_R^2 */
    addsd   %xmm13, %xmm14
    movapd  %xmm10, %xmm13
    mulsd   %xmm13, %xmm13        /* w_R^2 */
    addsd   %xmm13, %xmm14
    mulsd   %xmm7, %xmm14         /* rho_R * sum */
    mulsd   .LC_half(%rip), %xmm14 /* * 0.5 */
    addsd   %xmm13, %xmm14? Wait, re_R is in xmm13 originally but we overwrote xmm13 with w_R^2.
    /* Save re_R first. */
    movsd   %xmm13, 120(%rsp)     /* save w_R^2 temporarily? No, save re_R before overwriting. */
    /* Actually, re_R is in xmm13 at load. We used xmm13 for w_R^2. Let's reload re_R from memory. */
    movsd   48(%r11), %xmm13      /* reload re_R */
    addsd   %xmm13, %xmm14         /* + re_R -> E_R */

    /* Store U_R at offset 120 */
    movsd   %xmm7, 120(%rsp)                  /* U_R[0] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    movsd   %xmm13, 128(%rsp)                 /* U_R[1] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm13, 136(%rsp)                 /* U_R[2] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm10, %xmm13
    movsd   %xmm13, 144(%rsp)                 /* U_R[3] */
    movsd   %xmm14, 152(%rsp)                 /* U_R[4] */

    /* Store F_R at offset 160 */
    movapd  %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    movsd   %xmm13, 160(%rsp)                 /* F_R[0] */
    movapd  %xmm8, %xmm13
    mulsd   %xmm13, %xmm13                    /* u_R^2 */
    mulsd   %xmm7, %xmm13                     /* rho_R*u_R^2 */
    addsd   %xmm11, %xmm13                    /* + p_R */
    movsd   %xmm13, 168(%rsp)                 /* F_R[1] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm13, 176(%rsp)                 /* F_R[2] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm10, %xmm13
    movsd   %xmm13, 184(%rsp)                 /* F_R[3] */
    movapd  %xmm14, %xmm13                    /* E_R */
    addsd   %xmm11, %xmm13                    /* E_R + p_R */
    mulsd   %xmm8, %xmm13                     /* * u_R */
    movsd   %xmm13, 192(%rsp)                 /* F_R[4] */

    /* Decide between HLLE and HLLC */
    testq   %rbx, %rbx
    jz      .hllc
    /* hybrid != 0, check shock[f] and shock[f+1] */
    movq    (%r12), %rax          /* shock[f] */
    movq    8(%r12), %rcx         /* shock[f+1] */
    testq   %rax, %rax
    jnz     .hlle
    testq   %rcx, %rcx
    jz      .hllc

/* ==================== HLLE ==================== */
.hlle:
    movsd   24(%rsp), %xmm14      /* SL */
    movsd   32(%rsp), %xmm13      /* SR */

    /* if SL > 0: F = F_L */
    ucomisd %xmm15, %xmm14        /* 0 < SL? */
    ja      .hlle_sl_pos

    /* else if SR < 0: F = F_R */
    ucomisd %xmm13, %xmm15        /* SR < 0? */
    jb      .hlle_sr_neg

    /* else: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    /* Compute denominator = SR - SL */
    movapd  %xmm13, %xmm12
    subsd   %xmm14, %xmm12        /* SR - SL */
    movsd   %xmm12, 200(%rsp)     /* store denom */

    /* Compute SR * SL */
    movapd  %xmm14, %xmm12
    mulsd   %xmm13, %xmm12        /* SR * SL */
    movsd   %xmm12, 208(%rsp)     /* store SR*SL */

    /* Component 0 (mass) */
    movsd   80(%rsp), %xmm0       /* F_L[0] */
    movsd   160(%rsp), %xmm1      /* F_R[0] */
    movsd   40(%rsp), %xmm2       /* U_L[0] */
    movsd   120(%rsp), %xmm3      /* U_R[0] */
    call    .hlle_component
    movsd   %xmm0, (%r13)

    /* Component 1 (x-momentum) */
    movsd   88(%rsp), %xmm0
    movsd   168(%rsp), %xmm1
    movsd   48(%rsp), %xmm2
    movsd   128(%rsp), %xmm3
    call    .hlle_component
    movsd   %xmm0, 8(%r13)

    /* Component 2 (y-momentum) */
    movsd   96(%rsp), %xmm0
    movsd   176(%rsp), %xmm1
    movsd   56(%rsp), %xmm2
    movsd   136(%rsp), %xmm3
    call    .hlle_component
    movsd   %xmm0, 16(%r13)

    /* Component 3 (z-momentum) */
    movsd   104(%rsp), %xmm0
    movsd   184(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    movsd   144(%rsp), %xmm3
    call    .hlle_component
    movsd   %xmm0, 24(%r13)

    /* Component 4 (energy) */
    movsd   112(%rsp), %xmm0
    movsd   192(%rsp), %xmm1
    movsd   72(%rsp), %xmm2
    movsd   152(%rsp), %xmm3
    call    .hlle_component
    movsd   %xmm0, 32(%r13)

    jmp     .next_face

/* HLLE component helper: xmm0=F_L, xmm1=F_R, xmm2=U_L, xmm3=U_R */
/* uses xmm14=SL, xmm13=SR, stack: 208=SR*SL, 200=SR-SL */
.hlle_component:
    movapd  %xmm13, %xmm4         /* SR */
    mulsd   %xmm0, %xmm4          /* SR * F_L */
    movapd  %xmm14, %xmm5         /* SL */
    mulsd   %xmm1, %xmm5          /* SL * F_R */
    movapd  %xmm3, %xmm6
    subsd   %xmm2, %xmm6          /* U_R - U_L */
    mulsd   208(%rsp), %xmm6      /* * (SR*SL) */
    subsd   %xmm5, %xmm4          /* SR*F_L - SL*F_R */
    addsd   %xmm6, %xmm4          /* + SR*SL*(U_R-U_L) */
    divsd   200(%rsp), %xmm4      /* / (SR-SL) */
    movapd  %xmm4, %xmm0
    ret

.hlle_sl_pos:
    /* F = F_L */
    movapd  80(%rsp), %xmm0
    movapd  96(%rsp), %xmm1
    movsd   112(%rsp), %xmm2
    movapd  %xmm0, (%r13)
    movapd  %xmm1, 16(%r13)
    movsd   %xmm2, 32(%r13)
    jmp     .next_face

.hlle_sr_neg:
    /* F = F_R */
    movapd  160(%rsp), %xmm0
    movapd  176(%rsp), %xmm1
    movsd   192(%rsp), %xmm2
    movapd  %xmm0, (%r13)
    movapd  %xmm1, 16(%r13)
    movsd   %xmm2, 32(%r13)
    jmp     .next_face

/* ==================== HLLC ==================== */
.hllc:
    movsd   24(%rsp), %xmm14      /* SL */
    movsd   32(%rsp), %xmm13      /* SR */

    /* if SL >= 0: F = F_L */
    ucomisd %xmm15, %xmm14        /* 0 <= SL? */
    jae     .hllc_sl_ge_zero

    /* Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L)) */
    /* SR - u_R */
    movapd  %xmm13, %xmm12
    subsd   %xmm8, %xmm12         /* SR - u_R */
    movsd   %xmm12, 208(%rsp)     /* save SR-u_R */

    /* SL - u_L */
    movapd  %xmm14, %xmm11
    subsd   %xmm1, %xmm11         /* SL - u_L */
    movsd   %xmm11, 216(%rsp)     /* save SL-u_L */

    /* Numerator: rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R */
    movapd  %xmm7, %xmm0          /* rho_R */
    mulsd   %xmm8, %xmm0          /* rho_R * u_R */
    mulsd   208(%rsp), %xmm0      /* rho_R*u_R*(SR - u_R) */

    movapd  %xmm0, %xmm1          /* save term1 */
    movsd   40(%rsp), %xmm0       /* rho_L */
    mulsd   %xmm1, %xmm0? Wait, xmm1 is u_L? No, xmm1 is term1. u_L is in %xmm1 originally but we overwrote. u_L is at stack? We have u_L in register %xmm1 initially, but we used %xmm1 for term1. We can reload u_L from stack? We didn't save u_L separately. But we have U_L[1] = rho_L*u_L at 48(%rsp). So u_L = U_L[1] / rho_L. Or we can keep u_L in a register. Let's save u_L and u_R to stack earlier. */
    /* We have u_L in %xmm1, u_R in %xmm8 at this point (they haven't been overwritten since load). */
    /* Actually, we used %xmm1 for term1, but %xmm8 still holds u_R. %xmm1 is clobbered. Let's use %xmm8 for u_R, and for u_L we can use %xmm1 before clobbering, or reload. */
    /* Let's recompute using saved values from stack: rho_L at 40(%rsp), u_L = U_L[1]/rho_L = 48(%rsp)/40(%rsp). Similarly for right. */
    /* This is getting messy. Let's save u_L, u_R, p_L, p_R, rho_L, rho_R to dedicated stack slots at the beginning. */
    /* We'll save them now before they are clobbered. */
    movsd   %xmm1, 224(%rsp)      /* save u_L */
    movsd   %xmm8, 232(%rsp)      /* save u_R */
    movsd   %xmm0, 240(%rsp)      /* save rho_L (xmm0 is rho_L? No, xmm0 is term1 now. rho_L is at 40(%rsp)). */
    movsd   40(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)      /* rho_L */
    movsd   %xmm7, 248(%rsp)      /* rho_R */
    movsd   %xmm4, 256(%rsp)      /* p_L */
    movsd   %xmm11, 264(%rsp)     /* p_R */

    /* Now compute numerator using saved values */
    /* term1 = rho_R * u_R * (SR - u_R) */
    movsd   248(%rsp), %xmm0      /* rho_R */
    mulsd   232(%rsp), %xmm0      /* * u_R */
    mulsd   208(%rsp), %xmm0      /* * (SR - u_R) */

    /* term2 = rho_L * u_L * (SL - u_L) */
    movsd   240(%rsp), %xmm1      /* rho_L */
    mulsd   224(%rsp), %xmm1      /* * u_L */
    mulsd   216(%rsp), %xmm1      /* * (SL - u_L) */

    subsd   %xmm1, %xmm0          /* term1 - term2 */
    addsd   256(%rsp), %xmm0      /* + p_L */
    subsd   264(%rsp), %xmm0      /* - p_R */

    /* Denominator: rho_R*(SR - u_R) - rho_L*(SL - u_L) */
    movsd   248(%rsp), %xmm1      /* rho_R */
    mulsd   208(%rsp), %xmm1      /* rho_R*(SR - u_R) */
    movsd   240(%rsp), %xmm2      /* rho_L */
    mulsd   216(%rsp), %xmm2      /* rho_L*(SL - u_L) */
    subsd   %xmm2, %xmm1          /* denominator */

    divsd   %xmm1, %xmm0          /* qs */
    movsd   %xmm0, 208(%rsp)      /* save qs */

    /* Compute ps = rho_L*(SL - u_L)*(qs - u_L) + p_L */
    movsd   208(%rsp), %xmm1      /* qs */
    subsd   224(%rsp), %xmm1      /* qs - u_L */
    movsd   240(%rsp), %xmm0      /* rho_L */
    mulsd   216(%rsp), %xmm0      /* rho_L*(SL - u_L) */
    mulsd   %xmm1, %xmm0          /* * (qs - u_L) */
    addsd   256(%rsp), %xmm0      /* + p_L -> ps */
    movsd   %xmm0, 216(%rsp)      /* save ps */

    /* if qs >= 0: K = L, S = SL */
    ucomisd %xmm15, %xmm0         /* 0 <= qs? (xmm0 = qs) */
    jae     .hllc_k_left

    /* else if SR >= 0: K = R, S = SR */
    ucomisd %xmm15, %xmm13        /* 0 <= SR? */
    jae     .hllc_k_right

    /* else: F = F_R */
    movapd  160(%rsp), %xmm0
    movapd  176(%rsp), %xmm1
    movsd   192(%rsp), %xmm2
    movapd  %xmm0, (%r13)
    movapd  %xmm1, 16(%r13)
    movsd   %xmm2, 32(%r13)
    jmp     .next_face

.hllc_k_left:
    /* K = L, S = SL */
    movsd   24(%rsp), %xmm14      /* S = SL */
    movsd   208(%rsp), %xmm13     /* qs */
    subsd   %xmm13, %xmm14        /* d = S - qs */
    movsd   %xmm14, 200(%rsp)     /* save d */

    /* factor = (S - u_L) / d */
    movapd  %xmm14, %xmm12        /* S */
    subsd   224(%rsp), %xmm12     /* S - u_L */
    divsd   200(%rsp), %xmm12     /* factor */

    /* Component 0: mass */
    /* Us0 = rho_L * factor */
    movsd   240(%rsp), %xmm13     /* rho_L */
    mulsd   %xmm12, %xmm13        /* Us0 */
    /* F0 = F_L0 + S*(Us0 - U_L0) */
    movsd   80(%rsp), %xmm0       /* F_L0 */
    movsd   40(%rsp), %xmm1       /* U_L0 */
    subsd   %xmm1, %xmm13         /* Us0 - U_L0 */
    mulsd   %xmm14, %xmm13        /* S * (...) */
    addsd   %xmm0, %xmm13
    movsd   %xmm13, (%r13)

    /* Component 1: x-momentum */
    /* Us1 = rho_L * factor * qs */
    movapd  %xmm13, %xmm0         /* Us0 */
    mulsd   208(%rsp), %xmm0      /* * qs -> Us1 */
    movsd   88(%rsp), %xmm1       /* F_L1 */
    movsd   48(%rsp), %xmm2       /* U_L1 */
    subsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r13)

    /* Component 2: y-momentum */
    /* Us2 = rho_L * v_L * factor */
    movsd   240(%rsp), %xmm13     /* rho_L */
    mulsd   56(%rsp), %xmm13? Wait, v_L is not saved. We have U_L[2] = rho_L*v_L at 56(%rsp). So v_L = U_L[2]/rho_L. But we can compute Us2 = (rho_L*v_L) * factor = U_L[2] * factor.
    movsd   56(%rsp), %xmm13      /* U_L[2] = rho_L*v_L */
    mulsd   %xmm12, %xmm13        /* Us2 */
    movsd   96(%rsp), %xmm0       /* F_L2 */
    movsd   56(%rsp), %xmm1       /* U_L2 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 16(%r13)

    /* Component 3: z-momentum */
    movsd   64(%rsp), %xmm13      /* U_L[3] = rho_L*w_L */
    mulsd   %xmm12, %xmm13        /* Us3 */
    movsd   104(%rsp), %xmm0      /* F_L3 */
    movsd   64(%rsp), %xmm1       /* U_L3 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 24(%r13)

    /* Component 4: energy */
    /* Us4 = E_L * factor + (ps*qs - p_L*u_L)/d */
    movsd   72(%rsp), %xmm13      /* E_L = U_L[4] */
    mulsd   %xmm12, %xmm13        /* E_L * factor */
    /* term2 = (ps*qs - p_L*u_L)/d */
    movsd   216(%rsp), %xmm0      /* ps */
    mulsd   208(%rsp), %xmm0      /* ps*qs */
    movsd   256(%rsp), %xmm1      /* p_L */
    mulsd   224(%rsp), %xmm1      /* p_L*u_L */
    subsd   %xmm1, %xmm0
    divsd   200(%rsp), %xmm0      /* /d */
    addsd   %xmm0, %xmm13         /* Us4 */
    movsd   112(%rsp), %xmm0      /* F_L4 */
    movsd   72(%rsp), %xmm1       /* U_L4 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 32(%r13)
    jmp     .next_face

.hllc_k_right:
    /* K = R, S = SR */
    movsd   32(%rsp), %xmm14      /* S = SR */
    movsd   208(%rsp), %xmm13     /* qs */
    subsd   %xmm13, %xmm14        /* d = S - qs */
    movsd   %xmm14, 200(%rsp)     /* save d */

    /* factor = (S - u_R) / d */
    movapd  %xmm14, %xmm12        /* S */
    subsd   232(%rsp), %xmm12     /* S - u_R */
    divsd   200(%rsp), %xmm12     /* factor */

    /* Component 0: mass */
    movsd   248(%rsp), %xmm13     /* rho_R */
    mulsd   %xmm12, %xmm13        /* Us0 */
    movsd   160(%rsp), %xmm0      /* F_R0 */
    movsd   120(%rsp), %xmm1      /* U_R0 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, (%r13)

    /* Component 1: x-momentum */
    movapd  %xmm13, %xmm0         /* Us0 */
    mulsd   208(%rsp), %xmm0      /* * qs -> Us1 */
    movsd   168(%rsp), %xmm1      /* F_R1 */
    movsd   128(%rsp), %xmm2      /* U_R1 */
    subsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r13)

    /* Component 2: y-momentum */
    movsd   136(%rsp), %xmm13     /* U_R[2] = rho_R*v_R */
    mulsd   %xmm12, %xmm13        /* Us2 */
    movsd   176(%rsp), %xmm0      /* F_R2 */
    movsd   136(%rsp), %xmm1      /* U_R2 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 16(%r13)

    /* Component 3: z-momentum */
    movsd   144(%rsp), %xmm13     /* U_R[3] = rho_R*w_R */
    mulsd   %xmm12, %xmm13        /* Us3 */
    movsd   184(%rsp), %xmm0      /* F_R3 */
    movsd   144(%rsp), %xmm1      /* U_R3 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 24(%r13)

    /* Component 4: energy */
    movsd   152(%rsp), %xmm13     /* E_R = U_R[4] */
    mulsd   %xmm12, %xmm13        /* E_R * factor */
    movsd   216(%rsp), %xmm0      /* ps */
    mulsd   208(%rsp), %xmm0      /* ps*qs */
    movsd   264(%rsp), %xmm1      /* p_R */
    mulsd   232(%rsp), %xmm1      /* p_R*u_R */
    subsd   %xmm1, %xmm0
    divsd   200(%rsp), %xmm0
    addsd   %xmm0, %xmm13         /* Us4 */
    movsd   192(%rsp), %xmm0      /* F_R4 */
    movsd   152(%rsp), %xmm1      /* U_R4 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 32(%r13)
    jmp     .next_face

.hllc_sl_ge_zero:
    /* F = F_L */
    movapd  80(%rsp), %xmm0
    movapd  96(%rsp), %xmm1
    movsd   112(%rsp), %xmm2
    movapd  %xmm0, (%r13)
    movapd  %xmm1, 16(%r13)
    movsd   %xmm2, 32(%r13)
    jmp     .next_face

/* ==================== Tiny fail ==================== */
.tiny_fail:
    xorpd   %xmm0, %xmm0
    movapd  %xmm0, (%r13)
    movapd  %xmm0, 16(%r13)
    movsd   %xmm0, 32(%r13)

/* ==================== Next face ==================== */
.next_face:
    addq    $56, %r10
    addq    $56, %r11
    addq    $8, %r12
    addq    $40, %r13
    jmp     .face_loop

.loop_done:
    addq    $320, %rsp
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    movaps  64(%rsp), %xmm10
    movaps  80(%rsp), %xmm11
    movaps  96(%rsp), %xmm12
    movaps  112(%rsp), %xmm13
    movaps  128(%rsp), %xmm14
    movaps  144(%rsp), %xmm15
    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_riemann, .-spark_riemann
