.globl spark_riemann

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    sub     $512, %rsp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    /* Save arguments */
    mov     %rdi, %r12           /* r12 = n */
    mov     %rsi, %r13           /* r13 = qm */
    mov     %rdx, %r14           /* r14 = qp */
    mov     %rcx, %r15           /* r15 = shock */
    mov     %r8, %rbx            /* rbx = hybrid */
    movsd   %xmm0, -8(%rbp)      /* [rbp-8] = tiny */
    mov     16(%rbp), %rax       /* rax = flux */
    mov     %rax, -16(%rbp)      /* [rbp-16] = flux pointer */
    
    /* Stack layout (relative to rbp):
       -8: tiny
       -16: flux pointer
       -24 to -31: rho_L, u_L, v_L, w_L (8 bytes each, but stored as needed)
       -32 to -40: p_L, gamma_L, re_L
       -48 to -56: rho_R, u_R, v_R, w_R
       -64 to -72: p_R, gamma_R, re_R
       -80: c_L
       -88: c_R
       -96: SL
       -104: SR
       -112: E_L
       -120: E_R
       Individual flux components and state vectors stored as needed
    */
    
    /* Loop through faces 0 to n */
    xor     %r8, %r8             /* r8 = face index f */
    
.face_loop:
    cmp     %r12, %r8
    jg      .done
    
    /* Calculate indices for left and right cells */
    mov     %r8, %r9             /* r9 = f (for qp indexing) */
    mov     %r8, %r10
    add     $1, %r10             /* r10 = f+1 (for qm indexing) */
    
    /* Load left state (qp of cell f-1, which is qp[7*f + v]) */
    mov     $7, %rax
    imul    %r9, %rax            /* rax = 7*f */
    
    movsd   (%r14,%rax,8), %xmm0  /* rho_L */
    movsd   %xmm0, -24(%rbp)
    movsd   8(%r14,%rax,8), %xmm0 /* u_L */
    movsd   %xmm0, -32(%rbp)
    movsd   16(%r14,%rax,8), %xmm0 /* v_L */
    movsd   %xmm0, -40(%rbp)
    movsd   24(%r14,%rax,8), %xmm0 /* w_L */
    movsd   %xmm0, -48(%rbp)
    movsd   32(%r14,%rax,8), %xmm0 /* p_L */
    movsd   %xmm0, -56(%rbp)
    movsd   40(%r14,%rax,8), %xmm0 /* gamma_L */
    movsd   %xmm0, -64(%rbp)
    movsd   48(%r14,%rax,8), %xmm0 /* re_L */
    movsd   %xmm0, -72(%rbp)
    
    /* Load right state (qm of cell f, which is qm[7*(f+1) + v]) */
    mov     $7, %rax
    imul    %r10, %rax           /* rax = 7*(f+1) */
    
    movsd   (%r13,%rax,8), %xmm0  /* rho_R */
    movsd   %xmm0, -80(%rbp)
    movsd   8(%r13,%rax,8), %xmm0 /* u_R */
    movsd   %xmm0, -88(%rbp)
    movsd   16(%r13,%rax,8), %xmm0 /* v_R */
    movsd   %xmm0, -96(%rbp)
    movsd   24(%r13,%rax,8), %xmm0 /* w_R */
    movsd   %xmm0, -104(%rbp)
    movsd   32(%r13,%rax,8), %xmm0 /* p_R */
    movsd   %xmm0, -112(%rbp)
    movsd   40(%r13,%rax,8), %xmm0 /* gamma_R */
    movsd   %xmm0, -120(%rbp)
    movsd   48(%r13,%rax,8), %xmm0 /* re_R */
    movsd   %xmm0, -128(%rbp)
    
    /* Check if any density or pressure is in (0, tiny) */
    movsd   -8(%rbp), %xmm7      /* xmm7 = tiny */
    xor     %ecx, %ecx           /* flag = 0 */
    
    /* Check rho_L */
    movsd   -24(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .check_rhol_done
    comisd  %xmm0, %xmm7
    jbe     .check_rhol_done
    mov     $1, %ecx
    
.check_rhol_done:
    test    %ecx, %ecx
    jnz     .write_zero_flux
    
    /* Check rho_R */
    movsd   -80(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .check_rhor_done
    comisd  %xmm0, %xmm7
    jbe     .check_rhor_done
    mov     $1, %ecx
    
.check_rhor_done:
    test    %ecx, %ecx
    jnz     .write_zero_flux
    
    /* Check p_L */
    movsd   -56(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .check_pl_done
    comisd  %xmm0, %xmm7
    jbe     .check_pl_done
    mov     $1, %ecx
    
.check_pl_done:
    test    %ecx, %ecx
    jnz     .write_zero_flux
    
    /* Check p_R */
    movsd   -112(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .check_pr_done
    comisd  %xmm0, %xmm7
    jbe     .check_pr_done
    mov     $1, %ecx
    
.check_pr_done:
    test    %ecx, %ecx
    jz      .compute_speeds
    
.write_zero_flux:
    /* Write zero flux for this face */
    mov     -16(%rbp), %rax
    mov     $5, %rcx
    imul    %r8, %rcx
    
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rax,%rcx,8)
    movsd   %xmm0, 8(%rax,%rcx,8)
    movsd   %xmm0, 16(%rax,%rcx,8)
    movsd   %xmm0, 24(%rax,%rcx,8)
    movsd   %xmm0, 32(%rax,%rcx,8)
    
    jmp     .next_face
    
.compute_speeds:
    /* Compute c_L = sqrt(gamma_L * p_L / rho_L) */
    movsd   -64(%rbp), %xmm0     /* gamma_L */
    movsd   -56(%rbp), %xmm1     /* p_L */
    mulsd   %xmm1, %xmm0
    movsd   -24(%rbp), %xmm1     /* rho_L */
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -136(%rbp)    /* [rbp-136] = c_L */
    
    /* Compute c_R = sqrt(gamma_R * p_R / rho_R) */
    movsd   -120(%rbp), %xmm0    /* gamma_R */
    movsd   -112(%rbp), %xmm1    /* p_R */
    mulsd   %xmm1, %xmm0
    movsd   -80(%rbp), %xmm1     /* rho_R */
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -144(%rbp)    /* [rbp-144] = c_R */
    
    /* Compute SL = min(u_L - c_L, u_R - c_R) */
    movsd   -32(%rbp), %xmm0     /* u_L */
    movsd   -136(%rbp), %xmm1    /* c_L */
    subsd   %xmm1, %xmm0
    
    movsd   -88(%rbp), %xmm1     /* u_R */
    movsd   -144(%rbp), %xmm2    /* c_R */
    subsd   %xmm2, %xmm1
    
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -152(%rbp)    /* [rbp-152] = SL */
    
    /* Compute SR = max(u_L + c_L, u_R + c_R) */
    movsd   -32(%rbp), %xmm0     /* u_L */
    movsd   -136(%rbp), %xmm1    /* c_L */
    addsd   %xmm1, %xmm0
    
    movsd   -88(%rbp), %xmm1     /* u_R */
    movsd   -144(%rbp), %xmm2    /* c_R */
    addsd   %xmm2, %xmm1
    
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -160(%rbp)    /* [rbp-160] = SR */
    
    /* Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L */
    movsd   -32(%rbp), %xmm0     /* u_L */
    mulsd   %xmm0, %xmm0         /* u_L^2 */
    movsd   -40(%rbp), %xmm1     /* v_L */
    mulsd   %xmm1, %xmm1         /* v_L^2 */
    addsd   %xmm1, %xmm0
    movsd   -48(%rbp), %xmm1     /* w_L */
    mulsd   %xmm1, %xmm1         /* w_L^2 */
    addsd   %xmm1, %xmm0
    
    movsd   -24(%rbp), %xmm1     /* rho_L */
    mulsd   %xmm1, %xmm0
    
    mov     $0x3fe0000000000000, %rax  /* 0.5 as double bits */
    movq    %rax, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -72(%rbp), %xmm1     /* re_L */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -168(%rbp)    /* [rbp-168] = E_L */
    
    /* Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R */
    movsd   -88(%rbp), %xmm0     /* u_R */
    mulsd   %xmm0, %xmm0         /* u_R^2 */
    movsd   -96(%rbp), %xmm1     /* v_R */
    mulsd   %xmm1, %xmm1         /* v_R^2 */
    addsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1    /* w_R */
    mulsd   %xmm1, %xmm1         /* w_R^2 */
    addsd   %xmm1, %xmm0
    
    movsd   -80(%rbp), %xmm1     /* rho_R */
    mulsd   %xmm1, %xmm0
    mov     $0x3fe0000000000000, %rax  /* 0.5 as double bits */
    movq    %rax, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -128(%rbp), %xmm1    /* re_R */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -176(%rbp)    /* [rbp-176] = E_R */
    
    /* Decide which solver to use */
    test    %rbx, %rbx
    jz      .use_hllc
    
    /* Check shock condition for HLLE */
    mov     %r9, %rax            /* rax = f */
    mov     (%r15,%rax,8), %rcx   /* shock[f] */
    test    %rcx, %rcx
    jnz     .use_hlle
    
    mov     %r10, %rax           /* rax = f+1 */
    mov     (%r15,%rax,8), %rcx   /* shock[f+1] */
    test    %rcx, %rcx
    jz      .use_hllc
    
.use_hlle:
    /* HLLE scheme */
    movsd   -152(%rbp), %xmm0    /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .hlle_check_sr
    
    /* SL >= 0: F <- F_L */
    jmp     .compute_fl
    
.hlle_check_sr:
    movsd   -160(%rbp), %xmm0    /* SR */
    xorpd   %xmm1, %xmm1
    comisd  %xmm0, %xmm1
    jbe     .hlle_average
    
    /* SR <= 0: F <- F_R */
    jmp     .compute_fr
    
.hlle_average:
    /* F <- (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    
    /* Compute F_L and F_R first */
    /* Store F_L at -184,-192,-200,-208,-216 */
    /* Store F_R at -224,-232,-240,-248,-256 */
    /* Store U_L at -264,-272,-280,-288,-296 */
    /* Store U_R at -304,-312,-320,-328,-336 */
    
    /* Compute F_L */
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0         /* F_L[0] = rho_L*u_L */
    movsd   %xmm0, -184(%rbp)
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2         /* u_L^2 */
    mulsd   %xmm0, %xmm2
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm2         /* F_L[1] */
    movsd   %xmm2, -192(%rbp)
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0
    movsd   -40(%rbp), %xmm1     /* v_L */
    mulsd   %xmm0, %xmm1         /* F_L[2] */
    movsd   %xmm1, -200(%rbp)
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0
    movsd   -48(%rbp), %xmm1     /* w_L */
    mulsd   %xmm0, %xmm1         /* F_L[3] */
    movsd   %xmm1, -208(%rbp)
    
    movsd   -168(%rbp), %xmm0    /* E_L */
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm0         /* E_L + p_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0         /* F_L[4] */
    movsd   %xmm0, -216(%rbp)
    
    /* Compute F_R */
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0         /* F_R[0] = rho_R*u_R */
    movsd   %xmm0, -224(%rbp)
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2         /* u_R^2 */
    mulsd   %xmm0, %xmm2
    movsd   -112(%rbp), %xmm1    /* p_R */
    addsd   %xmm1, %xmm2         /* F_R[1] */
    movsd   %xmm2, -232(%rbp)
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm1     /* v_R */
    mulsd   %xmm0, %xmm1         /* F_R[2] */
    movsd   %xmm1, -240(%rbp)
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1    /* w_R */
    mulsd   %xmm0, %xmm1         /* F_R[3] */
    movsd   %xmm1, -248(%rbp)
    
    movsd   -176(%rbp), %xmm0    /* E_R */
    movsd   -112(%rbp), %xmm1    /* p_R */
    addsd   %xmm1, %xmm0         /* E_R + p_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0         /* F_R[4] */
    movsd   %xmm0, -256(%rbp)
    
    /* Compute U_L */
    movsd   -24(%rbp), %xmm0     /* U_L[0] = rho_L */
    movsd   %xmm0, -264(%rbp)
    
    movsd   -24(%rbp), %xmm0
    movsd   -32(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_L[1] = rho_L*u_L */
    movsd   %xmm0, -272(%rbp)
    
    movsd   -24(%rbp), %xmm0
    movsd   -40(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_L[2] = rho_L*v_L */
    movsd   %xmm0, -280(%rbp)
    
    movsd   -24(%rbp), %xmm0
    movsd   -48(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_L[3] = rho_L*w_L */
    movsd   %xmm0, -288(%rbp)
    
    movsd   -168(%rbp), %xmm0    /* U_L[4] = E_L */
    movsd   %xmm0, -296(%rbp)
    
    /* Compute U_R */
    movsd   -80(%rbp), %xmm0     /* U_R[0] = rho_R */
    movsd   %xmm0, -304(%rbp)
    
    movsd   -80(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_R[1] = rho_R*u_R */
    movsd   %xmm0, -312(%rbp)
    
    movsd   -80(%rbp), %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_R[2] = rho_R*v_R */
    movsd   %xmm0, -320(%rbp)
    
    movsd   -80(%rbp), %xmm0
    movsd   -104(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_R[3] = rho_R*w_R */
    movsd   %xmm0, -328(%rbp)
    
    movsd   -176(%rbp), %xmm0    /* U_R[4] = E_R */
    movsd   %xmm0, -336(%rbp)
    
    /* Compute SR - SL */
    movsd   -160(%rbp), %xmm0    /* SR */
    movsd   -152(%rbp), %xmm1    /* SL */
    subsd   %xmm1, %xmm0         /* SR - SL */
    movsd   %xmm0, -344(%rbp)    /* [rbp-344] = SR - SL */
    
    /* Write flux */
    mov     -16(%rbp), %rax
    mov     $5, %rcx
    imul    %r8, %rcx
    
    xor     %r11, %r11           /* component counter */
    
.hlle_component_loop:
    cmp     $5, %r11
    jge     .next_face
    
    /* Get offsets for F_L, F_R, U_L, U_R */
    mov     %r11, %r10
    imul    $8, %r10             /* r10 = component * 8 */
    
    /* Load F_L[i] and F_R[i] */
    movsd   -184(%rbp,%r10), %xmm0  /* F_L[i] */
    movsd   -224(%rbp,%r10), %xmm1  /* F_R[i] */
    movsd   -264(%rbp,%r10), %xmm2  /* U_L[i] */
    movsd   -304(%rbp,%r10), %xmm3  /* U_R[i] */
    
    /* Compute: (SR*F_L[i] - SL*F_R[i] + SR*SL*(U_R[i] - U_L[i])) / (SR - SL) */
    movsd   -160(%rbp), %xmm4    /* SR */
    movsd   %xmm4, %xmm5
    mulsd   %xmm0, %xmm5         /* SR * F_L[i] */
    
    movsd   -152(%rbp), %xmm4    /* SL */
    movsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6         /* SL * F_R[i] */
    
    subsd   %xmm6, %xmm5         /* SR*F_L[i] - SL*F_R[i] */
    
    movsd   -160(%rbp), %xmm4    /* SR */
    movsd   -152(%rbp), %xmm6    /* SL */
    mulsd   %xmm6, %xmm4         /* SR*SL */
    
    subsd   %xmm2, %xmm3         /* U_R[i] - U_L[i] */
    mulsd   %xmm3, %xmm4         /* SR*SL*(U_R[i] - U_L[i]) */
    
    addsd   %xmm4, %xmm5         /* Result before division */
    
    movsd   -344(%rbp), %xmm4    /* SR - SL */
    divsd   %xmm4, %xmm5
    
    movsd   %xmm5, (%rax,%rcx,8)
    add     $8, %rcx
    inc     %r11
    jmp     .hlle_component_loop
    
.use_hllc:
    /* HLLC scheme */
    movsd   -152(%rbp), %xmm0    /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jl      .hllc_check_negative
    
    /* SL >= 0: F <- F_L */
    jmp     .compute_fl
    
.hllc_check_negative:
    movsd   -160(%rbp), %xmm0    /* SR */
    xorpd   %xmm1, %xmm1
    comisd  %xmm0, %xmm1
    jbe     .hllc_compute_star
    
    /* SR < 0: F <- F_R */
    jmp     .compute_fr
    
.hllc_compute_star:
    /* Compute HLLC star state */
    /* qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L)) */
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    movsd   -160(%rbp), %xmm2    /* SR */
    movsd   %xmm2, %xmm3
    subsd   %xmm1, %xmm3         /* SR - u_R */
    movsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm4         /* rho_R*u_R */
    mulsd   %xmm3, %xmm4         /* rho_R*u_R*(SR - u_R) */
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    movsd   -152(%rbp), %xmm2    /* SL */
    movsd   %xmm2, %xmm3
    subsd   %xmm1, %xmm3         /* SL - u_L */
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5         /* rho_L*u_L */
    mulsd   %xmm3, %xmm5         /* rho_L*u_L*(SL - u_L) */
    
    subsd   %xmm5, %xmm4         /* rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) */
    movsd   -56(%rbp), %xmm0     /* p_L */
    addsd   %xmm0, %xmm4
    movsd   -112(%rbp), %xmm0    /* p_R */
    subsd   %xmm0, %xmm4         /* numerator */
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -160(%rbp), %xmm1    /* SR */
    movsd   -88(%rbp), %xmm2     /* u_R */
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3         /* SR - u_R */
    mulsd   %xmm3, %xmm0         /* rho_R*(SR - u_R) */
    
    movsd   -24(%rbp), %xmm1     /* rho_L */
    movsd   -152(%rbp), %xmm2    /* SL */
    movsd   -32(%rbp), %xmm3     /* u_L */
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5         /* SL - u_L */
    mulsd   %xmm5, %xmm1         /* rho_L*(SL - u_L) */
    
    subsd   %xmm1, %xmm0         /* denominator */
    
    divsd   %xmm0, %xmm4
    movsd   %xmm4, -184(%rbp)    /* [rbp-184] = qs */
    
    /* ps = rho_L*(SL - u_L)*(qs - u_L) + p_L */
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -152(%rbp), %xmm1    /* SL */
    movsd   -32(%rbp), %xmm2     /* u_L */
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3         /* SL - u_L */
    mulsd   %xmm3, %xmm0         /* rho_L*(SL - u_L) */
    
    movsd   -184(%rbp), %xmm1    /* qs */
    movsd   -32(%rbp), %xmm2     /* u_L */
    subsd   %xmm2, %xmm1         /* qs - u_L */
    mulsd   %xmm1, %xmm0         /* rho_L*(SL - u_L)*(qs - u_L) */
    
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm0         /* ps */
    movsd   %xmm0, -192(%rbp)    /* [rbp-192] = ps */
    
    /* Determine which side to use */
    movsd   -184(%rbp), %xmm0    /* qs */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jle     .hllc_check_sr_side
    
    /* qs >= 0: use left side */
    mov     $0, %r11             /* flag for left side */
    movsd   -152(%rbp), %xmm0    /* SL */
    movsd   %xmm0, -200(%rbp)    /* S = SL */
    jmp     .hllc_star_state
    
.hllc_check_sr_side:
    movsd   -160(%rbp), %xmm0    /* SR */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .hllc_use_right
    
    /* SR >= 0: use right side */
    mov     $1, %r11             /* flag for right side */
    movsd   -160(%rbp), %xmm0    /* SR */
    movsd   %xmm0, -200(%rbp)    /* S = SR */
    jmp     .hllc_star_state
    
.hllc_use_right:
    /* SR < 0: F <- F_R, done */
    jmp     .compute_fr
    
.hllc_star_state:
    /* d = S - qs */
    movsd   -200(%rbp), %xmm0    /* S */
    movsd   -184(%rbp), %xmm1    /* qs */
    subsd   %xmm1, %xmm0         /* d = S - qs */
    movsd   %xmm0, -208(%rbp)    /* [rbp-208] = d */
    
    /* Build Us and compute flux */
    test    %r11, %r11
    jz      .hllc_left_side
    
    /* Right side */
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -160(%rbp), %xmm1    /* SR */
    movsd   -88(%rbp), %xmm2     /* u_R */
    subsd   %xmm2, %xmm1         /* SR - u_R */
    mulsd   %xmm1, %xmm0         /* rho_R*(SR - u_R) */
    
    movsd   -208(%rbp), %xmm1    /* d */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)    /* Us[0] */
    
    movsd   %xmm0, %xmm1
    movsd   -184(%rbp), %xmm2    /* qs */
    mulsd   %xmm2, %xmm1         /* Us[0] * qs */
    movsd   %xmm1, -224(%rbp)    /* Us[1] */
    
    movsd   -216(%rbp), %xmm0
    movsd   -96(%rbp), %xmm1     /* v_R */
    mulsd   %xmm1, %xmm0         /* Us[0] * v_R */
    movsd   %xmm0, -232(%rbp)    /* Us[2] */
    
    movsd   -216(%rbp), %xmm0
    movsd   -104(%rbp), %xmm1    /* w_R */
    mulsd   %xmm1, %xmm0         /* Us[0] * w_R */
    movsd   %xmm0, -240(%rbp)    /* Us[3] */
    
    movsd   -176(%rbp), %xmm0    /* E_R */
    movsd   -160(%rbp), %xmm1    /* SR */
    movsd   -88(%rbp), %xmm2     /* u_R */
    subsd   %xmm2, %xmm1         /* SR - u_R */
    mulsd   %xmm1, %xmm0         /* E_R*(SR - u_R) */
    movsd   -208(%rbp), %xmm1    /* d */
    divsd   %xmm1, %xmm0
    
    movsd   -192(%rbp), %xmm1    /* ps */
    movsd   -184(%rbp), %xmm2    /* qs */
    mulsd   %xmm2, %xmm1         /* ps*qs */
    movsd   -112(%rbp), %xmm2    /* p_R */
    movsd   -88(%rbp), %xmm3     /* u_R */
    mulsd   %xmm3, %xmm2         /* p_R*u_R */
    subsd   %xmm2, %xmm1         /* ps*qs - p_R*u_R */
    movsd   -208(%rbp), %xmm2    /* d */
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -248(%rbp)    /* Us[4] */
    
    jmp     .hllc_compute_flux_rhs
    
.hllc_left_side:
    /* Left side */
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -152(%rbp), %xmm1    /* SL */
    movsd   -32(%rbp), %xmm2     /* u_L */
    subsd   %xmm2, %xmm1         /* SL - u_L */
    mulsd   %xmm1, %xmm0         /* rho_L*(SL - u_L) */
    
    movsd   -208(%rbp), %xmm1    /* d */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)    /* Us[0] */
    
    movsd   %xmm0, %xmm1
    movsd   -184(%rbp), %xmm2    /* qs */
    mulsd   %xmm2, %xmm1         /* Us[0] * qs */
    movsd   %xmm1, -224(%rbp)    /* Us[1] */
    
    movsd   -216(%rbp), %xmm0
    movsd   -40(%rbp), %xmm1     /* v_L */
    mulsd   %xmm1, %xmm0         /* Us[0] * v_L */
    movsd   %xmm0, -232(%rbp)    /* Us[2] */
    
    movsd   -216(%rbp), %xmm0
    movsd   -48(%rbp), %xmm1     /* w_L */
    mulsd   %xmm1, %xmm0         /* Us[0] * w_L */
    movsd   %xmm0, -240(%rbp)    /* Us[3] */
    
    movsd   -168(%rbp), %xmm0    /* E_L */
    movsd   -152(%rbp), %xmm1    /* SL */
    movsd   -32(%rbp), %xmm2     /* u_L */
    subsd   %xmm2, %xmm1         /* SL - u_L */
    mulsd   %xmm1, %xmm0         /* E_L*(SL - u_L) */
    movsd   -208(%rbp), %xmm1    /* d */
    divsd   %xmm1, %xmm0
    
    movsd   -192(%rbp), %xmm1    /* ps */
    movsd   -184(%rbp), %xmm2    /* qs */
    mulsd   %xmm2, %xmm1         /* ps*qs */
    movsd   -56(%rbp), %xmm2     /* p_L */
    movsd   -32(%rbp), %xmm3     /* u_L */
    mulsd   %xmm3, %xmm2         /* p_L*u_L */
    subsd   %xmm2, %xmm1         /* ps*qs - p_L*u_L */
    movsd   -208(%rbp), %xmm2    /* d */
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -248(%rbp)    /* Us[4] */
    
.hllc_compute_flux_lhs:
    /* F = F_K + S*(Us - U_K) */
    /* For left side, compute F_L first */
    
    /* Compute F_L */
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0         /* F_L[0] = rho_L*u_L */
    movsd   %xmm0, -256(%rbp)
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2         /* u_L^2 */
    mulsd   %xmm0, %xmm2
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm2         /* F_L[1] */
    movsd   %xmm2, -264(%rbp)
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0
    movsd   -40(%rbp), %xmm1     /* v_L */
    mulsd   %xmm0, %xmm1         /* F_L[2] */
    movsd   %xmm1, -272(%rbp)
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0
    movsd   -48(%rbp), %xmm1     /* w_L */
    mulsd   %xmm0, %xmm1         /* F_L[3] */
    movsd   %xmm1, -280(%rbp)
    
    movsd   -168(%rbp), %xmm0    /* E_L */
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm0         /* E_L + p_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0         /* F_L[4] */
    movsd   %xmm0, -288(%rbp)
    
    /* Compute U_L */
    movsd   -24(%rbp), %xmm0     /* U_L[0] = rho_L */
    movsd   %xmm0, -296(%rbp)
    
    movsd   -24(%rbp), %xmm0
    movsd   -32(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_L[1] = rho_L*u_L */
    movsd   %xmm0, -304(%rbp)
    
    movsd   -24(%rbp), %xmm0
    movsd   -40(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_L[2] = rho_L*v_L */
    movsd   %xmm0, -312(%rbp)
    
    movsd   -24(%rbp), %xmm0
    movsd   -48(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_L[3] = rho_L*w_L */
    movsd   %xmm0, -320(%rbp)
    
    movsd   -168(%rbp), %xmm0    /* U_L[4] = E_L */
    movsd   %xmm0, -328(%rbp)
    
    /* Write flux */
    mov     -16(%rbp), %rax
    mov     $5, %rcx
    imul    %r8, %rcx
    
    xor     %r11, %r11           /* component counter */
    
.hllc_flux_loop_lhs:
    cmp     $5, %r11
    jge     .next_face
    
    mov     %r11, %r10
    imul    $8, %r10             /* r10 = component * 8 */
    
    movsd   -256(%rbp,%r10), %xmm0  /* F_K[i] */
    movsd   -200(%rbp), %xmm1    /* S */
    movsd   -216(%rbp,%r10), %xmm2  /* Us[i] */
    movsd   -296(%rbp,%r10), %xmm3  /* U_K[i] */
    
    subsd   %xmm3, %xmm2         /* Us[i] - U_K[i] */
    mulsd   %xmm1, %xmm2         /* S * (Us[i] - U_K[i]) */
    addsd   %xmm2, %xmm0         /* F_K[i] + S * (Us[i] - U_K[i]) */
    
    movsd   %xmm0, (%rax,%rcx,8)
    add     $8, %rcx
    inc     %r11
    jmp     .hllc_flux_loop_lhs
    
.hllc_compute_flux_rhs:
    /* For right side, compute F_R first */
    
    /* Compute F_R */
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0         /* F_R[0] = rho_R*u_R */
    movsd   %xmm0, -256(%rbp)
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2         /* u_R^2 */
    mulsd   %xmm0, %xmm2
    movsd   -112(%rbp), %xmm1    /* p_R */
    addsd   %xmm1, %xmm2         /* F_R[1] */
    movsd   %xmm2, -264(%rbp)
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm1     /* v_R */
    mulsd   %xmm0, %xmm1         /* F_R[2] */
    movsd   %xmm1, -272(%rbp)
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1    /* w_R */
    mulsd   %xmm0, %xmm1         /* F_R[3] */
    movsd   %xmm1, -280(%rbp)
    
    movsd   -176(%rbp), %xmm0    /* E_R */
    movsd   -112(%rbp), %xmm1    /* p_R */
    addsd   %xmm1, %xmm0         /* E_R + p_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0         /* F_R[4] */
    movsd   %xmm0, -288(%rbp)
    
    /* Compute U_R */
    movsd   -80(%rbp), %xmm0     /* U_R[0] = rho_R */
    movsd   %xmm0, -296(%rbp)
    
    movsd   -80(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_R[1] = rho_R*u_R */
    movsd   %xmm0, -304(%rbp)
    
    movsd   -80(%rbp), %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_R[2] = rho_R*v_R */
    movsd   %xmm0, -312(%rbp)
    
    movsd   -80(%rbp), %xmm0
    movsd   -104(%rbp), %xmm1
    mulsd   %xmm1, %xmm0         /* U_R[3] = rho_R*w_R */
    movsd   %xmm0, -320(%rbp)
    
    movsd   -176(%rbp), %xmm0    /* U_R[4] = E_R */
    movsd   %xmm0, -328(%rbp)
    
    /* Write flux */
    mov     -16(%rbp), %rax
    mov     $5, %rcx
    imul    %r8, %rcx
    
    xor     %r11, %r11           /* component counter */
    
.hllc_flux_loop_rhs:
    cmp     $5, %r11
    jge     .next_face
    
    mov     %r11, %r10
    imul    $8, %r10             /* r10 = component * 8 */
    
    movsd   -256(%rbp,%r10), %xmm0  /* F_K[i] */
    movsd   -200(%rbp), %xmm1    /* S */
    movsd   -216(%rbp,%r10), %xmm2  /* Us[i] */
    movsd   -296(%rbp,%r10), %xmm3  /* U_K[i] */
    
    subsd   %xmm3, %xmm2         /* Us[i] - U_K[i] */
    mulsd   %xmm1, %xmm2         /* S * (Us[i] - U_K[i]) */
    addsd   %xmm2, %xmm0         /* F_K[i] + S * (Us[i] - U_K[i]) */
    
    movsd   %xmm0, (%rax,%rcx,8)
    add     $8, %rcx
    inc     %r11
    jmp     .hllc_flux_loop_rhs
    
.compute_fl:
    /* F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L) */
    mov     -16(%rbp), %rax
    mov     $5, %rcx
    imul    %r8, %rcx
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0         /* F_L[0] = rho_L*u_L */
    movsd   %xmm0, (%rax,%rcx,8)
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2         /* u_L^2 */
    mulsd   %xmm0, %xmm2
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm2         /* F_L[1] = rho_L*u_L^2 + p_L */
    movsd   %xmm2, 8(%rax,%rcx,8)
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0
    movsd   -40(%rbp), %xmm1     /* v_L */
    mulsd   %xmm0, %xmm1         /* F_L[2] = rho_L*u_L*v_L */
    movsd   %xmm1, 16(%rax,%rcx,8)
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0
    movsd   -48(%rbp), %xmm1     /* w_L */
    mulsd   %xmm0, %xmm1         /* F_L[3] = rho_L*u_L*w_L */
    movsd   %xmm1, 24(%rax,%rcx,8)
    
    movsd   -168(%rbp), %xmm0    /* E_L */
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm0         /* E_L + p_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0         /* F_L[4] = (E_L + p_L)*u_L */
    movsd   %xmm0, 32(%rax,%rcx,8)
    
    jmp     .next_face
    
.compute_fr:
    /* F_R = (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R + p_R)*u_R) */
    mov     -16(%rbp), %rax
    mov     $5, %rcx
    imul    %r8, %rcx
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0         /* F_R[0] = rho_R*u_R */
    movsd   %xmm0, (%rax,%rcx,8)
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2         /* u_R^2 */
    mulsd   %xmm0, %xmm2
    movsd   -112(%rbp), %xmm1    /* p_R */
    addsd   %xmm1, %xmm2         /* F_R[1] = rho_R*u_R^2 + p_R */
    movsd   %xmm2, 8(%rax,%rcx,8)
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm1     /* v_R */
    mulsd   %xmm0, %xmm1         /* F_R[2] = rho_R*u_R*v_R */
    movsd   %xmm1, 16(%rax,%rcx,8)
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1    /* w_R */
    mulsd   %xmm0, %xmm1         /* F_R[3] = rho_R*u_R*w_R */
    movsd   %xmm1, 24(%rax,%rcx,8)
    
    movsd   -176(%rbp), %xmm0    /* E_R */
    movsd   -112(%rbp), %xmm1    /* p_R */
    addsd   %xmm1, %xmm0         /* E_R + p_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0         /* F_R[4] = (E_R + p_R)*u_R */
    movsd   %xmm0, 32(%rax,%rcx,8)
    
.next_face:
    inc     %r8
    jmp     .face_loop
    
.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret
