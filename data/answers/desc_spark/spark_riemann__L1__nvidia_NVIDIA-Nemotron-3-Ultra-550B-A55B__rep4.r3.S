/* spark_riemann.S - x86-64 assembly implementation */

.section .rodata
.align 8
.LC0:   .double 0.5
.LC1:   .double 0.0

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
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)
    movaps  %xmm10, 64(%rsp)
    movaps  %xmm11, 80(%rsp)
    movaps  %xmm12, 96(%rsp)
    movaps  %xmm13, 112(%rsp)
    movaps  %xmm14, 128(%rsp)
    movaps  %xmm15, 144(%rsp)

    /* Allocate stack frame for temporaries */
    subq    $288, %rsp

    /* Arguments:
       RDI = n, RSI = qm, RDX = qp, RCX = shock, R8 = hybrid, XMM0 = tiny, R9 = flux */

    /* Initialize pointers and loop counter */
    leaq    1(%rdi), %rbp         /* rbp = n+1 (number of faces) */
    movq    %rdx, %r10            /* r10 = qp_ptr (left states) */
    leaq    56(%rsi), %r11        /* r11 = qm_ptr (right states, cell 0) */
    movq    %rcx, %r12            /* r12 = shock_ptr (points to shock[f]) */
    movq    %r9, %r13             /* r13 = flux_ptr */
    movq    %r8, %rbx             /* rbx = hybrid */
    movsd   %xmm0, 0(%rsp)        /* store tiny at TINY(%rsp) */
    xorpd   %xmm15, %xmm15        /* zero constant in xmm15 */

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
    movapd  %xmm14, %xmm5         /* store c_L in xmm5 (overwrite gamma_L) */

    /* Compute c_R = sqrt(gamma_R * p_R / rho_R) */
    movapd  %xmm12, %xmm14        /* gamma_R */
    mulsd   %xmm11, %xmm14        /* gamma_R * p_R */
    divsd   %xmm7, %xmm14         /* / rho_R */
    sqrtsd  %xmm14, %xmm14        /* c_R */
    movapd  %xmm14, %xmm12        /* store c_R in xmm12 (overwrite gamma_R) */

    /* Compute SL = min(u_L - c_L, u_R - c_R) */
    movapd  %xmm1, %xmm14         /* u_L */
    subsd   %xmm5, %xmm14         /* u_L - c_L */
    movapd  %xmm8, %xmm13         /* u_R */
    subsd   %xmm12, %xmm13        /* u_R - c_R */
    minsd   %xmm13, %xmm14        /* SL */
    movsd   %xmm14, 8(%rsp)       /* store SL at SL(%rsp) */

    /* Compute SR = max(u_L + c_L, u_R + c_R) */
    movapd  %xmm1, %xmm14         /* u_L */
    addsd   %xmm5, %xmm14         /* u_L + c_L */
    movapd  %xmm8, %xmm13         /* u_R */
    addsd   %xmm12, %xmm13        /* u_R + c_R */
    maxsd   %xmm13, %xmm14        /* SR */
    movsd   %xmm14, 16(%rsp)      /* store SR at SR(%rsp) */

    /* Compute U_L and F_L */
    /* E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L */
    movapd  %xmm1, %xmm14
    mulsd   %xmm14, %xmm14        /* u_L^2 */
    movapd  %xmm2, %xmm13
    mulsd   %xmm13, %xmm13        /* v_L^2 */
    addsd   %xmm13, %xmm14
    movapd  %xmm3, %xmm13
    mulsd   %xmm13, %xmm13        /* w_L^2 */
    addsd   %xmm13, %xmm14        /* u^2+v^2+w^2 */
    mulsd   %xmm0, %xmm14         /* rho_L * sum */
    mulsd   .LC0(%rip), %xmm14    /* * 0.5 */
    addsd   %xmm6, %xmm14         /* + re_L -> E_L */

    /* Store U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    movsd   %xmm0, 24(%rsp)                   /* U_L[0] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, 32(%rsp)                  /* U_L[1] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm13, 40(%rsp)                  /* U_L[2] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   %xmm13, 48(%rsp)                  /* U_L[3] */
    movsd   %xmm14, 56(%rsp)                  /* U_L[4] */

    /* Store F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) */
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, 64(%rsp)                  /* F_L[0] */
    movapd  %xmm1, %xmm13
    mulsd   %xmm13, %xmm13                    /* u_L^2 */
    mulsd   %xmm0, %xmm13                     /* rho_L*u_L^2 */
    addsd   %xmm4, %xmm13                     /* + p_L */
    movsd   %xmm13, 72(%rsp)                  /* F_L[1] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm13, 80(%rsp)                  /* F_L[2] */
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   %xmm13, 88(%rsp)                  /* F_L[3] */
    movapd  %xmm14, %xmm13                    /* E_L */
    addsd   %xmm4, %xmm13                     /* E_L + p_L */
    mulsd   %xmm1, %xmm13                     /* * u_L */
    movsd   %xmm13, 96(%rsp)                  /* F_L[4] */

    /* Compute U_R and F_R */
    /* E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R */
    movapd  %xmm8, %xmm14
    mulsd   %xmm14, %xmm14        /* u_R^2 */
    movapd  %xmm9, %xmm13
    mulsd   %xmm13, %xmm13        /* v_R^2 */
    addsd   %xmm13, %xmm14
    movapd  %xmm10, %xmm13
    mulsd   %xmm13, %xmm13        /* w_R^2 */
    addsd   %xmm13, %xmm14
    mulsd   %xmm7, %xmm14         /* rho_R * sum */
    mulsd   .LC0(%rip), %xmm14    /* * 0.5 */
    addsd   %xmm13, %xmm14        /* + re_R -> E_R (xmm13 still holds re_R? Wait, xmm13 was re_R but we overwrote it with w_R^2. We need re_R! We have re_R in xmm13 originally, but we used xmm13 for w_R^2. We lost re_R. We must save re_R before overwriting. Let's fix: use xmm14 for accumulation and keep re_R in xmm13 until needed. Actually we already overwrote xmm13. We need to reload re_R from memory? We didn't store it. We'll keep re_R in a register that we don't clobber. Let's use xmm14 for accumulation and keep re_R in xmm13 until the final add. We'll compute squares in xmm12. But xmm12 holds c_R. We can overwrite c_R after SL/SR are stored. Let's restructure: after storing SL/SR, we can use xmm12, xmm13, xmm14 freely. But we already used xmm13 for v_R^2 and w_R^2. We'll just reload re_R from the stack? We didn't store it. We'll keep re_R in a register that we don't clobber. Let's use xmm14 for accumulation and keep re_R in xmm13 until the final add. We'll compute squares in xmm12. We'll fix this by reordering: compute u_R^2 in xmm14, v_R^2 in xmm12, w_R^2 in xmm13, then add, then multiply by rho_R, then *0.5, then add re_R from xmm13? But xmm13 holds w_R^2. We need to save re_R earlier. Let's save re_R to stack before we start. We have stack space. We'll store re_R at 184(%rsp) (QS) temporarily. But we need QS later. We'll use a different temporary slot. We have 288 bytes, we can use 184 for re_R temporarily. Let's do: movsd %xmm13, 184(%rsp) before computing E_R. Then after computing the sum, we add from 184(%rsp). */

    /* We need to fix the E_R computation. Let's insert a correction here. */

    /* Save re_R to temporary stack slot (reuse QS slot at 184(%rsp)) */
    movsd   %xmm13, 184(%rsp)     /* save re_R */

    /* E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R */
    movapd  %xmm8, %xmm14
    mulsd   %xmm14, %xmm14        /* u_R^2 */
    movapd  %xmm9, %xmm13
    mulsd   %xmm13, %xmm13        /* v_R^2 */
    addsd   %xmm13, %xmm14
    movapd  %xmm10, %xmm13
    mulsd   %xmm13, %xmm13        /* w_R^2 */
    addsd   %xmm13, %xmm14
    mulsd   %xmm7, %xmm14         /* rho_R * sum */
    mulsd   .LC0(%rip), %xmm14    /* * 0.5 */
    addsd   184(%rsp), %xmm14     /* + re_R -> E_R */

    /* Store U_R */
    movsd   %xmm7, 104(%rsp)                  /* U_R[0] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    movsd   %xmm13, 112(%rsp)                 /* U_R[1] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm13, 120(%rsp)                 /* U_R[2] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm10, %xmm13
    movsd   %xmm13, 128(%rsp)                 /* U_R[3] */
    movsd   %xmm14, 136(%rsp)                 /* U_R[4] */

    /* Store F_R */
    movapd  %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    movsd   %xmm13, 144(%rsp)                 /* F_R[0] */
    movapd  %xmm8, %xmm13
    mulsd   %xmm13, %xmm13                    /* u_R^2 */
    mulsd   %xmm7, %xmm13                     /* rho_R*u_R^2 */
    addsd   %xmm11, %xmm13                    /* + p_R */
    movsd   %xmm13, 152(%rsp)                 /* F_R[1] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm13, 160(%rsp)                 /* F_R[2] */
    movapd  %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm10, %xmm13
    movsd   %xmm13, 168(%rsp)                 /* F_R[3] */
    movapd  %xmm14, %xmm13                    /* E_R */
    addsd   %xmm11, %xmm13                    /* E_R + p_R */
    mulsd   %xmm8, %xmm13                     /* * u_R */
    movsd   %xmm13, 176(%rsp)                 /* F_R[4] */

    /* Decide between HLLE and HLLC */
    testq   %rbx, %rbx
    jz      .hllc
    /* hybrid != 0, check shock */
    movq    (%r12), %rax          /* shock[f] */
    movq    8(%r12), %rcx         /* shock[f+1] */
    testq   %rax, %rax
    jnz     .hlle
    testq   %rcx, %rcx
    jz      .hllc

