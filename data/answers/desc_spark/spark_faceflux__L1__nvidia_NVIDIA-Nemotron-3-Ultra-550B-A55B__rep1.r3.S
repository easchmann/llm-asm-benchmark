/* spark_faceflux.S - x86-64 assembly implementation */
.file "spark_faceflux.S"
.text
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ------------------------------------------------------------ */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    /* ------------------------------------------------------------
     * Arguments (System V AMD64 ABI)
     * RDI = n, RSI = q, RDX = shock, RCX = hybrid
     * XMM0 = tiny, XMM1 = smalldens, XMM2 = smallpres, XMM3 = cvisc
     * R8  = flux
     * ------------------------------------------------------------ */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* q */
    movq    %rdx, %r14          /* shock */
    movq    %rcx, %r15          /* hybrid */
    movq    %r8,  %rbx          /* flux */

    /* Save double constants to stack (32-byte aligned area) */
    subq    $32, %rsp
    vmovsd  %xmm0, (%rsp)       /* tiny */
    vmovsd  %xmm1, 8(%rsp)      /* smalldens */
    vmovsd  %xmm2, 16(%rsp)     /* smallpres */
    vmovsd  %xmm3, 24(%rsp)     /* cvisc */

    /* ------------------------------------------------------------
     * Allocate temporary arrays on stack:
     * flat: (n+2) doubles
     * left: 7*(n+2) doubles
     * right: 7*(n+2) doubles
     * Total doubles = 15*(n+2)
     * ------------------------------------------------------------ */
    movq    %r12, %rax
    addq    $2, %rax                    /* n+2 */
    movq    %rax, %rcx
    imulq   $15, %rcx, %rcx             /* 15*(n+2) doubles */
    shlq    $3, %rcx                    /* bytes */
    addq    $31, %rcx
    andq    $-32, %rcx                  /* align 32 */
    subq    %rcx, %rsp
    movq    %rsp, %rbp                  /* rbp = base of temporaries */

    /* flat_base = rbp */
    /* left_base = rbp + (n+2)*8 */
    /* right_base = left_base + 7*(n+2)*8 */
    leaq    (%rbp,%rax,8), %r8          /* left_base */
    movq    %rax, %rcx
    imulq   $7, %rcx, %rcx              /* 7*(n+2) */
    leaq    (%r8,%rcx,8), %r10          /* right_base */

    /* ============================================================
     * STEP 1: Flattening coefficient flat[c] for c = -1 .. n
     * ============================================================ */
    movq    $-1, %rcx                   /* c = -1 */
.L_flat_loop:
    /* m = 1.0 */
    vmovsd  .LC_one(%rip), %xmm1        /* m in xmm1 */

    /* j loop: j = c-1, c, c+1 */
    movq    %rcx, %rdx
    subq    $1, %rdx                    /* j = c-1 */
    movq    $3, %rsi                    /* 3 iterations */
.L_flat_j_loop:
    /* Compute base address for cell j: q + 56*j + 224 */
    movq    %rdx, %rax
    imulq   $56, %rax, %rax
    addq    $224, %rax
    addq    %r13, %rax                  /* %rax = q + 56*j + 224 */

    /* Load p[j-2], p[j-1], p[j], p[j+1], p[j+2] (pressure at offset 32) */
    vmovsd  -80(%rax), %xmm2            /* p[j-2] */
    vmovsd  -24(%rax), %xmm3            /* p[j-1] */
    vmovsd  32(%rax), %xmm4             /* p[j] */
    vmovsd  88(%rax), %xmm5             /* p[j+1] */
    vmovsd  144(%rax), %xmm6            /* p[j+2] */

    /* Load u[j-1], u[j+1] (x-velocity at offset 8) */
    vmovsd  -48(%rax), %xmm7            /* u[j-1] */
    vmovsd  64(%rax), %xmm8             /* u[j+1] */

    /* Load gamma[j] (adiabatic index at offset 40) */
    vmovsd  40(%rax), %xmm9             /* gamma[j] */

    /* d1 = |p[j+1] - p[j-1]| */
    vmovsd  %xmm5, %xmm10
    vsubsd  %xmm3, %xmm10
    vandpd  .LC_abs_mask(%rip), %xmm10  /* d1 */

    /* d2 = |p[j+2] - p[j-2]| */
    vmovsd  %xmm6, %xmm11
    vsubsd  %xmm2, %xmm11
    vandpd  .LC_abs_mask(%rip), %xmm11  /* d2 */

    /* beta = d1 / max(d2, 1e-99) */
    vmaxsd  .LC_1e99(%rip), %xmm11, %xmm11
    vdivsd  %xmm11, %xmm10, %xmm10      /* beta in xmm10 */

    /* z = d1 / (gamma[j] * p[j]) */
    vmulsd  %xmm9, %xmm4, %xmm9
    vdivsd  %xmm9, %xmm10, %xmm9        /* z in xmm9 */

    /* g = max(0, min(1, (0.85 - beta) / 0.1)) */
    vmovsd  .LC_085(%rip), %xmm11
    vsubsd  %xmm10, %xmm11, %xmm11
    vdivsd  .LC_01(%rip), %xmm11, %xmm11
    vmaxsd  .LC_zero(%rip), %xmm11, %xmm11
    vminsd  .LC_one(%rip), %xmm11, %xmm11   /* g in xmm11 */

    /* if u[j+1] < u[j-1]: g = max(g, min(1, (0.75 - z) / 0.5)) */
    /* else g = 1 */
    vucomisd %xmm7, %xmm8
    jb      .L_flat_update_g
    vmovsd  .LC_one(%rip), %xmm11
    jmp     .L_flat_g_done
.L_flat_update_g:
    vmovsd  .LC_075(%rip), %xmm12
    vsubsd  %xmm9, %xmm12, %xmm12
    vdivsd  .LC_05(%rip), %xmm12, %xmm12
    vmaxsd  .LC_zero(%rip), %xmm12, %xmm12
    vminsd  .LC_one(%rip), %xmm12, %xmm12
    vmaxsd  %xmm12, %xmm11, %xmm11
.L_flat_g_done:

    /* m = min(m, g) */
    vminsd  %xmm11, %xmm1, %xmm1

    /* next j */
    addq    $1, %rdx
    decq    %rsi
    jnz     .L_flat_j_loop

    /* store flat[c] at flat_base[(c+1)] */
    movq    %rcx, %rax
    addq    $1, %rax
    vmovsd  %xmm1, (%rbp,%rax,8)

    /* next c */
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jle     .L_flat_loop

    /* ============================================================
     * STEP 2: Face states left/right for c = -1 .. n
     * ============================================================ */
    movq    $-1, %rcx                   /* c = -1 */
.L_face_loop:
    /* Precompute cell c base address in q: q + 56*c + 224 */
    movq    %rcx, %rdi
    imulq   $56, %rdi, %rdi
    addq    $224, %rdi
    addq    %r13, %rdi                  /* %rdi = q + 56*c + 224 */

    /* Loop over k = 0 .. 6 (variables) */
    movq    $6, %rsi                    /* k = 6 down to 0 */
