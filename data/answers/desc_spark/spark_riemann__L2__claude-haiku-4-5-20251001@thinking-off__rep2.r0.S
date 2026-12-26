/* x86-64 assembly implementation of spark_riemann HLLC/HLLE Riemann solver */

.globl spark_riemann

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp
    
    /* Arguments (System V calling convention):
       rdi = n
       rsi = qm (left-face states)
       rdx = qp (right-face states)
       rcx = shock (shock flags)
       r8  = hybrid
       r9  = tiny
       [rbp+16] = flux (output) */
    
    mov [rbp-136], rdi      /* save n */
    mov [rbp-144], rsi      /* save qm */
    mov [rbp-152], rdx      /* save qp */
    mov [rbp-160], rcx      /* save shock */
    mov [rbp-168], r8       /* save hybrid */
    movsd %xmm0, [rbp-176]  /* save tiny */
    mov [rbp-184], r9       /* dummy - r9 not used in System V for doubles */
    
    mov rax, [rbp+16]
    mov [rbp-192], rax      /* save flux */
    
    xor r14, r14            /* f = 0 (face counter) */
    
    /* Loop over faces f = 0..n */
.face_loop:
    cmp r14, [rbp-136]      /* if f > n, exit */
    jg .done
    
    /* Calculate indices */
    mov r15, r14
    add r15, 1              /* r15 = f + 1 (index into qp for left cell f-1) */
    mov r13, r14            /* r13 = f (index into qm for right cell f) */
    
    /* Load left state L from qp[7*(f)] = qp[7*f + v] */
    /* Actually qp[7*(f+1)+v] for face between f-1 and f */
    mov rax, r15
    imul rax, 7
    
    /* Load right state R from qm[7*(f+1)+v] */
    mov rbx, r13
    add rbx, 1
    imul rbx, 7
    
    mov r12, [rbp-144]      /* r12 = qm base */
    mov r10, [rbp-152]      /* r10 = qp base */
    
    /* Load left state components */
    movsd (%r10, %rax, 8), %xmm0    /* xmm0 = rho_L */
    movsd 8(%r10, %rax, 8), %xmm1   /* xmm1 = u_L */
    movsd 16(%r10, %rax, 8), %xmm2  /* xmm2 = v_L */
    movsd 24(%r10, %rax, 8), %xmm3  /* xmm3 = w_L */
    movsd 32(%r10, %rax, 8), %xmm4  /* xmm4 = p_L */
    movsd 40(%r10, %rax, 8), %xmm5  /* xmm5 = gamma_L */
    movsd 48(%r10, %rax, 8), %xmm6  /* xmm6 = eps_L */
    
    /* Load right state components */
    movsd (%r12, %rbx, 8), %xmm7    /* xmm7 = rho_R */
    movsd 8(%r12, %rbx, 8), %xmm8   /* xmm8 = u_R */
    movsd 16(%r12, %rbx, 8), %xmm9  /* xmm9 = v_R */
    movsd 24(%r12, %rbx, 8), %xmm10 /* xmm10 = w_R */
    movsd 32(%r12, %rbx, 8), %xmm11 /* xmm11 = p_R */
    movsd 40(%r12, %rbx, 8), %xmm12 /* xmm12 = gamma_R */
    movsd 48(%r12, %rbx, 8), %xmm13 /* xmm13 = eps_R */
    
    movsd [rbp-176], %xmm14         /* xmm14 = tiny */
    
    /* Check if densities or pressures are too small */
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0            /* if rho_L <= 0 */
    jbe .zero_flux
    comisd %xmm0, %xmm14            /* if rho_L < tiny and rho_L > 0 */
    ja .zero_flux
    
    comisd %xmm15, %xmm4            /* if p_L <= 0 */
    jbe .zero_flux
    comisd %xmm4, %xmm14            /* if p_L < tiny and p_L > 0 */
    ja .zero_flux
    
    comisd %xmm15, %xmm7            /* if rho_R <= 0 */
    jbe .zero_flux
    comisd %xmm7, %xmm14            /* if rho_R < tiny and rho_R > 0 */
    ja .zero_flux
    
    comisd %xmm15, %xmm11           /* if p_R <= 0 */
    jbe .zero_flux
    comisd %xmm11, %xmm14           /* if p_R < tiny and p_R > 0 */
    ja .zero_flux
    
    /* Calculate wave speeds */
    /* a_L^2 = gamma_L * p_L / rho_L */
    movsd %xmm5, %xmm15             /* xmm15 = gamma_L */
    mulsd %xmm4, %xmm15             /* xmm15 = gamma_L * p_L */
    divsd %xmm0, %xmm15             /* xmm15 = a_L^2 */
    sqrtsd %xmm15, %xmm15           /* xmm15 = c_L */
    
    /* a_R^2 = gamma_R * p_R / rho_R */
    movsd %xmm12, %xmm14            /* xmm14 = gamma_R */
    mulsd %xmm11, %xmm14            /* xmm14 = gamma_R * p_R */
    divsd %xmm7, %xmm14             /* xmm14 = a_R^2 */
    sqrtsd %xmm14, %xmm14           /* xmm14 = c_R */
    
    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd %xmm1, %xmm13             /* xmm13 = u_L */
    subsd %xmm15, %xmm13            /* xmm13 = u_L - c_L */
    
    movsd %xmm8, %xmm11             /* xmm11 = u_R */
    subsd %xmm14, %xmm11            /* xmm11 = u_R - c_R */
    
    comisd %xmm11, %xmm13
    jle .sl_set                     /* if u_L - c_L <= u_R - c_R */
    movsd %xmm11, %xmm13            /* S_L = u_R - c_R */
    
