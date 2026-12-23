/* spark_riemann.S - x86-64 assembly implementation */
#include <sys/asm.h>

/* Stack offsets for per-face temporaries (relative to %rsp after initial sub) */
.equ TINY, 0
.equ SL, 8
.equ SR, 16
.equ U_L, 32          /* 5 doubles = 40 bytes */
.equ F_L, 80          /* 5 doubles = 40 bytes */
.equ U_R, 128         /* 5 doubles = 40 bytes */
.equ F_R, 176         /* 5 doubles = 40 bytes */
.equ QS, 224
.equ PS, 232
.equ DVAL, 240
.equ US, 248          /* 5 doubles = 40 bytes */
.equ FRAME_SIZE, 512  /* total stack space for temporaries */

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

    /* Allocate stack frame for temporaries */
    subq    $FRAME_SIZE, %rsp

    /* Arguments:
       RDI = n, RSI = qm, RDX = qp, RCX = shock, R8 = hybrid, XMM0 = tiny, R9 = flux */
    movq    %rdi, %rbp            /* n -> loop counter */
    movq    %rdx, %r10            /* qp_ptr = qp (left states) */
    leaq    56(%rsi), %r11        /* qm_ptr = qm + 56 (right states, cell 0) */
    movq    %rcx, %r12            /* shock_ptr = shock */
    movq    %r9, %r13             /* flux_ptr = flux */
    movq    %r8, %rbx             /* hybrid */
    movsd   %xmm0, TINY(%rsp)     /* store tiny */
    xorpd   %xmm15, %xmm15        /* zero constant in xmm15 */

    /* Main loop over faces f = 0 .. n-1 */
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
    movsd   TINY(%rsp), %xmm14    /* load tiny */
    ucomisd %xmm15, %xmm0         /* 0 < rho_L? */
    jbe     1f
    ucomisd %xmm0, %xmm14         /* rho_L < tiny? */
    jb      .tiny_fail
1:
    ucomisd %xmm15, %xmm7         /* 0 < rho_R? */
    jbe     2f
    ucomisd %xmm7, %xmm14         /* rho_R < tiny? */
    jb      .tiny_fail
2:
    ucomisd %xmm15, %xmm4         /* 0 < p_L? */
    jbe     3f
    ucomisd %xmm4, %xmm14         /* p_L < tiny? */
    jb      .tiny_fail