.L_face_k_loop:
    /* Load s0..s4 for variable k (offset k*8) */
    /* s0: c-2, s1: c-1, s2: c, s3: c+1, s4: c+2 */
    vmovsd  -112(%rdi,%rsi,8), %xmm0    /* s0 */
    vmovsd  -56(%rdi,%rsi,8), %xmm1     /* s1 */
    vmovsd  (%rdi,%rsi,8), %xmm2        /* s2 */
    vmovsd  56(%rdi,%rsi,8), %xmm3      /* s3 */
    vmovsd  112(%rdi,%rsi,8), %xmm4     /* s4 */

    /* --- Smoothness indicators --- */
    /* b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2 */
    vmovsd  %xmm0, %xmm5
    vsubsd  %xmm1, %xmm5
    vsubsd  %xmm1, %xmm5
    vaddsd  %xmm2, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5

    vmovsd  %xmm0, %xmm6
    vsubsd  %xmm1, %xmm6
    vsubsd  %xmm1, %xmm6
    vsubsd  %xmm1, %xmm6
    vaddsd  %xmm2, %xmm6
    vaddsd  %xmm2, %xmm6
    vaddsd  %xmm2, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_14(%rip), %xmm6, %xmm6

    vaddsd  %xmm6, %xmm5, %xmm5         /* b1 in xmm5 */

    /* b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2 */
    vmovsd  %xmm1, %xmm6
    vsubsd  %xmm2, %xmm6
    vsubsd  %xmm2, %xmm6
    vaddsd  %xmm3, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm6, %xmm6

    vmovsd  %xmm1, %xmm7
    vsubsd  %xmm3, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_14(%rip), %xmm7, %xmm7

    vaddsd  %xmm7, %xmm6, %xmm6         /* b2 in xmm6 */

    /* b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2 */
    vmovsd  %xmm2, %xmm7
    vsubsd  %xmm3, %xmm7
    vsubsd  %xmm3, %xmm7
    vaddsd  %xmm4, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_13_12(%rip), %xmm7, %xmm7

    vmovsd  %xmm2, %xmm8
    vmulsd  .LC_three(%rip), %xmm8, %xmm8
    vmovsd  %xmm3, %xmm9
    vmulsd  .LC_four(%rip), %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8
    vaddsd  %xmm4, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC_14(%rip), %xmm8, %xmm8

    vaddsd  %xmm8, %xmm7, %xmm7         /* b3 in xmm7 */

    /* tau = |b1 - b3| */
    vmovsd  %xmm5, %xmm8
    vsubsd  %xmm7, %xmm8
    vandpd  .LC_abs_mask(%rip), %xmm8   /* tau in xmm8 */

    /* ck = 1 + tau / (bk + 1e-36) */
    vaddsd  .LC_1e36(%rip), %xmm5, %xmm5
    vdivsd  %xmm5, %xmm8, %xmm5
    vaddsd  .LC_one(%rip), %xmm5, %xmm5   /* c1 */

    vaddsd  .LC_1e36(%rip), %xmm6, %xmm6
    vdivsd  %xmm6, %xmm8, %xmm6
    vaddsd  .LC_one(%rip), %xmm6, %xmm6   /* c2 */

    vaddsd  .LC_1e36(%rip), %xmm7, %xmm7
    vdivsd  %xmm7, %xmm8, %xmm7
    vaddsd  .LC_one(%rip), %xmm7, %xmm7   /* c3 */

    /* --- Right weights (d = 0.1, 0.6, 0.3) --- */
    vmovsd  %xmm5, %xmm8
    vmulsd  .LC_01(%rip), %xmm8, %xmm8    /* a1 */
    vmovsd  %xmm6, %xmm9
    vmulsd  .LC_06(%rip), %xmm9, %xmm9    /* a2 */
    vmovsd  %xmm7, %xmm10
    vmulsd  .LC_03(%rip), %xmm10, %xmm10  /* a3 */
    vaddsd  %xmm9, %xmm8, %xmm11          /* sum = a1+a2 */
    vaddsd  %xmm10, %xmm11, %xmm11        /* sum = a1+a2+a3 */
    vdivsd  %xmm11, %xmm8, %xmm8          /* w1 */
    vdivsd  %xmm11, %xmm9, %xmm9          /* w2 */
    vdivsd  %xmm11, %xmm10, %xmm10        /* w3 */

    /* r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6 */
    /* term1 */
    vmovsd  %xmm0, %xmm11
    vmulsd  .LC_two(%rip), %xmm11, %xmm11
    vmovsd  %xmm1, %xmm12
    vmulsd  .LC_seven(%rip), %xmm12, %xmm12
    vsubsd  %xmm12, %xmm11
    vmovsd  %xmm2, %xmm12
    vmulsd  .LC_eleven(%rip), %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11
    vmulsd  .LC_16(%rip), %xmm11, %xmm11
    vmulsd  %xmm8, %xmm11, %xmm11

    /* term2 */
    vmovsd  %xmm1, %xmm12
    vxorpd  .LC_sign_mask(%rip), %xmm12, %xmm12
    vmovsd  %xmm2, %xmm13
    vmulsd  .LC_five(%rip), %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12
    vmovsd  %xmm3, %xmm13
    vmulsd  .LC_two(%rip), %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12
    vmulsd  .LC_16(%rip), %xmm12, %xmm12
    vmulsd  %xmm9, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11

    /* term3 */
    vmovsd  %xmm2, %xmm12
    vmulsd  .LC_two(%rip), %xmm12, %xmm12
    vmovsd  %xmm3, %xmm13
    vmulsd  .LC_five(%rip), %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12
    vsubsd  %xmm4, %xmm12
    vmulsd  .LC_16(%rip), %xmm12, %xmm12
    vmulsd  %xmm10, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11        /* r in xmm11 */

    /* --- Left weights (d = 0.3, 0.6, 0.1) --- */
    vmovsd  %xmm5, %xmm8
    vmulsd  .LC_03(%rip), %xmm8, %xmm8
    vmovsd  %xmm6, %xmm9
    vmulsd  .LC_06(%rip), %xmm9, %xmm9
    vmovsd  %xmm7, %xmm10
    vmulsd  .LC_01(%rip), %xmm10, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11
    vdivsd  %xmm11, %xmm8, %xmm8          /* w1 */
    vdivsd  %xmm11, %xmm9, %xmm9          /* w2 */
    vdivsd  %xmm11, %xmm10, %xmm10        /* w3 */

    /* l = w1*(-s0 + 5*s1 + 2*s2)/6 + w2*(2*s1 + 5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6 */
    /* term1 */
    vmovsd  %xmm0, %xmm12
    vxorpd  .LC_sign_mask(%rip), %xmm12, %xmm12
    vmovsd  %xmm1, %xmm13
    vmulsd  .LC_five(%rip), %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12
    vmovsd  %xmm2, %xmm13
    vmulsd  .LC_two(%rip), %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12
    vmulsd  .LC_16(%rip), %xmm12, %xmm12
    vmulsd  %xmm8, %xmm12, %xmm12

    /* term2 */
    vmovsd  %xmm1, %xmm13
    vmulsd  .LC_two(%rip), %xmm13, %xmm13
    vmovsd  %xmm2, %xmm14
    vmulsd  .LC_five(%rip), %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13
    vsubsd  %xmm3, %xmm13
    vmulsd  .LC_16(%rip), %xmm13, %xmm13
    vmulsd  %xmm9, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12

    /* term3 */
    vmovsd  %xmm2, %xmm13
    vmulsd  .LC_eleven(%rip), %xmm13, %xmm13
    vmovsd  %xmm3, %xmm14
    vmulsd  .LC_seven(%rip), %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13
    vmovsd  %xmm4, %xmm14
    vmulsd  .LC_two(%rip), %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13
    vmulsd  .LC_16(%rip), %xmm13, %xmm13
    vmulsd  %xmm10, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12        /* l in xmm12 */

    /* --- Apply flattening --- */
    movq    %rcx, %rax
    addq    $1, %rax
    vmovsd  (%rbp,%rax,8), %xmm13        /* flat_c */

    vmovsd  %xmm13, %xmm14
    vsubsd  %xmm14, .LC_one(%rip), %xmm14 /* 1 - flat_c */
    vmulsd  %xmm13, %xmm11, %xmm11
    vmulsd  %xmm14, %xmm2, %xmm14
    vaddsd  %xmm14, %xmm11, %xmm11        /* r */

    vmulsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm14, %xmm2, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12        /* l */

    /* --- Monotonicity fix --- */
    vmovsd  %xmm11, %xmm14
    vsubsd  %xmm2, %xmm14                 /* r - s2 */
    vmovsd  %xmm2, %xmm15
    vsubsd  %xmm12, %xmm15                /* s2 - l */
    vmulsd  %xmm15, %xmm14, %xmm14
    vucomisd .LC_zero(%rip), %xmm14
    jbe     .L_face_set_s2
    jmp     .L_face_store_rl
