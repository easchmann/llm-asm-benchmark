    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* Parameters:
   rdi = n
   rsi = qm
   rdx = qp
   rcx = shock
   r8  = hybrid
   r9  = tiny
   stack: flux = 8(%rsp)
*/

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $256, %rsp          /* large local storage */

    movq    %rdi, %r10          /* n */
    movq    %rsi, %r11          /* qm */
    movq    %rdx, %r12          /* qp */
    movq    %rcx, %r13          /* shock */
    movl    %r8d, %r14d         /* hybrid */
    movsd   %xmm0, -8(%rbp)     /* tiny */
    movq    16(%rbp), %r15      /* flux */

    xorl    %ebx, %ebx          /* face index f = 0 */

.Lface_loop:
    cmpq    %r10, %rbx
    jg      .Ldone

    /* Pointers: L = qp[7*(f-1)], R = qm[7*f] */
    leaq    -1(%rbx), %rax      /* f-1 */
    imulq   $7, %rax, %rax
    leaq    (%r12,%rax,8), %rsi /* qp + 7*8*(f-1) */
    imulq   $7, %rbx, %rax
    leaq    (%r11,%rax,8), %rdx /* qm + 7*8*f */

    /* Load L state */
    movsd   0(%rsi), %xmm0      /* rho_L */
    movsd   8(%rsi), %xmm1      /* u_L */
    movsd   16(%rsi), %xmm2     /* v_L */
    movsd   24(%rsi), %xmm3     /* w_L */
    movsd   32(%rsi), %xmm4     /* p_L */
    movsd   40(%rsi), %xmm5     /* gamma_L */
    movsd   48(%rsi), %xmm6     /* eps_L */

    /* Load R state */
    movsd   0(%rdx), %xmm7      /* rho_R */
    movsd   8(%rdx), %xmm8      /* u_R */
    movsd   16(%rdx), %xmm9     /* v_R */
    movsd   24(%rdx), %xmm10    /* w_R */
    movsd   32(%rdx), %xmm11    /* p_R */
    movsd   40(%rdx), %xmm12    /* gamma_R */
    movsd   48(%rdx), %xmm13    /* eps_R */

    /* Tiny check: if any rho or p < tiny, zero flux */
    movsd   -8(%rbp), %xmm14
    ucomisd %xmm14, %xmm0
    jb      .Lzero_flux
    ucomisd %xmm14, %xmm7
    jb      .Lzero_flux
    ucomisd %xmm14, %xmm4
    jb      .Lzero_flux
    ucomisd %xmm14, %xmm11
    jb      .Lzero_flux

    /* Compute c_L = sqrt(gamma_L * p_L / rho_L) */
    vmulsd  %xmm5, %xmm4, %xmm14
    vdivsd  %xmm0, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14, %xmm14    /* c_L */

    /* Compute c_R = sqrt(gamma_R * p_R / rho_R) */
    vmulsd  %xmm12, %xmm11, %xmm15
    vdivsd  %xmm7, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15, %xmm15    /* c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    vsubsd  %xmm14, %xmm1, %xmm14
    vsubsd  %xmm15, %xmm8, %xmm15
    vminsd  %xmm14, %xmm15, %xmm14    /* S_L */

    /* S_R = max(u_L + c_L, u_R + c_R) */
    /* Need original c_L, c_R; recompute or save */
    movsd   %xmm14, -16(%rbp)   /* S_L */
    /* recompute c_L, c_R */
    vmulsd  %xmm5, %xmm4, %xmm14
    vdivsd  %xmm0, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14, %xmm14
    vmulsd  %xmm12, %xmm11, %xmm15
    vdivsd  %xmm7, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15, %xmm15

    vaddsd  %xmm14, %xmm1, %xmm14 /* u_L + c_L */
    vaddsd  %xmm15, %xmm8, %xmm15 /* u_R + c_R */
    vmaxsd  %xmm14, %xmm15, %xmm15 /* S_R */
    movsd   %xmm15, -24(%rbp)   /* S_R */

    /* Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L */
    vmulsd  %xmm1, %xmm1, %xmm14
    vmulsd  %xmm2, %xmm2, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm14
    vmulsd  %xmm3, %xmm3, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm14
    vmulsd  %xmm0, %xmm14, %xmm14
    vmovsd  .Lhalf(%rip), %xmm15
    vmulsd  %xmm14, %xmm15, %xmm14
    vaddsd  %xmm6, %xmm14, %xmm14 /* E_L */
    movsd   %xmm14, -32(%rbp)   /* store E_L */

    /* Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R */
    vmulsd  %xmm8, %xmm8, %xmm14
    vmulsd  %xmm9, %xmm9, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm14
    vmulsd  %xmm10, %xmm10, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm14
    vmulsd  %xmm7, %xmm14, %xmm14
    vmovsd  .Lhalf(%rip), %xmm15
    vmulsd  %xmm14, %xmm15, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14 /* E_R */
    movsd   %xmm14, -40(%rbp)   /* store E_R */

    /* Compute N_L = S_L - u_L, N_R = S_R - u_R */
    movsd   -16(%rbp), %xmm14   /* S_L */
    vsubsd  %xmm1, %xmm14, %xmm14 /* N_L */
    movsd   %xmm14, -48(%rbp)

    movsd   -24(%rbp), %xmm15   /* S_R */
    vsubsd  %xmm8, %xmm15, %xmm15 /* N_R */
    movsd   %xmm15, -56(%rbp)

    /* q* numerator = rho_R * u_R * N_R - rho_L * u_L * N_L + p_L - p_R */
    movsd   -56(%rbp), %xmm14   /* N_R */
    vmulsd  %xmm7, %xmm8, %xmm13
    vmulsd  %xmm14, %xmm13, %xmm13 /* rho_R*u_R*N_R */

    movsd   -48(%rbp), %xmm14   /* N_L */
    vmulsd  %xmm0, %xmm1, %xmm12
    vmulsd  %xmm14, %xmm12, %xmm12 /* rho_L*u_L*N_L */

    vsubsd  %xmm12, %xmm13, %xmm13
    vaddsd  %xmm4, %xmm13, %xmm13
    vsubsd  %xmm11, %xmm13, %xmm13 /* numerator */

    /* denominator = rho_R * N_R - rho_L * N_L */
    movsd   -56(%rbp), %xmm14   /* N_R */
    vmulsd  %xmm7, %xmm14, %xmm14
    movsd   -48(%rbp), %xmm15   /* N_L */
    vmulsd  %xmm0, %xmm15, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14

    vdivsd  %xmm14, %xmm13, %xmm13 /* q* */
    movsd   %xmm13, -64(%rbp)   /* store q* */

    /* p* = rho_L * N_L * (q* - u_L) + p_L */
    vsubsd  %xmm1, %xmm13, %xmm14 /* q* - u_L */
    movsd   -48(%rbp), %xmm15   /* N_L */
    vmulsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm0, %xmm14, %xmm14
    vaddsd  %xmm4, %xmm14, %xmm14 /* p* */
    movsd   %xmm14, -72(%rbp)   /* store p* */

    /* Decide HLLC vs HLLE based on shock flags and hybrid */
    movl    %r14d, %eax
    testl   %eax, %eax
    jz      .Luse_hllc

    /* hybrid != 0: check shock flags */
    movq    %r13, %rax
    movq    %rbx, %rcx
    movq    -1(%rax,%rcx,8), %rdx /* shock[f-1] */
    movq    (%rax,%rcx,8), %rcx    /* shock[f] */
    orq     %rdx, %rcx
    testq   %rcx, %rcx
    jnz     .Luse_hlle

