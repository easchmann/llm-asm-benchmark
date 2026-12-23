/* spark_riemann implementation for x86-64 (AT&T syntax, GNU assembler) */
/* HLLC Riemann solver with HLLE switch */
/* Uses SSE2/AVX scalar instructions */

.section .text
.global spark_riemann
.type spark_riemann, @function

spark_riemann:
    /* Prologue: save callee-saved registers, align stack to 16 bytes */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $512, %rsp          /* 512 bytes for temporaries (16-byte aligned) */

    /* Save arguments */
    /* rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, [rbp+16]=flux */
    movq    %rdi, %r12           /* r12 = n */
    movq    %rsi, %r13           /* r13 = qm */
    movq    %rdx, %r14           /* r14 = qp */
    movq    %rcx, %r15           /* r15 = shock */
    movq    %r8, -8(%rbp)        /* hybrid */
    vmovsd  %xmm0, -16(%rbp)     /* tiny */
    movq    16(%rbp), %r9        /* flux */

    /* Loop index f in rbx (0 .. n) */
    xorq    %rbx, %rbx

.loop_face:
    cmpq    %r12, %rbx
    ja      .loop_end

    /* Load primitive variables for left (L) and right (R) states */
    /* L = qp of cell f-1 -> qp[7*f + v] */
    /* R = qm of cell f   -> qm[7*(f+1) + v] = qm[7*f + 56 + v] */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax      /* rax = 56*f (bytes) */

    /* Left state from qp */
    vmovsd  (%r14,%rax), %xmm1           /* rho_L */
    vmovsd  8(%r14,%rax), %xmm2          /* u_L */
    vmovsd  16(%r14,%rax), %xmm3         /* v_L */
    vmovsd  24(%r14,%rax), %xmm4         /* w_L */
    vmovsd  32(%r14,%rax), %xmm5         /* p_L */
    vmovsd  40(%r14,%rax), %xmm6         /* gamma_L */
    vmovsd  48(%r14,%rax), %xmm7         /* eps_L */

    /* Right state from qm at offset 56 bytes */
    vmovsd  56(%r13,%rax), %xmm8         /* rho_R */
    vmovsd  64(%r13,%rax), %xmm9         /* u_R */
    vmovsd  72(%r13,%rax), %xmm10        /* v_R */
    vmovsd  80(%r13,%rax), %xmm11        /* w_R */
    vmovsd  88(%r13,%rax), %xmm12        /* p_R */
    vmovsd  96(%r13,%rax), %xmm13        /* gamma_R */
    vmovsd  104(%r13,%rax), %xmm14       /* eps_R */

    /* Tiny check: if any rho or p < tiny -> zero flux */
    vmovsd  -16(%rbp), %xmm0             /* tiny */
    vcomisd %xmm0, %xmm1                 /* rho_L < tiny? */
    jb      .zero_flux
    vcomisd %xmm0, %xmm5                 /* p_L < tiny? */
    jb      .zero_flux
    vcomisd %xmm0, %xmm8                 /* rho_R < tiny? */
    jb      .zero_flux
    vcomisd %xmm0, %xmm12                /* p_R < tiny? */
    jb      .zero_flux

    /* Use stack slots for intermediates (relative to rbp) */
    /* Offsets: -64 to -576 (within 512 bytes) */

    /* Spill primitives */
    vmovsd  %xmm1, -64(%rbp)   /* rho_L */
    vmovsd  %xmm2, -72(%rbp)   /* u_L */
    vmovsd  %xmm3, -80(%rbp)   /* v_L */
    vmovsd  %xmm4, -88(%rbp)   /* w_L */
    vmovsd  %xmm5, -96(%rbp)   /* p_L */
    vmovsd  %xmm6, -104(%rbp)  /* gamma_L */
    vmovsd  %xmm7, -112(%rbp)  /* eps_L */
    vmovsd  %xmm8, -120(%rbp)  /* rho_R */
    vmovsd  %xmm9, -128(%rbp)  /* u_R */
    vmovsd  %xmm10, -136(%rbp) /* v_R */
    vmovsd  %xmm11, -144(%rbp) /* w_R */
    vmovsd  %xmm12, -152(%rbp) /* p_R */
    vmovsd  %xmm13, -160(%rbp) /* gamma_R */
    vmovsd  %xmm14, -168(%rbp) /* eps_R */

    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    vmovsd  -104(%rbp), %xmm0
    vmulsd  -96(%rbp), %xmm0, %xmm0
    vdivsd  -64(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -176(%rbp)  /* c_L */

    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    vmovsd  -160(%rbp), %xmm0
    vmulsd  -152(%rbp), %xmm0, %xmm0
    vdivsd  -120(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -184(%rbp)  /* c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    vmovsd  -72(%rbp), %xmm0
    vsubsd  -176(%rbp), %xmm0, %xmm0
    vmovsd  -128(%rbp), %xmm1
    vsubsd  -184(%rbp), %xmm1, %xmm1
    vminsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -192(%rbp)  /* S_L */

    /* S_R = max(u_L + c_L, u_R + c_R) */
    vmovsd  -72(%rbp), %xmm0
    vaddsd  -176(%rbp), %xmm0, %xmm0
    vmovsd  -128(%rbp), %xmm1
    vaddsd  -184(%rbp), %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -200(%rbp)  /* S_R */

    /* E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L */
    vmovsd  -72(%rbp), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  -80(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  -88(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  -64(%rbp), %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    vaddsd  -112(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -208(%rbp)  /* E_L */

    /* E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R */
    vmovsd  -128(%rbp), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  -136(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  -144(%rbp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  -120(%rbp), %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    vaddsd  -168(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -216(%rbp)  /* E_R */

    /* U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    vmovsd  -64(%rbp), %xmm0;  vmovsd %xmm0, -224(%rbp)  /* U_L0 */
    vmovsd  -64(%rbp), %xmm0;  vmulsd -72(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -232(%rbp)  /* U_L1 */
    vmovsd  -64(%rbp), %xmm0;  vmulsd -80(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -240(%rbp)  /* U_L2 */
    vmovsd  -64(%rbp), %xmm0;  vmulsd -88(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -248(%rbp)  /* U_L3 */
    vmovsd  -208(%rbp), %xmm0; vmovsd %xmm0, -256(%rbp)  /* U_L4 */

    /* U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R) */
    vmovsd  -120(%rbp), %xmm0; vmovsd %xmm0, -264(%rbp)  /* U_R0 */
    vmovsd  -120(%rbp), %xmm0; vmulsd -128(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -272(%rbp)  /* U_R1 */
    vmovsd  -120(%rbp), %xmm0; vmulsd -136(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -280(%rbp)  /* U_R2 */
    vmovsd  -120(%rbp), %xmm0; vmulsd -144(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -288(%rbp)  /* U_R3 */
    vmovsd  -216(%rbp), %xmm0; vmovsd %xmm0, -296(%rbp)  /* U_R4 */

    /* F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) */
    vmovsd  -64(%rbp), %xmm0;  vmulsd -72(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -304(%rbp)  /* F_L0 */
    vmovsd  -64(%rbp), %xmm0;  vmulsd -72(%rbp), %xmm0, %xmm0; vmulsd -72(%rbp), %xmm0, %xmm0; vaddsd -96(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -312(%rbp)  /* F_L1 */
    vmovsd  -64(%rbp), %xmm0;  vmulsd -72(%rbp), %xmm0, %xmm0; vmulsd -80(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -320(%rbp)  /* F_L2 */
    vmovsd  -64(%rbp), %xmm0;  vmulsd -72(%rbp), %xmm0, %xmm0; vmulsd -88(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -328(%rbp)  /* F_L3 */
    vmovsd  -208(%rbp), %xmm0; vaddsd -96(%rbp), %xmm0, %xmm0; vmulsd -72(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -336(%rbp)  /* F_L4 */

    /* F_R = (rho_R*u_R, rho_R*u_R^2+p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R+p_R)*u_R) */
    vmovsd  -120(%rbp), %xmm0; vmulsd -128(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -344(%rbp)  /* F_R0 */
    vmovsd  -120(%rbp), %xmm0; vmulsd -128(%rbp), %xmm0, %xmm0; vmulsd -128(%rbp), %xmm0, %xmm0; vaddsd -152(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -352(%rbp)  /* F_R1 */
    vmovsd  -120(%rbp), %xmm0; vmulsd -128(%rbp), %xmm0, %xmm0; vmulsd -136(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -360(%rbp)  /* F_R2 */
    vmovsd  -120(%rbp), %xmm0; vmulsd -128(%rbp), %xmm0, %xmm0; vmulsd -144(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -368(%rbp)  /* F_R3 */
    vmovsd  -216(%rbp), %xmm0; vaddsd -152(%rbp), %xmm0, %xmm0; vmulsd -128(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -376(%rbp)  /* F_R4 */

    /* qstar = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L)) */
    vmovsd  -200(%rbp), %xmm0; vsubsd -128(%rbp), %xmm0, %xmm0        /* S_R - u_R */
    vmovsd  -120(%rbp), %xmm1; vmulsd -128(%rbp), %xmm1, %xmm1; vmulsd %xmm0, %xmm1, %xmm1  /* rho_R*u_R*(S_R-u_R) */

    vmovsd  -192(%rbp), %xmm0; vsubsd -72(%rbp), %xmm0, %xmm0         /* S_L - u_L */
    vmovsd  -64(%rbp), %xmm2;  vmulsd -72(%rbp), %xmm2, %xmm2; vmulsd %xmm0, %xmm2, %xmm2   /* rho_L*u_L*(S_L-u_L) */

    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  -96(%rbp), %xmm0;  vsubsd -152(%rbp), %xmm0, %xmm0        /* p_L - p_R */
    vaddsd  %xmm0, %xmm1, %xmm1                                        /* numerator */

    vmovsd  -200(%rbp), %xmm0; vsubsd -128(%rbp), %xmm0, %xmm0; vmulsd -120(%rbp), %xmm0, %xmm0  /* rho_R*(S_R-u_R) */
    vmovsd  -192(%rbp), %xmm2; vsubsd -72(%rbp), %xmm2, %xmm2; vmulsd -64(%rbp), %xmm2, %xmm2    /* rho_L*(S_L-u_L) */
    vsubsd  %xmm2, %xmm0, %xmm0                                        /* denominator */

    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, -384(%rbp)  /* qstar */

    /* N_L = S_L - u_L, N_R = S_R - u_R */
    vmovsd  -192(%rbp), %xmm0; vsubsd -72(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -392(%rbp)  /* N_L */
    vmovsd  -200(%rbp), %xmm0; vsubsd -128(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -400(%rbp)  /* N_R */

    /* D_L = S_L - qstar, D_R = S_R - qstar */
    vmovsd  -192(%rbp), %xmm0; vsubsd -384(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -408(%rbp)  /* D_L */
    vmovsd  -200(%rbp), %xmm0; vsubsd -384(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -416(%rbp)  /* D_R */

    /* pstar = rho_L * N_L * (qstar - u_L) + p_L */
    vmovsd  -384(%rbp), %xmm0; vsubsd -72(%rbp), %xmm0, %xmm0
    vmulsd  -392(%rbp), %xmm0, %xmm0
    vmulsd  -64(%rbp), %xmm0, %xmm0
    vaddsd  -96(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -424(%rbp)  /* pstar */

    /* Ustar_L = (rho_L*N_L/D_L, rho_L*N_L/D_L*qstar, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L, (E_L*N_L + pstar*qstar - p_L*u_L)/D_L) */
    vmovsd  -64(%rbp), %xmm0;  vmulsd -392(%rbp), %xmm0, %xmm0; vdivsd -408(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -432(%rbp)  /* US_L0 */
    vmulsd  -384(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -440(%rbp)  /* US_L1 */

    vmovsd  -64(%rbp), %xmm0;  vmulsd -80(%rbp), %xmm0, %xmm0; vmulsd -392(%rbp), %xmm0, %xmm0; vdivsd -408(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -448(%rbp)  /* US_L2 */
    vmovsd  -64(%rbp), %xmm0;  vmulsd -88(%rbp), %xmm0, %xmm0; vmulsd -392(%rbp), %xmm0, %xmm0; vdivsd -408(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -456(%rbp)  /* US_L3 */

    vmovsd  -208(%rbp), %xmm0; vmulsd -392(%rbp), %xmm0, %xmm0
    vmovsd  -424(%rbp), %xmm1; vmulsd -384(%rbp), %xmm1, %xmm1; vaddsd %xmm1, %xmm0, %xmm0
    vmovsd  -96(%rbp), %xmm1;  vmulsd -72(%rbp), %xmm1, %xmm1; vsubsd %xmm1, %xmm0, %xmm0
    vdivsd  -408(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -464(%rbp)  /* US_L4 */

    /* Ustar_R */
    vmovsd  -120(%rbp), %xmm0; vmulsd -400(%rbp), %xmm0, %xmm0; vdivsd -416(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -472(%rbp)  /* US_R0 */
    vmulsd  -384(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -480(%rbp)  /* US_R1 */

    vmovsd  -120(%rbp), %xmm0; vmulsd -136(%rbp), %xmm0, %xmm0; vmulsd -400(%rbp), %xmm0, %xmm0; vdivsd -416(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -488(%rbp)  /* US_R2 */
    vmovsd  -120(%rbp), %xmm0; vmulsd -144(%rbp), %xmm0, %xmm0; vmulsd -400(%rbp), %xmm0, %xmm0; vdivsd -416(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -496(%rbp)  /* US_R3 */

    vmovsd  -216(%rbp), %xmm0; vmulsd -400(%rbp), %xmm0, %xmm0
    vmovsd  -424(%rbp), %xmm1; vmulsd -384(%rbp), %xmm1, %xmm1; vaddsd %xmm1, %xmm0, %xmm0
    vmovsd  -152(%rbp), %xmm1; vmulsd -128(%rbp), %xmm1, %xmm1; vsubsd %xmm1, %xmm0, %xmm0
    vdivsd  -416(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -504(%rbp)  /* US_R4 */

    /* F_HLLC */
    vmovsd  -192(%rbp), %xmm0        /* S_L */
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    jae     .hlccl_SL_ge_0

    vmovsd  -384(%rbp), %xmm0        /* qstar */
    vcomisd %xmm1, %xmm0
    jae     .hlccl_qstar_ge_0

    vmovsd  -200(%rbp), %xmm0        /* S_R */
    vcomisd %xmm1, %xmm0
    jae     .hlccl_SR_ge_0

    /* F_R */
    vmovsd  -344(%rbp), %xmm0; vmovsd %xmm0, -512(%rbp)
    vmovsd  -352(%rbp), %xmm0; vmovsd %xmm0, -520(%rbp)
    vmovsd  -360(%rbp), %xmm0; vmovsd %xmm0, -528(%rbp)
    vmovsd  -368(%rbp), %xmm0; vmovsd %xmm0, -536(%rbp)
    vmovsd  -376(%rbp), %xmm0; vmovsd %xmm0, -544(%rbp)
    jmp     .hlccl_done

.hlccl_SL_ge_0:
    /* F_L */
    vmovsd  -304(%rbp), %xmm0; vmovsd %xmm0, -512(%rbp)
    vmovsd  -312(%rbp), %xmm0; vmovsd %xmm0, -520(%rbp)
    vmovsd  -320(%rbp), %xmm0; vmovsd %xmm0, -528(%rbp)
    vmovsd  -328(%rbp), %xmm0; vmovsd %xmm0, -536(%rbp)
    vmovsd  -336(%rbp), %xmm0; vmovsd %xmm0, -544(%rbp)
    jmp     .hlccl_done

.hlccl_qstar_ge_0:
    /* F_L + S_L*(U*_L - U_L) */
    vmovsd  -192(%rbp), %xmm5      /* S_L */
    vmovsd  -432(%rbp), %xmm0; vsubsd -224(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -304(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -512(%rbp)
    vmovsd  -440(%rbp), %xmm0; vsubsd -232(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -312(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -520(%rbp)
    vmovsd  -448(%rbp), %xmm0; vsubsd -240(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -320(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -528(%rbp)
    vmovsd  -456(%rbp), %xmm0; vsubsd -248(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -328(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -536(%rbp)
    vmovsd  -464(%rbp), %xmm0; vsubsd -256(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -336(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -544(%rbp)
    jmp     .hlccl_done

.hlccl_SR_ge_0:
    /* F_R + S_R*(U*_R - U_R) */
    vmovsd  -200(%rbp), %xmm5      /* S_R */
    vmovsd  -472(%rbp), %xmm0; vsubsd -264(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -344(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -512(%rbp)
    vmovsd  -480(%rbp), %xmm0; vsubsd -272(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -352(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -520(%rbp)
    vmovsd  -488(%rbp), %xmm0; vsubsd -280(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -360(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -528(%rbp)
    vmovsd  -496(%rbp), %xmm0; vsubsd -288(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -368(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -536(%rbp)
    vmovsd  -504(%rbp), %xmm0; vsubsd -296(%rbp), %xmm0, %xmm0; vmulsd %xmm5, %xmm0, %xmm0; vaddsd -376(%rbp), %xmm0, %xmm0; vmovsd %xmm0, -544(%rbp)

.hlccl_done:

    /* F_HLLE */
    vmovsd  -192(%rbp), %xmm0      /* S_L */
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    ja      .hlle_SL_gt_0

    vmovsd  -200(%rbp), %xmm0      /* S_R */
    vcomisd %xmm0, %xmm1
    jb      .hlle_SR_lt_0

    /* HLLE flux: (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L) */
    vmovsd  -200(%rbp), %xmm5      /* S_R */
    vmovsd  -192(%rbp), %xmm6      /* S_L */
    vmovsd  %xmm5, %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7    /* S_R*S_L */
    vsubsd  %xmm6, %xmm5, %xmm5    /* S_R - S_L */

    /* v=0 */
    vmovsd  %xmm5, %xmm4           /* save denom */
    vmovsd  -200(%rbp), %xmm0; vmulsd -304(%rbp), %xmm0, %xmm0
    vmovsd  -192(%rbp), %xmm1; vmulsd -344(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -264(%rbp), %xmm1; vsubsd -224(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -552(%rbp)

    /* v=1 */
    vmovsd  -200(%rbp), %xmm0; vmulsd -312(%rbp), %xmm0, %xmm0
    vmovsd  -192(%rbp), %xmm1; vmulsd -352(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -272(%rbp), %xmm1; vsubsd -232(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -560(%rbp)

    /* v=2 */
    vmovsd  -200(%rbp), %xmm0; vmulsd -320(%rbp), %xmm0, %xmm0
    vmovsd  -192(%rbp), %xmm1; vmulsd -360(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -280(%rbp), %xmm1; vsubsd -240(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -568(%rbp)

    /* v=3 */
    vmovsd  -200(%rbp), %xmm0; vmulsd -328(%rbp), %xmm0, %xmm0
    vmovsd  -192(%rbp), %xmm1; vmulsd -368(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -288(%rbp), %xmm1; vsubsd -248(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -576(%rbp)

    /* v=4 */
    vmovsd  -200(%rbp), %xmm0; vmulsd -336(%rbp), %xmm0, %xmm0
    vmovsd  -192(%rbp), %xmm1; vmulsd -376(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -296(%rbp), %xmm1; vsubsd -256(%rbp), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -584(%rbp)
    jmp     .hlle_done

.hlle_SL_gt_0:
    /* F_L */
    vmovsd  -304(%rbp), %xmm0; vmovsd %xmm0, -552(%rbp)
    vmovsd  -312(%rbp), %xmm0; vmovsd %xmm0, -560(%rbp)
    vmovsd  -320(%rbp), %xmm0; vmovsd %xmm0, -568(%rbp)
    vmovsd  -328(%rbp), %xmm0; vmovsd %xmm0, -576(%rbp)
    vmovsd  -336(%rbp), %xmm0; vmovsd %xmm0, -584(%rbp)
    jmp     .hlle_done

.hlle_SR_lt_0:
    /* F_R */
    vmovsd  -344(%rbp), %xmm0; vmovsd %xmm0, -552(%rbp)
    vmovsd  -352(%rbp), %xmm0; vmovsd %xmm0, -560(%rbp)
    vmovsd  -360(%rbp), %xmm0; vmovsd %xmm0, -568(%rbp)
    vmovsd  -368(%rbp), %xmm0; vmovsd %xmm0, -576(%rbp)
    vmovsd  -376(%rbp), %xmm0; vmovsd %xmm0, -584(%rbp)

.hlle_done:

    /* Choose final flux: hybrid && (shock[f] || shock[f+1]) ? F_HLLE : F_HLLC */
    movq    -8(%rbp), %rax           /* hybrid */
    testq   %rax, %rax
    jz      .use_hlcc

    /* Check shock flags: shock[f] (cell f-1) and shock[f+1] (cell f) */
    movq    %r15, %rax               /* shock pointer */
    movq    (%rax,%rbx,8), %rcx      /* shock[f] - 64-bit load */
    testq   %rcx, %rcx
    jnz     .use_hlle
    movq    8(%rax,%rbx,8), %rcx     /* shock[f+1] */
    testq   %rcx, %rcx
    jnz     .use_hlle

.use_hlcc:
    vmovsd  -512(%rbp), %xmm0; vmovsd %xmm0, -592(%rbp)
    vmovsd  -520(%rbp), %xmm0; vmovsd %xmm0, -600(%rbp)
    vmovsd  -528(%rbp), %xmm0; vmovsd %xmm0, -608(%rbp)
    vmovsd  -536(%rbp), %xmm0; vmovsd %xmm0, -616(%rbp)
    vmovsd  -544(%rbp), %xmm0; vmovsd %xmm0, -624(%rbp)
    jmp     .store_flux

.use_hlle:
    vmovsd  -552(%rbp), %xmm0; vmovsd %xmm0, -592(%rbp)
    vmovsd  -560(%rbp), %xmm0; vmovsd %xmm0, -600(%rbp)
    vmovsd  -568(%rbp), %xmm0; vmovsd %xmm0, -608(%rbp)
    vmovsd  -576(%rbp), %xmm0; vmovsd %xmm0, -616(%rbp)
    vmovsd  -584(%rbp), %xmm0; vmovsd %xmm0, -624(%rbp)

.store_flux:
    /* Store flux to output array: flux[5*f + v] */
    movq    %rbx, %rax
    imulq   $5, %rax, %rax           /* 5*f */
    leaq    (%r9,%rax,8), %rax       /* flux + 5*f*8 */
    vmovsd  -592(%rbp), %xmm0; vmovsd %xmm0, (%rax)
    vmovsd  -600(%rbp), %xmm0; vmovsd %xmm0, 8(%rax)
    vmovsd  -608(%rbp), %xmm0; vmovsd %xmm0, 16(%rax)
    vmovsd  -616(%rbp), %xmm0; vmovsd %xmm0, 24(%rax)
    vmovsd  -624(%rbp), %xmm0; vmovsd %xmm0, 32(%rax)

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
    addq    $512, %rsp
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