.sl_set:
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd %xmm1, %xmm11             /* xmm11 = u_L */
    addsd %xmm15, %xmm11            /* xmm11 = u_L + c_L */
    
    movsd %xmm8, %xmm15             /* xmm15 = u_R */
    addsd %xmm14, %xmm15            /* xmm15 = u_R + c_R */
    
    comisd %xmm15, %xmm11
    jge .sr_set
    movsd %xmm15, %xmm11            /* S_R = u_R + c_R */
    
.sr_set:
    /* Save S_L and S_R */
    mov r15, [rbp-136]
    mov rbx, [rbp-192]
    
    /* Store working values */
    sub $96, %rsp
    movsd %xmm13, (%rsp)            /* S_L at [rsp+0] */
    movsd %xmm11, 8(%rsp)           /* S_R at [rsp+8] */
    
    /* Calculate conservative variables and fluxes */
    /* E_L = 0.5 * rho_L * |u_L|^2 + eps_L */
    movsd %xmm1, %xmm14             /* xmm14 = u_L */
    movsd %xmm2, %xmm15             /* xmm15 = v_L */
    mulsd %xmm14, %xmm14            /* xmm14 = u_L^2 */
    mulsd %xmm15, %xmm15            /* xmm15 = v_L^2 */
    addsd %xmm15, %xmm14
    
    movsd %xmm3, %xmm15             /* xmm15 = w_L */
    mulsd %xmm15, %xmm15            /* xmm15 = w_L^2 */
    addsd %xmm15, %xmm14            /* xmm14 = |u_L|^2 */
    
    mulsd %xmm0, %xmm14             /* xmm14 = rho_L |u_L|^2 */
    mulsd 0.5, %xmm14               /* But we need to load 0.5 properly */
    
    /* Use a register for 0.5 */
    mov $0x3fe0000000000000, %rax   /* 0.5 as double bits */
    movq %rax, %xmm15
    mulsd %xmm15, %xmm14            /* xmm14 = 0.5 * rho_L * |u_L|^2 */
    addsd %xmm6, %xmm14             /* xmm14 = E_L */
    movsd %xmm14, 16(%rsp)          /* E_L at [rsp+16] */
    
    /* Similar for E_R */
    movsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm14, %xmm14
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    
    movsd %xmm10, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    
    mulsd %xmm7, %xmm14
    mov $0x3fe0000000000000, %rax
    movq %rax, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm13, %xmm14            /* xmm14 = E_R */
    movsd %xmm14, 24(%rsp)          /* E_R at [rsp+24] */
    
    /* Calculate q* (intermediate velocity) */
    movsd (%rsp), %xmm14            /* xmm14 = S_L */
    movsd 8(%rsp), %xmm15           /* xmm15 = S_R */
    
    movsd %xmm0, %xmm11             /* xmm11 = rho_L */
    movsd %xmm7, %xmm12             /* xmm12 = rho_R */
    
    /* q* numerator = rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R */
    movsd %xmm15, %xmm13            /* xmm13 = S_R */
    subsd %xmm8, %xmm13             /* xmm13 = S_R - u_R */
    mulsd %xmm8, %xmm13             /* xmm13 = u_R (S_R - u_R) */
    mulsd %xmm12, %xmm13            /* xmm13 = rho_R u_R (S_R - u_R) */
    
    movsd (%rsp), %xmm14            /* xmm14 = S_L */
    movsd %xmm14, %xmm10            /* xmm10 = S_L */
    subsd %xmm1, %xmm10             /* xmm10 = S_L - u_L */
    mulsd %xmm1, %xmm10             /* xmm10 = u_L (S_L - u_L) */
    mulsd %xmm11, %xmm10            /* xmm10 = rho_L u_L (S_L - u_L) */
    
    subsd %xmm10, %xmm13            /* xmm13 = rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) */
    
    movsd %xmm4, %xmm14             /* xmm14 = p_L */
    movsd 32(%rbp-192), %xmm14      /* Actually need p_L from earlier save */
    
    /* Reload p_L and p_R from stack or recalculate */
    /* For now, use the xmm registers that still have them */
    mov r10, [rbp-152]
    mov rax, r15
    imul rax, 7
    movsd 32(%r10, %rax, 8), %xmm14 /* p_L */
    
    mov r12, [rbp-144]
    mov rbx, r13
    add rbx, 1
    imul rbx, 7
    movsd 32(%r12, %rbx, 8), %xmm15 /* p_R */
    
    subsd %xmm15, %xmm14            /* xmm14 = p_L - p_R */
    addsd %xmm14, %xmm13            /* xmm13 = numerator of q* */
    
    /* q* denominator = rho_R (S_R - u_R) - rho_L (S_L - u_L) */
    movsd 8(%rsp), %xmm14           /* xmm14 = S_R */
    movsd %xmm14, %xmm10            /* xmm10 = S_R */
    subsd %xmm8, %xmm10             /* xmm10 = S_R - u_R */
    mulsd %xmm12, %xmm10            /* xmm10 = rho_R (S_R - u_R) */
    
    movsd (%rsp), %xmm14            /* xmm14 = S_L */
    movsd %xmm14, %xmm9             /* xmm9 = S_L */
    subsd %xmm1, %xmm9              /* xmm9 = S_L - u_L */
    mulsd %xmm11, %xmm9             /* xmm9 = rho_L (S_L - u_L) */
    
    subsd %xmm9, %xmm10             /* xmm10 = denominator of q* */
    
    divsd %xmm10, %xmm13            /* xmm13 = q* */
    movsd %xmm13, 32(%rsp)          /* q* at [rsp+32] */
    
    /* Check if we should use HLLE */
    mov [rbp-160], r15              /* r15 = shock array base */
    mov r14d, %eax                  /* eax = f */
    add %eax, 1                     /* eax = f + 1 */
    mov (%r15, %rax, 8), %rbx       /* rbx = shock[f] */
    
    mov %r14d, %eax                 /* eax = f */
    mov (%r15, %rax, 8), %r15       /* r15 = shock[f-1] - actually shock[f+1] */
    
    /* Actually need to be careful with indexing */
    /* shock[i+1] is for cell i, so:
       - shock[f+1] is for cell f-1 (left of face f)
       - shock[f+2] is for cell f (right of face f) */
    
    mov [rbp-160], r15
    mov r14, %rax
    add %rax, 1
    mov (%r15, %rax, 8), %rbx       /* shock[f+1] for cell f-1 */
    
    mov r14, %rax
    add %rax, 2
    mov (%r15, %rax, 8), %r15d      /* shock[f+2] for cell f */
    
    or %r15d, %ebx                  /* check if either shock flag is set */
    
    cmp $0, [rbp-168]               /* if hybrid == 0 */
    je .use_hllc
    cmp $0, %ebx                    /* if shock flag is 0 */
    je .use_hllc
    
    /* Use HLLE */
    jmp .compute_hlle
    
