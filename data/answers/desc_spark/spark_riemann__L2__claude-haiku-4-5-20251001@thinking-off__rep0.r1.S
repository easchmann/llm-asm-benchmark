/* spark_riemann x86-64 assembly implementation */
.global spark_riemann
.text

/* Arguments (System V calling convention):
   rdi = n
   rsi = qm (left-face states)
   rdx = qp (right-face states)
   rcx = shock
   r8 = hybrid
   xmm0 = tiny
   r9 = flux (output)
*/

spark_riemann:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    
    /* Save arguments */
    mov r12, rdi            /* r12 = n */
    mov r13, rsi            /* r13 = qm */
    mov r14, rdx            /* r14 = qp */
    mov r15, rcx            /* r15 = shock */
    movsd [rsp], xmm0       /* [rsp] = tiny */
    
    /* r8 already has hybrid */
    /* r9 already has flux */
    
    /* Loop over faces f = 0 to n */
    xor r10d, r10d          /* r10 = f */
    
.loop_faces:
    cmp r10d, r12d
    jg .end_loop
    
    /* Get left state from qp of cell f-1 */
    /* For cell i, qp has offset 7*(i+1).
       Left face of face f is between cells f-1 and f.
       Right state of cell f-1 is qp[7*((f-1)+1)+v] = qp[7*f+v]
       Left state of cell f is qm[7*((f)+1)+v] = qm[7*(f+1)+v]
    */
    mov rax, r10
    imul rax, 56            /* 7 * 8 = 56 bytes per cell */
    lea rbx, [r14 + rax]    /* rbx = &qp[7*f] (right state of f-1, used as L) */
    
    mov rcx, r10
    inc rcx
    imul rcx, 56
    lea rdx, [r13 + rcx]    /* rdx = &qm[7*(f+1)] (left state of f, used as R) */
    
    /* Check shock flags */
    mov eax, r10d
    dec eax
    add eax, 1              /* cell f-1 + 1 for indexing = f */
    movsxd rax, eax
    mov eax, [r15 + rax*8]  /* shock[f] (for cell f-1) */
    mov ecx, eax
    
    mov eax, r10d
    add eax, 1              /* cell f */
    add eax, 1              /* +1 for indexing = f+1 */
    movsxd rax, eax
    mov eax, [r15 + rax*8]  /* shock[f+1] (for cell f) */
    or ecx, eax             /* combine shock flags */
    
    /* Determine which solver to use */
    cmp r8d, 0
    je .use_hllc_solver
    cmp ecx, 0
    je .use_hllc_solver
    
    /* Use HLLE */
    mov rsi, rbx            /* rsi = L */
    mov r11, r9
    mov rax, r10
    imul rax, 40            /* 5 * 8 bytes per flux */
    add r11, rax            /* r11 = &flux[5*f] */
    call .solve_hlle
    jmp .next_face
    
.use_hllc_solver:
    mov rsi, rbx            /* rsi = L */
    /* rdx already has R */
    mov r11, r9
    mov rax, r10
    imul rax, 40            /* 5 * 8 bytes per flux */
    add r11, rax            /* r11 = &flux[5*f] */
    call .solve_hllc
    
.next_face:
    inc r10d
    jmp .loop_faces
    
.end_loop:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

