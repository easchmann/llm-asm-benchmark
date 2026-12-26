#include <linux/unistd.h>

.text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    /* Prologue: save callee-saved registers and allocate stack frame */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $256, %rsp            /* 256 bytes for temporaries (16-byte aligned) */

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12            /* n */
    movq    %rsi, %r13            /* qm */
    movq    %rdx, %r14            /* qp */
    movq    %rcx, %r15            /* shock */
    movq    %r8,  %rbp            /* hybrid */
    movq    %r9,  %rbx            /* flux */
    vmovsd  %xmm0, %xmm15         /* tiny */

    /* Initialize pointers for face f = 0 */
    movq    %r14, %rdx            /* L_ptr = qp + 56*0 */
    leaq    56(%r13), %rsi        /* R_ptr = qm + 56*1 */
    movq    %rbx, %r8             /* flux_ptr = flux + 40*0 */
    movq    %r15, %r9             /* shock_f_ptr = shock + 8*0 (cell -1) */
    leaq    8(%r15), %r10         /* shock_f1_ptr = shock + 8*1 (cell 0) */
    movq    %r12, %rcx
    incq    %rcx                  /* remaining faces = n+1 */

    /* Constant 0.5 */
    .LC0_half:
    .long 0x00000000
    .long 0x3FE00000              /* 0.5 in double */

.Lface_loop:
    testq   %rcx, %rcx
    jz      .Ldone
    decq    %rcx

    /* Load L state (7 doubles) from qp + 56*f */
    vmovsd  (%rdx), %xmm4         /* rho_L */
    vmovsd  8(%rdx), %xmm5        /* u_L */
    vmovsd  16(%rdx), %xmm6       /* v_L */
    vmovsd  24(%rdx), %xmm7       /* w_L */
    vmovsd  32(%rdx), %xmm8       /* p_L */
    vmovsd  40(%rdx), %xmm9       /* gamma_L */
    vmovsd  48(%rdx), %xmm10      /* re_L */

    /* Load R state (7 doubles) from qm + 56*(f+1) */
    vmovsd  (%rsi), %xmm11        /* rho_R */
    vmovsd  8(%rsi), %xmm12       /* u_R */
    vmovsd  16(%rsi), %xmm13      /* v_R */
    vmovsd  24(%rsi), %xmm14      /* w_R */
    vmovsd  32(%rsi), %xmm0       /* p_R */
    vmovsd  40(%rsi), %xmm1       /* gamma_R */
    vmovsd  48(%rsi), %xmm2       /* re_R */

    /* Spill v_L, w_L, v_R, w_R to stack (offsets 0-31) */
    vmovsd  %xmm6, 0(%rsp)
    vmovsd  %xmm7, 8(%rsp)
    vmovsd  %xmm13, 16(%rsp)
    vmovsd  %xmm14, 24(%rsp)

    /* Spill p_L, p_R for later HLLC use (offsets 192, 200) */
    vmovsd  %xmm8, 192(%rsp)
    vmovsd  %xmm0, 200(%rsp)

    /* Zero register */
    vxorpd  %xmm3, %xmm3, %xmm3

    /* Check tiny condition: if any of rho_L, rho_R, p_L, p_R in (0, tiny) -> zero flux */
    vcomisd %xmm3, %xmm4
    jbe     .Lcheck_rho_R
    vcomisd %xmm15, %xmm4
    jb      .Lzero_flux
.Lcheck_rho_R:
    vcomisd %xmm3, %xmm11
    jbe     .Lcheck_p_L
    vcomisd %xmm15, %xmm11
    jb      .Lzero_flux
.Lcheck_p_L:
    vcomisd %xmm3, %xmm8
    jbe     .Lcheck_p_R
    vcomisd %xmm15, %xmm8
    jb      .Lzero_flux
.Lcheck_p_R:
    vcomisd %xmm3, %xmm0
    jbe     .Lcompute_c
    vcomisd %xmm15, %xmm0
    jb      .Lzero_flux

