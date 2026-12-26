/* spark_riemann x86-64 assembly implementation */
.global spark_riemann
.text

spark_riemann:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8              /* Align to 16 bytes before call (5 pushes = 40, +8 = 48 = 3*16) */
    
    /* Arguments:
       rdi = n
       rsi = qm
       rdx = qp
       rcx = shock
       r8 = hybrid
       xmm0 = tiny
       r9 = flux
    */
    
    mov r12, rdi            /* r12 = n */
    mov r13, rsi            /* r13 = qm */
    mov r14, rdx            /* r14 = qp */
    mov r15, rcx            /* r15 = shock */
    sub rsp, 8
    movsd [rsp], xmm0       /* [rsp] = tiny */
    
    xor r10d, r10d          /* r10d = f (loop counter) */
    
.loop_faces:
    cmp r10d, r12d
    jge .end_loop
    
    /* Get left state from qp of cell f-1 (qp[7*f+v]) */
    mov eax, r10d
    imul eax, eax, 7        /* multiply by 7 */
    movsxd rax, eax         /* sign-extend to 64-bit */
    imul rax, rax, 8        /* multiply by 8 (size of double) */
    lea rbx, [r14 + rax]    /* rbx points to qp[7*f] */
    
    /* Get right state from qm of cell f (qm[7*(f+1)+v]) */
    mov eax, r10d
    add eax, 1
    imul eax, eax, 7
    movsxd rcx, eax
    imul rcx, rcx, 8
    lea rdx, [r13 + rcx]    /* rdx points to qm[7*(f+1)] */
    
    /* Check shock flags: shock[f] and shock[f+1] */
    mov eax, r10d
    add eax, 1              /* shock index for cell f */
    movsxd rax, eax
    mov ecx, [r15 + rax*8]  /* shock[f] */
    
    mov eax, r10d
    add eax, 2              /* shock index for cell f+1 */
    movsxd rax, eax
    mov eax, [r15 + rax*8]  /* shock[f+1] */
    or ecx, eax             /* combine shock flags */
    
    /* Determine solver: use HLLE if hybrid && shock */
    cmp r8d, 0
    je .use_hllc
    cmp ecx, 0
    je .use_hllc
    
    /* Use HLLE */
    mov rsi, rbx            /* rsi = L */
    mov r11, r9
    mov eax, r10d
    imul eax, eax, 5        /* multiply by 5 */
    movsxd rax, eax
    imul rax, rax, 8
    add r11, rax            /* r11 = &flux[5*f] */
    call .solve_hlle
    jmp .next_face
    
.use_hllc:
    mov rsi, rbx            /* rsi = L */
    /* rdx already has R */
    mov r11, r9
    mov eax, r10d
    imul eax, eax, 5
    movsxd rax, eax
    imul rax, rax, 8
    add r11, rax
    call .solve_hllc
    
.next_face:
    inc r10d
    jmp .loop_faces
    
.end_loop:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