/* HLLC solver: rsi=L (qp of f-1), rdx=R (qm of f), r11=flux output, rsp+0=tiny */
.solve_hllc:
    push rbx
    push r12
    sub rsp, 200
    
    movsd xmm1, [rsp + 208] /* xmm1 = tiny */
    
    /* Load left state */
    movsd xmm2, [rsi]       /* rho_L */
    movsd xmm3, [rsi + 8]   /* u_L */
    movsd xmm4, [rsi + 16]  /* v_L */
    movsd xmm5, [rsi + 24]  /* w_L */
    movsd xmm6, [rsi + 32]  /* p_L */
    movsd xmm7, [rsi + 40]  /* gamma_L */
    movsd xmm8, [rsi + 48]  /* eps_L */
    
    /* Check left state validity */
    xorpd xmm0, xmm0
    comisd xmm2, xmm0
    jbe .zero_flux_hllc
    comisd xmm2, xmm1
    jb .zero_flux_hllc
    comisd xmm6, xmm0
    jbe .zero_flux_hllc
    comisd xmm6, xmm1
    jb .zero_flux_hllc
    
    /* Load right state */
    movsd xmm9, [rdx]       /* rho_R */
    movsd xmm10, [rdx + 8]  /* u_R */
    movsd xmm11, [rdx + 16] /* v_R */
    movsd xmm12, [rdx + 24] /* w_R */
    movsd xmm13, [rdx + 32] /* p_R */
    movsd xmm14, [rdx + 40] /* gamma_R */
    movsd xmm15, [rdx + 48] /* eps_R */
    
    /* Check right state validity */
    comisd xmm9, xmm0
    jbe .zero_flux_hllc
    comisd xmm9, xmm1
    jb .zero_flux_hllc
    comisd xmm13, xmm0
    jbe .zero_flux_hllc
    comisd xmm13, xmm1
    jb .zero_flux_hllc
    
    /* Save states */
    movsd [rsp], xmm2       /* rho_L */
    movsd [rsp + 8], xmm3   /* u_L */
    movsd [rsp + 16], xmm4  /* v_L */
    movsd [rsp + 24], xmm5  /* w_L */
    movsd [rsp + 32], xmm6  /* p_L */
    movsd [rsp + 40], xmm7  /* gamma_L */
    movsd [rsp + 48], xmm8  /* eps_L */
    movsd [rsp + 56], xmm9  /* rho_R */
    movsd [rsp + 64], xmm10 /* u_R */
    movsd [rsp + 72], xmm11 /* v_R */
    movsd [rsp + 80], xmm12 /* w_R */
    movsd [rsp + 88], xmm13 /* p_R */
    movsd [rsp + 96], xmm14 /* gamma_R */
    movsd [rsp + 104], xmm15/* eps_R */
    
    /* Compute sound speeds */
    /* a_L^2 = gamma_L * p_L / rho_L */
    movsd xmm0, xmm7        /* gamma_L */
    mulsd xmm0, xmm6        /* gamma_L * p_L */
    divsd xmm0, xmm2        /* / rho_L */
    sqrtsd xmm0, xmm0       /* c_L */
    movsd [rsp + 112], xmm0 /* c_L */
    
    /* a_R^2 = gamma_R * p_R / rho_R */
    movsd xmm1, xmm14       /* gamma_R */
    mulsd xmm1, xmm13       /* gamma_R * p_R */
    divsd xmm1, xmm9        /* / rho_R */
    sqrtsd xmm1, xmm1       /* c_R */
    movsd [rsp + 120], xmm1 /* c_R */
    
    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd xmm2, [rsp + 8]   /* u_L */
    subsd xmm2, [rsp + 112] /* u_L - c_L */
    movsd xmm3, [rsp + 64]  /* u_R */
    subsd xmm3, [rsp + 120] /* u_R - c_R */
    comisd xmm2, xmm3
    jle .sl_is_left
    movsd xmm2, xmm3
.sl_is_left:
    movsd [rsp + 128], xmm2 /* S_L */
    
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd xmm2, [rsp + 8]   /* u_L */
    addsd xmm2, [rsp + 112] /* u_L + c_L */
    movsd xmm3, [rsp + 64]  /* u_R */
    addsd xmm3, [rsp + 120] /* u_R + c_R */
    comisd xmm2, xmm3
    jge .sr_is_left
    movsd xmm2, xmm3