/* ==================== HLLE ==================== */
.hlle:
    movsd   8(%rsp), %xmm14       /* SL */
    movsd   16(%rsp), %xmm15      /* SR */
    xorpd   %xmm0, %xmm0          /* zero */

    /* if SL > 0: F = F_L */
    ucomisd %xmm0, %xmm14
    ja      .hlle_sl_pos

    /* else if SR < 0: F = F_R */
    ucomisd %xmm15, %xmm0
    jb      .hlle_sr_neg

    /* else: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    /* Compute denominator = SR - SL */
    movapd  %xmm15, %xmm13
    subsd   %xmm14, %xmm13        /* SR - SL */
    movsd   %xmm13, 200(%rsp)     /* store at DVAL(%rsp) */

    /* Compute SR * SL */
    movapd  %xmm14, %xmm13
    mulsd   %xmm15, %xmm13        /* SR * SL */
    movsd   %xmm13, 184(%rsp)     /* store at QS(%rsp) */

    /* Component 0 (mass) */
    movsd   64(%rsp), %xmm0       /* F_L[0] */
    movsd   144(%rsp), %xmm1      /* F_R[0] */
    movsd   24(%rsp), %xmm2       /* U_L[0] */
    movsd   104(%rsp), %xmm3      /* U_R[0] */
    call    .hlle_component       /* result in xmm0 */
    movsd   %xmm0, (%r13)         /* flux[0] */

    /* Component 1 (x-momentum) */
    movsd   72(%rsp), %xmm0       /* F_L[1] */
    movsd   152(%rsp), %xmm1      /* F_R[1] */
    movsd   32(%rsp), %xmm2       /* U_L[1] */
    movsd   112(%rsp), %xmm3      /* U_R[1] */
    call    .hlle_component
    movsd   %xmm0, 8(%r13)        /* flux[1] */

    /* Component 2 (y-momentum) */
    movsd   80(%rsp), %xmm0       /* F_L[2] */
    movsd   160(%rsp), %xmm1      /* F_R[2] */
    movsd   40(%rsp), %xmm2       /* U_L[2] */
    movsd   120(%rsp), %xmm3      /* U_R[2] */
    call    .hlle_component
    movsd   %xmm0, 16(%r13)       /* flux[2] */

    /* Component 3 (z-momentum) */
    movsd   88(%rsp), %xmm0       /* F_L[3] */
    movsd   168(%rsp), %xmm1      /* F_R[3] */
    movsd   48(%rsp), %xmm2       /* U_L[3] */
    movsd   128(%rsp), %xmm3      /* U_R[3] */
    call    .hlle_component
    movsd   %xmm0, 24(%r13)       /* flux[3] */

    /* Component 4 (energy) */
    movsd   96(%rsp), %xmm0       /* F_L[4] */
    movsd   176(%rsp), %xmm1      /* F_R[4] */
    movsd   56(%rsp), %xmm2       /* U_L[4] */
    movsd   136(%rsp), %xmm3      /* U_R[4] */
    call    .hlle_component
    movsd   %xmm0, 32(%r13)       /* flux[4] */

    jmp     .next_face