.L_face_set_s2:
    vmovsd  %xmm2, %xmm11
    vmovsd  %xmm2, %xmm12
.L_face_store_rl:

    /* Store to right[idx][k] and left[idx][k] */
    /* idx = c+1 in %rax, k in %rsi */
    movq    %rax, %rdx
    imulq   $7, %rdx, %rdx                /* idx*7 */
    leaq    (%r10,%rdx,8), %rdi           /* right_base + idx*56 */
    vmovsd  %xmm11, (%rdi,%rsi,8)
    leaq    (%r8,%rdx,8), %rdi            /* left_base + idx*56 */
    vmovsd  %xmm12, (%rdi,%rsi,8)

    /* next k */
    decq    %rsi
    jns     .L_face_k_loop

    /* --- Enforce rho >= smalldens, p >= smallpres --- */
    vmovsd  8(%rsp), %xmm13               /* smalldens */
    vmovsd  16(%rsp), %xmm14              /* smallpres */

    /* Right state */
    vmovsd  (%r10,%rdx,8), %xmm15
    vmaxsd  %xmm13, %xmm15, %xmm15
    vmovsd  %xmm15, (%r10,%rdx,8)
    vmovsd  32(%r10,%rdx,8), %xmm15
    vmaxsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, 32(%r10,%rdx,8)

    /* Left state */
    vmovsd  (%r8,%rdx,8), %xmm15
    vmaxsd  %xmm13, %xmm15, %xmm15
    vmovsd  %xmm15, (%r8,%rdx,8)
    vmovsd  32(%r8,%rdx,8), %xmm15
    vmaxsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, 32(%r8,%rdx,8)

    /* next c */
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jle     .L_face_loop

    /* ============================================================
     * STEP 3: Riemann flux for f = 0 .. n
     * ============================================================ */
    xorq    %rcx, %rcx                    /* f = 0 */
.L_riemann_loop:
    /* L = right[f] (idx = f), R = left[f+1] (idx = f+1) */
    movq    %rcx, %rax
    imulq   $7, %rax, %rdx                /* f*7 */
    /* Load L state */
    vmovsd  (%r10,%rdx,8), %xmm0          /* rho_L */
    vmovsd  8(%r10,%rdx,8), %xmm1         /* u_L */
    vmovsd  16(%r10,%rdx,8), %xmm2        /* v_L */
    vmovsd  24(%r10,%rdx,8), %xmm3        /* w_L */
    vmovsd  32(%r10,%rdx,8), %xmm4        /* p_L */
    vmovsd  40(%r10,%rdx,8), %xmm5        /* gamma_L */
    vmovsd  48(%r10,%rdx,8), %xmm6        /* re_L */

    movq    %rcx, %rax
    addq    $1, %rax
    imulq   $7, %rax, %rdx                /* (f+1)*7 */
    /* Load R state */
    vmovsd  (%r8,%rdx,8), %xmm7           /* rho_R */
    vmovsd  8(%r8,%rdx,8), %xmm8          /* u_R */
    vmovsd  16(%r8,%rdx,8), %xmm9         /* v_R */
    vmovsd  24(%r8,%rdx,8), %xmm10        /* w_R */
    vmovsd  32(%r8,%rdx,8), %xmm11        /* p_R */
    vmovsd  40(%r8,%rdx,8), %xmm12        /* gamma_R */
    vmovsd  48(%r8,%rdx,8), %xmm13        /* re_R */

    /* Check tiny condition */
    vmovsd  (%rsp), %xmm14                /* tiny */
    xorq    %rsi, %rsi                    /* zero_flux flag */

    vucomisd .LC_zero(%rip), %xmm0
    jbe     .L_check_rho_R
    vucomisd %xmm14, %xmm0
    jb      .L_zero_flux
.L_check_rho_R:
    vucomisd .LC_zero(%rip), %xmm7
    jbe     .L_check_p_L
    vucomisd %xmm14, %xmm7
    jb      .L_zero_flux
.L_check_p_L:
    vucomisd .LC_zero(%rip), %xmm4
    jbe     .L_check_p_R
    vucomisd %xmm14, %xmm4
    jb      .L_zero_flux
.L_check_p_R:
    vucomisd .LC_zero(%rip), %xmm11
    jbe     .L_compute_flux
    vucomisd %xmm14, %xmm11
    jb      .L_zero_flux
    jmp     .L_compute_flux

.L_zero_flux:
    movq    $1, %rsi
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    jmp     .L_riemann_store