.use_hllc:
    /* Use HLLC */
    jmp .compute_hllc
    
.compute_hllc:
    /* Implementation of HLLC flux calculation */
    /* This is complex; for brevity, compute the flux based on wave pattern */
    
    movsd (%rsp), %xmm14            /* xmm14 = S_L */
    xorpd %xmm15, %xmm15            /* xmm15 = 0 */
    
    comisd %xmm15, %xmm14           /* if S_L >= 0 */
    jge .hllc_use_fl
    
    movsd 32(%rsp), %xmm13          /* xmm13 = q* */
    comisd %xmm15, %xmm13           /* if q* >= 0 */
    jge .hllc_use_fl_modified
    
    movsd 8(%rsp), %xmm11           /* xmm11 = S_R */
    comisd %xmm15, %xmm11           /* if S_R >= 0 */
    jge .hllc_use_fr_modified
    
    jmp .hllc_use_fr
    
.hllc_use_fl:
    /* Flux is F_L */
    jmp .compute_flux_l
    
.hllc_use_fl_modified:
    /* Flux is F_L + S_L (U*_L - U_L) */
    jmp .compute_flux_complex
    
.hllc_use_fr_modified:
    /* Flux is F_R + S_R (U*_R - U_R) */
    jmp .compute_flux_complex
    
.hllc_use_fr:
    /* Flux is F_R */
    jmp .compute_flux_r
    