.Lcompute_c:
    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    vmulsd  %xmm8, %xmm9, %xmm6   /* gamma_L * p_L */
    vdivsd  %xmm4, %xmm6, %xmm6   /* / rho_L */
    vsqrtsd %xmm6, %xmm6          /* c_L in xmm6 */

    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    vmulsd  %xmm0, %xmm1, %xmm7   /* gamma_R * p_R */
    vdivsd  %xmm11, %xmm7, %xmm7  /* / rho_R */
    vsqrtsd %xmm7, %xmm7          /* c_R in xmm7 */

    /* SL = min(u_L - c_L, u_R - c_R) */
    vsubsd  %xmm6, %xmm5, %xmm3   /* u_L - c_L */
    vsubsd  %xmm7, %xmm12, %xmm13 /* u_R - c_R */
    vminsd  %xmm13, %xmm3, %xmm3  /* SL in xmm3 */

    /* SR = max(u_L + c_L, u_R + c_R) */
    vaddsd  %xmm6, %xmm5, %xmm6   /* u_L + c_L (overwrite c_L) */
    vaddsd  %xmm7, %xmm12, %xmm7  /* u_R + c_R (overwrite c_R) */
    vmaxsd  %xmm7, %xmm6, %xmm6   /* SR in xmm6 */

    /* Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L */
    vmovsd  0(%rsp), %xmm13       /* v_L */
    vmovsd  8(%rsp), %xmm14       /* w_L */
    vmulsd  %xmm5, %xmm5, %xmm7   /* u_L^2 (reuse xmm7) */
    vmulsd  %xmm13, %xmm13, %xmm13 /* v_L^2 */
    vmulsd  %xmm14, %xmm14, %xmm14 /* w_L^2 */
    vaddsd  %xmm13, %xmm7, %xmm7
    vaddsd  %xmm14, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7   /* rho_L * sum */
    vmulsd  .LC0_half(%rip), %xmm7, %xmm7
    vaddsd  %xmm10, %xmm7, %xmm7  /* + re_L -> E_L in xmm7 */

    /* Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R */
    vmovsd  16(%rsp), %xmm13      /* v_R */
    vmovsd  24(%rsp), %xmm14      /* w_R */
    vmulsd  %xmm12, %xmm12, %xmm9 /* u_R^2 (reuse xmm9) */
    vmulsd  %xmm13, %xmm13, %xmm13 /* v_R^2 */
    vmulsd  %xmm14, %xmm14, %xmm14 /* w_R^2 */
    vaddsd  %xmm13, %xmm9, %xmm9
    vaddsd  %xmm14, %xmm9, %xmm9
    vmulsd  %xmm11, %xmm9, %xmm9  /* rho_R * sum */
    vmulsd  .LC0_half(%rip), %xmm9, %xmm9
    vaddsd  %xmm2, %xmm9, %xmm9   /* + re_R -> E_R in xmm9 */

    /* Store U_L (5 doubles) at offsets 32-71 */
    vmovsd  %xmm4, 32(%rsp)                   /* rho_L */
    vmulsd  %xmm5, %xmm4, %xmm13
    vmovsd  %xmm13, 40(%rsp)                  /* rho_L*u_L */
    vmovsd  0(%rsp), %xmm13
    vmulsd  %xmm13, %xmm4, %xmm13
    vmovsd  %xmm13, 48(%rsp)                  /* rho_L*v_L */
    vmovsd  8(%rsp), %xmm13
    vmulsd  %xmm13, %xmm4, %xmm13
    vmovsd  %xmm13, 56(%rsp)                  /* rho_L*w_L */
    vmovsd  %xmm7, 64(%rsp)                   /* E_L */

    /* Store U_R (5 doubles) at offsets 72-111 */
    vmovsd  %xmm11, 72(%rsp)                  /* rho_R */
    vmulsd  %xmm12, %xmm11, %xmm13
    vmovsd  %xmm13, 80(%rsp)                  /* rho_R*u_R */
    vmovsd  16(%rsp), %xmm13
    vmulsd  %xmm13, %xmm11, %xmm13
    vmovsd  %xmm13, 88(%rsp)                  /* rho_R*v_R */
    vmovsd  24(%rsp), %xmm13
    vmulsd  %xmm13, %xmm11, %xmm13
    vmovsd  %xmm13, 96(%rsp)                  /* rho_R*w_R */
    vmovsd  %xmm9, 104(%rsp)                  /* E_R */

    /* Store F_L (5 doubles) at offsets 112-151 */
    vmovsd  40(%rsp), %xmm13
    vmovsd  %xmm13, 112(%rsp)                 /* F_L[0] = rho_L*u_L */
    vmulsd  %xmm5, %xmm5, %xmm14              /* u_L^2 */
    vmulsd  %xmm4, %xmm14, %xmm14
    vaddsd  %xmm8, %xmm14, %xmm14             /* + p_L */
    vmovsd  %xmm14, 120(%rsp)                 /* F_L[1] */
    vmovsd  0(%rsp), %xmm14
    vmulsd  %xmm5, %xmm14, %xmm14
    vmulsd  %xmm4, %xmm14, %xmm14
    vmovsd  %xmm14, 128(%rsp)                 /* F_L[2] */
    vmovsd  8(%rsp), %xmm14
    vmulsd  %xmm5, %xmm14, %xmm14
    vmulsd  %xmm4, %xmm14, %xmm14
    vmovsd  %xmm14, 136(%rsp)                 /* F_L[3] */
    vaddsd  %xmm8, %xmm7, %xmm14              /* E_L + p_L */
    vmulsd  %xmm5, %xmm14, %xmm14
    vmovsd  %xmm14, 144(%rsp)                 /* F_L[4] */

    /* Store F_R (5 doubles) at offsets 152-191 */
    vmovsd  80(%rsp), %xmm13
    vmovsd  %xmm13, 152(%rsp)                 /* F_R[0] */
    vmulsd  %xmm12, %xmm12, %xmm14            /* u_R^2 */
    vmulsd  %xmm11, %xmm14, %xmm14
    vaddsd  %xmm0, %xmm14, %xmm14             /* + p_R */
    vmovsd  %xmm14, 160(%rsp)                 /* F_R[1] */
    vmovsd  16(%rsp), %xmm14
    vmulsd  %xmm12, %xmm14, %xmm14
    vmulsd  %xmm11, %xmm14, %xmm14
    vmovsd  %xmm14, 168(%rsp)                 /* F_R[2] */
    vmovsd  24(%rsp), %xmm14
    vmulsd  %xmm12, %xmm14, %xmm14
    vmulsd  %xmm11, %xmm14, %xmm14
    vmovsd  %xmm14, 176(%rsp)                 /* F_R[3] */
    vaddsd  %xmm0, %xmm9, %xmm14              /* E_R + p_R */
    vmulsd  %xmm12, %xmm14, %xmm14
    vmovsd  %xmm14, 184(%rsp)                 /* F_R[4] */

    /* Check hybrid and shock */
    testq   %rbp, %rbp
    jz      .Lhllc
    movq    (%r9), %rax
    testq   %rax, %rax
    jnz     .Lhlle
    movq    (%r10), %rax
    testq   %rax, %rax
    jz      .Lhllc