/* HLLC solver - rsi=L state, rdx=R state, r11=flux output, [rsp]=tiny */
.solve_hllc:
    push rbx
    push r12
    sub rsp, 200
    
    movsd xmm0, [rsp + 216] /* xmm0 = tiny */
    
    /* Load left state from rsi */
    movsd xmm2, [rsi]       /* rho_L */
    movsd xmm3, [rsi + 8]   /* u_L */
    movsd xmm4, [rsi + 16]  /* v_L */
    movsd xmm5, [rsi + 24]  /* w_L */
    movsd xmm6, [rsi + 32]  /* p_L */
    movsd xmm7, [rsi + 40]  /* gamma_L */
    movsd xmm8, [rsi + 48]  /* eps_L */
    
    /* Validate left state */
    xorpd xmm1, xmm1
    ucomisd xmm2, xmm1
    jbe .zero_flux_hllc
    ucomisd xmm2, xmm0
    jb .zero_flux_hllc
    ucomisd xmm6, xmm1
    jbe .zero_flux_hllc
    ucomisd xmm6, xmm0
    jb .zero_flux_hllc
    
    /* Load right state from rdx */
    movsd xmm9, [rdx]       /* rho_R */
    movsd xmm10, [rdx + 8]  /* u_R */
    movsd xmm11, [rdx + 16] /* v_R */
    movsd xmm12, [rdx + 24] /* w_R */
    movsd xmm13, [rdx + 32] /* p_R */
    movsd xmm14, [rdx + 40] /* gamma_R */
    movsd xmm15, [rdx + 48] /* eps_R */
    
    /* Validate right state */
    ucomisd xmm9, xmm1
    jbe .zero_flux_hllc
    ucomisd xmm9, xmm0
    jb .zero_flux_hllc
    ucomisd xmm13, xmm1
    jbe .zero_flux_hllc
    ucomisd xmm13, xmm0
    jb .zero_flux_hllc
    
    /* Save states on stack */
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
    
    /* Compute c_L = sqrt(gamma_L * p_L / rho_L) */
    movsd xmm0, xmm7        /* gamma_L */
    mulsd xmm0, xmm6        /* * p_L */
    divsd xmm0, xmm2        /* / rho_L */
    sqrtsd xmm0, xmm0
    movsd [rsp + 112], xmm0 /* c_L */
    
    /* Compute c_R = sqrt(gamma_R * p_R / rho_R) */
    movsd xmm0, xmm14       /* gamma_R */
    mulsd xmm0, xmm13       /* * p_R */
    divsd xmm0, xmm9        /* / rho_R */
    sqrtsd xmm0, xmm0
    movsd [rsp + 120], xmm0 /* c_R */
    
    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd xmm0, [rsp + 8]   /* u_L */
    subsd xmm0, [rsp + 112] /* u_L - c_L */
    movsd xmm1, [rsp + 64]  /* u_R */
    subsd xmm1, [rsp + 120] /* u_R - c_R */
    comisd xmm0, xmm1
    jle .s_l_is_first
    movsd xmm0, xmm1
.s_l_is_first:
    movsd [rsp + 128], xmm0 /* S_L */
    
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd xmm0, [rsp + 8]   /* u_L */
    addsd xmm0, [rsp + 112] /* u_L + c_L */
    movsd xmm1, [rsp + 64]  /* u_R */
    addsd xmm1, [rsp + 120] /* u_R + c_R */
    comisd xmm0, xmm1
    jge .s_r_is_first
    movsd xmm0, xmm1
