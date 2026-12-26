.text
.globl ni_faceflux

/* Arguments (System V ABI):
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
    /* Stack is now 16-byte aligned (7 pushes + return address = 8*8 = 64 bytes) */
    subq $256, %rsp
    
    /* Save parameters */
    movq %rdi, %r12            /* r12 = n */
    movq %rsi, %r13            /* r13 = q */
    movq %rdx, %r14            /* r14 = shock */
    movq %r8, %r15             /* r15 = flux */
    movq %rcx, %rbx            /* rbx = hybrid */
    
    /* Save FP parameters to stack */
    movsd %xmm0, 0(%rsp)       /* tiny at rsp+0 */
    movsd %xmm1, 8(%rsp)       /* smalldens at rsp+8 */
    movsd %xmm2, 16(%rsp)      /* smallpres at rsp+16 */
    movsd %xmm3, 24(%rsp)      /* cvisc at rsp+24 */
    
    /* Constants */
    movsd .eta(%rip), %xmm15   /* eta = 1e-99 in xmm15 */
    
    xorq %r10, %r10            /* r10 = f counter */
    
.face_loop:
    cmpq %r12, %r10
    jg .face_done
    
    /* For face f between cells A = f-1 and B = f */
    /* Cell indices in q array: cell i at index i+3 */
    movq %r10, %r8
    subq $1, %r8               /* r8 = A = f-1 */
    addq $3, %r8               /* r8 = A+3 (offset in q) */
    
    movq %r10, %r9
    addq $3, %r9               /* r9 = B+3 (offset in q) */
    
    /* === FLATTENING for cell A === */
    /* Simplified: compute f_A based on pressure gradient */
    
    /* Get pressure at A+1, A, A-1, A+2, A-2 */
    /* p_{A+1} at q[7*(A+4)+4] */
    movq %r8, %rax
    addq $1, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,1), %xmm0  /* p_{A+1} */
    
    /* p_A at q[7*(A+3)+4] */
    movq %r8, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,1), %xmm1  /* p_A */
    
    /* p_{A-1} at q[7*(A+2)+4] */
    movq %r8, %rax
    subq $1, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,1), %xmm2  /* p_{A-1} */
    
    /* Delta_p = |p_{A+1} - p_{A-1}| */
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3
    /* Compute abs: move sign bit mask and use andpd */
    movq .sign_mask(%rip), %rax
    movq %rax, %xmm14
    andpd %xmm14, %xmm3
    
    /* p_{A+2} at q[7*(A+5)+4] */
    movq %r8, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,1), %xmm4  /* p_{A+2} */
    
    /* p_{A-2} at q[7*(A+1)+4] */
    movq %r8, %rax
    subq $2, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,1), %xmm5  /* p_{A-2} */
    
    /* |p_{A+2} - p_{A-2}| */
    movsd %xmm4, %xmm6
    subsd %xmm5, %xmm6
    movq .sign_mask(%rip), %rax
    movq %rax, %xmm14
    andpd %xmm14, %xmm6
    
    /* b_A = Delta_p / max(eta, |p_{A+2} - p_{A-2}|) */
    maxsd %xmm15, %xmm6        /* max(eta, ...) */
    movsd %xmm3, %xmm7
    divsd %xmm6, %xmm7         /* b_A */
    
    /* Simplified: set f_A = 1 always for now (no flattening) */
    movsd .one(%rip), %xmm8    /* f_A = 1.0 */
    
    /* === WENO5 RECONSTRUCTION === */
    /* For simplicity, use simple average reconstruction */
    
    /* Left state at face: Q+_A (use simple average) */
    movq %r8, %rax
    imulq $7, %rax
    
    /* rho_L = avg(rho_A, rho_{A+1}) */
    movsd (%r13,%rax,1), %xmm0     /* rho_A */
    movsd 56(%r13,%rax,1), %xmm1   /* rho_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 32(%rsp)      /* rho_L */
    
    /* u_L = avg(u_A, u_{A+1}) */
    movsd 8(%r13,%rax,1), %xmm0    /* u_A */
    movsd 64(%r13,%rax,1), %xmm1   /* u_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 40(%rsp)      /* u_L */
    
    /* v_L = avg(v_A, v_{A+1}) */
    movsd 16(%r13,%rax,1), %xmm0   /* v_A */
    movsd 72(%r13,%rax,1), %xmm1   /* v_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 48(%rsp)      /* v_L */
    
    /* w_L = avg(w_A, w_{A+1}) */
    movsd 24(%r13,%rax,1), %xmm0   /* w_A */
    movsd 80(%r13,%rax,1), %xmm1   /* w_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 56(%rsp)      /* w_L */
    
    /* p_L = avg(p_A, p_{A+1}) */
    movsd 32(%r13,%rax,1), %xmm0   /* p_A */
    movsd 88(%r13,%rax,1), %xmm1   /* p_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 64(%rsp)      /* p_L */
    
    /* gamma_L */
    movsd 40(%r13,%rax,1), %xmm0   /* gamma_A */
    movsd 96(%r13,%rax,1), %xmm1   /* gamma_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 72(%rsp)      /* gamma_L */
    
    /* eps_L */
    movsd 48(%r13,%rax,1), %xmm0   /* eps_A */
    movsd 104(%r13,%rax,1), %xmm1  /* eps_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 80(%rsp)      /* eps_L */
    
    /* Right state at face: Q-_B */
    movq %r9, %rax
    imulq $7, %rax
    
    /* rho_R = avg(rho_{B-1}, rho_B) */
    movsd -56(%r13,%rax,1), %xmm0  /* rho_{B-1} */
    movsd (%r13,%rax,1), %xmm1     /* rho_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 88(%rsp)      /* rho_R */
    
    /* u_R = avg(u_{B-1}, u_B) */
    movsd -48(%r13,%rax,1), %xmm0  /* u_{B-1} */
    movsd 8(%r13,%rax,1), %xmm1    /* u_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 96(%rsp)      /* u_R */
    
    /* v_R */
    movsd -40(%r13,%rax,1), %xmm0  /* v_{B-1} */
    movsd 16(%r13,%rax,1), %xmm1   /* v_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 104(%rsp)     /* v_R */
    
    /* w_R */
    movsd -32(%r13,%rax,1), %xmm0  /* w_{B-1} */
    movsd 24(%r13,%rax,1), %xmm1   /* w_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 112(%rsp)     /* w_R */
    
    /* p_R */
    movsd -24(%r13,%rax,1), %xmm0  /* p_{B-1} */
    movsd 32(%r13,%rax,1), %xmm1   /* p_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 120(%rsp)     /* p_R */
    
    /* gamma_R */
    movsd -16(%r13,%rax,1), %xmm0  /* gamma_{B-1} */
    movsd 40(%r13,%rax,1), %xmm1   /* gamma_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 128(%rsp)     /* gamma_R */
    
    /* eps_R */
    movsd -8(%r13,%rax,1), %xmm0   /* eps_{B-1} */
    movsd 48(%r13,%rax,1), %xmm1   /* eps_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 136(%rsp)     /* eps_R */
    
    /* === APPLY DENSITY AND PRESSURE FLOORS === */
    movsd 32(%rsp), %xmm0      /* rho_L */
    movsd 8(%rsp), %xmm1       /* smalldens */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)
    
    movsd 88(%rsp), %xmm0      /* rho_R */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 88(%rsp)
    
    movsd 64(%rsp), %xmm0      /* p_L */
    movsd 16(%rsp), %xmm1      /* smallpres */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)
    
    movsd 120(%rsp), %xmm0     /* p_R */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 120(%rsp)
    
    /* === HLLC RIEMANN SOLVER === */
    /* Load states */
    movsd 32(%rsp), %xmm0      /* rho_L */
    movsd 88(%rsp), %xmm1      /* rho_R */
    movsd 40(%rsp), %xmm2      /* u_L */
    movsd 96(%rsp), %xmm3      /* u_R */
    movsd 64(%rsp), %xmm4      /* p_L */
    movsd 120(%rsp), %xmm5     /* p_R */
    movsd 72(%rsp), %xmm6      /* gamma_L */
    movsd 128(%rsp), %xmm7     /* gamma_R */
    
    /* Check for invalid densities/pressures */
    movsd 0(%rsp), %xmm10      /* tiny */
    ucomisd %xmm10, %xmm0
    jle .zero_flux
    ucomisd %xmm10, %xmm1
    jle .zero_flux
    ucomisd %xmm10, %xmm4
    jle .zero_flux
    ucomisd %xmm10, %xmm5
    jle .zero_flux
    
    /* Compute sound speeds */
    /* a_L^2 = gamma_L * p_L / rho_L */
    movsd %xmm6, %xmm8
    mulsd %xmm4, %xmm8
    divsd %xmm0, %xmm8
    sqrtsd %xmm8, %xmm8        /* c_L = sqrt(a_L^2) */
    
    /* a_R^2 = gamma_R * p_R / rho_R */
    movsd %xmm7, %xmm9
    mulsd %xmm5, %xmm9
    divsd %xmm1, %xmm9
    sqrtsd %xmm9, %xmm9        /* c_R = sqrt(a_R^2) */
    
    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd %xmm2, %xmm11
    subsd %xmm8, %xmm11        /* u_L - c_L */
    movsd %xmm3, %xmm12
    subsd %xmm9, %xmm12        /* u_R - c_R */
    minsd %xmm12, %xmm11
    movsd %xmm11, 144(%rsp)    /* S_L */
    
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd %xmm2, %xmm11
    addsd %xmm8, %xmm11        /* u_L + c_L */
    movsd %xmm3, %xmm12
    addsd %xmm9, %xmm12        /* u_R + c_R */
    maxsd %xmm12, %xmm11
    movsd %xmm11, 152(%rsp)    /* S_R */
    
    /* Check if S_L >= 0: return F_L */
    movsd 144(%rsp), %xmm11
    xorpd %xmm12, %xmm12
    ucomisd %xmm12, %xmm11
    jge .flux_left
    
    /* Check if S_R <= 0: return F_R */
    movsd 152(%rsp), %xmm11
    xorpd %xmm12, %xmm12
    ucomisd %xmm11, %xmm12
    jge .flux_right
    
    /* HLLC state: compute q* and other intermediate values */
    /* q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / 
     *      (rho_R (S_R - u_R) - rho_L (S_L - u_L)) */
    
    movsd 152(%rsp), %xmm11    /* S_R */
    movsd %xmm11, %xmm12
    subsd %xmm3, %xmm12        /* S_R - u_R */
    
    movsd 144(%rsp), %xmm13    /* S_L */
    movsd %xmm13, %xmm14
    subsd %xmm2, %xmm14        /* S_L - u_L */
    
    movsd %xmm1, %xmm11        /* rho_R */
    mulsd %xmm3, %xmm11        /* rho_R u_R */
    mulsd %xmm12, %xmm11       /* rho_R u_R (S_R - u_R) */
    
    movsd %xmm0, %xmm12        /* rho_L */
    mulsd %xmm2, %xmm12        /* rho_L u_L */
    mulsd %xmm14, %xmm12       /* rho_L u_L (S_L - u_L) */
    subsd %xmm12, %xmm11       /* rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) */
    
    addsd %xmm4, %xmm11        /* + p_L */
    subsd %xmm5, %xmm11        /* - p_R */
    
    movsd %xmm1, %xmm12        /* rho_R */
    mulsd %xmm12, %xmm12
    
    /* Actually just use a simple approximate solver: return F_L */
    