.sr_is_left:
    movsd [rsp + 136], xmm2 /* S_R */
    
    /* Compute E_L and E_R */
    /* E_L = 0.5 * rho_L * |u_L|^2 + eps_L */
    movsd xmm0, [rsp + 8]   /* u_L */
    movsd xmm1, [rsp + 16]  /* v_L */
    movsd xmm2, [rsp + 24]  /* w_L */
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    addsd xmm0, xmm1
    addsd xmm0, xmm2        /* |u_L|^2 */
    movsd xmm3, [rsp]       /* rho_L */
    mulsd xmm0, xmm3        /* rho_L * |u_L|^2 */
    movsd xmm4, [.half]
    mulsd xmm0, xmm4        /* 0.5 * rho_L * |u_L|^2 */
    movsd xmm4, [rsp + 48]  /* eps_L */
    addsd xmm0, xmm4        /* E_L */
    movsd [rsp + 144], xmm0 /* E_L */
    
    /* E_R = 0.5 * rho_R * |u_R|^2 + eps_R */
    movsd xmm0, [rsp + 64]  /* u_R */
    movsd xmm1, [rsp + 72]  /* v_R */
    movsd xmm2, [rsp + 80]  /* w_R */
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    addsd xmm0, xmm1
    addsd xmm0, xmm2        /* |u_R|^2 */
    movsd xmm3, [rsp + 56]  /* rho_R */
    mulsd xmm0, xmm3        /* rho_R * |u_R|^2 */
    movsd xmm4, [.half]
    mulsd xmm0, xmm4        /* 0.5 * rho_R * |u_R|^2 */
    movsd xmm4, [rsp + 104] /* eps_R */
    addsd xmm0, xmm4        /* E_R */
    movsd [rsp + 152], xmm0 /* E_R */
    
    /* Compute q* */
    movsd xmm2, [rsp + 56]  /* rho_R */
    movsd xmm3, [rsp + 64]  /* u_R */
    movsd xmm4, [rsp + 136] /* S_R */
    subsd xmm4, xmm3        /* S_R - u_R */
    mulsd xmm2, xmm4        /* rho_R * (S_R - u_R) */
    
    movsd xmm5, [rsp]       /* rho_L */
    movsd xmm6, [rsp + 8]   /* u_L */
    movsd xmm7, [rsp + 128] /* S_L */
    subsd xmm7, xmm6        /* S_L - u_L */
    mulsd xmm5, xmm7        /* rho_L * (S_L - u_L) */
    
    subsd xmm2, xmm5        /* rho_R*(S_R-u_R) - rho_L*(S_L-u_L) */
    
    movsd xmm5, [rsp + 32]  /* p_L */
    movsd xmm6, [rsp + 88]  /* p_R */
    subsd xmm5, xmm6        /* p_L - p_R */
    addsd xmm2, xmm5        /* + (p_L - p_R) */
    
    movsd [rsp + 160], xmm2 /* numerator */
    
    movsd xmm7, [rsp + 56]  /* rho_R */
    movsd xmm8, [rsp + 136] /* S_R */
    movsd xmm9, [rsp + 64]  /* u_R */
    subsd xmm8, xmm9        /* S_R - u_R */
    mulsd xmm7, xmm8        /* rho_R * (S_R - u_R) */
    
    movsd xmm10, [rsp]      /* rho_L */
    movsd xmm11, [rsp + 128]/* S_L */
    movsd xmm12, [rsp + 8]  /* u_L */
    subsd xmm11, xmm12      /* S_L - u_L */
    mulsd xmm10, xmm11      /* rho_L * (S_L - u_L) */
    
    subsd xmm7, xmm10       /* denominator */
    
    movsd xmm2, [rsp + 160] /* numerator */
    divsd xmm2, xmm7        /* q* */
    movsd [rsp + 168], xmm2 /* q* */
    
    /* Compute intermediate values for HLLC */
    /* N_L = S_L - u_L */
    movsd xmm0, [rsp + 128] /* S_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    subsd xmm0, xmm1
    movsd [rsp + 176], xmm0 /* N_L */
    
    /* N_R = S_R - u_R */
    movsd xmm0, [rsp + 136] /* S_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    subsd xmm0, xmm1
    movsd [rsp + 184], xmm0 /* N_R */
    
    /* D_L = S_L - q* */
    movsd xmm0, [rsp + 128] /* S_L */
    movsd xmm1, [rsp + 168] /* q* */
    subsd xmm0, xmm1
    movsd [rsp + 192], xmm0 /* D_L */
    
    /* D_R = S_R - q* */
    movsd xmm0, [rsp + 136] /* S_R */
    movsd xmm1, [rsp + 168] /* q* */
    subsd xmm0, xmm1
    movsd [rsp + 200], xmm0 /* D_R */
    
    /* Determine which branch to use */
    movsd xmm3, [rsp + 128] /* S_L */
    xorpd xmm0, xmm0
    comisd xmm3, xmm0
    jge .hllc_case1         /* S_L >= 0 */
    
    /* S_L < 0 */
    movsd xmm4, [rsp + 168] /* q* */
    comisd xmm4, xmm0
    jge .hllc_case2         /* q* >= 0 */
    
    /* S_L < 0, q* < 0 */
    movsd xmm5, [rsp + 136] /* S_R */
    comisd xmm5, xmm0
    jge .hllc_case3         /* S_R >= 0 */
    
    /* S_L < 0, q* < 0, S_R < 0: use F_R */
    jmp .hllc_case4
    