3:
    ucomisd %xmm15, %xmm11        /* 0 < p_R? */
    jbe     4f
    ucomisd %xmm11, %xmm14        /* p_R < tiny? */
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
    movapd  %xmm8, %xmm15         /* u_R */
    subsd   %xmm12, %xmm15        /* u_R - c_R */
    minsd   %xmm15, %xmm14        /* SL */
    movsd   %xmm14, SL(%rsp)      /* store SL */

    /* Compute SR = max(u_L + c_L, u_R + c_R) */
    movapd  %xmm1, %xmm14         /* u_L */
    addsd   %xmm5, %xmm14         /* u_L + c_L */
    movapd  %xmm8, %xmm15         /* u_R */
    addsd   %xmm12, %xmm15        /* u_R + c_R */
    maxsd   %xmm15, %xmm14        /* SR */
    movsd   %xmm14, SR(%rsp)      /* store SR */

    /* Compute U_L and F_L */
    /* E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L */
    movapd  %xmm1, %xmm14
    mulsd   %xmm14, %xmm14        /* u_L^2 */
    movapd  %xmm2, %xmm15
    mulsd   %xmm15, %xmm15        /* v_L^2 */
    addsd   %xmm15, %xmm14
    movapd  %xmm3, %xmm15
    mulsd   %xmm15, %xmm15        /* w_L^2 */
    addsd   %xmm15, %xmm14        /* u^2+v^2+w^2 */
    mulsd   %xmm0, %xmm14         /* rho_L * sum */
    mulsd   .LC0(%rip), %xmm14    /* * 0.5 */
    addsd   %xmm6, %xmm14         /* + re_L -> E_L */

    /* Store U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    movsd   %xmm0, U_L(%rsp)
    movapd  %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, U_L+8(%rsp)
    movapd  %xmm0, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, U_L+16(%rsp)
    movapd  %xmm0, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, U_L+24(%rsp)
    movsd   %xmm14, U_L+32(%rsp)

    /* Store F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) */
    movapd  %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, F_L(%rsp)                 /* F_L0 */
    movapd  %xmm1, %xmm15
    mulsd   %xmm15, %xmm15                    /* u_L^2 */
    mulsd   %xmm0, %xmm15                     /* rho_L*u_L^2 */
    addsd   %xmm4, %xmm15                     /* + p_L */
    movsd   %xmm15, F_L+8(%rsp)               /* F_L1 */
    movapd  %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, F_L+16(%rsp)              /* F_L2 */
    movapd  %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, F_L+24(%rsp)              /* F_L3 */
    movapd  %xmm14, %xmm15                    /* E_L */
    addsd   %xmm4, %xmm15                     /* E_L + p_L */
    mulsd   %xmm1, %xmm15                     /* * u_L */
    movsd   %xmm15, F_L+32(%rsp)              /* F_L4 */

    /* Compute U_R and F_R (similar) */
    /* E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R */
    movapd  %xmm8, %xmm14
    mulsd   %xmm14, %xmm14        /* u_R^2 */
    movapd  %xmm9, %xmm15
    mulsd   %xmm15, %xmm15        /* v_R^2 */
    addsd   %xmm15, %xmm14
    movapd  %xmm10, %xmm15
    mulsd   %xmm15, %xmm15        /* w_R^2 */
    addsd   %xmm15, %xmm14
    mulsd   %xmm7, %xmm14         /* rho_R * sum */
    mulsd   .LC0(%rip), %xmm14    /* * 0.5 */
    addsd   %xmm13, %xmm14        /* + re_R -> E_R */

    /* Store U_R */
    movsd   %xmm7, U_R(%rsp)
    movapd  %xmm7, %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm15, U_R+8(%rsp)
    movapd  %xmm7, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, U_R+16(%rsp)
    movapd  %xmm7, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, U_R+24(%rsp)
    movsd   %xmm14, U_R+32(%rsp)

    /* Store F_R */
    movapd  %xmm7, %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm15, F_R(%rsp)                 /* F_R0 */
    movapd  %xmm8, %xmm15
    mulsd   %xmm15, %xmm15                    /* u_R^2 */
    mulsd   %xmm7, %xmm15                     /* rho_R*u_R^2 */
    addsd   %xmm11, %xmm15                    /* + p_R */
    movsd   %xmm15, F_R+8(%rsp)               /* F_R1 */
    movapd  %xmm7, %xmm15
    mulsd   %xmm8, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, F_R+16(%rsp)              /* F_R2 */
    movapd  %xmm7, %xmm15
    mulsd   %xmm8, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, F_R+24(%rsp)              /* F_R3 */
    movapd  %xmm14, %xmm15                    /* E_R */
    addsd   %xmm11, %xmm15                    /* E_R + p_R */
    mulsd   %xmm8, %xmm15                     /* * u_R */
    movsd   %xmm15, F_R+32(%rsp)              /* F_R4 */

    /* Decide HLLE vs HLLC */
    testq   %rbx, %rbx
    jz      .hllc
    /* hybrid != 0: check shock */
    movq    (%r12), %rax            /* shock[f] */
    movq    8(%r12), %rcx           /* shock[f+1] */
    testq   %rax, %rax
    jnz     .hlle
    testq   %rcx, %rcx
    jnz     .hlle
    jmp     .hllc