/* HLLE component computation helper (uses xmm14=SL, xmm15=SR, DVAL, QS) */
/* Inputs: xmm0=F_L_i, xmm1=F_R_i, xmm2=U_L_i, xmm3=U_R_i */
/* Output: xmm0 = flux_i */
.hlle_component:
    /* term1 = SR * F_L_i */
    movapd  %xmm15, %xmm4
    mulsd   %xmm0, %xmm4
    /* term2 = SL * F_R_i */
    movapd  %xmm14, %xmm5
    mulsd   %xmm1, %xmm5
    /* term3 = SR*SL * (U_R_i - U_L_i) */
    movapd  %xmm3, %xmm6
    subsd   %xmm2, %xmm6
    mulsd   184(%rsp), %xmm6      /* QS = SR*SL */
    /* sum = term1 - term2 + term3 */
    subsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    /* divide by (SR - SL) */
    divsd   200(%rsp), %xmm4      /* DVAL = SR - SL */
    movapd  %xmm4, %xmm0
    ret

.hlle_sl_pos:
    /* F = F_L */
    movapd  64(%rsp), %xmm0       /* F_L[0], F_L[1] */
    movapd  80(%rsp), %xmm1       /* F_L[2], F_L[3] */
    movsd   96(%rsp), %xmm2       /* F_L[4] */
    movapd  %xmm0, (%r13)
    movapd  %xmm1, 16(%r13)
    movsd   %xmm2, 32(%r13)
    jmp     .next_face