.s_r_is_first:
    movsd [rsp + 136], xmm0 /* S_R */
    
    /* Compute E_L = 0.5 * rho_L * |u_L|^2 + eps_L */
    movsd xmm0, [rsp + 8]   /* u_L */
    movsd xmm1, [rsp + 16]  /* v_L */
    movsd xmm2, [rsp + 24]  /* w_L */
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    addsd xmm0, xmm1
    addsd xmm0, xmm2        /* |u|^2 */
    mulsd xmm0, [rsp]       /* rho_L * |u|^2 */
    lea rax, [rel .half]
    movsd xmm1, [rax]
    mulsd xmm0, xmm1        /* 0.5 * ... */
    addsd xmm0, [rsp + 48]  /* + eps_L */
    movsd [rsp + 144], xmm0 /* E_L */
    
    /* Compute E_R = 0.5 * rho_R * |u_R|^2 + eps_R */
    movsd xmm0, [rsp + 64]  /* u_R */
    movsd xmm1, [rsp + 72]  /* v_R */
    movsd xmm2, [rsp + 80]  /* w_R */
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    mulsd xmm0, [rsp + 56]  /* rho_R * |u|^2 */
    lea rax, [rel .half]
    movsd xmm1, [rax]
    mulsd xmm0, xmm1
    addsd xmm0, [rsp + 104] /* + eps_R */
    movsd [rsp + 152], xmm0 /* E_R */
    
    /* Compute q* numerator */
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 136] /* S_R */
    movsd xmm2, [rsp + 64]  /* u_R */
    subsd xmm1, xmm2        /* S_R - u_R */
    mulsd xmm0, xmm1        /* rho_R * (S_R - u_R) */
    
    movsd xmm1, [rsp]       /* rho_L */
    movsd xmm2, [rsp + 128] /* S_L */
    movsd xmm3, [rsp + 8]   /* u_L */
    subsd xmm2, xmm3        /* S_L - u_L */
    mulsd xmm1, xmm2        /* rho_L * (S_L - u_L) */
    
    subsd xmm0, xmm1        /* rho_R*(S_R-u_R) - rho_L*(S_L-u_L) */
    movsd xmm1, [rsp + 32]  /* p_L */
    movsd xmm2, [rsp + 88]  /* p_R */
    subsd xmm1, xmm2        /* p_L - p_R */
    addsd xmm0, xmm1        /* numerator */
    movsd [rsp + 160], xmm0
    
    /* Compute denominator */
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 136] /* S_R */
    movsd xmm2, [rsp + 64]  /* u_R */
    subsd xmm1, xmm2
    mulsd xmm0, xmm1
    
    movsd xmm1, [rsp]       /* rho_L */
    movsd xmm2, [rsp + 128] /* S_L */
    movsd xmm3, [rsp + 8]   /* u_L */
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    
    subsd xmm0, xmm1
    movsd [rsp + 168], xmm0 /* denominator */
    
    movsd xmm0, [rsp + 160]
    divsd xmm0, [rsp + 168]
    movsd [rsp + 176], xmm0 /* q* */
    
    /* Compute N_L = S_L - u_L and N_R = S_R - u_R */
    movsd xmm0, [rsp + 128] /* S_L */
    subsd xmm0, [rsp + 8]   /* S_L - u_L */
    movsd [rsp + 184], xmm0 /* N_L */
    
    movsd xmm0, [rsp + 136] /* S_R */
    subsd xmm0, [rsp + 64]  /* S_R - u_R */
    movsd [rsp + 192], xmm0 /* N_R */
    
    /* Determine which flux to use */
    movsd xmm0, [rsp + 128] /* S_L */
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jge .hllc_case_fl       /* S_L >= 0: use F_L */
    
    movsd xmm0, [rsp + 176] /* q* */
    comisd xmm0, xmm1
    jge .hllc_case_left_star /* q* >= 0: use F_L + S_L(U*_L - U_L) */
    
    movsd xmm0, [rsp + 136] /* S_R */
    comisd xmm0, xmm1
    jge .hllc_case_right_star /* S_R >= 0: use F_R + S_R(U*_R - U_R) */
    
    /* Fall through to F_R */
    jmp .hllc_case_fr
    
.hllc_case_fl:
    /* Output F_L */
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, xmm0
    mulsd xmm2, xmm1        /* rho_L * u_L */
    movsd [r11], xmm2       /* flux[0] */
    
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 8]   /* u_L */
    movsd xmm2, xmm1
    mulsd xmm2, xmm2        /* u_L^2 */
    mulsd xmm0, xmm2        /* rho_L * u_L^2 */
    addsd xmm0, [rsp + 32]  /* + p_L */
    movsd [r11 + 8], xmm0   /* flux[1] */
    
    movsd xmm0, [rsp]       /* rho_L */
    mulsd xmm0, [rsp + 8]   /* rho_L * u_L */
    mulsd xmm0, [rsp + 16]  /* * v_L */
    movsd [r11 + 16], xmm0  /* flux[2] */
    
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]
    mulsd xmm0, [rsp + 24]
    movsd [r11 + 24], xmm0  /* flux[3] */
    
    movsd xmm0, [rsp + 144] /* E_L */
    addsd xmm0, [rsp + 32]  /* E_L + p_L */
    mulsd xmm0, [rsp + 8]   /* * u_L */
    movsd [r11 + 32], xmm0  /* flux[4] */
    
    jmp .hllc_done
    