/* HLLE flux */
.Lhlle:
    vxorpd  %xmm13, %xmm13, %xmm13    /* zero */
    vcomisd %xmm13, %xmm3             /* compare SL with 0 */
    ja      .Lhlle_FL                 /* SL > 0 */
    vcomisd %xmm13, %xmm6             /* compare SR with 0 */
    jb      .Lhlle_FR                 /* SR < 0 */

    /* HLLE formula: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    vsubsd  %xmm3, %xmm6, %xmm7       /* denom = SR - SL */
    vmulsd  %xmm3, %xmm6, %xmm8       /* SR*SL */
    vmovsd  %xmm7, %xmm9              /* denom */
    vmovsd  %xmm8, %xmm10             /* SR*SL */

    /* Component 0 (mass) */
    vmovsd  112(%rsp), %xmm11         /* F_L[0] */
    vmulsd  %xmm6, %xmm11, %xmm11
    vmovsd  152(%rsp), %xmm12         /* F_R[0] */
    vmulsd  %xmm3, %xmm12, %xmm12
    vsubsd  %xmm12, %xmm11, %xmm11
    vmovsd  72(%rsp), %xmm12          /* U_R[0] */
    vmovsd  32(%rsp), %xmm13          /* U_L[0] */
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm10, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vdivsd  %xmm9, %xmm11, %xmm11
    vmovsd  %xmm11, (%r8)

    /* Component 1 (x-momentum) */
    vmovsd  120(%rsp), %xmm11
    vmulsd  %xmm6, %xmm11, %xmm11
    vmovsd  160(%rsp), %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12
    vsubsd  %xmm12, %xmm11, %xmm11
    vmovsd  80(%rsp), %xmm12
    vmovsd  40(%rsp), %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm10, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vdivsd  %xmm9, %xmm11, %xmm11
    vmovsd  %xmm11, 8(%r8)

    /* Component 2 (y-momentum) */
    vmovsd  128(%rsp), %xmm11
    vmulsd  %xmm6, %xmm11, %xmm11
    vmovsd  168(%rsp), %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12
    vsubsd  %xmm12, %xmm11, %xmm11
    vmovsd  88(%rsp), %xmm12
    vmovsd  48(%rsp), %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm10, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vdivsd  %xmm9, %xmm11, %xmm11
    vmovsd  %xmm11, 16(%r8)

    /* Component 3 (z-momentum) */
    vmovsd  136(%rsp), %xmm11
    vmulsd  %xmm6, %xmm11, %xmm11
    vmovsd  176(%rsp), %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12
    vsubsd  %xmm12, %xmm11, %xmm11
    vmovsd  96(%rsp), %xmm12
    vmovsd  56(%rsp), %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm10, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vdivsd  %xmm9, %xmm11, %xmm11
    vmovsd  %xmm11, 24(%r8)

    /* Component 4 (energy) */
    vmovsd  144(%rsp), %xmm11
    vmulsd  %xmm6, %xmm11, %xmm11
    vmovsd  184(%rsp), %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12
    vsubsd  %xmm12, %xmm11, %xmm11
    vmovsd  104(%rsp), %xmm12
    vmovsd  64(%rsp), %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm10, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vdivsd  %xmm9, %xmm11, %xmm11
    vmovsd  %xmm11, 32(%r8)
    jmp     .Lnext_face