.L_compute_flux:
    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    vmulsd  %xmm5, %xmm4, %xmm5
    vdivsd  %xmm0, %xmm5, %xmm5
    vsqrtsd %xmm5, %xmm5, %xmm5           /* c_L in xmm5 */
    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    vmulsd  %xmm12, %xmm11, %xmm12
    vdivsd  %xmm7, %xmm12, %xmm12
    vsqrtsd %xmm12, %xmm12, %xmm12        /* c_R in xmm12 */

    /* SL = min(u_L - c_L, u_R - c_R) */
    vmovsd  %xmm1, %xmm14
    vsubsd  %xmm5, %xmm14, %xmm14
    vmovsd  %xmm8, %xmm15
    vsubsd  %xmm12, %xmm15, %xmm15
    vminsd  %xmm15, %xmm14, %xmm14        /* SL in xmm14 */

    /* SR = max(u_L + c_L, u_R + c_R) */
    vmovsd  %xmm1, %xmm15
    vaddsd  %xmm5, %xmm15, %xmm15
    vmovsd  %xmm8, %xmm5
    vaddsd  %xmm12, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm15, %xmm15         /* SR in xmm15 */

    /* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L */
    vmulsd  %xmm1, %xmm1, %xmm5
    vmulsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LC_half(%rip), %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm6? /* re_L in xmm6? No, xmm6 overwritten. Reload re_L from memory. */
    movq    %rcx, %rax
    imulq   $7, %rax, %rdx
    vmovsd  48(%r10,%rdx,8), %xmm6        /* re_L */
    vaddsd  %xmm6, %xmm5, %xmm5           /* E_L in xmm5 */

    /* E_R = 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + re_R */
    vmulsd  %xmm8, %xmm8, %xmm6
    vmulsd  %xmm9, %xmm9, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm10, %xmm10, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  .LC_half(%rip), %xmm6, %xmm6
    movq    %rcx, %rax
    addq    $1, %rax
    imulq   $7, %rax, %rdx
    vmovsd  (%r8,%rdx,8), %xmm7           /* rho_R */
    vmulsd  %xmm7, %xmm6, %xmm6
    vmovsd  48(%r8,%rdx,8), %xmm7         /* re_R */
    vaddsd  %xmm7, %xmm6, %xmm6           /* E_R in xmm6 */

    /* Now we have:
     * xmm0 = rho_L, xmm1 = u_L, xmm2 = v_L, xmm3 = w_L, xmm4 = p_L, xmm5 = E_L
     * xmm7 = rho_R, xmm8 = u_R, xmm9 = v_R, xmm10 = w_R, xmm11 = p_R, xmm6 = E_R
     * xmm14 = SL, xmm15 = SR */

    /* Compute F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) */
    /* Compute F_R = (rho_R*u_R, rho_R*u_R^2+p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R+p_R)*u_R) */

    /* F_L[0] = rho_L * u_L */
    vmulsd  %xmm0, %xmm1, %xmm0           /* F_L0 in xmm0 */
    /* F_L[1] = rho_L * u_L^2 + p_L = (rho_L*u_L)*u_L + p_L */
    vmulsd  %xmm1, %xmm0, %xmm1           /* F_L1 in xmm1 */
    vaddsd  %xmm4, %xmm1, %xmm1
    /* F_L[2] = rho_L * u_L * v_L = (rho_L*u_L)*v_L */
    vmulsd  %xmm2, %xmm0, %xmm2           /* F_L2 in xmm2 */
    /* F_L[3] = rho_L * u_L * w_L */
    vmulsd  %xmm3, %xmm0, %xmm3           /* F_L3 in xmm3 */
    /* F_L[4] = (E_L + p_L) * u_L */
    vaddsd  %xmm4, %xmm5, %xmm4
    vmulsd  %xmm1? /* u_L was in xmm1 but overwritten. Need u_L. Reload u_L from right[f]. */
    movq    %rcx, %rax
    imulq   $7, %rax, %rdx
    vmovsd  8(%r10,%rdx,8), %xmm5         /* u_L */
    vmulsd  %xmm5, %xmm4, %xmm4           /* F_L4 in xmm4 */
    vmovsd  %xmm5, %xmm12                 /* save u_L in xmm12 */

    /* F_R[0] = rho_R * u_R */
    vmulsd  %xmm7, %xmm8, %xmm7           /* F_R0 in xmm7 */
    /* F_R[1] = rho_R * u_R^2 + p_R */
    vmulsd  %xmm8, %xmm7, %xmm8           /* F_R1 in xmm8 */
    vaddsd  %xmm11, %xmm8, %xmm8
    /* F_R[2] = rho_R * u_R * v_R */
    vmulsd  %xmm9, %xmm7, %xmm9           /* F_R2 in xmm9 */
    /* F_R[3] = rho_R * u_R * w_R */
    vmulsd  %xmm10, %xmm7, %xmm10         /* F_R3 in xmm10 */
    /* F_R[4] = (E_R + p_R) * u_R */
    vaddsd  %xmm11, %xmm6, %xmm11
    vmovsd  8(%r8,%rdx,8), %xmm6          /* u_R (rdx is (f+1)*7) */
    vmulsd  %xmm6, %xmm11, %xmm11         /* F_R4 in xmm11 */
    vmovsd  %xmm6, %xmm13                 /* save u_R in xmm13 */

    /* U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    /* U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R) */
    /* Reload rho_L */
    movq    %rcx, %rax
    imulq   $7, %rax, %rdx
    vmovsd  (%r10,%rdx,8), %xmm5          /* rho_L */
    vmovsd  %xmm0, %xmm14                 /* U_L1 = F_L0 */
    vmulsd  %xmm5, %xmm2? /* v_L in xmm2? xmm2 has F_L2. Need v_L. Reload v_L. */
    vmovsd  16(%r10,%rdx,8), %xmm6        /* v_L */
    vmulsd  %xmm5, %xmm6, %xmm6           /* rho_L * v_L */
    vmovsd  %xmm6, %xmm15                 /* U_L2 */
    vmovsd  24(%r10,%rdx,8), %xmm6        /* w_L */
    vmulsd  %xmm5, %xmm6, %xmm6           /* rho_L * w_L */
    vmovsd  %xmm6, %xmm0                  /* U_L3 (reuse xmm0) */
    /* E_L in xmm5? xmm5 has rho_L. E_L was in xmm5 but overwritten. Reload E_L. */
    vmovsd  48(%r10,%rdx,8), %xmm6        /* re_L */
    /* Recompute E_L? Too expensive. Save E_L earlier. Use stack spill. */
    /* Instead, we can compute U_L components from primitive variables. */
    /* We have rho_L in xmm5, u_L in xmm12, v_L in memory, w_L in memory, p_L in memory, gamma_L in memory, re_L in memory. */
    /* Let's reload everything needed for hybrid flux. */
    /* This register pressure is extreme. We'll use stack slots for U_L, U_R, F_L, F_R. */
    /* Allocate spill space on stack (we have space below rbp). */
    /* But to keep code manageable, we'll compute flux using the formulas directly with careful register usage. */

    /* For hybrid flux, we need F_L, F_R, U_L, U_R, SL, SR. */
    /* We'll store intermediate values to stack. */
    /* Use rbp as base, offsets below rbp. We have flat, left, right above rbp. Below rbp is free. */
    /* Let's define spill area at -160(%rbp) etc. */

    /* Store F_L (5 doubles) at -40(%rbp) */
    vmovsd  %xmm0, -40(%rbp)   /* F_L0 */
    vmovsd  %xmm1, -32(%rbp)   /* F_L1 */
    vmovsd  %xmm2, -24(%rbp)   /* F_L2 */
    vmovsd  %xmm3, -16(%rbp)   /* F_L3 */
    vmovsd  %xmm4, -8(%rbp)    /* F_L4 */

    /* Store F_R (5 doubles) at -80(%rbp) */
    vmovsd  %xmm7, -80(%rbp)   /* F_R0 */
    vmovsd  %xmm8, -72(%rbp)   /* F_R1 */
    vmovsd  %xmm9, -64(%rbp)   /* F_R2 */
    vmovsd  %xmm10, -56(%rbp)  /* F_R3 */
    vmovsd  %xmm11, -48(%rbp)  /* F_R4 */

    /* Store U_L (5 doubles) at -120(%rbp) */
    vmovsd  %xmm5, -120(%rbp)  /* rho_L */
    vmovsd  %xmm14, -112(%rbp) /* rho_L*u_L (F_L0) */
    vmovsd  %xmm15, -104(%rbp) /* rho_L*v_L */
    vmovsd  %xmm0, -96(%rbp)   /* rho_L*w_L */
    /* E_L: recompute */
    vmovsd  48(%r10,%rdx,8), %xmm6  /* re_L */
    vmovsd  %xmm12, %xmm7           /* u_L */
    vmulsd  %xmm7, %xmm7, %xmm7
    vmovsd  16(%r10,%rdx,8), %xmm8  /* v_L */
    vmulsd  %xmm8, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  24(%r10,%rdx,8), %xmm8  /* w_L */
    vmulsd  %xmm8, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  .LC_half(%rip), %xmm7, %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, -88(%rbp)        /* E_L */

    /* Store U_R (5 doubles) at -160(%rbp) */
    vmovsd  (%r8,%rdx,8), %xmm5     /* rho_R */
    vmovsd  %xmm5, -160(%rbp)
    vmovsd  %xmm13, %xmm6           /* u_R */
    vmulsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, -152(%rbp)       /* rho_R*u_R */
    vmovsd  16(%r8,%rdx,8), %xmm6   /* v_R */
    vmulsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, -144(%rbp)       /* rho_R*v_R */
    vmovsd  24(%r8,%rdx,8), %xmm6   /* w_R */
    vmulsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, -136(%rbp)       /* rho_R*w_R */
    vmovsd  48(%r8,%rdx,8), %xmm6   /* re_R */
    vmovsd  %xmm13, %xmm7           /* u_R */
    vmulsd  %xmm7, %xmm7, %xmm7
    vmovsd  16(%r8,%rdx,8), %xmm8   /* v_R */
    vmulsd  %xmm8, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  24(%r8,%rdx,8), %xmm8   /* w_R */
    vmulsd  %xmm8, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  .LC_half(%rip), %xmm7, %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, -128(%rbp)       /* E_R */

    /* Store SL, SR */
    vmovsd  %xmm14, -168(%rbp)      /* SL */
    vmovsd  %xmm15, -176(%rbp)      /* SR */

    /* Now compute flux based on hybrid flag and shock detection */
    testq   %r15, %r15              /* hybrid */
    jz      .L_no_hybrid

    /* Check shock[f-1] or shock[f] */
    /* shock has n+2 elements, shock[i+1] for cell i (-1 <= i <= n) */
    /* For face f, cells are f-1 and f. shock index: (f-1)+1 = f, and f+1. */
    /* shock array in r14. shock[f] and shock[f+1] */
    movq    %rcx, %rax              /* f */
    movq    %r14, %rdx
    movl    (%rdx,%rax,8), %eax     /* shock[f] */
    testl   %eax, %eax
    jnz     .L_hybrid_flux
    movl    8(%rdx,%rax,8), %eax    /* shock[f+1] */
    testl   %eax, %eax
    jz      .L_no_hybrid

