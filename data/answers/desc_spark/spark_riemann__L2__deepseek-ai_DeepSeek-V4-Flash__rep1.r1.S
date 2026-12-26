    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* 
   Arguments:
   rdi = n
   rsi = qm
   rdx = qp
   rcx = shock
   r8  = hybrid
   r9  = tiny
   stack at rsp+8 = flux
*/

spark_riemann:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $640, %rsp

    /* Save arguments */
    mov    %rdi, 0(%rsp)     /* n */
    mov    %rsi, 8(%rsp)     /* qm */
    mov    %rdx, 16(%rsp)    /* qp */
    mov    %rcx, 24(%rsp)    /* shock */
    mov    %r8, 32(%rsp)     /* hybrid */
    mov    %r9, 40(%rsp)     /* tiny */
    mov    648(%rsp), %rax   /* flux at original rsp+8+640 */
    mov    %rax, 48(%rsp)

    xor    %r15, %r15        /* f = 0 */
    
L_face_loop:
    mov    0(%rsp), %rax
    cmp    %rax, %r15
    jge    L_done

    /* Compute cell indices: cell_left = f-1, cell_right = f */
    lea    -1(%r15), %rax    /* cell_left = f-1 */
    mov    %r15, %rbx        /* cell_right = f */

    /* Check shock flags for left and right cells */
    mov    24(%rsp), %rcx    /* shock array */
    lea    (%rcx,%rax,8), %rdx  /* shock[f] */
    mov    (%rdx), %r10d
    lea    (%rcx,%rbx,8), %rdx  /* shock[f+1] */
    mov    (%rdx), %r11d
    or     %r11d, %r10d
    mov    %r10d, 56(%rsp)   /* or_flag */

    /* Load left state (qp of cell_left) */
    mov    16(%rsp), %rsi    /* qp */
    lea    (%rax,%rax,2), %rdx   /* 3*cell_left */
    lea    (%rsi,%rdx,8), %rsi   /* qp + 24*cell_left */
    
    vmovsd  0(%rsi), %xmm0
    vmovsd  %xmm0, 64(%rsp)  /* rho_L */
    vmovsd  8(%rsi), %xmm0
    vmovsd  %xmm0, 72(%rsp)  /* u_L */
    vmovsd  16(%rsi), %xmm0
    vmovsd  %xmm0, 80(%rsp)  /* v_L */
    vmovsd  24(%rsi), %xmm0
    vmovsd  %xmm0, 88(%rsp)  /* w_L */
    vmovsd  32(%rsi), %xmm0
    vmovsd  %xmm0, 96(%rsp)  /* p_L */
    vmovsd  40(%rsi), %xmm0
    vmovsd  %xmm0, 104(%rsp) /* gamma_L */
    vmovsd  48(%rsi), %xmm0
    vmovsd  %xmm0, 112(%rsp) /* eps_L */

    /* Load right state (qm of cell_right) */
    mov    8(%rsp), %rsi     /* qm */
    lea    (%rbx,%rbx,2), %rdx  /* 3*cell_right */
    lea    (%rsi,%rdx,8), %rsi  /* qm + 24*cell_right */
    
    vmovsd  0(%rsi), %xmm0
    vmovsd  %xmm0, 120(%rsp) /* rho_R */
    vmovsd  8(%rsi), %xmm0
    vmovsd  %xmm0, 128(%rsp) /* u_R */
    vmovsd  16(%rsi), %xmm0
    vmovsd  %xmm0, 136(%rsp) /* v_R */
    vmovsd  24(%rsi), %xmm0
    vmovsd  %xmm0, 144(%rsp) /* w_R */
    vmovsd  32(%rsi), %xmm0
    vmovsd  %xmm0, 152(%rsp) /* p_R */
    vmovsd  40(%rsi), %xmm0
    vmovsd  %xmm0, 160(%rsp) /* gamma_R */
    vmovsd  48(%rsi), %xmm0
    vmovsd  %xmm0, 168(%rsp) /* eps_R */

    /* Check tiny validation */
    movsd  40(%rsp), %xmm0   /* tiny */
    movsd  64(%rsp), %xmm1   /* rho_L */
    xorpd  %xmm2, %xmm2, %xmm2
    ucomisd %xmm1, %xmm2
    jae    L_tiny_check_fail
    ucomisd %xmm0, %xmm1
    jb     L_tiny_check_fail
    
    movsd  96(%rsp), %xmm1   /* p_L */
    ucomisd %xmm1, %xmm2
    jae    L_tiny_check_fail
    ucomisd %xmm0, %xmm1
    jb     L_tiny_check_fail
    
    movsd  120(%rsp), %xmm1  /* rho_R */
    ucomisd %xmm1, %xmm2
    jae    L_tiny_check_fail
    ucomisd %xmm0, %xmm1
    jb     L_tiny_check_fail
    
    movsd  152(%rsp), %xmm1  /* p_R */
    ucomisd %xmm1, %xmm2
    jae    L_tiny_check_fail
    ucomisd %xmm0, %xmm1
    jb     L_tiny_check_fail
    jmp    L_tiny_check_ok