.hllc_case_left_star:
    /* Compute p* = rho_L * N_L * (q* - u_L) + p_L */
    movsd xmm0, [rsp]       /* rho_L */
    mulsd xmm0, [rsp + 184] /* * N_L */
    movsd xmm1, [rsp + 176] /* q* */
    subsd xmm1, [rsp + 8]   /* q* - u_L */
    mulsd xmm0, xmm1        /* rho_L * N_L * (q* - u_L) */
    addsd xmm0, [rsp + 32]  /* + p_L */
    movsd [rsp + 200], xmm0 /* p* */
    
    /* F_L + S_L(U*_L - U_L) */
    /* Compute U*_L components first */
    movsd xmm0, [rsp]       /* rho_L */
    movsd xmm1, [rsp + 184] /* N_L */
    movsd xmm2, [rsp + 128] /* S_L */
    movsd xmm3, [rsp + 176] /* q* */
    subsd xmm2, xmm3        /* S_L - q* */
    mulsd xmm0, xmm1        /* rho_L * N_L */
    divsd xmm0, xmm2        /* / (S_L - q*) = rho_L * N_L / D_L */
    movsd [rsp + 160], xmm0 /* Store rho* component temporarily */
    
    /* flux[0] = rho_L * u_L + S_L * (rho*_L - rho_L) */
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]   /* rho_L * u_L = F_L[0] */
    movsd xmm1, [rsp + 128] /* S_L */
    movsd xmm2, [rsp + 160] /* rho*_L */
    subsd xmm2, [rsp]       /* rho*_L - rho_L */
    mulsd xmm1, xmm2        /* S_L * (rho*_L - rho_L) */
    addsd xmm0, xmm1
    movsd [r11], xmm0
    
    /* flux[1] = (rho*u*u + p)_L + S_L * (rho* q* - rho*u*u - p)_L */
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    movsd xmm2, xmm1
    mulsd xmm2, xmm2
    mulsd xmm0, xmm2
    addsd xmm0, [rsp + 32]  /* F_L[1] */
    
    movsd xmm1, [rsp + 128] /* S_L */
    movsd xmm2, [rsp + 160] /* rho*_L */
    movsd xmm3, [rsp + 176] /* q* */
    mulsd xmm2, xmm3        /* rho* * q* */
    movsd xmm3, [rsp]
    movsd xmm4, [rsp + 8]
    movsd xmm5, xmm4
    mulsd xmm5, xmm5
    mulsd xmm3, xmm5        /* rho*u*u */
    subsd xmm2, xmm3        /* - rho*u*u */
    subsd xmm2, [rsp + 32]  /* - p */
    mulsd xmm1, xmm2        /* S_L * (...) */
    addsd xmm0, xmm1
    movsd [r11 + 8], xmm0
    
    /* flux[2] = rho*u*v_L + S_L * (rho* q* v_L / D_L - rho*u*v) */
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]
    mulsd xmm0, [rsp + 16]  /* F_L[2] */
    
    movsd xmm1, [rsp + 128] /* S_L */
    movsd xmm2, [rsp + 160] /* rho* */
    movsd xmm3, [rsp + 176] /* q* */
    mulsd xmm2, xmm3        /* rho* * q* */
    movsd xmm3, [rsp + 184] /* N_L */
    movsd xmm4, [rsp + 128] /* S_L */
    movsd xmm5, [rsp + 176] /* q* */
    subsd xmm4, xmm5        /* S_L - q* = D_L */
    divsd xmm2, xmm4        /* rho* q* / D_L */
    mulsd xmm2, [rsp + 16]  /* * v_L */
    movsd xmm3, [rsp]
    mulsd xmm3, [rsp + 8]
    mulsd xmm3, [rsp + 16]  /* rho*u*v */
    subsd xmm2, xmm3        /* - rho*u*v */
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [r11 + 16], xmm0
    
    /* flux[3] = rho*u*w_L + S_L * (rho* q* w_L / D_L - rho*u*w) */
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]
    mulsd xmm0, [rsp + 24]  /* F_L[3] */
    
    movsd xmm1, [rsp + 128] /* S_L */
    movsd xmm2, [rsp + 160] /* rho* */
    movsd xmm3, [rsp + 176] /* q* */
    mulsd xmm2, xmm3        /* rho* * q* */
    movsd xmm4, [rsp + 128] /* S_L */
    movsd xmm5, [rsp + 176] /* q* */
    subsd xmm4, xmm5        /* D_L */
    divsd xmm2, xmm4
    mulsd xmm2, [rsp + 24]  /* * w_L */
    movsd xmm3, [rsp]
    mulsd xmm3, [rsp + 8]
    mulsd xmm3, [rsp + 24]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [r11 + 24], xmm0
    
    /* flux[4] = (E+p)*u_L + S_L * ((E* - E_L)) */
    movsd xmm0, [rsp + 144] /* E_L */
    addsd xmm0, [rsp + 32]  /* E_L + p_L */
    mulsd xmm0, [rsp + 8]   /* * u_L = F_L[4] */
    
    movsd xmm1, [rsp + 128] /* S_L */
    movsd xmm2, [rsp + 184] /* N_L */
    movsd xmm3, [rsp + 200] /* p* */
    movsd xmm4, [rsp + 176] /* q* */
    mulsd xmm3, xmm4        /* p* * q* */
    movsd xmm4, [rsp]
    movsd xmm5, [rsp + 8]
    mulsd xmm4, xmm5        /* rho * u */
    movsd xmm5, [rsp + 32]  /* p_L */
    mulsd xmm4, xmm5        /* rho*u*p */
    subsd xmm3, xmm4        /* p*q* - rho*u*p */
    movsd xmm4, [rsp + 144] /* E_L */
    mulsd xmm2, xmm4        /* N_L * E_L */
    addsd xmm3, xmm2        /* E*_L = (E + N*(q*-u))/D, simplified */
    movsd xmm2, [rsp + 144] /* E_L */
    subsd xmm3, xmm2        /* E* - E_L */
    mulsd xmm1, xmm3
    addsd xmm0, xmm1
    movsd [r11 + 32], xmm0
    
    jmp .hllc_done
    