.L_hybrid_flux:
    /* Hybrid flux: F = F_L if SL > 0; F_R if SR < 0; else (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    vmovsd  -168(%rbp), %xmm14      /* SL */
    vmovsd  -176(%rbp), %xmm15      /* SR */
    vucomisd .LC_zero(%rip), %xmm14
    ja      .L_flux_FL
    vucomisd .LC_zero(%rip), %xmm15
    jb      .L_flux_FR

    /* Compute (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    /* SR - SL */
    vmovsd  %xmm15, %xmm0
    vsubsd  %xmm14, %xmm0, %xmm0    /* denom */
    /* SR*SL */
    vmulsd  %xmm14, %xmm15, %xmm1   /* SR*SL */

    /* For each component v = 0..4 */
    /* F_L at -40(%rbp), F_R at -80(%rbp), U_L at -120(%rbp), U_R at -160(%rbp) */
    /* Result in xmm2..xmm6 */
    leaq    -40(%rbp), %rdi         /* F_L */
    leaq    -80(%rbp), %rsi         /* F_R */
    leaq    -120(%rbp), %rdx        /* U_L */
    leaq    -160(%rbp), %rcx        /* U_R */

    /* v=0 */
    vmovsd  (%rdi), %xmm2           /* F_L0 */
    vmovsd  (%rsi), %xmm3           /* F_R0 */
    vmovsd  (%rdx), %xmm4           /* U_L0 */
    vmovsd  (%rcx), %xmm5           /* U_R0 */
    vmulsd  %xmm15, %xmm2, %xmm2    /* SR*F_L0 */
    vmulsd  %xmm14, %xmm3, %xmm3    /* SL*F_R0 */
    vsubsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm4, %xmm5, %xmm5     /* U_R0 - U_L0 */
    vmulsd  %xmm1, %xmm5, %xmm5     /* SR*SL*(U_R0 - U_L0) */
    vaddsd  %xmm5, %xmm2, %xmm2
    vdivsd  %xmm0, %xmm2, %xmm2     /* flux0 */

    /* v=1 */
    vmovsd  8(%rdi), %xmm3
    vmovsd  8(%rsi), %xmm4
    vmovsd  8(%rdx), %xmm5
    vmovsd  8(%rcx), %xmm6
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm14, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3     /* flux1 */

    /* v=2 */
    vmovsd  16(%rdi), %xmm4
    vmovsd  16(%rsi), %xmm5
    vmovsd  16(%rdx), %xmm6
    vmovsd  16(%rcx), %xmm7
    vmulsd  %xmm15, %xmm4, %xmm4
    vmulsd  %xmm14, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4     /* flux2 */

    /* v=3 */
    vmovsd  24(%rdi), %xmm5
    vmovsd  24(%rsi), %xmm6
    vmovsd  24(%rdx), %xmm7
    vmovsd  24(%rcx), %xmm8
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm8, %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm5, %xmm5
    vdivsd  %xmm0, %xmm5, %xmm5     /* flux3 */

    /* v=4 */
    vmovsd  32(%rdi), %xmm6
    vmovsd  32(%rsi), %xmm7
    vmovsd  32(%rdx), %xmm8
    vmovsd  32(%rcx), %xmm9
    vmulsd  %xmm15, %xmm6, %xmm6
    vmulsd  %xmm14, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vsubsd  %xmm8, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm6, %xmm6
    vdivsd  %xmm0, %xmm6, %xmm6     /* flux4 */

    /* Store flux */
    jmp     .L_riemann_store_regs

