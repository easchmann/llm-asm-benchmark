/* spark_riemann implementation for x86-64 (AT&T syntax, GNU assembler) */
/* HLLC Riemann solver with HLLE switch */
/* Uses SSE2/AVX scalar instructions */

.section .text
.global spark_riemann
.type spark_riemann, @function

spark_riemann:
    /* Prologue: save callee-saved registers, align stack */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp         /* 1024 bytes for temporaries (16-byte aligned) */

    /* Save arguments in stack frame */
    movq    %rdi, -56(%rbp)     /* n */
    movq    %rsi, -64(%rbp)     /* qm */
    movq    %rdx, -72(%rbp)     /* qp */
    movq    %rcx, -80(%rbp)     /* shock */
    movq    %r8,  -88(%rbp)     /* hybrid */
    vmovsd  %xmm0, -96(%rbp)    /* tiny */
    movq    16(%rbp), %r9       /* flux */

    /* Loop index f in rbx (0 .. n) */
    xorq    %rbx, %rbx

.loop_face:
    movq    -56(%rbp), %rax     /* n */
    cmpq    %rax, %rbx
    ja      .loop_end

    /* Load primitive variables for left (L) and right (R) states */
    /* L = qp of cell f-1 -> qp[7*f + v] */
    /* R = qm of cell f   -> qm[7*(f+1) + v] = qm[7*f + 56 + v] */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax      /* rax = 56*f (bytes) */

    /* Left state from qp */
    movq    -72(%rbp), %r10     /* qp */
    vmovsd  (%r10,%rax), %xmm1           /* rho_L */
    vmovsd  8(%r10,%rax), %xmm2          /* u_L */
    vmovsd  16(%r10,%rax), %xmm3         /* v_L */
    vmovsd  24(%r10,%rax), %xmm4         /* w_L */
    vmovsd  32(%r10,%rax), %xmm5         /* p_L */
    vmovsd  40(%r10,%rax), %xmm6         /* gamma_L */
    vmovsd  48(%r10,%rax), %xmm7         /* eps_L */

    /* Right state from qm at offset 56 bytes */
    movq    -64(%rbp), %r11     /* qm */
    vmovsd  56(%r11,%rax), %xmm8         /* rho_R */
    vmovsd  64(%r11,%rax), %xmm9         /* u_R */
    vmovsd  72(%r11,%rax), %xmm10        /* v_R */
    vmovsd  80(%r11,%rax), %xmm11        /* w_R */
    vmovsd  88(%r11,%rax), %xmm12        /* p_R */
    vmovsd  96(%r11,%rax), %xmm13        /* gamma_R */
    vmovsd  104(%r11,%rax), %xmm14       /* eps_R */

    /* Tiny check: if any rho or p < tiny -> zero flux */
    vmovsd  -96(%rbp), %xmm0             /* tiny */
    vcomisd %xmm0, %xmm1                 /* rho_L < tiny? */
    jb      .zero_flux
    vcomisd %xmm0, %xmm5                 /* p_L < tiny? */
    jb      .zero_flux
    vcomisd %xmm0, %xmm8                 /* rho_R < tiny? */
    jb      .zero_flux
    vcomisd %xmm0, %xmm12                /* p_R < tiny? */
    jb      .zero_flux

    /* Spill primitives to stack */
    vmovsd  %xmm1, -128(%rbp)   /* rho_L */
    vmovsd  %xmm2, -136(%rbp)   /* u_L */
    vmovsd  %xmm3, -144(%rbp)   /* v_L */
    vmovsd  %xmm4, -152(%rbp)   /* w_L */
    vmovsd  %xmm5, -160(%rbp)   /* p_L */
    vmovsd  %xmm6, -168(%rbp)   /* gamma_L */
    vmovsd  %xmm7, -176(%rbp)   /* eps_L */
    vmovsd  %xmm8, -184(%rbp)   /* rho_R */
    vmovsd  %xmm9, -192(%rbp)   /* u_R */
    vmovsd  %xmm10, -200(%rbp)  /* v_R */
    vmovsd  %xmm11, -208(%rbp)  /* w_R */
    vmovsd  %xmm12, -216(%rbp)  /* p_R */
    vmovsd  %xmm13, -224(%rbp)  /* gamma_R */
    vmovsd  %xmm14, -232(%rbp)  /* eps_R */

    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    vmovsd  -168(%rbp), %xmm0
    vmulsd  -160(%rbp), %xmm0, %xmm0
    vdivsd  -128(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0
    vmovsd  %xmm0, -240(%rbp)  /* c_L */

    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    vmovsd  -224(%rbp), %xmm0
    vmulsd  -216(%rbp), %xmm0, %xmm0
    vdivsd  -184(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0
    vmovsd  %xmm0, -248(%rbp)  /* c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    vmovsd  -136(%rbp), %xmm0
    vsubsd  -240(%rbp), %xmm0, %xmm0
    vmovsd  -192(%rbp), %xmm1
    vsubsd  -248(%rbp), %xmm1, %xmm1
    vminsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -256(%rbp)  /* S_L */

    /* S_R = max(u_L + c_L, u_R + c_R) */
    vmovsd  -136(%rbp), %xmm0
    vaddsd  -240(%rbp), %xmm0, %xmm0
    vmovsd  -192(%rbp), %xmm1
    vaddsd  -248(%rbp), %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -264(%rbp)  /* S_R */

    /* E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L */
    vmovsd  -136(%rbp), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  -144(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  -152(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  -128(%rbp), %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    vaddsd  -176(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -272(%rbp)  /* E_L */

    /* E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R */
    vmovsd  -192(%rbp), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  -200(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  -208(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  -184(%rbp), %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    vaddsd  -232(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -280(%rbp)  /* E_R */

    /* U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    vmovsd  -128(%rbp), %xmm0
    vmovsd  %xmm0, -288(%rbp)  /* U_L0 */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  -136(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -296(%rbp)  /* U_L1 */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  -144(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -304(%rbp)  /* U_L2 */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  -152(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -312(%rbp)  /* U_L3 */
    vmovsd  -272(%rbp), %xmm0
    vmovsd  %xmm0, -320(%rbp)  /* U_L4 */

    /* U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R) */
    vmovsd  -184(%rbp), %xmm0
    vmovsd  %xmm0, -328(%rbp)  /* U_R0 */
    vmovsd  -184(%rbp), %xmm0
    vmulsd  -192(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -336(%rbp)  /* U_R1 */
    vmovsd  -184(%rbp), %xmm0
    vmulsd  -200(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -344(%rbp)  /* U_R2 */
    vmovsd  -184(%rbp), %xmm0
    vmulsd  -208(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -352(%rbp)  /* U_R3 */
    vmovsd  -280(%rbp), %xmm0
    vmovsd  %xmm0, -360(%rbp)  /* U_R4 */

    /* F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  -136(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -368(%rbp)  /* F_L0 */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  -136(%rbp), %xmm0, %xmm0
    vmulsd  -136(%rbp), %xmm0, %xmm0
    vaddsd  -160(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -376(%rbp)  /* F_L1 */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  -136(%rbp), %xmm0, %xmm0
    vmulsd  -144(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -384(%rbp)  /* F_L2 */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  -136(%rbp), %xmm0, %xmm0
    vmulsd  -152(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -392(%rbp)  /* F_L3 */
    vmovsd  -272(%rbp), %xmm0
    vaddsd  -160(%rbp), %xmm0, %xmm0
    vmulsd  -136(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -400(%rbp)  /* F_L4 */

    /* F_R = (rho_R*u_R, rho_R*u_R^2+p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R+p_R)*u_R) */
    vmovsd  -184(%rbp), %xmm0
    vmulsd  -192(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -408(%rbp)  /* F_R0 */
    vmovsd  -184(%rbp), %xmm0
    vmulsd  -192(%rbp), %xmm0, %xmm0
    vmulsd  -192(%rbp), %xmm0, %xmm0
    vaddsd  -216(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -416(%rbp)  /* F_R1 */
    vmovsd  -184(%rbp), %xmm0
    vmulsd  -192(%rbp), %xmm0, %xmm0
    vmulsd  -200(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -424(%rbp)  /* F_R2 */
    vmovsd  -184(%rbp), %xmm0
    vmulsd  -192(%rbp), %xmm0, %xmm0
    vmulsd  -208(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -432(%rbp)  /* F_R3 */
    vmovsd  -280(%rbp), %xmm0
    vaddsd  -216(%rbp), %xmm0, %xmm0
    vmulsd  -192(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -440(%rbp)  /* F_R4 */

    /* qstar = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L)) */
    vmovsd  -264(%rbp), %xmm0
    vsubsd  -192(%rbp), %xmm0, %xmm0        /* S_R - u_R */
    vmovsd  -184(%rbp), %xmm1
    vmulsd  -192(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1             /* rho_R*u_R*(S_R-u_R) */

    vmovsd  -256(%rbp), %xmm0
    vsubsd  -136(%rbp), %xmm0, %xmm0         /* S_L - u_L */
    vmovsd  -128(%rbp), %xmm2
    vmulsd  -136(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2              /* rho_L*u_L*(S_L-u_L) */

    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  -160(%rbp), %xmm0
    vsubsd  -216(%rbp), %xmm0, %xmm0        /* p_L - p_R */
    vaddsd  %xmm0, %xmm1, %xmm1              /* numerator */

    vmovsd  -264(%rbp), %xmm0
    vsubsd  -192(%rbp), %xmm0, %xmm0
    vmulsd  -184(%rbp), %xmm0, %xmm0        /* rho_R*(S_R-u_R) */
    vmovsd  -256(%rbp), %xmm2
    vsubsd  -136(%rbp), %xmm2, %xmm2
    vmulsd  -128(%rbp), %xmm2, %xmm2        /* rho_L*(S_L-u_L) */
    vsubsd  %xmm2, %xmm0, %xmm0              /* denominator */

    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -448(%rbp)  /* qstar */

    /* N_L = S_L - u_L, N_R = S_R - u_R */
    vmovsd  -256(%rbp), %xmm0
    vsubsd  -136(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -456(%rbp)  /* N_L */
    vmovsd  -264(%rbp), %xmm0
    vsubsd  -192(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -464(%rbp)  /* N_R */

    /* D_L = S_L - qstar, D_R = S_R - qstar */
    vmovsd  -256(%rbp), %xmm0
    vsubsd  -448(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -472(%rbp)  /* D_L */
    vmovsd  -264(%rbp), %xmm0
    vsubsd  -448(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -480(%rbp)  /* D_R */

    /* pstar = rho_L * N_L * (qstar - u_L) + p_L */
    vmovsd  -448(%rbp), %xmm0
    vsubsd  -136(%rbp), %xmm0, %xmm0
    vmulsd  -456(%rbp), %xmm0, %xmm0
    vmulsd  -128(%rbp), %xmm0, %xmm0
    vaddsd  -160(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -488(%rbp)  /* pstar */

    /* Ustar_L */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  -456(%rbp), %xmm0, %xmm0
    vdivsd  -472(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -496(%rbp)  /* US_L0 */
    vmovsd  -496(%rbp), %xmm0
    vmulsd  -448(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -504(%rbp)  /* US_L1 */

    vmovsd  -128(%rbp), %xmm0
    vmulsd  -144(%rbp), %xmm0, %xmm0
    vmulsd  -456(%rbp), %xmm0, %xmm0
    vdivsd  -472(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -512(%rbp)  /* US_L2 */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  -152(%rbp), %xmm0, %xmm0
    vmulsd  -456(%rbp), %xmm0, %xmm0
    vdivsd  -472(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -520(%rbp)  /* US_L3 */

    vmovsd  -272(%rbp), %xmm0
    vmulsd  -456(%rbp), %xmm0, %xmm0
    vmovsd  -488(%rbp), %xmm1
    vmulsd  -448(%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  -160(%rbp), %xmm1
    vmulsd  -136(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vdivsd  -472(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -528(%rbp)  /* US_L4 */

    /* Ustar_R */
    vmovsd  -184(%rbp), %xmm0
    vmulsd  -464(%rbp), %xmm0, %xmm0
    vdivsd  -480(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -536(%rbp)  /* US_R0 */
    vmovsd  -536(%rbp), %xmm0
    vmulsd  -448(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -544(%rbp)  /* US_R1 */

    vmovsd  -184(%rbp), %xmm0
    vmulsd  -200(%rbp), %xmm0, %xmm0
    vmulsd  -464(%rbp), %xmm0, %xmm0
    vdivsd  -480(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -552(%rbp)  /* US_R2 */
    vmovsd  -184(%rbp), %xmm0
    vmulsd  -208(%rbp), %xmm0, %xmm0
    vmulsd  -464(%rbp), %xmm0, %xmm0
    vdivsd  -480(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -560(%rbp)  /* US_R3 */

    vmovsd  -280(%rbp), %xmm0
    vmulsd  -464(%rbp), %xmm0, %xmm0
    vmovsd  -488(%rbp), %xmm1
    vmulsd  -448(%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  -216(%rbp), %xmm1
    vmulsd  -192(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vdivsd  -480(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -568(%rbp)  /* US_R4 */

    /* F_HLLC */
    vmovsd  -256(%rbp), %xmm0        /* S_L */
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    jae     .hlccl_SL_ge_0

    vmovsd  -448(%rbp), %xmm0        /* qstar */
    vcomisd %xmm1, %xmm0
    jae     .hlccl_qstar_ge_0

    vmovsd  -264(%rbp), %xmm0        /* S_R */
    vcomisd %xmm1, %xmm0
    jae     .hlccl_SR_ge_0

    /* F_R */
    vmovsd  -408(%rbp), %xmm0
    vmovsd  %xmm0, -576(%rbp)
    vmovsd  -416(%rbp), %xmm0
    vmovsd  %xmm0, -584(%rbp)
    vmovsd  -424(%rbp), %xmm0
    vmovsd  %xmm0, -592(%rbp)
    vmovsd  -432(%rbp), %xmm0
    vmovsd  %xmm0, -600(%rbp)
    vmovsd  -440(%rbp), %xmm0
    vmovsd  %xmm0, -608(%rbp)
    jmp     .hlccl_done

.hlccl_SL_ge_0:
    /* F_L */
    vmovsd  -368(%rbp), %xmm0
    vmovsd  %xmm0, -576(%rbp)
    vmovsd  -376(%rbp), %xmm0
    vmovsd  %xmm0, -584(%rbp)
    vmovsd  -384(%rbp), %xmm0
    vmovsd  %xmm0, -592(%rbp)
    vmovsd  -392(%rbp), %xmm0
    vmovsd  %xmm0, -600(%rbp)
    vmovsd  -400(%rbp), %xmm0
    vmovsd  %xmm0, -608(%rbp)
    jmp     .hlccl_done

.hlccl_qstar_ge_0:
    /* F_L + S_L*(U*_L - U_L) */
    vmovsd  -256(%rbp), %xmm5      /* S_L */
    vmovsd  -496(%rbp), %xmm0
    vsubsd  -288(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -368(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -576(%rbp)
    vmovsd  -504(%rbp), %xmm0
    vsubsd  -296(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -376(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -584(%rbp)
    vmovsd  -512(%rbp), %xmm0
    vsubsd  -304(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -384(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -592(%rbp)
    vmovsd  -520(%rbp), %xmm0
    vsubsd  -312(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -392(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -600(%rbp)
    vmovsd  -528(%rbp), %xmm0
    vsubsd  -320(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -400(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -608(%rbp)
    jmp     .hlccl_done

.hlccl_SR_ge_0:
    /* F_R + S_R*(U*_R - U_R) */
    vmovsd  -264(%rbp), %xmm5      /* S_R */
    vmovsd  -536(%rbp), %xmm0
    vsubsd  -328(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -408(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -576(%rbp)
    vmovsd  -544(%rbp), %xmm0
    vsubsd  -336(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -416(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -584(%rbp)
    vmovsd  -552(%rbp), %xmm0
    vsubsd  -344(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -424(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -592(%rbp)
    vmovsd  -560(%rbp), %xmm0
    vsubsd  -352(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -432(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -600(%rbp)
    vmovsd  -568(%rbp), %xmm0
    vsubsd  -360(%rbp), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  -440(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -608(%rbp)

.hlccl_done:

    /* F_HLLE */
    vmovsd  -256(%rbp), %xmm0      /* S_L */
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    ja      .hlle_SL_gt_0

    vmovsd  -264(%rbp), %xmm0      /* S_R */
    vcomisd %xmm0, %xmm1
    jb      .hlle_SR_lt_0

    /* HLLE flux: (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L) */
    vmovsd  -264(%rbp), %xmm5      /* S_R */
    vmovsd  -256(%rbp), %xmm6      /* S_L */
    vmovsd  %xmm5, %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7    /* S_R*S_L */
    vsubsd  %xmm6, %xmm5, %xmm5    /* S_R - S_L */
    vmovsd  %xmm5, %xmm4           /* save denom */

    /* v=0 */
    vmovsd  -264(%rbp), %xmm0
    vmulsd  -368(%rbp), %xmm0, %xmm0
    vmovsd  -256(%rbp), %xmm1
    vmulsd  -408(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -328(%rbp), %xmm1
    vsubsd  -288(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -616(%rbp)

    /* v=1 */
    vmovsd  -264(%rbp), %xmm0
    vmulsd  -376(%rbp), %xmm0, %xmm0
    vmovsd  -256(%rbp), %xmm1
    vmulsd  -416(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vsubsd  -296(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -624(%rbp)

    /* v=2 */
    vmovsd  -264(%rbp), %xmm0
    vmulsd  -384(%rbp), %xmm0, %xmm0
    vmovsd  -256(%rbp), %xmm1
    vmulsd  -424(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -344(%rbp), %xmm1
    vsubsd  -304(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -632(%rbp)

    /* v=3 */
    vmovsd  -264(%rbp), %xmm0
    vmulsd  -392(%rbp), %xmm0, %xmm0
    vmovsd  -256(%rbp), %xmm1
    vmulsd  -432(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -352(%rbp), %xmm1
    vsubsd  -312(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -640(%rbp)

    /* v=4 */
    vmovsd  -264(%rbp), %xmm0
    vmulsd  -400(%rbp), %xmm0, %xmm0
    vmovsd  -256(%rbp), %xmm1
    vmulsd  -440(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -360(%rbp), %xmm1
    vsubsd  -320(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -648(%rbp)
    jmp     .hlle_done

.hlle_SL_gt_0:
    /* F_L */
    vmovsd  -368(%rbp), %xmm0
    vmovsd  %xmm0, -616(%rbp)
    vmovsd  -376(%rbp), %xmm0
    vmovsd  %xmm0, -624(%rbp)
    vmovsd  -384(%rbp), %xmm0
    vmovsd  %xmm0, -632(%rbp)
    vmovsd  -392(%rbp), %xmm0
    vmovsd  %xmm0, -640(%rbp)
    vmovsd  -400(%rbp), %xmm0
    vmovsd  %xmm0, -648(%rbp)
    jmp     .hlle_done

.hlle_SR_lt_0:
    /* F_R */
    vmovsd  -408(%rbp), %xmm0
    vmovsd  %xmm0, -616(%rbp)
    vmovsd  -416(%rbp), %xmm0
    vmovsd  %xmm0, -624(%rbp)
    vmovsd  -424(%rbp), %xmm0
    vmovsd  %xmm0, -632(%rbp)
    vmovsd  -432(%rbp), %xmm0
    vmovsd  %xmm0, -640(%rbp)
    vmovsd  -440(%rbp), %xmm0
    vmovsd  %xmm0, -648(%rbp)

.hlle_done:

    /* Choose final flux: hybrid && (shock[f] || shock[f+1]) ? F_HLLE : F_HLLC */
    movq    -88(%rbp), %rax        /* hybrid */
    testq   %rax, %rax
    jz      .use_hlcc

    /* Check shock flags: shock[f] (cell f-1) and shock[f+1] (cell f) */
    movq    -80(%rbp), %rax        /* shock pointer */
    movq    (%rax,%rbx,8), %rcx    /* shock[f] */
    testq   %rcx, %rcx
    jnz     .use_hlle
    movq    8(%rax,%rbx,8), %rcx   /* shock[f+1] */
    testq   %rcx, %rcx
    jnz     .use_hlle

.use_hlcc:
    vmovsd  -576(%rbp), %xmm0
    vmovsd  %xmm0, -656(%rbp)
    vmovsd  -584(%rbp), %xmm0
    vmovsd  %xmm0, -664(%rbp)
    vmovsd  -592(%rbp), %xmm0
    vmovsd  %xmm0, -672(%rbp)
    vmovsd  -600(%rbp), %xmm0
    vmovsd  %xmm0, -680(%rbp)
    vmovsd  -608(%rbp), %xmm0
    vmovsd  %xmm0, -688(%rbp)
    jmp     .store_flux

.use_hlle:
    vmovsd  -616(%rbp), %xmm0
    vmovsd  %xmm0, -656(%rbp)
    vmovsd  -624(%rbp), %xmm0
    vmovsd  %xmm0, -664(%rbp)
    vmovsd  -632(%rbp), %xmm0
    vmovsd  %xmm0, -672(%rbp)
    vmovsd  -640(%rbp), %xmm0
    vmovsd  %xmm0, -680(%rbp)
    vmovsd  -648(%rbp), %xmm0
    vmovsd  %xmm0, -688(%rbp)

.store_flux:
    /* Store flux to output array: flux[5*f + v] */
    movq    %rbx, %rax
    imulq   $5, %rax, %rax           /* 5*f */
    leaq    (%r9,%rax,8), %rax       /* flux + 5*f*8 */
    vmovsd  -656(%rbp), %xmm0
    vmovsd  %xmm0, (%rax)
    vmovsd  -664(%rbp), %xmm0
    vmovsd  %xmm0, 8(%rax)
    vmovsd  -672(%rbp), %xmm0
    vmovsd  %xmm0, 16(%rax)
    vmovsd  -680(%rbp), %xmm0
    vmovsd  %xmm0, 24(%rax)
    vmovsd  -688(%rbp), %xmm0
    vmovsd  %xmm0, 32(%rax)

    incq    %rbx
    jmp     .loop_face

.zero_flux:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rbx, %rax
    imulq   $5, %rax, %rax
    leaq    (%r9,%rax,8), %rax
    vmovsd  %xmm0, (%rax)
    vmovsd  %xmm0, 8(%rax)
    vmovsd  %xmm0, 16(%rax)
    vmovsd  %xmm0, 24(%rax)
    vmovsd  %xmm0, 32(%rax)
    incq    %rbx
    jmp     .loop_face

.loop_end:
    addq    $1024, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.LC0: .double 0.5