.Lhlle_FL:
    vmovupd 112(%rsp), %xmm0
    vmovupd %xmm0, (%r8)
    vmovsd  144(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r8)
    jmp     .Lnext_face

.Lhlle_FR:
    vmovupd 152(%rsp), %xmm0
    vmovupd %xmm0, (%r8)
    vmovsd  184(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r8)
    jmp     .Lnext_face

/* HLLC flux */
.Lhllc:
    vxorpd  %xmm13, %xmm13, %xmm13
    vcomisd %xmm13, %xmm3
    jae     .Lhllc_FL                 /* SL >= 0 */

    /* Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R)
                 / (rho_R*(SR - u_R) - rho_L*(SL - u_L)) */
    vsubsd  %xmm12, %xmm6, %xmm7      /* SR - u_R */
    vsubsd  %xmm5, %xmm3, %xmm8       /* SL - u_L */
    vmulsd  %xmm11, %xmm12, %xmm9     /* rho_R * u_R */
    vmulsd  %xmm4, %xmm5, %xmm10      /* rho_L * u_L */
    vmulsd  %xmm7, %xmm9, %xmm9       /* rho_R*u_R*(SR - u_R) */
    vmulsd  %xmm8, %xmm10, %xmm10     /* rho_L*u_L*(SL - u_L) */
    vsubsd  %xmm10, %xmm9, %xmm9
    vmovsd  192(%rsp), %xmm10         /* p_L */
    vmovsd  200(%rsp), %xmm11         /* p_R */
    vaddsd  %xmm10, %xmm9, %xmm9
    vsubsd  %xmm11, %xmm9, %xmm9      /* numerator in xmm9 */

    vmulsd  %xmm11, %xmm7, %xmm10     /* rho_R*(SR - u_R) */
    vmulsd  %xmm4, %xmm8, %xmm11      /* rho_L*(SL - u_L) */
    vsubsd  %xmm11, %xmm10, %xmm10    /* denominator in xmm10 */
    vdivsd  %xmm10, %xmm9, %xmm9      /* qs in xmm9 */

    /* ps = rho_L*(SL - u_L)*(qs - u_L) + p_L */
    vsubsd  %xmm5, %xmm9, %xmm11      /* qs - u_L */
    vmulsd  %xmm8, %xmm11, %xmm11     /* (SL - u_L)*(qs - u_L) */
    vmulsd  %xmm4, %xmm11, %xmm11     /* rho_L * ... */
    vaddsd  %xmm10, %xmm11, %xmm11    /* + p_L -> ps in xmm11 */

    /* Determine K and S */
    vcomisd %xmm13, %xmm9
    jae     .Lhllc_KL                 /* qs >= 0 -> K=L, S=SL */
    vcomisd %xmm13, %xmm6
    jae     .Lhllc_KR                 /* SR >= 0 -> K=R, S=SR */
    /* else F = F_R */
    vmovupd 152(%rsp), %xmm0
    vmovupd %xmm0, (%r8)
    vmovsd  184(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r8)
    jmp     .Lnext_face