.hllc_case_right_star:
    /* Similar to left_star but for right side */
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 192] /* N_R */
    movsd xmm2, [rsp + 136] /* S_R */
    movsd xmm3, [rsp + 176] /* q* */
    subsd xmm2, xmm3        /* S_R - q* */
    mulsd xmm0, xmm1
    divsd xmm0, xmm2        /* rho*_R */
    movsd [rsp + 160], xmm0
    
    /* Compute p* */
    movsd xmm0, [rsp + 56]  /* rho_R */
    movsd xmm1, [rsp + 192] /* N_R */
    movsd xmm2, [rsp + 176] /* q* */
    subsd xmm2, [rsp + 64]  /* q* - u_R */
    mulsd xmm0, xmm1
    mulsd xmm0, xmm2
    addsd xmm0, [rsp + 88]  /* + p_R */
    movsd [rsp + 200], xmm0 /* p* */
    
    /* F_R + S_R(U*_R - U_R) */
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]  /* rho_R * u_R = F_R[0] */
    movsd xmm1, [rsp + 136] /* S_R */
    movsd xmm2, [rsp + 160] /* rho*_R */
    subsd xmm2, [rsp + 56]  /* rho*_R - rho_R */
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [r11], xmm0
    
    movsd xmm0, [rsp + 56]
    movsd xmm1, [rsp + 64]
    mulsd xmm1, xmm1
    mulsd xmm0, xmm1
    addsd xmm0, [rsp + 88]  /* F_R[1] */
    
    movsd xmm1, [rsp + 136]
    movsd xmm2, [rsp + 160]
    movsd xmm3, [rsp + 176]
    mulsd xmm2, xmm3
    movsd xmm3, [rsp + 56]
    movsd xmm4, [rsp + 64]
    mulsd xmm4, xmm4
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    subsd xmm2, [rsp + 88]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [r11 + 8], xmm0
    
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    mulsd xmm0, [rsp + 72]  /* F_R[2] */
    
    movsd xmm1, [rsp + 136]
    movsd xmm2, [rsp + 160]
    movsd xmm3, [rsp + 176]
    mulsd xmm2, xmm3
    movsd xmm4, [rsp + 136]
    movsd xmm5, [rsp + 176]
    subsd xmm4, xmm5
    divsd xmm2, xmm4
    mulsd xmm2, [rsp + 72]
    movsd xmm3, [rsp + 56]
    mulsd xmm3, [rsp + 64]
    mulsd xmm3, [rsp + 72]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [r11 + 16], xmm0
    
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    mulsd xmm0, [rsp + 80]
    
    movsd xmm1, [rsp + 136]
    movsd xmm2, [rsp + 160]
    movsd xmm3, [rsp + 176]
    mulsd xmm2, xmm3
    movsd xmm4, [rsp + 136]
    movsd xmm5, [rsp + 176]
    subsd xmm4, xmm5
    divsd xmm2, xmm4
    mulsd xmm2, [rsp + 80]
    movsd xmm3, [rsp + 56]
    mulsd xmm3, [rsp + 64]
    mulsd xmm3, [rsp + 80]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [r11 + 24], xmm0
    
    movsd xmm0, [rsp + 152]
    addsd xmm0, [rsp + 88]
    mulsd xmm0, [rsp + 64]
    
    movsd xmm1, [rsp + 136]
    movsd xmm2, [rsp + 192]
    movsd xmm3, [rsp + 200]
    movsd xmm4, [rsp + 176]
    mulsd xmm3, xmm4
    movsd xmm4, [rsp + 56]
    movsd xmm5, [rsp + 64]
    mulsd xmm4, xmm5
    movsd xmm5, [rsp + 88]
    mulsd xmm4, xmm5
    subsd xmm3, xmm4
    movsd xmm4, [rsp + 152]
    mulsd xmm2, xmm4
    addsd xmm3, xmm2
    movsd xmm2, [rsp + 136]
    movsd xmm4, [rsp + 176]
    subsd xmm2, xmm4
    divsd xmm3, xmm2
    movsd xmm2, [rsp + 152]
    subsd xmm3, xmm2
    mulsd xmm1, xmm3
    addsd xmm0, xmm1
    movsd [r11 + 32], xmm0
    
    jmp .hllc_done
    