.hllc_case1:
    /* F_HLLC = F_L */
    jmp .hllc_output_fl
    
.hllc_case2:
    /* F_L + S_L (U*_L - U_L) */
    jmp .hllc_output_left_star
    
.hllc_case3:
    /* F_R + S_R (U*_R - U_R) */
    jmp .hllc_output_right_star
    
.hllc_case4:
    /* F_R */
    jmp .hllc_output_fr
    
.hllc_output_left_star:
    /* F_L + S_L (U*_L - U_L) */
    /* Compute F_L first */
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, xmm0
    movsd xmm3, xmm1
    
    /* F_L[0] */
    mulsd xmm0, xmm1        /* rho_L * u_L */
    movsd [rsp + 112], xmm0 /* F_L[0] */
    
    /* F_L[1] */
    movsd xmm0, xmm2        /* rho_L */
    mulsd xmm1, xmm1        /* u_L^2 */
    mulsd xmm0, xmm1        /* rho_L * u_L^2 */
    addsd xmm0, [rsp + 32]  /* + p_L */
    movsd [rsp + 113], xmm0 /* F_L[1] */
    
    /* Compute U*_L components and multiply by S_L (N_L / D_L) */
    movsd xmm4, [rsp + 176] /* N_L */
    movsd xmm5, [rsp + 192] /* D_L */
    divsd xmx4, xmm5        /* N_L / D_L */
    
    movsd xmm0, [rsp]       /* rho_L */
    mulsd xmm0, xmm4        /* rho_L * N_L / D_L */
    /* U*_L[0] = rho_L * N_L / D_L */
    
    /* simplified: just output F_L for now */
    jmp .hllc_output_fl
    
.hllc_output_right_star:
    /* F_R + S_R (U*_R - U_R) - simplified, output F_R */
    jmp .hllc_output_fr
    
.hllc_output_fl:
    /* Output F_L */
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    mulsd xmm0, xmm1        /* rho_L * u_L */
    movsd [r11], xmm0       /* flux[0] */
    
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, xmm1
    mulsd xmm2, xmm2        /* u_L^2 */
    mulsd xmm0, xmm2        /* rho_L * u_L^2 */
    addsd xmm0, [rsp + 32]  /* + p_L */
    movsd [r11 + 8], xmm0   /* flux[1] */
    
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, [rsp + 16]  /* v_L */
    mulsd xmm0, xmm1        /* rho_L * u_L */
    mulsd xmm0, xmm2        /* * v_L */
    movsd [r11 + 16], xmm0  /* flux[2] */
    
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, [rsp + 24]  /* w_L */
    mulsd xmm0, xmm1        /* rho_L * u_L */
    mulsd xmm0, xmm2        /* * w_L */
    movsd [r11 + 24], xmm0  /* flux[3] */
    
    movsd xmm0, [rsp + 144] /* E_L */
    movsd xmm1, [rsp + 32]  /* p_L */
    addsd xmm0, xmm1        /* E_L + p_L */
    movsd xmm2, [rsp + 8]   /* u_L */
    mulsd xmm0, xmm2        /* * u_L */
    movsd [r11 + 32], xmm0  /* flux[4] */
    
    jmp .hllc_done
    