.Luse_hllc:
    /* HLLC branch decision */
    movsd   -16(%rbp), %xmm0   /* S_L */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1        /* compare S_L with 0 (careful: need S_L >= 0) */
    jb      .Lcheck_qstar      /* if S_L < 0, continue; else S_L >= 0 */

    /* For S_L >= 0: flux = F_L */
    /* Build and store F_L */
    /* F_L components:
       f0 = rho_L * u_L
       f1 = rho_L * u_L * u_L + p_L
       f2 = rho_L * u_L * v_L
       f3 = rho_L * u_L * w_L
       f4 = (E_L + p_L) * u_L
    */
    movq    %r15, %rax
    imulq   $5, %rbx, %rcx
    leaq    (%rax,%rcx,8), %rdx

    vmulsd  %xmm0, %xmm1, %xmm0 /* (will be overwritten later) */
    /* simpler: compute components */
    vmulsd  %xmm1, %xmm0, %xmm0 /* rho_L * u_L */
    movsd   %xmm0, 0(%rdx)

    vmulsd  %xmm1, %xmm0, %xmm0 /* rho_L*u_L*u_L */
    vaddsd  %xmm4, %xmm0, %xmm0 /* + p_L */
    movsd   %xmm0, 8(%rdx)

    vmulsd  %xmm2, %xmm0, %xmm0 /* rho_L*u_L*v_L */
    /* note: %xmm0 currently has f1; overwrite with f2 */
    vmulsd  %xmm1, %xmm2, %xmm0 /* rho_L * u_L * v_L */
    movsd   %xmm0, 16(%rdx)

    vmulsd  %xmm3, %xmm1, %xmm0 /* rho_L * u_L * w_L */
    movsd   %xmm0, 24(%rdx)

    /* f4 = (E_L + p_L) * u_L */
    movsd   -32(%rbp), %xmm0   /* E_L */
    vaddsd  %xmm4, %xmm0, %xmm0 /* E_L + p_L */
    vmulsd  %xmm1, %xmm0, %xmm0 /* * u_L */
    movsd   %xmm0, 32(%rdx)
    jmp     .Lnext_face