.L_flux_FL:
    /* F = F_L */
    vmovsd  -40(%rbp), %xmm2
    vmovsd  -32(%rbp), %xmm3
    vmovsd  -24(%rbp), %xmm4
    vmovsd  -16(%rbp), %xmm5
    vmovsd  -8(%rbp), %xmm6
    jmp     .L_riemann_store_regs

.L_flux_FR:
    /* F = F_R */
    vmovsd  -80(%rbp), %xmm2
    vmovsd  -72(%rbp), %xmm3
    vmovsd  -64(%rbp), %xmm4
    vmovsd  -56(%rbp), %xmm5
    vmovsd  -48(%rbp), %xmm6
    jmp     .L_riemann_store_regs

.L_no_hybrid:
    /* Standard Roe-like flux: if SL >= 0: F = F_L; else: ... */
    vmovsd  -168(%rbp), %xmm14      /* SL */
    vucomisd .LC_zero(%rip), %xmm14
    jae     .L_flux_FL

    /* SL < 0 */
    vmovsd  -176(%rbp), %xmm15      /* SR */
    vucomisd .LC_zero(%rip), %xmm15
    jb      .L_flux_FR              /* SR < 0 -> F_R */

    /* SL < 0 <= SR */
    /* qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L)) */
    /* We need rho_L, u_L, p_L, rho_R, u_R, p_R, SL, SR. Reload from memory. */
    movq    %rcx, %rax
    imulq   $7, %rax, %rdx
    vmovsd  (%r10,%rdx,8), %xmm0    /* rho_L */
    vmovsd  8(%r10,%rdx,8), %xmm1   /* u_L */
    vmovsd  32(%r10,%rdx,8), %xmm4  /* p_L */
    movq    %rcx, %rax
    addq    $1, %rax
    imulq   $7, %rax, %rdx
    vmovsd  (%r8,%rdx,8), %xmm7     /* rho_R */
    vmovsd  8(%r8,%rdx,8), %xmm8    /* u_R */
    vmovsd  32(%r8,%rdx,8), %xmm11  /* p_R */

    vmovsd  -168(%rbp), %xmm14      /* SL */
    vmovsd  -176(%rbp), %xmm15      /* SR */

    /* denom = rho_R*(SR - u_R) - rho_L*(SL - u_L) */
    vmovsd  %xmm15, %xmm2
    vsubsd  %xmm8, %xmm2, %xmm2     /* SR - u_R */
    vmulsd  %xmm7, %xmm2, %xmm2     /* rho_R*(SR - u_R) */
    vmovsd  %xmm14, %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3     /* SL - u_L */
    vmulsd  %xmm0, %xmm3, %xmm3     /* rho_L*(SL - u_L) */
    vsubsd  %xmm3, %xmm2, %xmm2     /* denom */

    /* num = rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R */
    vmulsd  %xmm8, %xmm7, %xmm3     /* rho_R*u_R */
    vmulsd  %xmm2? no, %xmm2 has denom. Save denom.
    vmovsd  %xmm2, %xmm12           /* save denom */
    vmulsd  %xmm3, %xmm2, %xmm3     /* rho_R*u_R*(SR - u_R) */
    vmulsd  %xmm1, %xmm0, %xmm4     /* rho_L*u_L */
    vmulsd  %xmm4, %xmm3? %xmm3 overwritten. Use %xmm5.
    vmovsd  %xmm14, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5     /* SL - u_L */
    vmulsd  %xmm4, %xmm5, %xmm4     /* rho_L*u_L*(SL - u_L) */
    vsubsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm11, %xmm4? p_L in %xmm4? p_L in %xmm4 was rho_L*u_L. Reload p_L.
    vmovsd  32(%r10,%rdx), %xmm4    /* p_L */
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm11, %xmm3, %xmm3    /* num */

    vdivsd  %xmm12, %xmm3, %xmm3    /* qs */

    /* ps = rho_L*(SL - u_L)*(qs - u_L) + p_L */
    vmovsd  %xmm14, %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4     /* SL - u_L */
    vmovsd  %xmm3, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5     /* qs - u_L */
    vmulsd  %xmm0, %xmm4, %xmm4     /* rho_L*(SL - u_L) */
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  32(%r10,%rdx), %xmm4, %xmm4  /* + p_L -> ps */

    /* if qs >= 0: K <- L, S <- SL; else if SR >= 0: K <- R, S <- SR; else F <- F_R */
    vucomisd .LC_zero(%rip), %xmm3
    jae     .L_K_is_L
    vucomisd .LC_zero(%rip), %xmm15
    jae     .L_K_is_R
    /* else F <- F_R */
    jmp     .L_flux_FR