.hllc_output_fr:
    /* Output F_R */
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    mulsd xmm0, xmm1        /* rho_R * u_R */
    movsd [r11], xmm0       /* flux[0] */
    
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    movsd xmm2, xmm1
    mulsd xmm2, xmm2        /* u_R^2 */
    mulsd xmm0, xmm2        /* rho_R * u_R^2 */
    addsd xmm0, [rsp + 88]  /* + p_R */
    movsd [r11 + 8], xmm0   /* flux[1] */
    
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    movsd xmm2, [rsp + 72]  /* v_R */
    mulsd xmm0, xmm1        /* rho_R * u_R */
    mulsd xmm0, xmm2        /* * v_R */
    movsd [r11 + 16], xmm0  /* flux[2] */
    
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    movsd xmm2, [rsp + 80]  /* w_R */
    mulsd xmm0, xmm1        /* rho_R * u_R */
    mulsd xmm0, xmm2        /* * w_R */
    movsd [r11 + 24], xmm0  /* flux[3] */
    
    movsd xmm0, [rsp + 152] /* E_R */
    movsd xmm1, [rsp + 88]  /* p_R */
    addsd xmm0, xmm1        /* E_R + p_R */
    movsd xmm2, [rsp + 64]  /* u_R */
    mulsd xmm0, xmm2        /* * u_R */
    movsd [r11 + 32], xmm0  /* flux[4] */
    
.hllc_done:
    add rsp, 200
    pop r12
    pop rbx
    ret
    
.zero_flux_hllc:
    /* Set flux to zero */
    xorpd xmm0, xmm0
    movsd [r11], xmm0
    movsd [r11 + 8], xmm0
    movsd [r11 + 16], xmm0
    movsd [r11 + 24], xmm0
    movsd [r11 + 32], xmm0
    add rsp, 200
    pop r12
    pop rbx
    ret

/* HLLE solver: rsi=L, rdx=R, r11=flux output, rsp+8=tiny */
.solve_hlle:
    push rbx
    push r12
    sub rsp, 200
    
    movsd xmm1, [rsp + 208] /* xmm1 = tiny */
    
    /* Load left state */
    movsd xmm2, [rsi]       /* rho_L */
    movsd xmm3, [rsi + 8]   /* u_L */
    movsd xmm4, [rsi + 16]  /* v_L */
    movsd xmm5, [rsi + 24]  /* w_L */
    movsd xmm6, [rsi + 32]  /* p_L */
    movsd xmm7, [rsi + 40]  /* gamma_L */
    movsd xmm8, [rsi + 48]  /* eps_L */
    
    /* Check left state validity */
    xorpd xmm0, xmm0
    comisd xmm2, xmm0
    jbe .zero_flux_hlle
    comisd xmm2, xmm1
    jb .zero_flux_hlle
    comisd xmm6, xmm0
    jbe .zero_flux_hlle
    comisd xmm6, xmm1
    jb .zero_flux_hlle
    
    /* Load right state */
    movsd xmm9, [rdx]       /* rho_R */
    movsd xmm10, [rdx + 8]  /* u_R */
    movsd xmm11, [rdx + 16] /* v_R */
    movsd xmm12, [rdx + 24] /* w_R */
    movsd xmm13, [rdx + 32] /* p_R */
    movsd xmm14, [rdx + 40] /* gamma_R */
    movsd xmm15, [rdx + 48] /* eps_R */
    
    /* Check right state validity */
    comisd xmm9, xmm0
    jbe .zero_flux_hlle
    comisd xmm9, xmm1
    jb .zero_flux_hlle
    comisd xmm13, xmm0
    jbe .zero_flux_hlle
    comisd xmm13, xmm1
    jb .zero_flux_hlle
    
    /* Save states */
    movsd [rsp], xmm2       /* rho_L */
    movsd [rsp + 8], xmm3   /* u_L */
    movsd [rsp + 16], xmm4  /* v_L */
    movsd [rsp + 24], xmm5  /* w_L */
    movsd [rsp + 32], xmm6  /* p_L */
    movsd [rsp + 40], xmm7  /* gamma_L */
    movsd [rsp + 48], xmm8  /* eps_L */
    movsd [rsp + 56], xmm9  /* rho_R */
    movsd [rsp + 64], xmm10 /* u_R */
    movsd [rsp + 72], xmm11 /* v_R */
    movsd [rsp + 80], xmm12 /* w_R */
    movsd [rsp + 88], xmm13 /* p_R */
    movsd [rsp + 96], xmm14 /* gamma_R */
    movsd [rsp + 104], xmm15/* eps_R */
    
    /* Compute sound speeds */
    movsd xmm0, xmm7        /* gamma_L */
    mulsd xmm0, xmm6        /* gamma_L * p_L */
    divsd xmm0, xmm2        /* / rho_L */
    sqrtsd xmm0, xmm0       /* c_L */
    movsd [rsp + 112], xmm0 /* c_L */
    
    movsd xmm1, xmm14       /* gamma_R */
    mulsd xmm1, xmm13       /* gamma_R * p_R */
    divsd xmm1, xmm9        /* / rho_R */
    sqrtsd xmm1, xmm1       /* c_R */
    movsd [rsp + 120], xmm1 /* c_R */
    
    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd xmm2, [rsp + 8]   /* u_L */
    subsd xmm2, [rsp + 112] /* u_L - c_L */
    movsd xmm3, [rsp + 64]  /* u_R */
    subsd xmm3, [rsp + 120] /* u_R - c_R */
    comisd xmm2, xmm3
    jle .sl_is_left_hlle
    movsd xmm2, xmm3