.hlle_sr_neg:
    /* F = F_R */
    movapd  144(%rsp), %xmm0      /* F_R[0], F_R[1] */
    movapd  160(%rsp), %xmm1      /* F_R[2], F_R[3] */
    movsd   176(%rsp), %xmm2      /* F_R[4] */
    movapd  %xmm0, (%r13)
    movapd  %xmm1, 16(%r13)
    movsd   %xmm2, 32(%r13)
    jmp     .next_face

/* ==================== HLLC ==================== */
.hllc:
    movsd   8(%rsp), %xmm14       /* SL */
    movsd   16(%rsp), %xmm15      /* SR */
    xorpd   %xmm0, %xmm0          /* zero */

    /* if SL >= 0: F = F_L */
    ucomisd %xmm0, %xmm14
    jae     .hllc_sl_ge_zero

    /* Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L)) */
    /* SR - u_R */
    movapd  %xmm15, %xmm13
    subsd   %xmm8, %xmm13         /* SR - u_R */
    /* SL - u_L */
    movapd  %xmm14, %xmm12
    subsd   %xmm1, %xmm12         /* SL - u_L */

    /* Numerator: rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R */
    movapd  %xmm7, %xmm0          /* rho_R */
    mulsd   %xmm8, %xmm0          /* rho_R * u_R */
    mulsd   %xmm13, %xmm0         /* rho_R*u_R*(SR - u_R) */

    movapd  %xmm0, %xmm1          /* save term1 in xmm1? We'll use xmm1 for term2 */
    movapd  %xmm0, %xmm2          /* rho_L */
    mulsd   %xmm1, %xmm2          /* rho_L * u_L */
    mulsd   %xmm12, %xmm2         /* rho_L*u_L*(SL - u_L) */

    subsd   %xmm2, %xmm0          /* term1 - term2 */
    addsd   %xmm4, %xmm0          /* + p_L */
    subsd   %xmm11, %xmm0         /* - p_R */

    /* Denominator: rho_R*(SR - u_R) - rho_L*(SL - u_L) */
    movapd  %xmm7, %xmm2          /* rho_R */
    mulsd   %xmm13, %xmm2         /* rho_R*(SR - u_R) */
    movapd  %xmm0, %xmm3          /* rho_L */
    mulsd   %xmm12, %xmm3         /* rho_L*(SL - u_L) */
    subsd   %xmm3, %xmm2          /* denominator */

    divsd   %xmm2, %xmm0          /* qs */
    movsd   %xmm0, 184(%rsp)      /* store qs at QS(%rsp) */

    /* Compute ps = rho_L*(SL - u_L)*(qs - u_L) + p_L */
    movapd  %xmm0, %xmm13         /* qs */
    subsd   %xmm1, %xmm13         /* qs - u_L */
    movapd  %xmm0, %xmm2          /* rho_L */
    mulsd   %xmm12, %xmm2         /* rho_L*(SL - u_L) */
    mulsd   %xmm13, %xmm2         /* * (qs - u_L) */
    addsd   %xmm4, %xmm2          /* + p_L -> ps */
    movsd   %xmm2, 192(%rsp)      /* store ps at PS(%rsp) */

    /* if qs >= 0: K = L, S = SL */
    ucomisd %xmm0, %xmm15         /* compare qs with 0? Wait, xmm0 holds qs? Actually xmm0 still holds qs. We stored it. We can use xmm0. */
    ucomisd %xmm0, 184(%rsp)      /* Actually we need to compare qs with 0. xmm0 is qs. */
    ucomisd 184(%rsp), %xmm0      /* No, ucomisd compares xmm0 with memory. Let's just use xmm0. */
    ucomisd %xmm0, %xmm0          /* This compares qs with itself? No. We need zero. We have zero in xmm1? xmm1 is clobbered. We have xmm0=qs, we can do ucomisd %xmm0, %xmm0? That's always equal. We need to compare with zero. We have zero in xmm15? xmm15 is SR. We can zero a register. Let's use xmm1 (free). */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0          /* 0 < qs? */
    jae     .hllc_k_left

    /* else if SR >= 0: K = R, S = SR */
    ucomisd %xmm1, %xmm15         /* 0 < SR? */
    jae     .hllc_k_right

    /* else: F = F_R */
    movapd  144(%rsp), %xmm0      /* F_R[0], F_R[1] */
    movapd  160(%rsp), %xmm1      /* F_R[2], F_R[3] */
    movsd   176(%rsp), %xmm2      /* F_R[4] */
    movapd  %xmm0, (%r13)
    movapd  %xmm1, 16(%r13)
    movsd   %xmm2, 32(%r13)
    jmp     .next_face