.Lhllc_KL:
    /* K = L, S = SL */
    vmovsd  %xmm3, %xmm12             /* S = SL */
    /* Us = (rho_L*(S - u_L)/d, rho_L*(S - u_L)/d * qs, rho_L*v_L*(S - u_L)/d,
            rho_L*w_L*(S - u_L)/d, E_L*(S - u_L)/d + (ps*qs - p_L*u_L)/d) */
    vsubsd  %xmm5, %xmm12, %xmm13     /* S - u_L */
    vdivsd  %xmm13, %xmm13, %xmm14    /* d = S - qs? Wait d = S - qs. We have qs in xmm9. */
    vsubsd  %xmm9, %xmm12, %xmm14     /* d = S - qs */
    /* rho_K = rho_L in xmm4, u_K = u_L in xmm5, v_K = v_L (stack), w_K = w_L (stack),
       E_K = E_L in xmm7, p_K = p_L in xmm10 (from stack), ps in xmm11, qs in xmm9 */
    vmovsd  %xmm4, %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0      /* rho_L*(S - u_L) */
    vdivsd  %xmm14, %xmm0, %xmm0      /* rho_L*(S - u_L)/d -> Us[0] */
    vmulsd  %xmm9, %xmm0, %xmm1       /* Us[1] = Us[0]*qs */
    vmovsd  0(%rsp), %xmm2            /* v_L */
    vmulsd  %xmm13, %xmm2, %xmm2
    vdivsd  %xmm14, %xmm2, %xmm2      /* Us[2] */
    vmovsd  8(%rsp), %xmm3            /* w_L */
    vmulsd  %xmm13, %xmm3, %xmm3
    vdivsd  %xmm14, %xmm3, %xmm3      /* Us[3] */
    /* Us[4] = E_L*(S - u_L)/d + (ps*qs - p_L*u_L)/d */
    vmulsd  %xmm13, %xmm7, %xmm4      /* E_L*(S - u_L) */
    vdivsd  %xmm14, %xmm4, %xmm4
    vmulsd  %xmm11, %xmm9, %xmm5      /* ps*qs */
    vmulsd  %xmm10, %xmm5, %xmm5? Wait p_L in xmm10, u_L in xmm5. */
    vmulsd  %xmm10, %xmm5, %xmm5      /* p_L*u_L (overwrite u_L? we still need u_L for F_K? F_K uses F_L which is on stack. So we can overwrite xmm5.) */
    vsubsd  %xmm5, %xmm5? Actually we need ps*qs - p_L*u_L. Let's use xmm5 for p_L*u_L.
    vmovsd  %xmm10, %xmm5
    vmulsd  %xmm5? No, u_L is in xmm5. We'll use xmm6 for temp.
    vmovsd  %xmm5, %xmm6              /* u_L */
    vmulsd  %xmm10, %xmm6, %xmm6      /* p_L*u_L */
    vsubsd  %xmm6, %xmm5, %xmm5       /* ps*qs - p_L*u_L (xmm5 had ps*qs? No, ps*qs in xmm5? We did vmulsd %xmm11, %xmm9, %xmm5 -> xmm5 = ps*qs. Good. */
    vdivsd  %xmm14, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4       /* Us[4] in xmm4 */

    /* F = F_L + S*(Us - U_L) */
    /* U_L at 32, F_L at 112 */
    vmovsd  32(%rsp), %xmm5           /* U_L[0] */
    vsubsd  %xmm5, %xmm0, %xmm0       /* Us[0] - U_L[0] */
    vmulsd  %xmm12, %xmm0, %xmm0      /* S*(...) */
    vaddsd  112(%rsp), %xmm0, %xmm0   /* + F_L[0] */
    vmovsd  %xmm0, (%r8)

    vmovsd  40(%rsp), %xmm5           /* U_L[1] */
    vsubsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  120(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r8)

    vmovsd  48(%rsp), %xmm5
    vsubsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  128(%rsp), %xmm2, %xmm2
    vmovsd  %xmm2, 16(%r8)

    vmovsd  56(%rsp), %xmm5
    vsubsd  %xmm5, %xmm3, %xmm3
    vmulsd  %xmm12, %xmm3, %xmm3
    vaddsd  136(%rsp), %xmm3, %xmm3
    vmovsd  %xmm3, 24(%r8)

    vmovsd  64(%rsp), %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm12, %xmm4, %xmm4
    vaddsd  144(%rsp), %xmm4, %xmm4
    vmovsd  %xmm4, 32(%r8)
    jmp     .Lnext_face