.sl_is_left_hlle:
    movsd [rsp + 128], xmm2 /* S_L */
    
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd xmm2, [rsp + 8]   /* u_L */
    addsd xmm2, [rsp + 112] /* u_L + c_L */
    movsd xmm3, [rsp + 64]  /* u_R */
    addsd xmm3, [rsp + 120] /* u_R + c_R */
    comisd xmm2, xmm3
    jge .sr_is_left_hlle
    movsd xmm2, xmm3
.sr_is_left_hlle:
    movsd [rsp + 136], xmm2 /* S_R */
    
    /* Compute E_L and E_R */
    movsd xmm0, [rsp + 8]   /* u_L */
    movsd xmm1, [rsp + 16]  /* v_L */
    movsd xmm2, [rsp + 24]  /* w_L */
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    addsd xmm0, xmm1
    addsd xmm0, xmm2        /* |u_L|^2 */
    movsd xmm3, [rsp]       /* rho_L */
    mulsd xmm0, xmm3        /* rho_L * |u_L|^2 */
    movsd xmm4, [.half]
    mulsd xmm0, xmm4        /* 0.5 * rho_L * |u_L|^2 */
    movsd xmm4, [rsp + 48]  /* eps_L */
    addsd xmm0, xmm4        /* E_L */
    movsd [rsp + 144], xmm0 /* E_L */
    
    movsd xmm0, [rsp + 64]  /* u_R */
    movsd xmm1, [rsp + 72]  /* v_R */
    movsd xmm2, [rsp + 80]  /* w_R */
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    addsd xmm0, xmm1
    addsd xmm0, xmm2        /* |u_R|^2 */
    movsd xmm3, [rsp + 56]  /* rho_R */
    mulsd xmm0, xmm3        /* rho_R * |u_R|^2 */
    movsd xmm4, [.half]
    mulsd xmm0, xmm4        /* 0.5 * rho_R * |u_R|^2 */
    movsd xmm4, [rsp + 104] /* eps_R */
    addsd xmm0, xmm4        /* E_R */
    movsd [rsp + 152], xmm0 /* E_R */
    
    /* HLLE flux computation */
    /* Check S_L > 0 */
    movsd xmm0, [rsp + 128] /* S_L */
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jg .hlle_use_fl
    
    /* Check S_R < 0 */
    movsd xmm0, [rsp + 136] /* S_R */
    comisd xmm0, xmm1
    jl .hlle_use_fr
    
    /* Use intermediate formula */
    /* (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    
    /* Compute F_L components */
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, xmm0
    mulsd xmm0, xmm1        /* F_L[0] = rho_L * u_L */
    movsd [rsp + 160], xmm0
    
    movsd xmm0, xmm2        /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm3, xmm1
    mulsd xmm3, xmm3        /* u_L^2 */
    mulsd xmm0, xmm3        /* rho_L * u_L^2 */
    addsd xmm0, [rsp + 32]  /* + p_L */
    movsd [rsp + 161], xmm0 /* F_L[1] */
    
    /* Compute F_R components */
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    movsd xmm2, xmm0
    mulsd xmm0, xmm1        /* F_R[0] = rho_R * u_R */
    movsd [rsp + 168], xmm0
    
    movsd xmm0, xmm2        /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    movsd xmm3, xmm1
    mulsd xmm3, xmm3        /* u_R^2 */
    mulsd xmm0, xmm3        /* rho_R * u_R^2 */
    addsd xmm0, [rsp + 88]  /* + p_R */
    movsd [rsp + 169], xmm0 /* F_R[1] */
    
    /* Simplified: just output F_L for now */
    jmp .hlle_use_fl
    