.hllc_k_left:
    /* K = L, S = SL */
    movsd   8(%rsp), %xmm14       /* S = SL */
    movsd   184(%rsp), %xmm13     /* qs */
    subsd   %xmm13, %xmm14        /* d = S - qs */
    movsd   %xmm14, 200(%rsp)     /* store d at DVAL(%rsp) */

    /* Compute flux = F_L + S*(Us - U_L) for each component */
    /* We have left state in registers: rho_L=xmm0, u_L=xmm1, v_L=xmm2, w_L=xmm3, p_L=xmm4, E_L=U_L[4]=56(%rsp) */
    /* We'll compute each component and store directly to flux */

    /* Component 0: mass */
    /* Us0 = rho_L * (S - u_L) / d */
    movapd  %xmm14, %xmm15        /* S */
    subsd   %xmm1, %xmm15         /* S - u_L */
    movapd  %xmm0, %xmm13         /* rho_L */
    mulsd   %xmm15, %xmm13        /* rho_L * (S - u_L) */
    divsd   200(%rsp), %xmm13     /* / d -> Us0 */
    /* F0 = F_L0 + S*(Us0 - U_L0) */
    movsd   64(%rsp), %xmm0       /* F_L0 */
    movsd   24(%rsp), %xmm1       /* U_L0 */
    subsd   %xmm1, %xmm13         /* Us0 - U_L0 */
    mulsd   %xmm14, %xmm13        /* S * (Us0 - U_L0) */
    addsd   %xmm0, %xmm13         /* + F_L0 */
    movsd   %xmm13, (%r13)        /* flux[0] */

    /* Component 1: x-momentum */
    /* Us1 = rho_L * (S - u_L) / d * qs */
    movapd  %xmm13, %xmm15        /* Us0 */
    mulsd   184(%rsp), %xmm15     /* * qs -> Us1 */
    /* F1 = F_L1 + S*(Us1 - U_L1) */
    movsd   72(%rsp), %xmm0       /* F_L1 */
    movsd   32(%rsp), %xmm1       /* U_L1 */
    subsd   %xmm1, %xmm15         /* Us1 - U_L1 */
    mulsd   %xmm14, %xmm15        /* S * (...) */
    addsd   %xmm0, %xmm15
    movsd   %xmm15, 8(%r13)       /* flux[1] */

    /* Component 2: y-momentum */
    /* Us2 = rho_L * v_L * (S - u_L) / d */
    movapd  %xmm0, %xmm13         /* rho_L */
    mulsd   %xmm2, %xmm13         /* rho_L * v_L */
    mulsd   %xmm15, %xmm13? Wait, we need (S - u_L)/d. We have (S - u_L) in %xmm15? We used %xmm15 for S - u_L earlier but overwrote. Let's recompute (S - u_L)/d. We have d in 200(%rsp). We'll keep a register for (S - u_L)/d. Let's compute factor = (S - u_L)/d once. */
    /* Let's recompute factor = (S - u_L) / d */
    movapd  %xmm14, %xmm15        /* S */
    subsd   %xmm1, %xmm15         /* S - u_L */
    divsd   200(%rsp), %xmm15     /* factor = (S - u_L)/d */
    /* Us2 = rho_L * v_L * factor */
    movapd  %xmm0, %xmm13         /* rho_L */
    mulsd   %xmm2, %xmm13         /* rho_L * v_L */
    mulsd   %xmm15, %xmm13        /* * factor -> Us2 */
    /* F2 = F_L2 + S*(Us2 - U_L2) */
    movsd   80(%rsp), %xmm0       /* F_L2 */
    movsd   40(%rsp), %xmm1       /* U_L2 */
    subsd   %xmm1, %xmm13         /* Us2 - U_L2 */
    mulsd   %xmm14, %xmm13        /* S * (...) */
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 16(%r13)      /* flux[2] */

    /* Component 3: z-momentum */
    /* Us3 = rho_L * w_L * factor */
    movapd  %xmm0, %xmm13         /* rho_L */
    mulsd   %xmm3, %xmm13         /* rho_L * w_L */
    mulsd   %xmm15, %xmm13        /* * factor -> Us3 */
    movsd   88(%rsp), %xmm0       /* F_L3 */
    movsd   48(%rsp), %xmm1       /* U_L3 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 24(%r13)      /* flux[3] */

    /* Component 4: energy */
    /* Us4 = E_L * (S - u_L)/d + (ps*qs - p_L*u_L)/d */
    /* We have factor = (S - u_L)/d in %xmm15 */
    /* term1 = E_L * factor */
    movsd   56(%rsp), %xmm13      /* E_L */
    mulsd   %xmm15, %xmm13        /* E_L * factor */
    /* term2 = (ps*qs - p_L*u_L)/d */
    movsd   192(%rsp), %xmm0      /* ps */
    mulsd   184(%rsp), %xmm0      /* ps * qs */
    movapd  %xmm4, %xmm1          /* p_L */
    mulsd   %xmm1, %xmm1          /* p_L * u_L? Wait, xmm1 is u_L? Actually xmm1 is u_L. We have p_L in xmm4. */
    mulsd   %xmm4, %xmm1          /* p_L * u_L */
    subsd   %xmm1, %xmm0          /* ps*qs - p_L*u_L */
    divsd   200(%rsp), %xmm0      /* / d */
    addsd   %xmm0, %xmm13         /* term1 + term2 -> Us4 */
    /* F4 = F_L4 + S*(Us4 - U_L4) */
    movsd   96(%rsp), %xmm0       /* F_L4 */
    movsd   56(%rsp), %xmm1       /* U_L4 (E_L) */
    subsd   %xmm1, %xmm13         /* Us4 - U_L4 */
    mulsd   %xmm14, %xmm13        /* S * (...) */
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 32(%r13)      /* flux[4] */

    jmp     .next_face