L_tiny_check_fail:
    /* flux = 0 */
    mov    48(%rsp), %rdi
    mov    %r15, %rax
    imul   $40, %rax
    add    %rax, %rdi
    vxorps %xmm0, %xmm0, %xmm0
    vmovups %xmm0, 0(%rdi)
    vmovups %xmm0, 16(%rdi)
    vmovups %xmm0, 32(%rdi)
    jmp    L_next_face

L_tiny_check_ok:
    /* Compute speeds of sound */
    movsd  104(%rsp), %xmm0  /* gamma_L */
    mulsd  96(%rsp), %xmm0   /* gamma*p */
    divsd  64(%rsp), %xmm0   /* / rho */
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, 176(%rsp)  /* c_L */

    movsd  160(%rsp), %xmm0  /* gamma_R */
    mulsd  152(%rsp), %xmm0
    divsd  120(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, 184(%rsp)  /* c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd  72(%rsp), %xmm0
    subsd  176(%rsp), %xmm0
    movsd  128(%rsp), %xmm1
    subsd  184(%rsp), %xmm1
    minsd  %xmm1, %xmm0
    movsd  %xmm0, 192(%rsp)  /* S_L */

    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd  72(%rsp), %xmm0
    addsd  176(%rsp), %xmm0
    movsd  128(%rsp), %xmm1
    addsd  184(%rsp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, 200(%rsp)  /* S_R */

    /* E_L = 0.5*rho_L*(u^2+v^2+w^2) + eps_L */
    movsd  72(%rsp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  80(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  88(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  64(%rsp), %xmm0
    movsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1       /* 2*kinetic */
    movsd  64(%rsp), %xmm2
    mulsd  72(%rsp), %xmm2
    mulsd  72(%rsp), %xmm2
    /* compute properly: 0.5*rho*vel^2 */
    movsd  72(%rsp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  80(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  88(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  64(%rsp), %xmm0
    mulsd  8(%rsp), %xmm0    /* dummy, fix below */
    /* Recompute carefully */
    movsd  72(%rsp), %xmm0
    mulsd  %xmm0, %xmm0      /* u^2 */
    movsd  80(%rsp), %xmm1
    mulsd  %xmm1, %xmm1      /* v^2 */
    addsd  %xmm1, %xmm0
    movsd  88(%rsp), %xmm1
    mulsd  %xmm1, %xmm1      /* w^2 */
    addsd  %xmm1, %xmm0      /* u^2+v^2+w^2 */
    mulsd  64(%rsp), %xmm0   /* rho*... */
    movsd  %xmm0, %xmm1
    addsd  %xmm1, %xmm1      /* 2*that */
    movsd  %xmm1, %xmm0
    movsd  8(%rsp), %xmm2    /* load dummy value to clear */
    /* use 0.5 multiplier via multiply by 0.5 constant */
    movsd  .Lhalf(%rip), %xmm2
    mulsd  %xmm2, %xmm0      /* 0.5*rho*vel^2 */
    addsd  112(%rsp), %xmm0  /* + eps_L */
    movsd  %xmm0, 208(%rsp)  /* E_L */

    /* E_R similarly */
    movsd  128(%rsp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  136(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  144(%rsp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  120(%rsp), %xmm0
    movsd  .Lhalf(%rip), %xmm2
    mulsd  %xmm2, %xmm0
    addsd  168(%rsp), %xmm0
    movsd  %xmm0, 216(%rsp)  /* E_R */

    /* Flux_L */
    movsd  64(%rsp), %xmm0
    mulsd  72(%rsp), %xmm0
    movsd  %xmm0, 224(%rsp)  /* flux_L[0] */
    
    movsd  64(%rsp), %xmm0
    mulsd  72(%rsp), %xmm0
    mulsd  72(%rsp), %xmm0
    addsd  96(%rsp), %xmm0
    movsd  %xmm0, 232(%rsp)  /* flux_L[1] */
    
    movsd  64(%rsp), %xmm0
    mulsd  72(%rsp), %xmm0
    mulsd  80(%rsp), %xmm0
    movsd  %xmm0, 240(%rsp)  /* flux_L[2] */
    
    movsd  64(%rsp), %xmm0
    mulsd  72(%rsp), %xmm0
    mulsd  88(%rsp), %xmm0
    movsd  %xmm0, 248(%rsp)  /* flux_L[3] */
    
    movsd  208(%rsp), %xmm0
    addsd  96(%rsp), %xmm0
    mulsd  72(%rsp), %xmm0
    movsd  %xmm0, 256(%rsp)  /* flux_L[4] */

    /* Flux_R */
    movsd  120(%rsp), %xmm0
    mulsd  128(%rsp), %xmm0
    movsd  %xmm0, 264(%rsp)  /* flux_R[0] */
    
    movsd  120(%rsp), %xmm0
    mulsd  128(%rsp), %xmm0
    mulsd  128(%rsp), %xmm0
    addsd  152(%rsp), %xmm0
    movsd  %xmm0, 272(%rsp)  /* flux_R[1] */
    
    movsd  120(%rsp), %xmm0
    mulsd  128(%rsp), %xmm0
    mulsd  136(%rsp), %xmm0
    movsd  %xmm0, 280(%rsp)  /* flux_R[2] */
    
    movsd  120(%rsp), %xmm0
    mulsd  128(%rsp), %xmm0
    mulsd  144(%rsp), %xmm0
    movsd  %xmm0, 288(%rsp)  /* flux_R[3] */
    
    movsd  216(%rsp), %xmm0
    addsd  152(%rsp), %xmm0
    mulsd  128(%rsp), %xmm0
    movsd  %xmm0, 296(%rsp)  /* flux_R[4] */

    /* q_star computation */
    movsd  120(%rsp), %xmm0   /* rho_R */
    movsd  128(%rsp), %xmm1   /* u_R */
    movsd  200(%rsp), %xmm2   /* S_R */
    subsd  %xmm1, %xmm2       /* S_R-u_R */
    mulsd  %xmm1, %xmm2       /* u_R*(S_R-u_R) */
    mulsd  %xmm0, %xmm2       /* rho_R*u_R*(S_R-u_R) */
    movsd  %xmm2, %xmm10

    movsd  64(%rsp), %xmm0    /* rho_L */
    movsd  72(%rsp), %xmm1    /* u_L */
    movsd  192(%rsp), %xmm3   /* S_L */
    subsd  %xmm1, %xmm3       /* S_L-u_L */
    mulsd  %xmm1, %xmm3
    mulsd  %xmm0, %xmm3       /* rho_L*u_L*(S_L-u_L) */
    subsd  %xmm3, %xmm10
    addsd  96(%rsp), %xmm10   /* +p_L */
    subsd  152(%rsp), %xmm10  /* -p_R */
    movsd  %xmm10, %xmm5      /* numerator */

    movsd  120(%rsp), %xmm0
    movsd  200(%rsp), %xmm2
    subsd  128(%rsp), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  64(%rsp), %xmm0
    movsd  192(%rsp), %xmm3
    subsd  72(%rsp), %xmm3
    mulsd  %xmm0, %xmm3
    subsd  %xmm3, %xmm2       /* denominator */
    divsd  %xmm2, %xmm5
    movsd  %xmm5, 304(%rsp)   /* q_star */

    /* N_L, D_L, N_R, D_R */
    movsd  192(%rsp), %xmm0
    subsd  72(%rsp), %xmm0
    movsd  %xmm0, 312(%rsp)   /* N_L */
    
    movsd  192(%rsp), %xmm0
    subsd  304(%rsp), %xmm0
    movsd  %xmm0, 320(%rsp)   /* D_L */
    
    movsd  200(%rsp), %xmm0
    subsd  128(%rsp), %xmm0
    movsd  %xmm0, 328(%rsp)   /* N_R */
    
    movsd  200(%rsp), %xmm0
    subsd  304(%rsp), %xmm0
    movsd  %xmm0, 336(%rsp)   /* D_R */

    /* p_star = rho_L*N_L*(q_star-u_L) + p_L */
    movsd  64(%rsp), %xmm0
    mulsd  312(%rsp), %xmm0
    movsd  304(%rsp), %xmm1
    subsd  72(%rsp), %xmm1
    mulsd  %xmm1, %xmm0
    addsd  96(%rsp), %xmm0
    movsd  %xmm0, 344(%rsp)   /* p_star */

    /* U*_L */
    movsd  64(%rsp), %xmm0
    mulsd  312(%rsp), %xmm0
    divsd  320(%rsp), %xmm0
    movsd  %xmm0, 352(%rsp)   /* U*_L[0] */
    
    movsd  352(%rsp), %xmm0
    mulsd  304(%rsp), %xmm0
    movsd  %xmm0, 360(%rsp)   /* U*_L[1] */
    
    movsd  64(%rsp), %xmm0
    mulsd  80(%rsp), %xmm0
    mulsd  312(%rsp), %xmm0
    divsd  320(%rsp), %xmm0
    movsd  %xmm0, 368(%rsp)   /* U*_L[2] */
    
    movsd  64(%rsp), %xmm0
    mulsd  88(%rsp), %xmm0
    mulsd  312(%rsp), %xmm0
    divsd  320(%rsp), %xmm0
    movsd  %xmm0, 376(%rsp)   /* U*_L[3] */
    
    movsd  208(%rsp), %xmm0
    mulsd  312(%rsp), %xmm0
    movsd  344(%rsp), %xmm1
    mulsd  304(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  96(%rsp), %xmm1
    mulsd  72(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  320(%rsp), %xmm0
    movsd  %xmm0, 384(%rsp)   /* U*_L[4] */

    /* U*_R */
    movsd  120(%rsp), %xmm0
    mulsd  328(%rsp), %xmm0
    divsd  336(%rsp), %xmm0
    movsd  %xmm0, 392(%rsp)   /* U*_R[0] */
    
    movsd  392(%rsp), %xmm0
    mulsd  304(%rsp), %xmm0
    movsd  %xmm0, 400(%rsp)   /* U*_R[1] */
    
    movsd  120(%rsp), %xmm0
    mulsd  136(%rsp), %xmm0
    mulsd  328(%rsp), %xmm0
    divsd  336(%rsp), %xmm0
    movsd  %xmm0, 408(%rsp)   /* U*_R[2] */
    
    movsd  120(%rsp), %xmm0
    mulsd  144(%rsp), %xmm0
    mulsd  328(%rsp), %xmm0
    divsd  336(%rsp), %xmm0
    movsd  %xmm0, 416(%rsp)   /* U*_R[3] */
    
    movsd  216(%rsp), %xmm0
    mulsd  328(%rsp), %xmm0
    movsd  344(%rsp), %xmm1
    mulsd  304(%rsp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  152(%rsp), %xmm1
    mulsd  128(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  336(%rsp), %xmm0
    movsd  %xmm0, 424(%rsp)   /* U*_R[4] */

    /* Determine flux selection */
    cmpl   $0, 56(%rsp)
    je     L_use_HLLC
    cmpl   $0, 32(%rsp)
    je     L_use_HLLC

    /* HLLE */
    movsd  192(%rsp), %xmm0   /* S_L */
    xorpd  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja     L_HLLE_use_F_L

    movsd  192(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb     L_SL_positive_check
    movsd  200(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb     L_HLLE_use_F_R

    /* HLLE formula for component 0 */
    movsd  200(%rsp), %xmm0
    movsd  224(%rsp), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  192(%rsp), %xmm2
    movsd  264(%rsp), %xmm3
    mulsd  %xmm3, %xmm2
    subsd  %xmm2, %xmm0
    movsd  200(%rsp), %xmm2
    mulsd  192(%rsp), %xmm2
    movsd  120(%rsp), %xmm3
    subsd  64(%rsp), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0
    movsd  200(%rsp), %xmm2
    subsd  192(%rsp), %xmm2
    divsd  %xmm2, %xmm0
    movsd  %xmm0, 432(%rsp)

    /* component 1 */
    movsd  200(%rsp), %xmm0
    movsd  232(%rsp), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  192(%rsp), %xmm2
    movsd  272(%rsp), %xmm3
    mulsd  %xmm3, %xmm2
    subsd  %xmm2, %xmm0
    movsd  200(%rsp), %xmm2
    mulsd  192(%rsp), %xmm2
    movsd  120(%rsp), %xmm3
    mulsd  128(%rsp), %xmm3
    movsd  64(%rsp), %xmm4
    mulsd  72(%rsp), %xmm4
    subsd  %xmm4, %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0
    movsd  200(%rsp), %xmm2
    subsd  192(%rsp), %xmm2
    divsd  %xmm2, %xmm0
    movsd  %xmm0, 440(%rsp)

    /* component 2 */
    movsd  200(%rsp), %xmm0
    movsd  240(%rsp), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  192(%rsp), %xmm2
    movsd  280(%rsp), %xmm3
    mulsd  %xmm3, %xmm2
    subsd  %xmm2, %xmm0
    movsd  200(%rsp), %xmm2
    mulsd  192(%rsp), %xmm2
    movsd  120(%rsp), %xmm3
    mulsd  136(%rsp), %xmm3
    movsd  64(%rsp), %xmm4
    mulsd  80(%rsp), %xmm4
    subsd  %xmm4, %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0
    movsd  200(%rsp), %xmm2
    subsd  192(%rsp), %xmm2
    divsd  %xmm2, %xmm0
    movsd  %xmm0, 448(%rsp)

    /* component 3 */
    movsd  200(%rsp), %xmm0
    movsd  248(%rsp), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  192(%rsp), %xmm2
    movsd  288(%rsp), %xmm3
    mulsd  %xmm3, %xmm2
    subsd  %xmm2, %xmm0
    movsd  200(%rsp), %xmm2
    mulsd  192(%rsp), %xmm2
    movsd  120(%rsp), %xmm3
    mulsd  144(%rsp), %xmm3
    movsd  64(%rsp), %xmm4
    mulsd  88(%rsp), %xmm4
    subsd  %xmm4, %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0
    movsd  200(%rsp), %xmm2
    subsd  192(%rsp), %xmm2
    divsd  %xmm2, %xmm0
    movsd  %xmm0, 456(%rsp)

    /* component 4 */
    movsd  200(%rsp), %xmm0
    movsd  256(%rsp), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  192(%rsp), %xmm2
    movsd  296(%rsp), %xmm3
    mulsd  %xmm3, %xmm2
    subsd  %xmm2, %xmm0
    movsd  200(%rsp), %xmm2
    mulsd  192(%rsp), %xmm2
    movsd  216(%rsp), %xmm3
    subsd  208(%rsp), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0
    movsd  200(%rsp), %xmm2
    subsd  192(%rsp), %xmm2
    divsd  %xmm2, %xmm0
    movsd  %xmm0, 464(%rsp)

    jmp    L_store_flux

L_SL_positive_check:
L_HLLE_use_F_L:
    movsd  224(%rsp), %xmm0
    movsd  %xmm0, 432(%rsp)
    movsd  232(%rsp), %xmm0
    movsd  %xmm0, 440(%rsp)
    movsd  240(%rsp), %xmm0
    movsd  %xmm0, 448(%rsp)
    movsd  248(%rsp), %xmm0
    movsd  %xmm0, 456(%rsp)
    movsd  256(%rsp), %xmm0
    movsd  %xmm0, 464(%rsp)
    jmp    L_store_flux

L_HLLE_use_F_R:
    movsd  264(%rsp), %xmm0
    movsd  %xmm0, 432(%rsp)
    movsd  272(%rsp), %xmm0
    movsd  %xmm0, 440(%rsp)
    movsd  280(%rsp), %xmm0
    movsd  %xmm0, 448(%rsp)
    movsd  288(%rsp), %xmm0
    movsd  %xmm0, 456(%rsp)
    movsd  296(%rsp), %xmm0
    movsd  %xmm0, 464(%rsp)
    jmp    L_store_flux

L_use_HLLC:
    movsd  192(%rsp), %xmm0
    xorpd  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae    L_HLLC_use_F_L

    movsd  304(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae    L_HLLC_use_Ustar_L

    movsd  200(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae    L_HLLC_use_Ustar_R
    jmp    L_HLLC_use_F_R

L_HLLC_use_F_L:
    movsd  224(%rsp), %xmm0
    movsd  %xmm0, 432(%rsp)
    movsd  232(%rsp), %xmm0
    movsd  %xmm0, 440(%rsp)
    movsd  240(%rsp), %xmm0
    movsd  %xmm0, 448(%rsp)
    movsd  248(%rsp), %xmm0
    movsd  %xmm0, 456(%rsp)
    movsd  256(%rsp), %xmm0
    movsd  %xmm0, 464(%rsp)
    jmp    L_store_flux

L_HLLC_use_Ustar_L:
    movsd  224(%rsp), %xmm0
    movsd  192(%rsp), %xmm1
    movsd  352(%rsp), %xmm2
    subsd  64(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 432(%rsp)

    movsd  232(%rsp), %xmm0
    movsd  192(%rsp), %xmm1
    movsd  360(%rsp), %xmm2
    subsd  72(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 440(%rsp)

    movsd  240(%rsp), %xmm0
    movsd  192(%rsp), %xmm1
    movsd  368(%rsp), %xmm2
    subsd  80(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 448(%rsp)

    movsd  248(%rsp), %xmm0
    movsd  192(%rsp), %xmm1
    movsd  376(%rsp), %xmm2
    subsd  88(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 456(%rsp)

    movsd  256(%rsp), %xmm0
    movsd  192(%rsp), %xmm1
    movsd  384(%rsp), %xmm2
    subsd  208(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 464(%rsp)
    jmp    L_store_flux

L_HLLC_use_Ustar_R:
    movsd  264(%rsp), %xmm0
    movsd  200(%rsp), %xmm1
    movsd  392(%rsp), %xmm2
    subsd  120(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 432(%rsp)

    movsd  272(%rsp), %xmm0
    movsd  200(%rsp), %xmm1
    movsd  400(%rsp), %xmm2
    subsd  128(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 440(%rsp)

    movsd  280(%rsp), %xmm0
    movsd  200(%rsp), %xmm1
    movsd  408(%rsp), %xmm2
    subsd  136(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 448(%rsp)

    movsd  288(%rsp), %xmm0
    movsd  200(%rsp), %xmm1
    movsd  416(%rsp), %xmm2
    subsd  144(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 456(%rsp)

    movsd  296(%rsp), %xmm0
    movsd  200(%rsp), %xmm1
    movsd  424(%rsp), %xmm2
    subsd  216(%rsp), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, 464(%rsp)
    jmp    L_store_flux

L_HLLC_use_F_R:
    movsd  264(%rsp), %xmm0
    movsd  %xmm0, 432(%rsp)
    movsd  272(%rsp), %xmm0
    movsd  %xmm0, 440(%rsp)
    movsd  280(%rsp), %xmm0
    movsd  %xmm0, 448(%rsp)
    movsd  288(%rsp), %xmm0
    movsd  %xmm0, 456(%rsp)
    movsd  296(%rsp), %xmm0
    movsd  %xmm0, 464(%rsp)
    jmp    L_store_flux

L_store_flux:
    mov    48(%rsp), %rdi
    mov    %r15, %rax
    imul   $40, %rax
    add    %rax, %rdi
    movsd  432(%rsp), %xmm0
    movsd  %xmm0, 0(%rdi)
    movsd  440(%rsp), %xmm0
    movsd  %xmm0, 8(%rdi)
    movsd  448(%rsp), %xmm0
    movsd  %xmm0, 16(%rdi)
    movsd  456(%rsp), %xmm0
    movsd  %xmm0, 24(%rdi)
    movsd  464(%rsp), %xmm0
    movsd  %xmm0, 32(%rdi)

L_next_face:
    inc    %r15
    jmp    L_face_loop

L_done:
    add    $640, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5

    .size spark_riemann, .-spark_riemann