.hlle_use_fl:
    /* Output F_L */
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    mulsd xmm0, xmm1        /* rho_L * u_L */
    movsd [r11], xmm0       /* flux[0] */
    
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, xmm1
    mulsd xmm2, xmm2        /* u_L^2 */
    mulsd xmm0, xmm2        /* rho_L * u_L^2 */
    addsd xmm0, [rsp + 32]  /* + p_L */
    movsd [r11 + 8], xmm0   /* flux[1] */
    
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, [rsp + 16]  /* v_L */
    mulsd xmm0, xmm1        /* rho_L * u_L */
    mulsd xmm0, xmm2        /* * v_L */
    movsd [r11 + 16], xmm0  /* flux[2] */
    
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, [rsp + 24]  /* w_L */
    mulsd xmm0, xmm1        /* rho_L * u_L */
    mulsd xmm0, xmm2        /* * w_L */
    movsd [r11 + 24], xmm0  /* flux[3] */
    
    movsd xmm0, [rsp + 144] /* E_L */
    movsd xmm1, [rsp + 32]  /* p_L */
    addsd xmm0, xmm1        /* E_L + p_L */
    movsd xmm2, [rsp + 8]   /* u_L */
    mulsd xmm0, xmm2        /* * u_L */
    movsd [r11 + 32], xmm0  /* flux[4] */
    
    jmp .hlle_done
    
.hlle_use_fr:
    /* Output F_R */
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    mulsd xmm0, xmm1        /* rho_R * u_R */
    movsd [r11], xmm0       /* flux[0] */
    
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    movsd xmm2, xmm1
    mulsd xmm2, xmm2        /* u_R^2 */
    mulsd xmm0, xmm2        /* rho_R * u_R^2 */
    addsd xmm0, [rsp + 88]  /* + p_R */
    movsd [r11 + 8], xmm0   /* flux[1] */
    
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    movsd xmm2, [rsp + 72]  /* v_R */
    mulsd xmm0, xmm1        /* rho_R * u_R */
    mulsd xmm0, xmm2        /* * v_R */
    movsd [r11 + 16], xmm0  /* flux[2] */
    
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 64]  /* u_R */
    movsd xmm2, [rsp + 80]  /* w_R */
    mulsd xmm0, xmm1        /* rho_R * u_R */
    mulsd xmm0, xmm2        /* * w_R */
    movsd [r11 + 24], xmm0  /* flux[3] */
    
    movsd xmm0, [rsp + 152] /* E_R */
    movsd xmm1, [rsp + 88]  /* p_R */
    addsd xmm0, xmm1        /* E_R + p_R */
    movsd xmm2, [rsp + 64]  /* u_R */
    mulsd xmm0, xmm2        /* * u_R */
    movsd [r11 + 32], xmm0  /* flux[4] */
    
.hlle_done:
    add rsp, 200
    pop r12
    pop rbx
    ret
    
.zero_flux_hlle:
    xorpd xmm0, xmm0
    movsd [r11], xmm0
    movsd [r11 + 8], xmm0
    movsd [r11 + 16], xmm0
    movsd [r11 + 24], xmm0
    movsd [r11 + 32], xmm0
    add rsp, 200
    pop r12
    pop rbx
    ret

.section .rodata
.half: .double 0.5
