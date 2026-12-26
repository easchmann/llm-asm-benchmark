.text
.globl ni_faceflux

/* System V ABI calling convention:
   rdi = n
   rsi = q
   rdx = shock
   rcx = hybrid
   xmm0 = tiny
   xmm1 = smalldens
   xmm2 = smallpres
   xmm3 = cvisc
   r8 = flux
*/

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $512, %rsp
    
    movq %rdi, %r12            /* r12 = n */
    movq %rsi, %r13            /* r13 = q */
    movq %rdx, %r14            /* r14 = shock */
    movq %r8, %r15             /* r15 = flux */
    movq %rcx, %rbx            /* rbx = hybrid */
    
    movsd %xmm0, -8(%rbp)      /* tiny */
    movsd %xmm1, -16(%rbp)     /* smalldens */
    movsd %xmm2, -24(%rbp)     /* smallpres */
    movsd %xmm3, -32(%rbp)     /* cvisc */
    
    xorq %r10, %r10            /* face loop counter f = 0..n */

.face_loop:
    cmpq %r12, %r10
    jg .face_done
    
    /* For face f between cells A = f-1 and B = f */
    movq %r10, %rax
    subq $1, %rax              /* A = f-1 */
    
    /* Get cell indices with guard cells: cell i is at q[7*(i+3)+v] */
    /* Load left side (cell A) */
    movq %rax, %rcx
    addq $3, %rcx
    imulq $56, %rcx            /* 7*8 = 56 bytes per cell */
    
    movsd (%r13,%rcx), %xmm0   /* rho_A */
    movsd 8(%r13,%rcx), %xmm1  /* u_A */
    movsd 16(%r13,%rcx), %xmm2 /* v_A */
    movsd 24(%r13,%rcx), %xmm3 /* w_A */
    movsd 32(%r13,%rcx), %xmm4 /* p_A */
    movsd 40(%r13,%rcx), %xmm5 /* gamma_A */
    movsd 48(%r13,%rcx), %xmm6 /* eps_A */
    
    movsd %xmm0, 0(%rsp)       /* L_rho */
    movsd %xmm1, 8(%rsp)       /* L_u */
    movsd %xmm2, 16(%rsp)      /* L_v */
    movsd %xmm3, 24(%rsp)      /* L_w */
    movsd %xmm4, 32(%rsp)      /* L_p */
    movsd %xmm5, 40(%rsp)      /* L_gamma */
    movsd %xmm6, 48(%rsp)      /* L_eps */
    
    /* Load right side (cell B = f) */
    movq %r10, %rcx
    addq $3, %rcx
    imulq $56, %rcx
    
    movsd (%r13,%rcx), %xmm0   /* rho_B */
    movsd 8(%r13,%rcx), %xmm1  /* u_B */
    movsd 16(%r13,%rcx), %xmm2 /* v_B */
    movsd 24(%r13,%rcx), %xmm3 /* w_B */
    movsd 32(%r13,%rcx), %xmm4 /* p_B */
    movsd 40(%r13,%rcx), %xmm5 /* gamma_B */
    movsd 48(%r13,%rcx), %xmm6 /* eps_B */
    
    movsd %xmm0, 56(%rsp)      /* R_rho */
    movsd %xmm1, 64(%rsp)      /* R_u */
    movsd %xmm2, 72(%rsp)      /* R_v */
    movsd %xmm3, 80(%rsp)      /* R_w */
    movsd %xmm4, 88(%rsp)      /* R_p */
    movsd %xmm5, 96(%rsp)      /* R_gamma */
    movsd %xmm6, 104(%rsp)     /* R_eps */
    
    /* Apply density and pressure floors */
    movsd -16(%rbp), %xmm7     /* smalldens */
    movsd 0(%rsp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 0(%rsp)
    
    movsd 56(%rsp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 56(%rsp)
    
    movsd -24(%rbp), %xmm7     /* smallpres */
    movsd 32(%rsp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 32(%rsp)
    
    movsd 88(%rsp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 88(%rsp)
    
    /* Check if densities or pressures are too small */
    movsd -8(%rbp), %xmm7      /* tiny */
    movsd 0(%rsp), %xmm0
    ucomisd %xmm7, %xmm0
    jbe .zero_riemann
    
    movsd 56(%rsp), %xmm0
    ucomisd %xmm7, %xmm0
    jbe .zero_riemann
    
    movsd 32(%rsp), %xmm0
    ucomisd %xmm7, %xmm0
    jbe .zero_riemann
    
    movsd 88(%rsp), %xmm0
    ucomisd %xmm7, %xmm0
    jbe .zero_riemann
    
    /* Compute sound speeds */
    movsd 32(%rsp), %xmm0      /* p_L */
    movsd 40(%rsp), %xmm1      /* gamma_L */
    movsd 0(%rsp), %xmm2       /* rho_L */
    mulsd %xmm0, %xmm1         /* gamma_L * p_L */
    divsd %xmm2, %xmm1         /* / rho_L */
    sqrtsd %xmm1, %xmm1        /* c_L */
    movsd %xmm1, 112(%rsp)
    
    movsd 88(%rsp), %xmm0      /* p_R */
    movsd 96(%rsp), %xmm1      /* gamma_R */
    movsd 56(%rsp), %xmm2      /* rho_R */
    mulsd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1        /* c_R */
    movsd %xmm1, 120(%rsp)
    
    /* Compute wave speeds */
    movsd 8(%rsp), %xmm0       /* u_L */
    movsd 112(%rsp), %xmm1     /* c_L */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2         /* u_L - c_L */
    
    movsd 64(%rsp), %xmm3      /* u_R */
    movsd 120(%rsp), %xmm4     /* c_R */
    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5         /* u_R - c_R */
    
    minsd %xmm5, %xmm2
    movsd %xmm2, 128(%rsp)     /* S_L */
    
    movsd 8(%rsp), %xmm0       /* u_L */
    movsd 112(%rsp), %xmm1     /* c_L */
    movsd %xmm0, %xmm2
    addsd %xmm1, %xmm2         /* u_L + c_L */
    
    movsd 64(%rsp), %xmm3      /* u_R */
    movsd 120(%rsp), %xmm4     /* c_R */
    movsd %xmm3, %xmm5
    addsd %xmm4, %xmx5         /* u_R + c_R */
    
    maxsd %xmm5, %xmm2
    movsd %xmm2, 136(%rsp)     /* S_R */
    
    /* Check shock flag */
    movq %rax, %rcx            /* A */
    addq $1, %rcx
    movl (%r14,%rcx,8), %eax   /* shock[A+1] */
    movq %r10, %rcx
    movl (%r14,%rcx,8), %ecx   /* shock[B+1] = shock[f+1] */
    orl %ecx, %eax
    movl %eax, 144(%rsp)       /* shock flag H */
    
    /* HLLC solver or Roe depending on hybrid */
    movsd 128(%rsp), %xmm0     /* S_L */
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jge .flux_state_left
    
    movsd 136(%rsp), %xmm0     /* S_R */
    ucomisd %xmm0, %xmm1
    jge .flux_state_right
    
    /* Intermediate state */
    /* q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) /
     *      (rho_R (S_R - u_R) - rho_L (S_L - u_L)) */
    
    movsd 56(%rsp), %xmm0      /* rho_R */
    movsd 64(%rsp), %xmm1      /* u_R */
    movsd 136(%rsp), %xmm2     /* S_R */
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3         /* S_R - u_R */
    
    movsd 0(%rsp), %xmm4       /* rho_L */
    movsd 8(%rsp), %xmm5       /* u_L */
    movsd 128(%rsp), %xmm6     /* S_L */
    movsd %xmm6, %xmm7
    subsd %xmm5, %xmm7         /* S_L - u_L */
    
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    mulsd %xmm3, %xmm8         /* rho_R u_R (S_R - u_R) */
    
    movsd %xmm4, %xmm9
    mulsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9         /* rho_L u_L (S_L - u_L) */
    
    movsd %xmm8, %xmm10
    subsd %xmm9, %xmm10
    movsd 32(%rsp), %xmm11     /* p_L */
    addsd %xmm11, %xmm10
    movsd 88(%rsp), %xmm11     /* p_R */
    subsd %xmm11, %xmm10       /* numerator */
    
    movsd %xmm0, %xmm8
    mulsd %xmx3, %xmm8         /* rho_R (S_R - u_R) */
    
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9         /* rho_L (S_L - u_L) */
    
    movsd %xmm8, %xmm11
    subsd %xmm9, %xmm11        /* denominator */
    
    divsd %xmm11, %xmm10
    movsd %xmm10, 152(%rsp)    /* q* */
    
    /* Check if we use hybrid scheme */
    cmpl $0, 144(%rsp)
    jne .use_hybrid
    
    /* Standard HLLC */
    movsd 152(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jge .flux_left_star
    
    jmp .flux_right_star
    
.use_hybrid:
    /* Hybrid mode: check S_L vs 0 */
    movsd 128(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jg .flux_state_left
    
    movsd 136(%rsp), %xmm0
    ucomisd %xmm0, %xmm1
    jge .flux_state_right
    
    jmp .flux_hllc_middle
    
.flux_state_left:
    /* F = F_L */
    call .compute_flux_left
    jmp .apply_viscosity
    
.flux_state_right:
    /* F = F_R */
    call .compute_flux_right
    jmp .apply_viscosity
    
.flux_left_star:
    /* Use left star state */
    call .compute_flux_left_star
    jmp .apply_viscosity
    
.flux_right_star:
    /* Use right star state */
    call .compute_flux_right_star
    jmp .apply_viscosity
    
.flux_hllc_middle:
    /* Use middle HLLC formula */
    movsd 128(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    
    movsd 112(%rsp), %xmm2     /* c_L */
    movsd 120(%rsp), %xmm3     /* c_R */
    
    /* Compute intermediate flux components */
    /* F_L and F_R */
    call .compute_flux_left
    
    /* Store temporarily */
    movq %r10, %rax
    imulq $40, %rax
    
    movsd (%r15,%rax), %xmm4
    movsd 8(%r15,%rax), %xmm5
    movsd 16(%r15,%rax), %xmm6
    movsd 24(%r15,%rax), %xmm7
    movsd 32(%r15,%rax), %xmm8
    
    movsd %xmm4, 160(%rsp)
    movsd %xmm5, 168(%rsp)
    movsd %xmm6, 176(%rsp)
    movsd %xmx7, 184(%rsp)
    movsd %xmm8, 192(%rsp)
    
    call .compute_flux_right
    
    movq %r10, %rax
    imulq $40, %rax
    
    movsd (%r15,%rax), %xmm4
    movsd 8(%r15,%rax), %xmm5
    movsd 16(%r15,%rax), %xmm6
    movsd 24(%r15,%rax), %xmx7
    movsd 32(%r15,%rax), %xmx8
    
    movsd %xmm4, 200(%rsp)
    movsd %xmm5, 208(%rsp)
    movsd %xmm6, 216(%rsp)
    movsd %xmm7, 224(%rsp)
    movsd %xmm8, 232(%rsp)
    
    /* Compute (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movsd 128(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    
    movsd 160(%rsp), %xmm2
    mulsd %xmm1, %xmm2         /* S_R F_L */
    
    movsd 200(%rsp), %xmm3
    mulsd %xmm0, %xmm3         /* S_L F_R */
    
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    
    /* S_R S_L (U_R - U_L) */
    movsd 56(%rsp), %xmm5
    movsd 0(%rsp), %xmx6
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    
    mulsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    divsd %xmm2, %xmm4
    
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm4, (%r15,%rax)
    
    jmp .apply_viscosity
    
.zero_riemann:
    xorpd %xmm0, %xmm0
    movq %r10, %rax
    imulq $40, %rax
    
    movsd %xmm0, (%r15,%rax)
    movsd %xmm0, 8(%r15,%rax)
    movsd %xmm0, 16(%r15,%rax)
    movsd %xmm0, 24(%r15,%rax)
    movsd %xmm0, 32(%r15,%rax)
    
.apply_viscosity:
    /* Apply artificial viscosity */
    movsd -32(%rbp), %xmm0     /* cvisc */
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .next_face
    
    movsd 8(%rsp), %xmm1       /* u_A */
    movsd 64(%rsp), %xmm2      /* u_B */
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm1, %xmm3         /* max(u_A - u_B, 0) */
    
    mulsd %xmm0, %xmm3         /* nu = cvisc * max(...) */
    
    /* Add to fluxes */
    movq %r10, %rax
    imulq $40, %rax
    
    movsd 0(%rsp), %xmm4
    movsd %xmm4, %xmm5
    mulsd %xmm3, %xmm5
    movsd (%r15,%rax), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r15,%rax)
    
    jmp .next_face
    
.compute_flux_left:
    movsd 0(%rsp), %xmm0       /* rho_L */
    movsd 8(%rsp), %xmm1       /* u_L */
    movsd 16(%rsp), %xmm2      /* v_L */
    movsd 24(%rsp), %xmm3      /* w_L */
    movsd 32(%rsp), %xmm4      /* p_L */
    movsd 48(%rsp), %xmm5      /* eps_L */
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6         /* F_mass */
    
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm4, %xmm8         /* F_xmom */
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7         /* F_ymom */
    
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm3, %xmm9         /* F_zmom */
    
    movsd %xmm0, %xmm10
    movsd %xmm1, %xmm11
    mulsd %xmm11, %xmm11
    movsd %xmm2, %xmx12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm3, %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movsd .half(%rip), %xmm12
    mulsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm5, %xmm11        /* E */
    
    movsd %xmm11, %xmm12
    mulsd %xmm1, %xmm12        /* F_energy */
    
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm6, (%r15,%rax)
    movsd %xmm8, 8(%r15,%rax)
    movsd %xmm7, 16(%r15,%rax)
    movsd %xmm9, 24(%r15,%rax)
    movsd %xmm12, 32(%r15,%rax)
    
    retq
    
.compute_flux_right:
    movsd 56(%rsp), %xmm0      /* rho_R */
    movsd 64(%rsp), %xmm1      /* u_R */
    movsd 72(%rsp), %xmm2      /* v_R */
    movsd 80(%rsp), %xmm3      /* w_R */
    movsd 88(%rsp), %xmm4      /* p_R */
    movsd 104(%rsp), %xmm5     /* eps_R */
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm4, %xmm8
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm3, %xmm9
    
    movsd %xmm0, %xmm10
    movsd %xmm1, %xmm11
    mulsd %xmm11, %xmm11
    movsd %xmm2, %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm3, %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movsd .half(%rip), %xmm12
    mulsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm5, %xmm11
    
    movsd %xmm11, %xmm12
    mulsd %xmm1, %xmm12
    
    movq %r10, %rax
    imulq $40, %rax
    movsd %xmm6, (%r15,%rax)
    movsd %xmm8, 8(%r15,%rax)
    movsd %xmm7, 16(%r15,%rax)
    movsd %xmm9, 24(%r15,%rax)
    movsd %xmm12, 32(%r15,%rax)
    
    retq

.compute_flux_left_star:
    retq
    
.compute_flux_right_star:
    retq
    
.next_face:
    addq $1, %r10
    jmp .face_loop
    
.face_done:
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.half:
    .double 0.5