.L_K_is_L:
    /* K = L, S = SL */
    /* Us = (rho_K*(S - u_K)/d, rho_K*(S - u_K)/d*qs, rho_K*v_K*(S - u_K)/d, rho_K*w_K*(S - u_K)/d, E_K*(S - u_K)/d + (ps*qs - p_K*u_K)/d) */
    /* d = S - qs */
    vmovsd  %xmm14, %xmm5           /* S = SL */
    vsubsd  %xmm3, %xmm5, %xmm5     /* d = SL - qs */
    /* rho_K = rho_L, u_K = u_L, v_K = v_L, w_K = w_L, p_K = p_L, E_K = E_L */
    vmovsd  (%r10,%rdx,8), %xmm0    /* rho_L */
    vmovsd  8(%r10,%rdx,8), %xmm1   /* u_L */
    vmovsd  16(%r10,%rdx,8), %xmm2  /* v_L */
    vmovsd  24(%r10,%rdx,8), %xmm6  /* w_L */
    vmovsd  32(%r10,%rdx,8), %xmm7  /* p_L */
    vmovsd  48(%r10,%rdx,8), %xmm8  /* re_L */
    /* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L */
    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm6, %xmm6, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  .LC_half(%rip), %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9     /* E_L */

    vmovsd  %xmm14, %xmm10          /* S - u_K = SL - u_L */
    vsubsd  %xmm1, %xmm10, %xmm10
    vdivsd  %xmm5, %xmm10, %xmm10   /* (S - u_K)/d */
    /* Us0 = rho_L * (S - u_L)/d */
    vmulsd  %xmm0, %xmm10, %xmm0
    /* Us1 = rho_L * (S - u_L)/d * qs */
    vmulsd  %xmm3, %xmm0, %xmm1
    /* Us2 = rho_L * v_L * (S - u_L)/d */
    vmulsd  %xmm2, %xmm0, %xmm2
    /* Us3 = rho_L * w_L * (S - u_L)/d */
    vmulsd  %xmm6, %xmm0, %xmm6
    /* Us4 = E_L*(S - u_L)/d + (ps*qs - p_L*u_L)/d */
    vmulsd  %xmm9, %xmm10, %xmm9
    vmovsd  %xmm4, %xmm11           /* ps */
    vmulsd  %xmm3, %xmm11, %xmm11   /* ps*qs */
    vmulsd  %xmm7, %xmm1, %xmm7     /* p_L*u_L */
    vsubsd  %xmm7, %xmm11, %xmm11
    vdivsd  %xmm5, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9

    /* F = F_K + S*(Us - U_K) */
    /* F_K = F_L */
    vmovsd  -40(%rbp), %xmm12       /* F_L0 */
    vmovsd  -32(%rbp), %xmm13       /* F_L1 */
    vmovsd  -24(%rbp), %xmm14       /* F_L2 */
    vmovsd  -16(%rbp), %xmm15       /* F_L3 */
    vmovsd  -8(%rbp), %xmm5         /* F_L4 */

    /* U_K = U_L */
    vmovsd  -120(%rbp), %xmm6       /* U_L0 */
    vmovsd  -112(%rbp), %xmm7       /* U_L1 */
    vmovsd  -104(%rbp), %xmm8       /* U_L2 */
    vmovsd  -96(%rbp), %xmm9        /* U_L3 */
    vmovsd  -88(%rbp), %xmm10       /* U_L4 */

    /* S = SL */
    vmovsd  -168(%rbp), %xmm11

    /* Us - U_K */
    vsubsd  %xmm6, %xmm0, %xmm0
    vsubsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm8, %xmm2, %xmm2
    vsubsd  %xmm9, %xmm6, %xmm6
    vsubsd  %xmm10, %xmm9, %xmm9

    /* S*(Us - U_K) */
    vmulsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm1, %xmm1
    vmulsd  %xmm11, %xmm2, %xmm2
    vmulsd  %xmm11, %xmm6, %xmm6
    vmulsd  %xmm11, %xmm9, %xmm9

    /* F = F_K + ... */
    vaddsd  %xmm12, %xmm0, %xmm2    /* flux0 */
    vaddsd  %xmm13, %xmm1, %xmm3    /* flux1 */
    vaddsd  %xmm14, %xmm2, %xmm4    /* flux2 */
    vaddsd  %xmm15, %xmm6, %xmm5    /* flux3 */
    vaddsd  %xmm5, %xmm9, %xmm6     /* flux4 */
    jmp     .L_riemann_store_regs

.L_K_is_R:
    /* K = R, S = SR */
    /* Similar but with R state */
    vmovsd  %xmm15, %xmm5           /* S = SR */
    vsubsd  %xmm3, %xmm5, %xmm5     /* d = SR - qs */
    movq    %rcx, %rax
    addq    $1, %rax
    imulq   $7, %rax, %rdx
    vmovsd  (%r8,%rdx,8), %xmm0     /* rho_R */
    vmovsd  8(%r8,%rdx,8), %xmm1    /* u_R */
    vmovsd  16(%r8,%rdx,8), %xmm2   /* v_R */
    vmovsd  24(%r8,%rdx,8), %xmm6   /* w_R */
    vmovsd  32(%r8,%rdx,8), %xmm7   /* p_R */
    vmovsd  48(%r8,%rdx,8), %xmm8   /* re_R */
    /* E_R */
    vmulsd  %xmm1, %xmm1, %xmm9
    vmulsd  %xmm2, %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm6, %xmm6, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  .LC_half(%rip), %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9     /* E_R */

    vmovsd  %xmm15, %xmm10          /* S - u_K = SR - u_R */
    vsubsd  %xmm1, %xmm10, %xmm10
    vdivsd  %xmm5, %xmm10, %xmm10   /* (S - u_K)/d */
    vmulsd  %xmm0, %xmm10, %xmm0    /* Us0 */
    vmulsd  %xmm3, %xmm0, %xmm1     /* Us1 */
    vmulsd  %xmm2, %xmm0, %xmm2     /* Us2 */
    vmulsd  %xmm6, %xmm0, %xmm6     /* Us3 */
    vmulsd  %xmm9, %xmm10, %xmm9
    vmovsd  %xmm4, %xmm11           /* ps */
    vmulsd  %xmm3, %xmm11, %xmm11   /* ps*qs */
    vmulsd  %xmm7, %xmm1, %xmm7     /* p_R*u_R */
    vsubsd  %xmm7, %xmm11, %xmm11
    vdivsd  %xmm5, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9    /* Us4 */

    /* F_K = F_R */
    vmovsd  -80(%rbp), %xmm12       /* F_R0 */
    vmovsd  -72(%rbp), %xmm13       /* F_R1 */
    vmovsd  -64(%rbp), %xmm14       /* F_R2 */
    vmovsd  -56(%rbp), %xmm15       /* F_R3 */
    vmovsd  -48(%rbp), %xmm5        /* F_R4 */

    /* U_K = U_R */
    vmovsd  -160(%rbp), %xmm6       /* U_R0 */
    vmovsd  -152(%rbp), %xmm7       /* U_R1 */
    vmovsd  -144(%rbp), %xmm8       /* U_R2 */
    vmovsd  -136(%rbp), %xmm9       /* U_R3 */
    vmovsd  -128(%rbp), %xmm10      /* U_R4 */

    /* S = SR */
    vmovsd  -176(%rbp), %xmm11

    vsubsd  %xmm6, %xmm0, %xmm0
    vsubsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm8, %xmm2, %xmm2
    vsubsd  %xmm9, %xmm6, %xmm6
    vsubsd  %xmm10, %xmm9, %xmm9

    vmulsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm1, %xmm1
    vmulsd  %xmm11, %xmm2, %xmm2
    vmulsd  %xmm11, %xmm6, %xmm6
    vmulsd  %xmm11, %xmm9, %xmm9

    vaddsd  %xmm12, %xmm0, %xmm2
    vaddsd  %xmm13, %xmm1, %xmm3
    vaddsd  %xmm14, %xmm2, %xmm4
    vaddsd  %xmm15, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm9, %xmm6
    jmp     .L_riemann_store_regs

.L_riemann_store_regs:
    /* flux in xmm2, xmm3, xmm4, xmm5, xmm6 */
    vmovsd  %xmm2, %xmm0
    vmovsd  %xmm3, %xmm1
    vmovsd  %xmm4, %xmm2
    vmovsd  %xmm5, %xmm3
    vmovsd  %xmm6, %xmm4