.Lcheck_qstar:
    /* S_L < 0: check q* >= 0 */
    movsd   -64(%rbp), %xmm0   /* q* */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1        /* q* >= 0 ? */
    jb      .Lcheck_SR         /* if q* < 0, continue; else q* >= 0 */

    /* q* >= 0: flux = F_L + S_L*(U*_L - U_L) */
    /* Need U*_L and F_L */
    /* Compute U*_L =
       U*_L[0] = rho_L * N_L / D_L   where D_L = S_L - q*
       U*_L[1] = U*_L[0] * q*
       U*_L[2] = rho_L * v_L * N_L / D_L
       U*_L[3] = rho_L * w_L * N_L / D_L
       U*_L[4] = (E_L * N_L + p* * q* - p_L * u_L) / D_L
    */
    movsd   -48(%rbp), %xmm0   /* N_L */
    movsd   -64(%rbp), %xmm1   /* q* */
    movsd   -16(%rbp), %xmm2   /* S_L */
    vsubsd  %xmm1, %xmm2, %xmm2 /* D_L = S_L - q* */

    /* U*_L[0] = rho_L * N_L / D_L */
    vmulsd  %xmm0, %xmm0, %xmm3 /* rho_L * N_L (ry: we need rho_L!) */
    /* reload rho_L in xmm3 */
    movsd   0(%rsi), %xmm3     /* rho_L */
    vmulsd  %xmm0, %xmm3, %xmm3 /* rho_L * N_L */
    vdivsd  %xmm2, %xmm3, %xmm3 /* U*_L[0] */
    movsd   %xmm3, -80(%rbp)   /* save U*_L[0] */

    /* U*_L[1] = U*_L[0] * q* */
    vmulsd  %xmm1, %xmm3, %xmm4 /* U*_L[1] */
    movsd   %xmm4, -88(%rbp)

    /* U*_L[2] = rho_L * v_L * N_L / D_L */
    movsd   16(%rsi), %xmm5    /* v_L */
    vmulsd  %xmm5, %xmm3, %xmm5 /* (U*_L[0]) * v_L */  /* Actually: rho_L*v_L*N_L/D_L = U*_L[0]*v_L */
    /* since U*_L[0] = rho_L*N_L/D_L, so v_L * U*_L[0] */
    movsd   %xmm5, -96(%rbp)

    /* U*_L[3] = U*_L[0] * w_L */
    movsd   24(%rsi), %xmm5    /* w_L */
    vmulsd  %xmm5, %xmm3, %xmm5
    movsd   %xmm5, -104(%rbp)

    /* U*_L[4] = (E_L * N_L + p* * q* - p_L * u_L) / D_L */
    movsd   -32(%rbp), %xmm5   /* E_L */
    vmulsd  %xmm0, %xmm5, %xmm5 /* E_L * N_L */
    movsd   -72(%rbp), %xmm6   /* p* */
    vmulsd  %xmm1, %xmm6, %xmm6 /* p* * q* */
    vaddsd  %xmm6, %xmm5, %xmm5
    movsd   32(%rsi), %xmm6    /* p_L */
    vmulsd  %xmm1, %xmm6, %xmm6 /* p_L * u_L (note: u_L = xmm1) */
    /* careful: xmm1 still has q*; use u_L from xmm1?  xmm1 = q* */
    /* reload u_L */
    movsd   8(%rsi), %xmm7     /* u_L */
    vmulsd  %xmm7, %xmm6, %xmm6 /* p_L * u_L */
    vsubsd  %xmm6, %xmm5, %xmm5
    vdivsd  %xmm2, %xmm5, %xmm5 /* U*_L[4] */
    movsd   %xmm5, -112(%rbp)

    /* Now compute F_L + S_L * (U*_L - U_L) and store */
    movq    %r15, %rax
    imulq   $5, %rbx, %rcx
    leaq    (%rax,%rcx,8), %rdx

    /* F_L components */
    movsd   0(%rsi), %xmm0     /* rho_L */
    movsd   8(%rsi), %xmm1     /* u_L */
    vmulsd  %xmm1, %xmm0, %xmm0 /* rho_L*u_L */
    movsd   %xmm0, 0(%rdx)     /* store F_L[0] temporarily */
    /* Actually better: compute F_L + S_L*(U*_L - U_L) component-wise */

    /* Component 0: F_L0 + S_L*(U*_L0 - U_L0) */
    movsd   0(%rsi), %xmm0     /* rho_L */
    vmulsd  %xmm1, %xmm0, %xmm0 /* F_L0 = rho_L*u_L */
    subq    $8, %rsp           /* align? no need */
    movsd   -80(%rbp), %xmm1   /* U*_L0 */
    movsd   0(%rsi), %xmm2     /* rho_L = U_L0 */
    vsubsd  %xmm2, %xmm1, %xmm1 /* U*_L0 - U_L0 */
    movsd   -16(%rbp), %xmm2   /* S_L */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0 /* F_L0 + S_L*(...) */
    movsd   %xmm0, 0(%rdx)

    /* Component 1: F_L1 = rho_L*u_L^2 + p_L; U_L1 = rho_L*u_L */
    movsd   0(%rsi), %xmm0     /* rho_L */
    movsd   8(%rsi), %xmm1     /* u_L */
    vmulsd  %xmm1, %xmm0, %xmm0 /* rho_L*u_L */
    vmulsd  %xmm1, %xmm0, %xmm0 /* rho_L*u_L^2 */
    vaddsd  32(%rsi), %xmm0, %xmm0 /* + p_L = F_L1 */
    movsd   -88(%rbp), %xmm1   /* U*_L1 */
    movsd   0(%rsi), %xmm2     /* rho_L */
    movsd   8(%rsi), %xmm3     /* u_L */
    vmulsd  %xmm3, %xmm2, %xmm2 /* U_L1 = rho_L*u_L */
    vsubsd  %xmm2, %xmm1, %xmm1
    movsd   -16(%rbp), %xmm2   /* S_L */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 8(%rdx)

    /* Component 2: F_L2 = rho_L*u_L*v_L; U_L2 = rho_L*v_L */
    movsd   0(%rsi), %xmm0     /* rho_L */
    movsd   8(%rsi), %xmm1     /* u_L */
    movsd   16(%rsi), %xmm2    /* v_L */
    vmulsd  %xmm2, %xmm0, %xmm0 /* rho_L*v_L */
    vmulsd  %xmm1, %xmm0, %xmm0 /* rho_L*u_L*v_L = F_L2 */
    movsd   -96(%rbp), %xmm1   /* U*_L2 */
    movsd   0(%rsi), %xmm2     /* rho_L */
    movsd   16(%rsi), %xmm3    /* v_L */
    vmulsd  %xmm3, %xmm2, %xmm2 /* U_L2 = rho_L*v_L */
    vsubsd  %xmm2, %xmm1, %xmm1
    movsd   -16(%rbp), %xmm2   /* S_L */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 16(%rdx)

    /* Component 3: F_L3 = rho_L*u_L*w_L; U_L3 = rho_L*w_L */
    movsd   0(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   24(%rsi), %xmm2    /* w_L */
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0 /* F_L3 */
    movsd   -104(%rbp), %xmm1  /* U*_L3 */
    movsd   0(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2 /* U_L3 */
    vsubsd  %xmm2, %xmm1, %xmm1
    movsd   -16(%rbp), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 24(%rdx)

    /* Component 4: F_L4 = (E_L + p_L)*u_L; U_L4 = E_L */
    movsd   -32(%rbp), %xmm0   /* E_L */
    vaddsd  32(%rsi), %xmm0, %xmm0 /* E_L + p_L */
    movsd   8(%rsi), %xmm1     /* u_L */
    vmulsd  %xmm1, %xmm0, %xmm0 /* F_L4 */
    movsd   -112(%rbp), %xmm1  /* U*_L4 */
    movsd   -32(%rbp), %xmm2   /* E_L */
    vsubsd  %xmm2, %xmm1, %xmm1
    movsd   -16(%rbp), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lnext_face

.Lcheck_SR:
    /* q* < 0; check S_R >= 0 */
    movsd   -24(%rbp), %xmm0   /* S_R */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Luse_FR          /* if S_R < 0, use F_R */

    /* S_R >= 0: flux = F_R + S_R*(U*_R - U_R) */
    /* Similar to L side but with R state */
    movsd   -56(%rbp), %xmm0   /* N_R */
    movsd   -64(%rbp), %xmm1   /* q* */
    movsd   -24(%rbp), %xmm2   /* S_R */
    vsubsd  %xmm1, %xmm2, %xmm2 /* D_R = S_R - q* */

    /* U*_R[0] = rho_R * N_R / D_R */
    movsd   0(%rdx), %xmm3     /* rho_R */
    vmulsd  %xmm0, %xmm3, %xmm3
    vdivsd  %xmm2, %xmm3, %xmm3 /* U*_R[0] */
    movsd   %xmm3, -120(%rbp)

    /* U*_R[1] = U*_R[0] * q* */
    vmulsd  %xmm1, %xmm3, %xmm4
    movsd   %xmm4, -128(%rbp)

    /* U*_R[2] = U*_R[0] * v_R */
    movsd   16(%rdx), %xmm5    /* v_R */
    vmulsd  %xmm5, %xmm3, %xmm5
    movsd   %xmm5, -136(%rbp)

    /* U*_R[3] = U*_R[0] * w_R */
    movsd   24(%rdx), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm5
    movsd   %xmm5, -144(%rbp)

    /* U*_R[4] = (E_R * N_R + p* * q* - p_R * u_R) / D_R */
    movsd   -40(%rbp), %xmm5   /* E_R */
    vmulsd  %xmm0, %xmm5, %xmm5
    movsd   -72(%rbp), %xmm6   /* p* */
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    movsd   32(%rdx), %xmm6    /* p_R */
    movsd   8(%rdx), %xmm7     /* u_R */
    vmulsd  %xmm7, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vdivsd  %xmm2, %xmm5, %xmm5
    movsd   %xmm5, -152(%rbp)

    /* Compute F_R + S_R*(U*_R - U_R) and store */
    movq    %r15, %rax
    imulq   $5, %rbx, %rcx
    leaq    (%rax,%rcx,8), %rdx

    /* Component 0: F_R0 + S_R*(U*_R0 - U_R0) */
    movsd   0(%rdx), %xmm0     /* rho_R */
    movsd   8(%rdx), %xmm1     /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm0 /* F_R0 */
    movsd   -120(%rbp), %xmm1  /* U*_R0 */
    movsd   0(%rdx), %xmm2     /* rho_R = U_R0 */
    vsubsd  %xmm2, %xmm1, %xmm1
    movsd   -24(%rbp), %xmm2   /* S_R */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 0(%rdx)

    /* Component 1: F_R1 + S_R*(U*_R1 - U_R1) */
    movsd   0(%rdx), %xmm0     /* rho_R */
    movsd   8(%rdx), %xmm1     /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0 /* rho_R*u_R^2 */
    vaddsd  32(%rdx), %xmm0, %xmm0 /* + p_R = F_R1 */
    movsd   -128(%rbp), %xmm1  /* U*_R1 */
    movsd   0(%rdx), %xmm2
    movsd   8(%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2 /* U_R1 = rho_R*u_R */
    vsubsd  %xmm2, %xmm1, %xmm1
    movsd   -24(%rbp), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 8(%rdx)

    /* Component 2: F_R2 + S_R*(U*_R2 - U_R2) */
    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   16(%rdx), %xmm2   /* v_R */
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0 /* F_R2 */
    movsd   -136(%rbp), %xmm1  /* U*_R2 */
    movsd   0(%rdx), %xmm2
    movsd   16(%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2 /* U_R2 = rho_R*v_R */
    vsubsd  %xmm2, %xmm1, %xmm1
    movsd   -24(%rbp), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 16(%rdx)

    /* Component 3: F_R3 + S_R*(U*_R3 - U_R3) */
    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   24(%rdx), %xmm2   /* w_R */
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0 /* F_R3 */
    movsd   -144(%rbp), %xmm1  /* U*_R3 */
    movsd   0(%rdx), %xmm2
    movsd   24(%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2 /* U_R3 */
    vsubsd  %xmm2, %xmm1, %xmm1
    movsd   -24(%rbp), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 24(%rdx)

    /* Component 4: F_R4 + S_R*(U*_R4 - U_R4) */
    movsd   -40(%rbp), %xmm0   /* E_R */
    vaddsd  32(%rdx), %xmm0, %xmm0 /* E_R + p_R */
    movsd   8(%rdx), %xmm1     /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm0 /* F_R4 */
    movsd   -152(%rbp), %xmm1  /* U*_R4 */
    movsd   -40(%rbp), %xmm2   /* E_R */
    vsubsd  %xmm2, %xmm1, %xmm1
    movsd   -24(%rbp), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lnext_face

.Luse_FR:
    /* flux = F_R */
    movq    %r15, %rax
    imulq   $5, %rbx, %rcx
    leaq    (%rax,%rcx,8), %rdx

    /* F_R0 = rho_R * u_R */
    movsd   0(%rdx), %xmm0     /* rho_R */
    movsd   8(%rdx), %xmm1     /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 0(%rdx)

    /* F_R1 = rho_R * u_R^2 + p_R */
    vmulsd  %xmm1, %xmm0, %xmm0 /* rho_R*u_R^2 */
    vaddsd  32(%rdx), %xmm0, %xmm0
    movsd   %xmm0, 8(%rdx)

    /* F_R2 = rho_R * u_R * v_R */
    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   16(%rdx), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 16(%rdx)

    /* F_R3 = rho_R * u_R * w_R */
    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   24(%rdx), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 24(%rdx)

    /* F_R4 = (E_R + p_R) * u_R */
    movsd   -40(%rbp), %xmm0   /* E_R */
    vaddsd  32(%rdx), %xmm0, %xmm0
    movsd   8(%rdx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lnext_face

.Luse_hlle:
    /* HLLE branch */
    movsd   -16(%rbp), %xmm0   /* S_L */
    movsd   -24(%rbp), %xmm1   /* S_R */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm0, %xmm2
    jb      .Lcheck_SR_hlle   /* if S_L > 0? Actually need S_L > 0 */

    /* if S_L > 0: flux = F_L */
    /* For S_L > 0 */
    cmpq    $0, %r8            /* hybrid check already done, but we are in HLLE branch */
    /* Just build F_L (similar to above) and store */
    movq    %r15, %rax
    imulq   $5, %rbx, %rcx
    leaq    (%rax,%rcx,8), %rdx

    movsd   0(%rsi), %xmm0     /* rho_L */
    movsd   8(%rsi), %xmm1     /* u_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 0(%rdx)

    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%rsi), %xmm0, %xmm0
    movsd   %xmm0, 8(%rdx)

    movsd   0(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 16(%rdx)

    movsd   0(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   24(%rsi), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 24(%rdx)

    movsd   -32(%rbp), %xmm0   /* E_L */
    vaddsd  32(%rsi), %xmm0, %xmm0
    movsd   8(%rsi), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lnext_face

.Lcheck_SR_hlle:
    /* S_L <= 0, check S_R < 0 */
    movsd   -24(%rbp), %xmm0   /* S_R */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Luse_FR_hlle     /* if S_R < 0 */

    /* otherwise: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    /* Need to build this formula */
    /* We'll compute component-wise */
    movq    %r15, %rax
    imulq   $5, %rbx, %rcx
    leaq    (%rax,%rcx,8), %rdx
    movsd   -16(%rbp), %xmm0   /* S_L */
    movsd   -24(%rbp), %xmm1   /* S_R */
    vsubsd  %xmm0, %xmm1, %xmm14 /* S_R - S_L (denom) */

    /* For each component i (0..4):
       flux_i = (S_R * F_L_i - S_L * F_R_i + S_R * S_L * (U_R_i - U_L_i)) / (S_R - S_L)
    */
    /* Component 0 */
    /* F_L0 = rho_L*u_L */
    movsd   0(%rsi), %xmm2
    movsd   8(%rsi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2 /* F_L0 */
    vmulsd  %xmm1, %xmm2, %xmm2 /* S_R * F_L0 */

    /* F_R0 = rho_R*u_R */
    movsd   0(%rdx), %xmm4
    movsd   8(%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4 /* F_R0 */
    vmulsd  %xmm0, %xmm4, %xmm4 /* - S_L * F_R0 */
    vsubsd  %xmm4, %xmm2, %xmm2 /* S_R F_L0 - S_L F_R0 */

    /* U_R0 - U_L0 = rho_R - rho_L */
    movsd   0(%rdx), %xmm4
    movsd   0(%rsi), %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4 /* U_R0 - U_L0 */
    vmulsd  %xmm1, %xmm0, %xmm5 /* S_R * S_L */
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vdivsd  %xmm14, %xmm2, %xmm2
    movsd   %xmm2, 0(%rdx)

    /* Component 1 */
    /* F_L1 = rho_L*u_L^2 + p_L */
    movsd   0(%rsi), %xmm2
    movsd   8(%rsi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  32(%rsi), %xmm2, %xmm2 /* F_L1 */
    vmulsd  %xmm1, %xmm2, %xmm2

    /* F_R1 = rho_R*u_R^2 + p_R */
    movsd   0(%rdx), %xmm4
    movsd   8(%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  32(%rdx), %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm2, %xmm2

    /* U_R1 - U_L1 = rho_R*u_R - rho_L*u_L */
    movsd   0(%rdx), %xmm4
    movsd   8(%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    movsd   0(%rsi), %xmm6
    movsd   8(%rsi), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4  /* wait: rho_R*u_R - rho_L*u_L */
    /* Actually line above is wrong: should just use the subtraction result */
    /* reload */
    movsd   0(%rdx), %xmm4
    movsd   8(%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    movsd   0(%rsi), %xmm6
    movsd   8(%rsi), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4  /* S_R*S_L*(U_R1-U_L1) */
    vaddsd  %xmm4, %xmm2, %xmm2
    vdivsd  %xmm14, %xmm2, %xmm2
    movsd   %xmm2, 8(%rdx)

    /* Component 2 */
    /* F_L2 = rho_L*u_L*v_L */
    movsd   0(%rsi), %xmm2
    movsd   8(%rsi), %xmm3
    movsd   16(%rsi), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2

    /* F_R2 = rho_R*u_R*v_R */
    movsd   0(%rdx), %xmm4
    movsd   8(%rdx), %xmm5
    movsd   16(%rdx), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm2, %xmm2

    /* U_R2 - U_L2 = rho_R*v_R - rho_L*v_L */
    movsd   0(%rdx), %xmm4
    movsd   16(%rdx), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    movsd   0(%rsi), %xmm6
    movsd   16(%rsi), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vdivsd  %xmm14, %xmm2, %xmm2
    movsd   %xmm2, 16(%rdx)

    /* Component 3 */
    /* F_L3 = rho_L*u_L*w_L */
    movsd   0(%rsi), %xmm2
    movsd   8(%rsi), %xmm3
    movsd   24(%rsi), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2

    /* F_R3 = rho_R*u_R*w_R */
    movsd   0(%rdx), %xmm4
    movsd   8(%rdx), %xmm5
    movsd   24(%rdx), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm2, %xmm2

    /* U_R3 - U_L3 = rho_R*w_R - rho_L*w_L */
    movsd   0(%rdx), %xmm4
    movsd   24(%rdx), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    movsd   0(%rsi), %xmm6
    movsd   24(%rsi), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vdivsd  %xmm14, %xmm2, %xmm2
    movsd   %xmm2, 24(%rdx)

    /* Component 4 */
    /* F_L4 = (E_L + p_L)*u_L */
    movsd   -32(%rbp), %xmm2   /* E_L */
    vaddsd  32(%rsi), %xmm2, %xmm2
    movsd   8(%rsi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2

    /* F_R4 = (E_R + p_R)*u_R */
    movsd   -40(%rbp), %xmm4   /* E_R */
    vaddsd  32(%rdx), %xmm4, %xmm4
    movsd   8(%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm2, %xmm2

    /* U_R4 - U_L4 = E_R - E_L */
    movsd   -40(%rbp), %xmm4   /* E_R */
    movsd   -32(%rbp), %xmm5   /* E_L */
    vsubsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm1, %xmm5 /* S_R * S_L */
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vdivsd  %xmm14, %xmm2, %xmm2
    movsd   %xmm2, 32(%rdx)
    jmp     .Lnext_face

.Luse_FR_hlle:
    /* flux = F_R */
    movq    %r15, %rax
    imulq   $5, %rbx, %rcx
    leaq    (%rax,%rcx,8), %rdx

    movsd   0(%rdx), %xmm0     /* rho_R */
    movsd   8(%rdx), %xmm1     /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 0(%rdx)

    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%rdx), %xmm0, %xmm0
    movsd   %xmm0, 8(%rdx)

    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   16(%rdx), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 16(%rdx)

    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   24(%rdx), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 24(%rdx)

    movsd   -40(%rbp), %xmm0   /* E_R */
    vaddsd  32(%rdx), %xmm0, %xmm0
    movsd   8(%rdx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lnext_face

.Lzero_flux:
    movq    %r15, %rax
    imulq   $5, %rbx, %rcx
    leaq    (%rax,%rcx,8), %rdx
    vxorps  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    vmovsd  %xmm0, 32(%rdx)
    jmp     .Lnext_face

.Lnext_face:
    incq    %rbx
    jmp     .Lface_loop

.Ldone:
    vzeroupper
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5

    .size spark_riemann, .-spark_riemann