/* HLLE flux */
.hlle:
    movsd   SL(%rsp), %xmm14        /* SL */
    movsd   SR(%rsp), %xmm15        /* SR */
    xorpd   %xmm0, %xmm0            /* zero */

    /* if SL > 0 -> F = F_L */
    ucomisd %xmm14, %xmm0
    ja      .flux_F_L

    /* else if SR < 0 -> F = F_R */
    ucomisd %xmm15, %xmm0
    jb      .flux_F_R

    /* else: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    /* Compute denominator = SR - SL */
    movapd  %xmm15, %xmm14
    subsd   %xmm13, %xmm14          /* xmm13 = SL? Wait, we have SL in memory. Let's reload. */
    /* Better: reload SL, SR into registers */
    movsd   SL(%rsp), %xmm13        /* SL */
    movsd   SR(%rsp), %xmm14        /* SR */
    movapd  %xmm14, %xmm15
    subsd   %xmm13, %xmm15          /* denom = SR - SL */
    /* Compute SR*SL */
    movapd  %xmm14, %xmm12
    mulsd   %xmm13, %xmm12          /* xmm12 = SR*SL */

    /* Compute flux components (5) */
    /* We'll compute each component using scalar operations */
    /* Component 0: mass */
    movsd   F_L(%rsp), %xmm0        /* F_L0 */
    mulsd   %xmm14, %xmm0           /* SR * F_L0 */
    movsd   F_R(%rsp), %xmm1
    mulsd   %xmm13, %xmm1           /* SL * F_R0 */
    subsd   %xmm1, %xmm0            /* SR*F_L0 - SL*F_R0 */
    movsd   U_R(%rsp), %xmm1
    subsd   U_L(%rsp), %xmm1        /* U_R0 - U_L0 */
    mulsd   %xmm12, %xmm1           /* SR*SL * (U_R0 - U_L0) */
    addsd   %xmm1, %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, (%r13)           /* store flux[0] */

    /* Component 1: x-momentum */
    movsd   F_L+8(%rsp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   F_R+8(%rsp), %xmm1
    mulsd   %xmm13, %xmm1
    subsd   %xmm1, %xmm0
    movsd   U_R+8(%rsp), %xmm1
    subsd   U_L+8(%rsp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, 8(%r13)

    /* Component 2: y-momentum */
    movsd   F_L+16(%rsp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   F_R+16(%rsp), %xmm1
    mulsd   %xmm13, %xmm1
    subsd   %xmm1, %xmm0
    movsd   U_R+16(%rsp), %xmm1
    subsd   U_L+16(%rsp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, 16(%r13)

    /* Component 3: z-momentum */
    movsd   F_L+24(%rsp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   F_R+24(%rsp), %xmm1
    mulsd   %xmm13, %xmm1
    subsd   %xmm1, %xmm0
    movsd   U_R+24(%rsp), %xmm1
    subsd   U_L+24(%rsp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, 24(%r13)

    /* Component 4: energy */
    movsd   F_L+32(%rsp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   F_R+32(%rsp), %xmm1
    mulsd   %xmm13, %xmm1
    subsd   %xmm1, %xmm0
    movsd   U_R+32(%rsp), %xmm1
    subsd   U_L+32(%rsp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r13)

    jmp     .next_face

.flux_F_L:
    /* Copy F_L to flux */
    movapd  F_L(%rsp), %xmm0
    movapd  %xmm0, (%r13)
    movapd  F_L+16(%rsp), %xmm0
    movapd  %xmm0, 16(%r13)
    movsd   F_L+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)
    jmp     .next_face

.flux_F_R:
    /* Copy F_R to flux */
    movapd  F_R(%rsp), %xmm0
    movapd  %xmm0, (%r13)
    movapd  F_R+16(%rsp), %xmm0
    movapd  %xmm0, 16(%r13)
    movsd   F_R+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)
    jmp     .next_face

/* HLLC flux */
.hllc:
    movsd   SL(%rsp), %xmm13        /* SL */
    movsd   SR(%rsp), %xmm14        /* SR */
    xorpd   %xmm0, %xmm0            /* zero */

    /* if SL >= 0 -> F = F_L */
    ucomisd %xmm13, %xmm0
    jae     .flux_F_L

    /* Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L)) */
    /* Compute SR - u_R */
    movapd  %xmm14, %xmm0
    subsd   %xmm8, %xmm0            /* SR - u_R */
    movsd   %xmm0, DVAL(%rsp)       /* reuse DVAL for SR-u_R */
    /* Compute SL - u_L */
    movapd  %xmm13, %xmm1
    subsd   %xmm1, %xmm1            /* SL - u_L */
    movsd   %xmm1, QS(%rsp)         /* reuse QS for SL-u_L */

    /* Numerator: rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R */
    movapd  %xmm7, %xmm0            /* rho_R */
    mulsd   %xmm8, %xmm0            /* rho_R*u_R */
    mulsd   DVAL(%rsp), %xmm0       /* rho_R*u_R*(SR-u_R) */
    movapd  %xmm0, %xmm15           /* save in xmm15 */
    movapd  %xmm0, %xmm0? Wait, we need second term.
    movapd  %xmm0, %xmm? Let's use xmm0 for numerator.
    /* Actually, let's compute step by step with available registers. */
    /* We have xmm0-xmm12 mostly free now (state values still in xmm0-xmm13 but we can overwrite). */
    /* We'll use xmm0 for numerator, xmm1 for denominator. */

    /* Denominator: rho_R*(SR-u_R) - rho_L*(SL-u_L) */
    movapd  %xmm7, %xmm1            /* rho_R */
    mulsd   DVAL(%rsp), %xmm1       /* rho_R*(SR-u_R) */
    movapd  %xmm0, %xmm? Wait, rho_L is in xmm0 originally but we overwrote? We have rho_L in memory U_L. Let's reload.
    /* We'll reload rho_L, u_L, p_L, etc. from stack if needed. But we still have them in registers? */
    /* xmm0 = rho_L, xmm1 = u_L, xmm4 = p_L, xmm7 = rho_R, xmm8 = u_R, xmm11 = p_R */
    /* Actually we haven't overwritten xmm0, xmm1, xmm4, xmm7, xmm8, xmm11. Good. */
    /* So we can use them. */

    /* Let's recompute using registers: */
    /* xmm0 = rho_L, xmm1 = u_L, xmm4 = p_L, xmm7 = rho_R, xmm8 = u_R, xmm11 = p_R */
    /* xmm13 = SL, xmm14 = SR */

    /* Compute SL - u_L */
    movapd  %xmm13, %xmm15
    subsd   %xmm1, %xmm15           /* SL - u_L */
    /* Compute SR - u_R */
    movapd  %xmm14, %xmm12
    subsd   %xmm8, %xmm12           /* SR - u_R */

    /* Denominator = rho_R*(SR-u_R) - rho_L*(SL-u_L) */
    movapd  %xmm7, %xmm10
    mulsd   %xmm12, %xmm10          /* rho_R*(SR-u_R) */
    movapd  %xmm0, %xmm9
    mulsd   %xmm15, %xmm9           /* rho_L*(SL-u_L) */
    movapd  %xmm10, %xmm1
    subsd   %xmm9, %xmm1            /* denominator in xmm1 */

    /* Numerator = rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R */
    movapd  %xmm7, %xmm10
    mulsd   %xmm8, %xmm10           /* rho_R*u_R */
    mulsd   %xmm12, %xmm10          /* rho_R*u_R*(SR-u_R) */
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9            /* rho_L*u_L */
    mulsd   %xmm15, %xmm9           /* rho_L*u_L*(SL-u_L) */
    movapd  %xmm10, %xmm0
    subsd   %xmm9, %xmm0            /* rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) */
    addsd   %xmm4, %xmm0            /* + p_L */
    subsd   %xmm11, %xmm0           /* - p_R */

    /* qs = numerator / denominator */
    divsd   %xmm1, %xmm0            /* qs in xmm0 */
    movsd   %xmm0, QS(%rsp)         /* store qs */

    /* ps = rho_L*(SL - u_L)*(qs - u_L) + p_L */
    /* SL - u_L is in xmm15 */
    movapd  %xmm0, %xmm10           /* qs */
    subsd   %xmm1, %xmm10           /* qs - u_L */
    movapd  %xmm0, %xmm? Wait, we need rho_L*(SL-u_L) which is in xmm9.
    /* rho_L*(SL-u_L) is in xmm9 */
    movapd  %xmm9, %xmm11
    mulsd   %xmm10, %xmm11          /* rho_L*(SL-u_L)*(qs-u_L) */
    addsd   %xmm4, %xmm11           /* + p_L -> ps */
    movsd   %xmm11, PS(%rsp)        /* store ps */

    /* Determine K and S */
    /* if qs >= 0: K = L, S = SL */
    ucomisd %xmm0, %xmm? zero is in xmm? We can use xmm15? xmm15 has SL-u_L. Let's generate zero.
    xorpd   %xmm12, %xmm12
    ucomisd %xmm0, %xmm12
    jae     .qs_ge_zero

    /* else if SR >= 0: K = R, S = SR */
    ucomisd %xmm14, %xmm12
    jae     .qs_lt_zero_sr_ge_zero

    /* else: F = F_R */
    jmp     .flux_F_R

.qs_ge_zero:
    /* K = L, S = SL */
    /* We'll set up registers for L side */
    /* rho_K = rho_L (xmm0), u_K = u_L (xmm1), v_K = v_L (xmm2), w_K = w_L (xmm3), p_K = p_L (xmm4), E_K = E_L (need to reload) */
    /* We have E_L in U_L+32 on stack. */
    movsd   U_L+32(%rsp), %xmm5     /* E_L -> xmm5 */
    movapd  %xmm13, %xmm6           /* S = SL */
    movq    $0, %rax                /* flag for L side */
    jmp     .compute_hllc_flux

.qs_lt_zero_sr_ge_zero:
    /* K = R, S = SR */
    movsd   U_R+32(%rsp), %xmm5     /* E_R -> xmm5 */
    movapd  %xmm14, %xmm6           /* S = SR */
    /* rho_K = rho_R (xmm7), u_K = u_R (xmm8), v_K = v_R (xmm9), w_K = w_R (xmm10), p_K = p_R (xmm11) */
    /* We'll move them to xmm0-xmm4 for uniform computation */
    movapd  %xmm7, %xmm0
    movapd  %xmm8, %xmm1
    movapd  %xmm9, %xmm2
    movapd  %xmm10, %xmm3
    movapd  %xmm11, %xmm4
    movq    $1, %rax                /* flag for R side */
    jmp     .compute_hllc_flux

.compute_hllc_flux:
    /* Now we have:
       xmm0 = rho_K, xmm1 = u_K, xmm2 = v_K, xmm3 = w_K, xmm4 = p_K, xmm5 = E_K, xmm6 = S
       qs in QS(%rsp), ps in PS(%rsp) */
    /* d = S - qs */
    movsd   QS(%rsp), %xmm7
    movapd  %xmm6, %xmm8
    subsd   %xmm7, %xmm8            /* d = S - qs */
    movsd   %xmm8, DVAL(%rsp)       /* store d */

    /* Us = (rho_K*(S-u_K)/d, rho_K*(S-u_K)/d * qs, rho_K*v_K*(S-u_K)/d, rho_K*w_K*(S-u_K)/d,
             E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d) */

    /* Compute S - u_K */
    movapd  %xmm6, %xmm9
    subsd   %xmm1, %xmm9            /* S - u_K */

    /* factor = (S - u_K) / d */
    movapd  %xmm9, %xmm10
    divsd   %xmm8, %xmm10           /* factor in xmm10 */

    /* Us0 = rho_K * factor */
    movapd  %xmm0, %xmm11
    mulsd   %xmm10, %xmm11
    movsd   %xmm11, US(%rsp)        /* Us0 */

    /* Us1 = Us0 * qs */
    mulsd   %xmm7, %xmm11
    movsd   %xmm11, US+8(%rsp)      /* Us1 */

    /* Us2 = rho_K * v_K * factor */
    movapd  %xmm0, %xmm11
    mulsd   %xmm2, %xmm11
    mulsd   %xmm10, %xmm11
    movsd   %xmm11, US+16(%rsp)     /* Us2 */

    /* Us3 = rho_K * w_K * factor */
    movapd  %xmm0, %xmm11
    mulsd   %xmm3, %xmm11
    mulsd   %xmm10, %xmm11
    movsd   %xmm11, US+24(%rsp)     /* Us3 */

    /* Us4 = E_K * factor + (ps*qs - p_K*u_K)/d */
    movapd  %xmm5, %xmm11
    mulsd   %xmm10, %xmm11          /* E_K * factor */
    /* compute (ps*qs - p_K*u_K)/d */
    movsd   PS(%rsp), %xmm12        /* ps */
    mulsd   %xmm7, %xmm12           /* ps*qs */
    movapd  %xmm4, %xmm13
    mulsd   %xmm1, %xmm13           /* p_K*u_K */
    subsd   %xmm13, %xmm12          /* ps*qs - p_K*u_K */
    divsd   %xmm8, %xmm12           /* / d */
    addsd   %xmm12, %xmm11
    movsd   %xmm11, US+32(%rsp)     /* Us4 */

    /* F = F_K + S*(Us - U_K) */
    /* We need F_K and U_K for the chosen side. */
    /* If L side (rax=0): F_K = F_L, U_K = U_L */
    /* If R side (rax=1): F_K = F_R, U_K = U_R */
    testq   %rax, %rax
    jz      .hllc_L_side

    /* R side */
    /* Component 0: F_R0 + S*(Us0 - U_R0) */
    movsd   F_R(%rsp), %xmm0
    movsd   US(%rsp), %xmm1
    subsd   U_R(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13)

    /* Component 1 */
    movsd   F_R+8(%rsp), %xmm0
    movsd   US+8(%rsp), %xmm1
    subsd   U_R+8(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r13)

    /* Component 2 */
    movsd   F_R+16(%rsp), %xmm0
    movsd   US+16(%rsp), %xmm1
    subsd   U_R+16(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r13)

    /* Component 3 */
    movsd   F_R+24(%rsp), %xmm0
    movsd   US+24(%rsp), %xmm1
    subsd   U_R+24(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r13)

    /* Component 4 */
    movsd   F_R+32(%rsp), %xmm0
    movsd   US+32(%rsp), %xmm1
    subsd   U_R+32(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r13)
    jmp     .next_face

.hllc_L_side:
    /* L side */
    movsd   F_L(%rsp), %xmm0
    movsd   US(%rsp), %xmm1
    subsd   U_L(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13)

    movsd   F_L+8(%rsp), %xmm0
    movsd   US+8(%rsp), %xmm1
    subsd   U_L+8(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r13)

    movsd   F_L+16(%rsp), %xmm0
    movsd   US+16(%rsp), %xmm1
    subsd   U_L+16(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r13)

    movsd   F_L+24(%rsp), %xmm0
    movsd   US+24(%rsp), %xmm1
    subsd   U_L+24(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r13)

    movsd   F_L+32(%rsp), %xmm0
    movsd   US+32(%rsp), %xmm1
    subsd   U_L+32(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r13)

.next_face:
    /* Advance pointers */
    addq    $56, %r10               /* qp_ptr += 56 */
    addq    $56, %r11               /* qm_ptr += 56 */
    addq    $8, %r12                /* shock_ptr += 8 */
    addq    $40, %r13               /* flux_ptr += 40 */
    jmp     .face_loop

.tiny_fail:
    /* Set flux to zero */
    xorpd   %xmm0, %xmm0
    movapd  %xmm0, (%r13)
    movapd  %xmm0, 16(%r13)
    movsd   %xmm0, 32(%r13)
    jmp     .next_face

.loop_done:
    /* Restore stack and registers */
    addq    $FRAME_SIZE, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
.LC0:
    .double 0.5

.size spark_riemann, .-spark_riemann