.L_riemann_store:
    /* Store flux[5*f + v] for v=0..4 */
    movq    %rcx, %rax
    imulq   $5, %rax, %rax
    leaq    (%rbx,%rax,8), %rdi
    vmovsd  %xmm0, (%rdi)           /* mass flux */
    vmovsd  %xmm1, 8(%rdi)          /* x-momentum */
    vmovsd  %xmm2, 16(%rdi)         /* y-momentum */
    vmovsd  %xmm3, 24(%rdi)         /* z-momentum */
    vmovsd  %xmm4, 32(%rdi)         /* energy flux */

    /* next f */
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jle     .L_riemann_loop

    /* ============================================================
     * STEP 4: Artificial viscosity
     * ============================================================ */
    xorq    %rcx, %rcx                    /* f = 0 */
.L_visc_loop:
    /* nu = cvisc * max(-(u_B - u_A), 0) */
    /* A = cell f-1, B = cell f of q */
    /* u_A = q[7*((f-1)+4)+1] = q[7*(f+3)+1] */
    /* u_B = q[7*(f+4)+1] */
    movq    %rcx, %rax
    addq    $3, %rax                      /* f+3 for cell f-1 */
    imulq   $56, %rax, %rax               /* 7*8*(f+3) */
    addq    $8, %rax                      /* offset 1*8 */
    addq    %r13, %rax
    vmovsd  (%rax), %xmm0                 /* u_A */

    movq    %rcx, %rax
    addq    $4, %rax                      /* f+4 for cell f */
    imulq   $56, %rax, %rax
    addq    $8, %rax
    addq    %r13, %rax
    vmovsd  (%rax), %xmm1                 /* u_B */

    vsubsd  %xmm0, %xmm1, %xmm1           /* u_B - u_A */
    vxorpd  .LC_sign_mask(%rip), %xmm1, %xmm1  /* -(u_B - u_A) */
    vmaxsd  .LC_zero(%rip), %xmm1, %xmm1  /* max(-(u_B-u_A), 0) */
    vmulsd  24(%rsp), %xmm1, %xmm1        /* cvisc * ... -> nu in xmm1 */

    /* Save nu to stack */
    vmovsd  %xmm1, -184(%rbp)

    /* C_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, rho_A*0.5*(u_A^2+v_A^2+w_A^2) + re_A) */
    /* Load cell A (f-1) state from q */
    movq    %rcx, %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    addq    %r13, %rax                    /* q + 56*(f+3) */
    vmovsd  (%rax), %xmm2                 /* rho_A */
    vmovsd  8(%rax), %xmm3                /* u_A */
    vmovsd  16(%rax), %xmm4               /* v_A */
    vmovsd  24(%rax), %xmm5               /* w_A */
    vmovsd  48(%rax), %xmm6               /* re_A */

    /* C_A0 = rho_A */
    vmovsd  %xmm2, %xmm7
    /* C_A1 = rho_A * u_A */
    vmulsd  %xmm2, %xmm3, %xmm8
    /* C_A2 = rho_A * v_A */
    vmulsd  %xmm2, %xmm4, %xmm9
    /* C_A3 = rho_A * w_A */
    vmulsd  %xmm2, %xmm5, %xmm10
    /* C_A4 = rho_A*0.5*(u_A^2+v_A^2+w_A^2) + re_A */
    vmulsd  %xmm3, %xmm3, %xmm11
    vmulsd  %xmm4, %xmm4, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm5, %xmm5, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  .LC_half(%rip), %xmm11, %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11         /* C_A4 in xmm11 */

    /* Load cell B (f) state from q */
    movq    %rcx, %rax
    addq    $4, %rax
    imulq   $56, %rax, %rax
    addq    %r13, %rax                    /* q + 56*(f+4) */
    vmovsd  (%rax), %xmm2                 /* rho_B */
    vmovsd  8(%rax), %xmm3                /* u_B */
    vmovsd  16(%rax), %xmm4               /* v_B */
    vmovsd  24(%rax), %xmm5               /* w_B */
    vmovsd  48(%rax), %xmm6               /* re_B */

    /* C_B0 = rho_B */
    vmovsd  %xmm2, %xmm12
    /* C_B1 = rho_B * u_B */
    vmulsd  %xmm2, %xmm3, %xmm13
    /* C_B2 = rho_B * v_B */
    vmulsd  %xmm2, %xmm4, %xmm14
    /* C_B3 = rho_B * w_B */
    vmulsd  %xmm2, %xmm5, %xmm15
    /* C_B4 = rho_B*0.5*(u_B^2+v_B^2+w_B^2) + re_B */
    vmulsd  %xmm3, %xmm3, %xmm0
    vmulsd  %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm5, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC_half(%rip), %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0          /* rho_B in xmm12 */
    vaddsd  %xmm6, %xmm0, %xmm0           /* C_B4 in xmm0 */

    /* flux[f] += nu * (C_A - C_B) */
    movq    %rcx, %rax
    imulq   $5, %rax, %rax
    leaq    (%rbx,%rax,8), %rdi

    /* Reload nu */
    vmovsd  -184(%rbp), %xmm1

    /* v = 0: mass */
    vmovsd  (%rdi), %xmm2
    vsubsd  %xmm12, %xmm7, %xmm7          /* C_A0 - C_B0 */
    vmulsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)

    /* v = 1: x-momentum */
    vmovsd  8(%rdi), %xmm2
    vsubsd  %xmm13, %xmm8, %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2
    vmovsd  %xmm2, 8(%rdi)

    /* v = 2: y-momentum */
    vmovsd  16(%rdi), %xmm2
    vsubsd  %xmm14, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%rdi)

    /* v = 3: z-momentum */
    vmovsd  24(%rdi), %xmm2
    vsubsd  %xmm15, %xmm10, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm2, %xmm2
    vmovsd  %xmm2, 24(%rdi)

    /* v = 4: energy */
    vmovsd  32(%rdi), %xmm2
    vsubsd  %xmm0, %xmm11, %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm2, %xmm2
    vmovsd  %xmm2, 32(%rdi)

    /* next f */
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jle     .L_visc_loop

    /* ------------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------------ */
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux

/* ============================================================
 * Constants
 * ============================================================ */
.section .rodata
.LC_abs_mask: .quad 0x7fffffffffffffff
.LC_sign_mask: .quad 0x8000000000000000
.LC_zero: .double 0.0
.LC_one: .double 1.0
.LC_half: .double 0.5
.LC_two: .double 2.0
.LC_three: .double 3.0
.LC_four: .double 4.0
.LC_five: .double 5.0
.LC_seven: .double 7.0
.LC_eleven: .double 11.0
.LC_01: .double 0.1
.LC_03: .double 0.3
.LC_05: .double 0.5
.LC_06: .double 0.6
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_13_12: .double 1.0833333333333333
.LC_14: .double 0.25
.LC_16: .double 0.16666666666666666
.LC_1e99: .double 1e-99
.LC_1e36: .double 1e-36