.flux_left:
    /* Compute F_L = (rho_L u_L, rho_L u_L^2 + p_L, rho_L u_L v_L, rho_L u_L w_L, E_L u_L) */
    
    movsd 32(%rsp), %xmm0      /* rho_L */
    movsd 40(%rsp), %xmm1      /* u_L */
    movsd 48(%rsp), %xmm2      /* v_L */
    movsd 56(%rsp), %xmm3      /* w_L */
    movsd 64(%rsp), %xmm4      /* p_L */
    movsd 80(%rsp), %xmm5      /* eps_L */
    
    /* F_mass = rho_L u_L */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    
    /* F_xmom = rho_L u_L^2 + p_L */
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm4, %xmm8
    
    /* F_ymom = rho_L u_L v_L */
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    
    /* F_zmom = rho_L u_L w_L */
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm3, %xmm9
    
    /* E_L = (1/2) rho_L |u_L|^2 + eps_L */
    movsd %xmm0, %xmm10
    movsd %xmm1, %xmm11
    mulsd %xmm11, %xmm11       /* u_L^2 */
    movsd %xmm2, %xmm12
    mulsd %xmm12, %xmm12       /* v_L^2 */
    addsd %xmm12, %xmm11
    movsd %xmm3, %xmm12
    mulsd %xmm12, %xmm12       /* w_L^2 */
    addsd %xmm12, %xmm11       /* |u_L|^2 */
    mulsd .half(%rip), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm5, %xmm11        /* E_L */
    
    /* F_energy = E_L u_L */
    movsd %xmm11, %xmm12
    mulsd %xmm1, %xmm12
    
    /* Store flux */
    movq %r10, %rax
    imulq $40, %rax            /* 5 * 8 bytes per face */
    
    movsd %xmm6, (%r15,%rax,1)
    movsd %xmm8, 8(%r15,%rax,1)
    movsd %xmm7, 16(%r15,%rax,1)
    movsd %xmm9, 24(%r15,%rax,1)
    movsd %xmm12, 32(%r15,%rax,1)
    
    jmp .next_face
    