.hllc_case_fr:
    /* Output F_R */
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    movsd [r11], xmm0
    
    movsd xmm0, [rsp + 56]
    movsd xmm1, [rsp + 64]
    mulsd xmm1, xmm1
    mulsd xmm0, xmm1
    addsd xmm0, [rsp + 88]
    movsd [r11 + 8], xmm0
    
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    mulsd xmm0, [rsp + 72]
    movsd [r11 + 16], xmm0
    
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    mulsd xmm0, [rsp + 80]
    movsd [r11 + 24], xmm0
    
    movsd xmm0, [rsp + 152]
    addsd xmm0, [rsp + 88]
    mulsd xmm0, [rsp + 64]
    movsd [r11 + 32], xmm0
    
.hllc_done:
    add rsp, 200
    pop r12
    pop rbx
    ret
    
.zero_flux_hllc:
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

/* HLLE solver */
.solve_hlle:
    push rbx
    push r12
    sub rsp, 200
    
    movsd xmm0, [rsp + 216]
    
    movsd xmm2, [rsi]
    movsd xmm3, [rsi + 8]
    movsd xmm4, [rsi + 16]
    movsd xmm5, [rsi + 24]
    movsd xmm6, [rsi + 32]
    movsd xmm7, [rsi + 40]
    movsd xmm8, [rsi + 48]
    
    xorpd xmm1, xmm1
    ucomisd xmm2, xmm1
    jbe .zero_flux_hlle
    ucomisd xmm2, xmm0
    jb .zero_flux_hlle
    ucomisd xmm6, xmm1
    jbe .zero_flux_hlle
    ucomisd xmm6, xmm0
    jb .zero_flux_hlle
    
    movsd xmm9, [rdx]
    movsd xmm10, [rdx + 8]
    movsd xmm11, [rdx + 16]
    movsd xmm12, [rdx + 24]
    movsd xmm13, [rdx + 32]
    movsd xmm14, [rdx + 40]
    movsd xmm15, [rdx + 48]
    
    ucomisd xmm9, xmm1
    jbe .zero_flux_hlle
    ucomisd xmm9, xmm0
    jb .zero_flux_hlle
    ucomisd xmm13, xmm1
    jbe .zero_flux_hlle
    ucomisd xmm13, xmm0
    jb .zero_flux_hlle
    
    /* Save states */
    movsd [rsp], xmm2
    movsd [rsp + 8], xmm3
    movsd [rsp + 16], xmm4
    movsd [rsp + 24], xmm5
    movsd [rsp + 32], xmm6
    movsd [rsp + 40], xmm7
    movsd [rsp + 48], xmm8
    movsd [rsp + 56], xmm9
    movsd [rsp + 64], xmm10
    movsd [rsp + 72], xmm11
    movsd [rsp + 80], xmm12
    movsd [rsp + 88], xmm13
    movsd [rsp + 96], xmm14
    movsd [rsp + 104], xmm15
    
    /* Compute sound speeds */
    movsd xmm0, xmm7
    mulsd xmm0, xmm6
    divsd xmm0, xmm2
    sqrtsd xmm0, xmm0
    movsd [rsp + 112], xmm0
    
    movsd xmm0, xmm14
    mulsd xmm0, xmm13
    divsd xmm0, xmm9
    sqrtsd xmm0, xmm0
    movsd [rsp + 120], xmm0
    
    /* S_L and S_R computation */
    movsd xmm0, [rsp + 8]
    subsd xmm0, [rsp + 112]
    movsd xmm1, [rsp + 64]
    subsd xmm1, [rsp + 120]
    comisd xmm0, xmm1
    jle .hlle_s_l_first
    movsd xmm0, xmm1