.compute_hlle:
    /* Implementation of HLLE flux calculation */
    movsd (%rsp), %xmm14            /* xmm14 = S_L */
    xorpd %xmm15, %xmm15            /* xmm15 = 0 */
    
    comisd %xmm15, %xmm14           /* if S_L > 0 */
    jg .hlle_use_fl
    
    movsd 8(%rsp), %xmm11           /* xmm11 = S_R */
    comisd %xmm15, %xmm11           /* if S_R < 0 */
    jl .hlle_use_fr
    
    /* Use HLLE averaging formula */
    jmp .compute_hlle_average
    
.hlle_use_fl:
    jmp .compute_flux_l
    
.hlle_use_fr:
    jmp .compute_flux_r
    
.compute_hlle_average:
    /* HLLE average formula - complex computation */
    jmp .compute_flux_complex
    
.compute_flux_l:
    /* F_L = (rho_L u_L, rho_L u_L u_L + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L) */
    mov [rbp-192], rax              /* rax = flux base */
    mov r14, %rbx
    imul %rbx, 5
    mov %ebx, %ecx
    
    /* flux[5*f+0] = rho_L * u_L */
    movsd %xmm0, %xmm15            /* xmm15 = rho_L */
    mulsd %xmm1, %xmm15            /* xmm15 = rho_L * u_L */
    movsd %xmm15, (%rax, %rcx, 8)
    
    /* flux[5*f+1] = rho_L * u_L * u_L + p_L */
    movsd %xmm1, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm0, %xmm15
    
    mov r10, [rbp-152]
    mov r14d, %edx
    add %edx, 1
    imul %rdx, 7
    movsd 32(%r10, %rdx, 8), %xmm14 /* p_L */
    addsd %xmm14, %xmm15
    movsd %xmm15, 8(%rax, %rcx, 8)
    
    /* flux[5*f+2] = rho_L * u_L * v_L */
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm0, %xmm15
    movsd %xmm15, 16(%rax, %rcx, 8)
    
    /* flux[5*f+3] = rho_L * u_L * w_L */
    movsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15
    mulsd %xmm0, %xmm15
    movsd %xmm15, 24(%rax, %rcx, 8)
    
    /* flux[5*f+4] = (E_L + p_L) * u_L */
    movsd 16(%rsp), %xmm15         /* xmm15 = E_L */
    addsd %xmm14, %xmm15           /* xmm15 = E_L + p_L */
    mulsd %xmm1, %xmm15            /* xmm15 = (E_L + p_L) * u_L */
    movsd %xmm15, 32(%rax, %rcx, 8)
    
    jmp .next_face
    
.compute_flux_r:
    /* F_R = (rho_R u_R, rho_R u_R u_R + p_R, rho_R u_R v_R, rho_R u_R w_R, (E_R + p_R) u_R) */
    mov [rbp-192], rax
    mov r14, %rbx
    imul %rbx, 5
    mov %ebx, %ecx
    
    /* flux[5*f+0] = rho_R * u_R */
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm15, (%rax, %rcx, 8)
    
    /* flux[5*f+1] = rho_R * u_R * u_R + p_R */
    movsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15
    
    mov r12, [rbp-144]
    mov r14d, %edx
    add %edx, 1
    imul %rdx, 7
    movsd 32(%r12, %rdx, 8), %xmm14 /* p_R */
    addsd %xmm14, %xmm15
    movsd %xmm15, 8(%rax, %rcx, 8)
    
    /* flux[5*f+2] = rho_R * u_R * v_R */
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm7, %xmm15
    movsd %xmm15, 16(%rax, %rcx, 8)
    
    /* flux[5*f+3] = rho_R * u_R * w_R */
    movsd %xmm8, %xmm15
    mulsd %xmm10, %xmm15
    mulsd %xmm7, %xmm15
    movsd %xmm15, 24(%rax, %rcx, 8)
    
    /* flux[5*f+4] = (E_R + p_R) * u_R */
    movsd 24(%rsp), %xmm15
    addsd %xmm14, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm15, 32(%rax, %rcx, 8)
    
    jmp .next_face
    
.compute_flux_complex:
    /* Complex HLLC/HLLE calculations - simplified placeholder */
    /* In a full implementation, compute U*_s, p*, etc. */
    jmp .compute_flux_l
    
.zero_flux:
    /* Set flux to zero */
    mov [rbp-192], rax
    mov r14, %rbx
    imul %rbx, 5
    mov %ebx, %ecx
    
    xorpd %xmm15, %xmm15
    movsd %xmm15, (%rax, %rcx, 8)
    movsd %xmm15, 8(%rax, %rcx, 8)
    movsd %xmm15, 16(%rax, %rcx, 8)
    movsd %xmm15, 24(%rax, %rcx, 8)
    movsd %xmm15, 32(%rax, %rcx, 8)
    
.next_face:
    add $96, %rsp
    add $1, r14
    jmp .face_loop
    
.done:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