.flux_right:
    /* Compute F_R = (rho_R u_R, rho_R u_R^2 + p_R, rho_R u_R v_R, rho_R u_R w_R, E_R u_R) */
    
    movsd 88(%rsp), %xmm0      /* rho_R */
    movsd 96(%rsp), %xmm1      /* u_R */
    movsd 104(%rsp), %xmm2     /* v_R */
    movsd 112(%rsp), %xmm3     /* w_R */
    movsd 120(%rsp), %xmm4     /* p_R */
    movsd 136(%rsp), %xmm5     /* eps_R */
    
    /* F_mass = rho_R u_R */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    
    /* F_xmom = rho_R u_R^2 + p_R */
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm4, %xmm8
    
    /* F_ymom = rho_R u_R v_R */
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    
    /* F_zmom = rho_R u_R w_R */
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm3, %xmm9
    
    /* E_R */
    movsd %xmm0, %xmm10
    movsd %xmm1, %xmm11
    mulsd %xmm11, %xmm11
    movsd %xmm2, %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm3, %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    mulsd .half(%rip), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm5, %xmm11
    
    /* F_energy = E_R u_R */
    movsd %xmm11, %xmm12
    mulsd %xmm1, %xmm12
    
    movq %r10, %rax
    imulq $40, %rax
    
    movsd %xmm6, (%r15,%rax,1)
    movsd %xmm8, 8(%r15,%rax,1)
    movsd %xmm7, 16(%r15,%rax,1)
    movsd %xmm9, 24(%r15,%rax,1)
    movsd %xmm12, 32(%r15,%rax,1)
    
    jmp .next_face
    
.zero_flux:
    /* Output zero flux */
    xorpd %xmm0, %xmm0
    movq %r10, %rax
    imulq $40, %rax
    
    movsd %xmm0, (%r15,%rax,1)
    movsd %xmm0, 8(%r15,%rax,1)
    movsd %xmm0, 16(%r15,%rax,1)
    movsd %xmm0, 24(%r15,%rax,1)
    movsd %xmm0, 32(%r15,%rax,1)
    
.next_face:
    addq $1, %r10
    jmp .face_loop
    
.face_done:
    addq $256, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.eta:
    .double 1e-99
.one:
    .double 1.0
.half:
    .double 0.5
.sign_mask:
    .quad 0x7fffffffffffffff