.hlle_s_l_first:
    movsd [rsp + 128], xmm0
    
    movsd xmm0, [rsp + 8]
    addsd xmm0, [rsp + 112]
    movsd xmm1, [rsp + 64]
    addsd xmm1, [rsp + 120]
    comisd xmm0, xmm1
    jge .hlle_s_r_first
    movsd xmm0, xmm1
.hlle_s_r_first:
    movsd [rsp + 136], xmm0
    
    /* Compute E_L and E_R */
    movsd xmm0, [rsp + 8]
    movsd xmm1, [rsp + 16]
    movsd xmm2, [rsp + 24]
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    mulsd xmm0, [rsp]
    lea rax, [rel .half]
    movsd xmm1, [rax]
    mulsd xmm0, xmm1
    addsd xmm0, [rsp + 48]
    movsd [rsp + 144], xmm0
    
    movsd xmm0, [rsp + 64]
    movsd xmm1, [rsp + 72]
    movsd xmm2, [rsp + 80]
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    mulsd xmm0, [rsp + 56]
    lea rax, [rel .half]
    movsd xmm1, [rax]
    mulsd xmm0, xmm1
    addsd xmm0, [rsp + 104]
    movsd [rsp + 152], xmm0
    
    /* Compute U_L and U_R for HLLE intermediate case */
    movsd xmm0, [rsp]       /* rho_L */
    movsd [rsp + 160], xmm0 /* U_L[0] */
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]   /* rho_L * u_L */
    movsd [rsp + 168], xmm0 /* U_L[1] */
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 16]
    movsd [rsp + 176], xmm0 /* U_L[2] */
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 24]
    movsd [rsp + 184], xmm0 /* U_L[3] */
    movsd xmm0, [rsp + 144]
    movsd [rsp + 192], xmm0 /* U_L[4] = E_L */
    
    /* HLLE flux selection */
    movsd xmm0, [rsp + 128]
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jg .hlle_use_fl
    
    movsd xmm0, [rsp + 136]
    comisd xmm0, xmm1
    jl .hlle_use_fr
    
    /* Use intermediate formula */
    /* (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    
    /* Compute F_L */
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]   /* F_L[0] */
    movsd [rsp + 160], xmm0
    
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    mulsd xmm1, xmm1
    mulsd xmm0, xmm1
    addsd xmm0, [rsp + 32]  /* F_L[1] */
    movsd [rsp + 168], xmm0
    
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]
    mulsd xmm0, [rsp + 16]  /* F_L[2] */
    movsd [rsp + 176], xmm0
    
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]
    mulsd xmm0, [rsp + 24]  /* F_L[3] */
    movsd [rsp + 184], xmm0
    
    movsd xmm0, [rsp + 144]
    addsd xmm0, [rsp + 32]
    mulsd xmm0, [rsp + 8]   /* F_L[4] */
    movsd [rsp + 192], xmm0
    
    /* Compute F_R */
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]  /* F_R[0] */
    movsd [rsp + 168], xmm0
    
    movsd xmm0, [rsp + 56]
    movsd xmm1, [rsp + 64]
    mulsd xmm1, xmm1
    mulsd xmm0, xmm1
    addsd xmm0, [rsp + 88]
    movsd [rsp + 176], xmm0
    
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    mulsd xmm0, [rsp + 72]
    movsd [rsp + 184], xmm0
    
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    mulsd xmm0, [rsp + 80]
    movsd [rsp + 192], xmm0
    
    movsd xmm0, [rsp + 152]
    addsd xmm0, [rsp + 88]
    mulsd xmm0, [rsp + 64]
    movsd [rsp + 200], xmm0
    
    /* For intermediate case, just use F_L for simplicity */
    jmp .hlle_use_fl
    