.Lhllc_KR:
    /* K = R, S = SR */
    vmovsd  %xmm6, %xmm12             /* S = SR */
    vsubsd  %xmm12, %xmm12, %xmm13    /* S - u_R (u_R in xmm12) */
    vsubsd  %xmm9, %xmm12, %xmm14     /* d = S - qs */
    /* rho_K = rho_R (xmm11), u_K = u_R (xmm12), v_K = v_R (stack), w_K = w_R (stack),
       E_K = E_R (xmm9? Wait E_R in xmm9? No, E_R in xmm9 was overwritten? E_R is in xmm9? Earlier we put E_R in xmm9. But qs is in xmm9 now. We have E_R on stack at 104. We'll reload.)
       p_K = p_R (xmm11 from stack? p_R at 200), ps in xmm11, qs in xmm9. */
    vmovsd  104(%rsp), %xmm7          /* E_R */
    vmovsd  200(%rsp), %xmm10         /* p_R */
    vmovsd  %xmm11, %xmm0             /* rho_R */
    vmulsd  %xmm13, %xmm0, %xmm0      /* rho_R*(S - u_R) */
    vdivsd  %xmm14, %xmm0, %xmm0      /* Us[0] */
    vmulsd  %xmm9, %xmm0, %xmm1       /* Us[1] */
    vmovsd  16(%rsp), %xmm2           /* v_R */
    vmulsd  %xmm13, %xmm2, %xmm2
    vdivsd  %xmm14, %xmm2, %xmm2      /* Us[2] */
    vmovsd  24(%rsp), %xmm3           /* w_R */
    vmulsd  %xmm13, %xmm3, %xmm3
    vdivsd  %xmm14, %xmm3, %xmm3      /* Us[3] */
    /* Us[4] = E_R*(S - u_R)/d + (ps*qs - p_R*u_R)/d */
    vmulsd  %xmm13, %xmm7, %xmm4      /* E_R*(S - u_R) */
    vdivsd  %xmm14, %xmm4, %xmm4
    vmulsd  %xmm11, %xmm9, %xmm5      /* ps*qs */
    vmovsd  %xmm12, %xmm6             /* u_R */
    vmulsd  %xmm10, %xmm6, %xmm6      /* p_R*u_R */
    vsubsd  %xmm6, %xmm5, %xmm5
    vdivsd  %xmm14, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4       /* Us[4] */

    /* F = F_R + S*(Us - U_R) */
    vmovsd  72(%rsp), %xmm5           /* U_R[0] */
    vsubsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  152(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)

    vmovsd  80(%rsp), %xmm5
    vsubsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  160(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r8)

    vmovsd  88(%rsp), %xmm5
    vsubsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  168(%rsp), %xmm2, %xmm2
    vmovsd  %xmm2, 16(%r8)

    vmovsd  96(%rsp), %xmm5
    vsubsd  %xmm5, %xmm3, %xmm3
    vmulsd  %xmm12, %xmm3, %xmm3
    vaddsd  176(%rsp), %xmm3, %xmm3
    vmovsd  %xmm3, 24(%r8)

    vmovsd  104(%rsp), %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm12, %xmm4, %xmm4
    vaddsd  184(%rsp), %xmm4, %xmm4
    vmovsd  %xmm4, 32(%r8)
    jmp     .Lnext_face

.Lhllc_FL:
    vmovupd 112(%rsp), %xmm0
    vmovupd %xmm0, (%r8)
    vmovsd  144(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r8)
    jmp     .Lnext_face

.Lzero_flux:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovupd %xmm0, (%r8)
    vmovsd  %xmm0, 32(%r8)

.Lnext_face:
    /* Advance pointers: L_ptr += 56, R_ptr += 56, flux_ptr += 40, shock_f_ptr += 8, shock_f1_ptr += 8 */
    addq    $56, %rdx
    addq    $56, %rsi
    addq    $40, %r8
    addq    $8, %r9
    addq    $8, %r10
    jmp     .Lface_loop

.Ldone:
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_riemann, .-spark_riemann
