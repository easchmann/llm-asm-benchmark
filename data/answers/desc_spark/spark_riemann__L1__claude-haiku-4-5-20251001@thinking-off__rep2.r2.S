.globl spark_riemann

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    sub     $256, %rsp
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
       -24 to -95: temporary state variables and computed values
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
    movsd   8(%r14,%rax,8), %xmm1 /* u_L */
    movsd   16(%r14,%rax,8), %xmm2 /* v_L */
    movsd   24(%r14,%rax,8), %xmm3 /* w_L */
    movsd   32(%r14,%rax,8), %xmm4 /* p_L */
    movsd   40(%r14,%rax,8), %xmm5 /* gamma_L */
    movsd   48(%r14,%rax,8), %xmm6 /* re_L */
    
    movsd   %xmm0, -24(%rbp)     /* [rbp-24] = rho_L */
    movsd   %xmm1, -32(%rbp)     /* [rbp-32] = u_L */
    movsd   %xmm2, -40(%rbp)     /* [rbp-40] = v_L */
    movsd   %xmm3, -48(%rbp)     /* [rbp-48] = w_L */
    movsd   %xmm4, -56(%rbp)     /* [rbp-56] = p_L */
    movsd   %xmm5, -64(%rbp)     /* [rbp-64] = gamma_L */
    movsd   %xmm6, -72(%rbp)     /* [rbp-72] = re_L */
    
    /* Load right state (qm of cell f, which is qm[7*(f+1) + v]) */
    mov     $7, %rax
    imul    %r10, %rax           /* rax = 7*(f+1) */
    
    movsd   (%r13,%rax,8), %xmm0  /* rho_R */
    movsd   8(%r13,%rax,8), %xmm1 /* u_R */
    movsd   16(%r13,%rax,8), %xmm2 /* v_R */
    movsd   24(%r13,%rax,8), %xmm3 /* w_R */
    movsd   32(%r13,%rax,8), %xmm4 /* p_R */
    movsd   40(%r13,%rax,8), %xmm5 /* gamma_R */
    movsd   48(%r13,%rax,8), %xmm6 /* re_R */
    
    movsd   %xmm0, -80(%rbp)     /* [rbp-80] = rho_R */
    movsd   %xmm1, -88(%rbp)     /* [rbp-88] = u_R */
    movsd   %xmm2, -96(%rbp)     /* [rbp-96] = v_R */
    movsd   %xmm3, -104(%rbp)    /* [rbp-104] = w_R */
    movsd   %xmm4, -112(%rbp)    /* [rbp-112] = p_R */
    movsd   %xmm5, -120(%rbp)    /* [rbp-120] = gamma_R */
    movsd   %xmm6, -128(%rbp)    /* [rbp-128] = re_R */
    
    /* Check if any density or pressure is in (0, tiny) */
    movsd   -8(%rbp), %xmm7      /* xmm7 = tiny */
    xor     %ecx, %ecx           /* flag = 0 */
    
    /* Check rho_L */
    movsd   -24(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .check_rhor_tiny
    comisd  %xmm0, %xmm7
    jbe     .check_rhor_tiny
    mov     $1, %ecx
    jmp     .write_zero_flux
    
.check_rhor_tiny:
    movsd   -80(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .check_pl_tiny
    comisd  %xmm0, %xmm7
    jbe     .check_pl_tiny
    mov     $1, %ecx
    jmp     .write_zero_flux
    
.check_pl_tiny:
    movsd   -56(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .check_pr_tiny
    comisd  %xmm0, %xmm7
    jbe     .check_pr_tiny
    mov     $1, %ecx
    jmp     .write_zero_flux
    
.check_pr_tiny:
    movsd   -112(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .compute_speeds
    comisd  %xmm0, %xmm7
    jbe     .compute_speeds
    mov     $1, %ecx
    
.write_zero_flux:
    test    %ecx, %ecx
    jz      .compute_speeds
    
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
    movsd   -8(%rbp), %xmm1      /* load tiny */
    movsd   -8(%rbp), %xmm1
    movsd   -8(%rbp), %xmm1
    /* Create 0.5 by dividing 1.0 by 2.0 */
    movsd   -8(%rbp), %xmm2
    addsd   %xmm2, %xmm2         /* 2.0 * tiny */
    movsd   -56(%rbp), %xmm1     /* use p_L as temporary */
    xorpd   %xmm1, %xmm1
    movsd   $1.0, %xmm1
    mov     $0x3fe0000000000000, %rax  /* 0.5 as double */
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
    mov     $0x3fe0000000000000, %rax  /* 0.5 as double */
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
    /* Compute and store F_L, F_R, U_L, U_R first */
    
    /* U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   %xmm0, -184(%rbp)    /* U_L[0] */
    
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -192(%rbp)    /* U_L[1] */
    
    movsd   -40(%rbp), %xmm1     /* v_L */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -200(%rbp)    /* U_L[2] */
    
    movsd   -48(%rbp), %xmm1     /* w_L */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -208(%rbp)    /* U_L[3] */
    
    movsd   -168(%rbp), %xmm1    /* E_L */
    movsd   %xmm1, -216(%rbp)    /* U_L[4] */
    
    /* U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R) */
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   %xmm0, -224(%rbp)    /* U_R[0] */
    
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -232(%rbp)    /* U_R[1] */
    
    movsd   -96(%rbp), %xmm1     /* v_R */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -240(%rbp)    /* U_R[2] */
    
    movsd   -104(%rbp), %xmm1    /* w_R */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -248(%rbp)    /* U_R[3] */
    
    movsd   -176(%rbp), %xmm1    /* E_R */
    movsd   %xmm1, -256(%rbp)    /* U_R[4] */
    
    /* Compute F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L) */
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0         /* F_L[0] = rho_L*u_L */
    movsd   %xmm0, -184(%rbp)    /* temp store F_L[0] */
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2         /* u_L^2 */
    mulsd   %xmm0, %xmm2
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm2         /* F_L[1] = rho_L*u_L^2 + p_L */
    movsd   %xmm2, -192(%rbp)    /* temp store F_L[1] */
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0
    movsd   -40(%rbp), %xmm1     /* v_L */
    mulsd   %xmm0, %xmm1         /* F_L[2] = rho_L*u_L*v_L */
    movsd   %xmm1, -200(%rbp)    /* temp store F_L[2] */
    
    movsd   -24(%rbp), %xmm0     /* rho_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0
    movsd   -48(%rbp), %xmm1     /* w_L */
    mulsd   %xmm0, %xmm1         /* F_L[3] = rho_L*u_L*w_L */
    movsd   %xmm1, -208(%rbp)    /* temp store F_L[3] */
    
    movsd   -168(%rbp), %xmm0    /* E_L */
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm0         /* E_L + p_L */
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0         /* F_L[4] = (E_L + p_L)*u_L */
    movsd   %xmm0, -216(%rbp)    /* temp store F_L[4] */
    
    /* Compute F_R */
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0         /* F_R[0] = rho_R*u_R */
    movsd   %xmm0, -224(%rbp)    /* temp store F_R[0] */
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2         /* u_R^2 */
    mulsd   %xmm0, %xmm2
    movsd   -112(%rbp), %xmm1    /* p_R */
    addsd   %xmm1, %xmm2         /* F_R[1] = rho_R*u_R^2 + p_R */
    movsd   %xmm2, -232(%rbp)    /* temp store F_R[1] */
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm1     /* v_R */
    mulsd   %xmm0, %xmm1         /* F_R[2] = rho_R*u_R*v_R */
    movsd   %xmm1, -240(%rbp)    /* temp store F_R[2] */
    
    movsd   -80(%rbp), %xmm0     /* rho_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1    /* w_R */
    mulsd   %xmm0, %xmm1         /* F_R[3] = rho_R*u_R*w_R */
    movsd   %xmm1, -248(%rbp)    /* temp store F_R[3] */
    
    movsd   -176(%rbp), %xmm0    /* E_R */
    movsd   -112(%rbp), %xmm1    /* p_R */
    addsd   %xmm1, %xmm0         /* E_R + p_R */
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0         /* F_R[4] = (E_R + p_R)*u_R */
    movsd   %xmm0, -256(%rbp)    /* temp store F_R[4] */
    
    /* Compute HLLE flux: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    movsd   -160(%rbp), %xmm7    /* SR */
    movsd   -152(%rbp), %xmm6    /* SL */
    subsd   %xmm6, %xmm7         /* SR - SL */
    
    mov     -16(%rbp), %rax      /* flux pointer */
    mov     $5, %rcx
    imul    %r8, %rcx            /* rcx = 5*f */
    
    /* Compute each flux component */
    xor     %r11, %r11           /* component counter */
    
.hlle_component_loop:
    cmp     $5, %r11
    jge     .next_face
    
    movsd   -160(%rbp), %xmm0    /* SR */
    mov     %r11, %r11d
    mov     %r11d, %eax
    imul    $8, %eax
    movsd   -184(%rbp,%rax), %xmm1 /* F_L[component] */
    mulsd   %xmm1, %xmm0
    
    movsd   -152(%rbp), %xmm1    /* SL */
    mov     %r11d, %eax
    imul    $8, %eax
    movsd   -224(%rbp,%rax), %xmm2 /* F_R[component] */
    mulsd   %xmm2, %xmm1
    
    subsd   %xmm1, %xmm0
    
    movsd   -160(%rbp), %xmm1    /* SR */
    movsd   -152(%rbp), %xmm2    /* SL */
    mulsd   %xmm2, %xmm1         /* SR * SL */
    
    mov     %r11d, %eax
    imul    $8, %eax
    movsd   -224(%rbp,%rax), %xmm2 /* U_R[component] */
    movsd   -184(%rbp,%rax), %xmm3 /* U_L[component] */
    subsd   %xmm3, %xmm2         /* U_R[component] - U_L[component] */
    mulsd   %xmm2, %xmm1
    
    addsd   %xmm1, %xmm0
    
    divsd   %xmm7, %xmm0
    
    mov     -16(%rbp), %rax
    mov     %r11d, %eax
    imul    $8, %eax
    movsd   %xmm0, (%rax,%rcx,8)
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
    
    movsd   %xmm0, %xmm0
    movsd   -184(%rbp), %xmm1    /* qs */
    mulsd   %xmm1, %xmm0         /* Us[0] * qs */
    movsd   %xmm0, -224(%rbp)    /* Us[1] */
    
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
    
    jmp     .hllc_compute_flux
    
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
    
    movsd   %xmm0, %xmm0
    movsd   -184(%rbp), %xmm1    /* qs */
    mulsd   %xmm1, %xmm0         /* Us[0] * qs */
    movsd   %xmm0, -224(%rbp)    /* Us[1] */
    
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
    
.hllc_compute_flux:
    /* F = F_K + S*(Us - U_K) */
    /* First compute F_K and U_K */
    
    test    %r11, %r11
    jz      .hllc_fl_uk
    
    /* Use right side: F_R and U_R */
    mov     -16(%rbp), %rax
    mov     $5, %rcx
    imul    %r8, %rcx
    
    /* Compute F_R[0] = rho_R*u_R */
    movsd   -80(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    
    movsd   -160(%rbp), %xmm1    /* SR */
    movsd   -216(%rbp), %xmm2    /* Us[0] */
    movsd   -80(%rbp), %xmm3     /* rho_R */
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rax,%rcx,8)
    
    /* Compute F_R[1] = rho_R*u_R^2 + p_R */
    movsd   -80(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   -112(%rbp), %xmm1
    addsd   %xmm1, %xmm2
    
    movsd   -160(%rbp), %xmm0    /* SR */
    movsd   -224(%rbp), %xmm1    /* Us[1] */
    movsd   -88(%rbp), %xmm3     /* rho_R*u_R */
    movsd   -80(%rbp), %xmm4
    movsd   -88(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 8(%rax,%rcx,8)
    
    /* Compute F_R[2] = rho_R*u_R*v_R */
    movsd   -80(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -160(%rbp), %xmm0    /* SR */
    movsd   -232(%rbp), %xmm2    /* Us[2] */
    movsd   -80(%rbp), %xmm3
    movsd   -96(%rbp), %xmm4
    movsd   -88(%rbp), %xmm5
    mulsd   %xmm5, %xmm3
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%rax,%rcx,8)
    
    /* Compute F_R[3] = rho_R*u_R*w_R */
    movsd   -80(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -160(%rbp), %xmm0    /* SR */
    movsd   -240(%rbp), %xmm2    /* Us[3] */
    movsd   -80(%rbp), %xmm3
    movsd   -104(%rbp), %xmm4
    movsd   -88(%rbp), %xmm5
    mulsd   %xmm5, %xmm3
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%rax,%rcx,8)
    
    /* Compute F_R[4] = (E_R + p_R)*u_R */
    movsd   -176(%rbp), %xmm0    /* E_R */
    movsd   -112(%rbp), %xmm1    /* p_R */
    addsd   %xmm1, %xmm0
    movsd   -88(%rbp), %xmm1     /* u_R */
    mulsd   %xmm1, %xmm0
    
    movsd   -160(%rbp), %xmm1    /* SR */
    movsd   -248(%rbp), %xmm2    /* Us[4] */
    movsd   -176(%rbp), %xmm3    /* E_R */
    movsd   -112(%rbp), %xmm4    /* p_R */
    addsd   %xmm4, %xmm3
    movsd   -88(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 32(%rax,%rcx,8)
    
    jmp     .next_face
    
.hllc_fl_uk:
    /* Use left side: F_L and U_L */
    mov     -16(%rbp), %rax
    mov     $5, %rcx
    imul    %r8, %rcx
    
    /* Compute F_L[0] = rho_L*u_L */
    movsd   -24(%rbp), %xmm0
    movsd   -32(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    
    movsd   -152(%rbp), %xmm1    /* SL */
    movsd   -216(%rbp), %xmm2    /* Us[0] */
    movsd   -24(%rbp), %xmm3     /* rho_L */
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rax,%rcx,8)
    
    /* Compute F_L[1] = rho_L*u_L^2 + p_L */
    movsd   -24(%rbp), %xmm0
    movsd   -32(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   -56(%rbp), %xmm1
    addsd   %xmm1, %xmm2
    
    movsd   -152(%rbp), %xmm0    /* SL */
    movsd   -224(%rbp), %xmm1    /* Us[1] */
    movsd   -32(%rbp), %xmm3     /* rho_L*u_L */
    movsd   -24(%rbp), %xmm4
    movsd   -32(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 8(%rax,%rcx,8)
    
    /* Compute F_L[2] = rho_L*u_L*v_L */
    movsd   -24(%rbp), %xmm0
    movsd   -32(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -40(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -152(%rbp), %xmm0    /* SL */
    movsd   -232(%rbp), %xmm2    /* Us[2] */
    movsd   -24(%rbp), %xmm3
    movsd   -40(%rbp), %xmm4
    movsd   -32(%rbp), %xmm5
    mulsd   %xmm5, %xmm3
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%rax,%rcx,8)
    
    /* Compute F_L[3] = rho_L*u_L*w_L */
    movsd   -24(%rbp), %xmm0
    movsd   -32(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -48(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    
    movsd   -152(%rbp), %xmm0    /* SL */
    movsd   -240(%rbp), %xmm2    /* Us[3] */
    movsd   -24(%rbp), %xmm3
    movsd   -48(%rbp), %xmm4
    movsd   -32(%rbp), %xmm5
    mulsd   %xmm5, %xmm3
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%rax,%rcx,8)
    
    /* Compute F_L[4] = (E_L + p_L)*u_L */
    movsd   -168(%rbp), %xmm0    /* E_L */
    movsd   -56(%rbp), %xmm1     /* p_L */
    addsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm1     /* u_L */
    mulsd   %xmm1, %xmm0
    
    movsd   -152(%rbp), %xmm1    /* SL */
    movsd   -248(%rbp), %xmm2    /* Us[4] */
    movsd   -168(%rbp), %xmm3    /* E_L */
    movsd   -56(%rbp), %xmm4     /* p_L */
    addsd   %xmm4, %xmm3
    movsd   -32(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 32(%rax,%rcx,8)
    
    jmp     .next_face
    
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