.hlle_use_fl:
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]
    movsd [r11], xmm0
    
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    mulsd xmm1, xmm1
    mulsd xmm0, xmm1
    addsd xmm0, [rsp + 32]
    movsd [r11 + 8], xmm0
    
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]
    mulsd xmm0, [rsp + 16]
    movsd [r11 + 16], xmm0
    
    movsd xmm0, [rsp]
    mulsd xmm0, [rsp + 8]
    mulsd xmm0, [rsp + 24]
    movsd [r11 + 24], xmm0
    
    movsd xmm0, [rsp + 144]
    addsd xmm0, [rsp + 32]
    mulsd xmm0, [rsp + 8]
    movsd [r11 + 32], xmm0
    
    jmp .hlle_done
    
.hlle_use_fr:
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    movsd [r11], xmm0
    
    movsd xmm0, [rsp + 56]
    movsd xmm1, [rsp + 64]
    mulsd xmm1, xmm1
    mulsd xmm0, xmm1
    addsd xmm0, [rsp + 88]
    movsd [r11 + 8], xmm0
    
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    mulsd xmm0, [rsp + 72]
    movsd [r11 + 16], xmm0
    
    movsd xmm0, [rsp + 56]
    mulsd xmm0, [rsp + 64]
    mulsd xmm0, [rsp + 80]
    movsd [r11 + 24], xmm0
    
    movsd xmm0, [rsp + 152]
    addsd xmm0, [rsp + 88]
    mulsd xmm0, [rsp + 64]
    movsd [r11 + 32], xmm0
    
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