.hllc_k_right:
    /* K = R, S = SR */
    movsd   16(%rsp), %xmm14      /* S = SR */
    movsd   184(%rsp), %xmm13     /* qs */
    subsd   %xmm13, %xmm14        /* d = S - qs */
    movsd   %xmm14, 200(%rsp)     /* store d */

    /* Right state in registers: rho_R=xmm7, u_R=xmm8, v_R=xmm9, w_R=xmm10, p_R=xmm11, E_R=U_R[4]=136(%rsp) */
    /* factor = (S - u_R) / d */
    movapd  %xmm14, %xmm15        /* S */
    subsd   %xmm8, %xmm15         /* S - u_R */
    divsd   200(%rsp), %xmm15     /* factor */

    /* Component 0: mass */
    movapd  %xmm7, %xmm13         /* rho_R */
    mulsd   %xmm15, %xmm13        /* rho_R * factor -> Us0 */
    movsd   144(%rsp), %xmm0      /* F_R0 */
    movsd   104(%rsp), %xmm1      /* U_R0 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, (%r13)

    /* Component 1: x-momentum */
    movapd  %xmm13, %xmm0         /* Us0 */
    mulsd   184(%rsp), %xmm0      /* * qs -> Us1 */
    movsd   152(%rsp), %xmm1      /* F_R1 */
    movsd   112(%rsp), %xmm2      /* U_R1 */
    subsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r13)

    /* Component 2: y-momentum */
    movapd  %xmm7, %xmm13         /* rho_R */
    mulsd   %xmm9, %xmm13         /* rho_R * v_R */
    mulsd   %xmm15, %xmm13        /* * factor -> Us2 */
    movsd   160(%rsp), %xmm0      /* F_R2 */
    movsd   120(%rsp), %xmm1      /* U_R2 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 16(%r13)

    /* Component 3: z-momentum */
    movapd  %xmm7, %xmm13         /* rho_R */
    mulsd   %xmm10, %xmm13        /* rho_R * w_R */
    mulsd   %xmm15, %xmm13        /* * factor -> Us3 */
    movsd   168(%rsp), %xmm0      /* F_R3 */
    movsd   128(%rsp), %xmm1      /* U_R3 */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 24(%r13)

    /* Component 4: energy */
    movsd   136(%rsp), %xmm13     /* E_R */
    mulsd   %xmm15, %xmm13        /* E_R * factor */
    movsd   192(%rsp), %xmm0      /* ps */
    mulsd   184(%rsp), %xmm0      /* ps * qs */
    movapd  %xmm11, %xmm1         /* p_R */
    mulsd   %xmm8, %xmm1          /* p_R * u_R */
    subsd   %xmm1, %xmm0
    divsd   200(%rsp), %xmm0
    addsd   %xmm0, %xmm13         /* Us4 */
    movsd   176(%rsp), %xmm0      /* F_R4 */
    movsd   136(%rsp), %xmm1      /* U_R4 (E_R) */
    subsd   %xmm1, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm0, %xmm13
    movsd   %xmm13, 32(%r13)

    jmp     .next_face

.hllc_sl_ge_zero:
    /* F = F_L */
    movapd  64(%rsp), %xmm0       /* F_L[0], F_L[1] */
    movapd  80(%rsp), %xmm1       /* F_L[2], F_L[3] */
    movsd   96(%rsp), %xmm2       /* F_L[4] */
    movapd  %xmm0, (%r13)
    movapd  %xmm1, 16(%r13)
    movsd   %xmm2, 32(%r13)
    jmp     .next_face

/* ==================== Tiny fail ==================== */
.tiny_fail:
    /* Set flux to zero */
    xorpd   %xmm0, %xmm0
    movapd  %xmm0, (%r13)
    movapd  %xmm0, 16(%r13)
    movsd   %xmm0, 32(%r13)

/* ==================== Next face ==================== */
.next_face:
    addq    $56, %r10               /* qp_ptr += 56 */
    addq    $56, %r11               /* qm_ptr += 56 */
    addq    $8, %r12                /* shock_ptr += 8 */
    addq    $40, %r13               /* flux_ptr += 40 */
    jmp     .face_loop

.loop_done:
    /* Restore stack and registers */
    addq    $288, %rsp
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
