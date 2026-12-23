.globl spark_riemann

spark_riemann:
    push rbp
    mov rbp, rsp
    sub rsp, 512
    
    # Arguments:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid
    # xmm0 = tiny, r9 = flux
    
    movsd [rbp - 8], xmm0      # Save tiny
    
    xor r10, r10               # f = 0
    
.Lface_loop:
    cmp r10, rdi
    jg .Lend_loop
    
    # Load left state from qp[7*f]
    mov rax, r10
    imul rax, 56
    lea r11, [rdx + rax]
    
    movsd xmm1, [r11]          # rho_L
    movsd xmm2, [r11 + 8]      # u_L
    movsd xmm3, [r11 + 16]     # v_L
    movsd xmm4, [r11 + 24]     # w_L
    movsd xmm5, [r11 + 32]     # p_L
    movsd xmm6, [r11 + 40]     # gamma_L
    movsd xmm7, [r11 + 48]     # re_L
    
    # Store L state
    movsd [rbp - 16], xmm1     # rho_L
    movsd [rbp - 24], xmm2     # u_L
    movsd [rbp - 32], xmm3     # v_L
    movsd [rbp - 40], xmm4     # w_L
    movsd [rbp - 48], xmm5     # p_L
    movsd [rbp - 56], xmm6     # gamma_L
    movsd [rbp - 64], xmm7     # re_L
    
    # Load right state from qm[7*(f+1)]
    mov rax, r10
    add rax, 1
    imul rax, 56
    lea r11, [rsi + rax]
    
    movsd xmm1, [r11]          # rho_R
    movsd xmm2, [r11 + 8]      # u_R
    movsd xmm3, [r11 + 16]     # v_R
    movsd xmm4, [r11 + 24]     # w_R
    movsd xmm5, [r11 + 32]     # p_R
    movsd xmm6, [r11 + 40]     # gamma_R
    movsd xmm7, [r11 + 48]     # re_R
    
    # Store R state
    movsd [rbp - 80], xmm1     # rho_R
    movsd [rbp - 88], xmm2     # u_R
    movsd [rbp - 96], xmm3     # v_R
    movsd [rbp - 104], xmm4    # w_R
    movsd [rbp - 112], xmm5    # p_R
    movsd [rbp - 120], xmm6    # gamma_R
    movsd [rbp - 128], xmm7    # re_R
    
    # Check tiny violation
    movsd xmm0, [rbp - 8]
    xorpd xmm15, xmm15
    
    movsd xmm1, [rbp - 16]     # rho_L
    cmpsd xmm1, xmm15, 1
    movmskpd eax, xmm1
    test eax, eax
    jz .Ltiny_zero
    cmpsd xmm1, xmm0, 2
    movmskpd eax, xmm1
    test eax, eax
    jnz .Ltiny_zero
    
    movsd xmm1, [rbp - 80]     # rho_R
    cmpsd xmm1, xmm15, 1
    movmskpd eax, xmm1
    test eax, eax
    jz .Ltiny_zero
    cmpsd xmm1, xmm0, 2
    movmskpd eax, xmm1
    test eax, eax
    jnz .Ltiny_zero
    
    movsd xmm1, [rbp - 48]     # p_L
    cmpsd xmm1, xmm15, 1
    movmskpd eax, xmm1
    test eax, eax
    jz .Ltiny_zero
    cmpsd xmm1, xmm0, 2
    movmskpd eax, xmm1
    test eax, eax
    jnz .Ltiny_zero
    
    movsd xmm1, [rbp - 112]    # p_R
    cmpsd xmm1, xmm15, 1
    movmskpd eax, xmm1
    test eax, eax
    jz .Ltiny_zero
    cmpsd xmm1, xmm0, 2
    movmskpd eax, xmm1
    test eax, eax
    jnz .Ltiny_zero
    
    # Compute sound speeds
    movsd xmm1, [rbp - 56]     # gamma_L
    movsd xmm2, [rbp - 48]     # p_L
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 16]     # rho_L
    divsd xmm1, xmm2
    sqrtsd xmm1, xmm1
    movsd [rbp - 136], xmm1    # c_L
    
    movsd xmm1, [rbp - 120]    # gamma_R
    movsd xmm2, [rbp - 112]    # p_R
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 80]     # rho_R
    divsd xmm1, xmm2
    sqrtsd xmm1, xmm1
    movsd [rbp - 144], xmm1    # c_R
    
    # Wave speeds
    movsd xmm1, [rbp - 24]     # u_L
    movsd xmm2, [rbp - 136]    # c_L
    subsd xmm1, xmm2
    movsd xmm2, [rbp - 88]     # u_R
    movsd xmm3, [rbp - 144]    # c_R
    subsd xmm2, xmm3
    minsd xmm1, xmm2
    movsd [rbp - 152], xmm1    # SL
    
    movsd xmm1, [rbp - 24]     # u_L
    movsd xmm2, [rbp - 136]    # c_L
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 88]     # u_R
    movsd xmm3, [rbp - 144]    # c_R
    addsd xmm2, xmm3
    maxsd xmm1, xmm2
    movsd [rbp - 160], xmm1    # SR
    
    # Compute E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L
    movsd xmm1, [rbp - 24]
    mulsd xmm1, xmm1
    movsd xmm2, [rbp - 32]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 40]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 16]
    mulsd xmm1, xmm2
    movsd xmm2, 0x3fe0000000000000
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 64]
    addsd xmm1, xmm2
    movsd [rbp - 168], xmm1    # E_L
    
    # Compute E_R
    movsd xmm1, [rbp - 88]
    mulsd xmm1, xmm1
    movsd xmm2, [rbp - 96]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 104]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 80]
    mulsd xmm1, xmm2
    movsd xmm2, 0x3fe0000000000000
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 128]
    addsd xmm1, xmm2
    movsd [rbp - 176], xmm1    # E_R
    
    # Compute fluxes
    # F_L[0] = rho_L*u_L
    movsd xmm1, [rbp - 16]
    movsd xmm2, [rbp - 24]
    mulsd xmm1, xmm2
    movsd [rbp - 184], xmm1    # F_L[0]
    
    # F_L[1] = rho_L*u_L^2 + p_L
    movsd xmm1, [rbp - 16]
    movsd xmm2, [rbp - 24]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 24]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 48]
    addsd xmm1, xmm2
    movsd [rbp - 192], xmm1    # F_L[1]
    
    # F_L[2] = rho_L*u_L*v_L
    movsd xmm1, [rbp - 16]
    movsd xmm2, [rbp - 24]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 32]
    mulsd xmm1, xmm2
    movsd [rbp - 200], xmm1    # F_L[2]
    
    # F_L[3] = rho_L*u_L*w_L
    movsd xmm1, [rbp - 16]
    movsd xmm2, [rbp - 24]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 40]
    mulsd xmm1, xmm2
    movsd [rbp - 208], xmm1    # F_L[3]
    
    # F_L[4] = (E_L+p_L)*u_L
    movsd xmm1, [rbp - 168]
    movsd xmm2, [rbp - 48]
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 24]
    mulsd xmm1, xmm2
    movsd [rbp - 216], xmm1    # F_L[4]
    
    # F_R[0] = rho_R*u_R
    movsd xmm1, [rbp - 80]
    movsd xmm2, [rbp - 88]
    mulsd xmm1, xmm2
    movsd [rbp - 224], xmm1    # F_R[0]
    
    # F_R[1] = rho_R*u_R^2 + p_R
    movsd xmm1, [rbp - 80]
    movsd xmm2, [rbp - 88]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 88]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 112]
    addsd xmm1, xmm2
    movsd [rbp - 232], xmm1    # F_R[1]
    
    # F_R[2] = rho_R*u_R*v_R
    movsd xmm1, [rbp - 80]
    movsd xmm2, [rbp - 88]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 96]
    mulsd xmm1, xmm2
    movsd [rbp - 240], xmm1    # F_R[2]
    
    # F_R[3] = rho_R*u_R*w_R
    movsd xmm1, [rbp - 80]
    movsd xmm2, [rbp - 88]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 104]
    mulsd xmm1, xmm2
    movsd [rbp - 248], xmm1    # F_R[3]
    
    # F_R[4] = (E_R+p_R)*u_R
    movsd xmm1, [rbp - 176]
    movsd xmm2, [rbp - 112]
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 88]
    mulsd xmm1, xmm2
    movsd [rbp - 256], xmm1    # F_R[4]
    
    # Decide HLLE vs HLLC
    mov eax, r8d
    test eax, eax
    jz .Lhllc_path
    
    # Check shock
    mov eax, [rcx + r10*8]
    or eax, [rcx + r10*8 + 8]
    test eax, eax
    jz .Lhllc_path
    
    # HLLE path
    movsd xmm1, [rbp - 152]    # SL
    xorpd xmm0, xmm0
    cmpsd xmm1, xmm0, 13
    movmskpd eax, xmm1
    test eax, eax
    jnz .Lhlle_use_fl
    
    movsd xmm1, [rbp - 160]    # SR
    xorpd xmm0, xmm0
    cmpsd xmm1, xmm0, 2
    movmskpd eax, xmm1
    test eax, eax
    jnz .Lhlle_use_fr
    
    # Use HLLE formula
    movsd xmm1, [rbp - 160]    # SR
    movsd xmm2, [rbp - 152]    # SL
    subsd xmm1, xmm2
    movsd [rbp - 264], xmm1    # SR - SL
    
    # Compute U_L and U_R differences
    movsd xmm1, [rbp - 80]     # rho_R
    movsd xmm2, [rbp - 88]     # u_R
    movsd xmm3, [rbp - 152]    # SL
    subsd xmm2, xmm3           # u_R - SL
    mulsd xmm1, xmm2
    movsd [rbp - 272], xmm1    # rho_R*(u_R-SL)
    
    movsd xmm1, [rbp - 16]     # rho_L
    movsd xmm2, [rbp - 24]     # u_L
    movsd xmm3, [rbp - 160]    # SR
    subsd xmm3, xmm2           # SR - u_L
    mulsd xmm1, xmm3
    movsd [rbp - 280], xmm1    # rho_L*(SR-u_L)
    
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd xmm1, [rbp - 184]    # F_L[0]
    movsd xmm2, [rbp - 160]    # SR
    mulsd xmm1, xmm2           # SR*F_L[0]
    
    movsd xmm2, [rbp - 224]    # F_R[0]
    movsd xmm3, [rbp - 152]    # SL
    mulsd xmm2, xmm3           # SL*F_R[0]
    subsd xmm1, xmm2           # SR*F_L[0] - SL*F_R[0]
    
    movsd xmm2, [rbp - 160]    # SR
    movsd xmm3, [rbp - 152]    # SL
    mulsd xmm2, xmm3           # SR*SL
    
    movsd xmm3, [rbp - 80]     # rho_R
    subsd xmm3, [rbp - 16]     # rho_R - rho_L
    mulsd xmm2, xmm3           # SR*SL*(rho_R-rho_L)
    addsd xmm1, xmm2
    
    movsd xmm2, [rbp - 264]    # SR - SL
    divsd xmm1, xmm2
    movsd [rbp - 288], xmm1    # F[0]
    
    movsd xmm1, [rbp - 192]    # F_L[1]
    movsd xmm2, [rbp - 160]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 232]
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    subsd xmm1, xmm2
    movsd xmm2, [rbp - 160]
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    movsd xmm3, [rbp - 88]
    movsd xmm4, [rbp - 24]
    subsd xmm3, xmm4
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 264]
    divsd xmm1, xmm2
    movsd [rbp - 296], xmm1    # F[1]
    
    movsd xmm1, [rbp - 200]
    movsd xmm2, [rbp - 160]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 240]
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    subsd xmm1, xmm2
    movsd xmm2, [rbp - 160]
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    movsd xmm3, [rbp - 96]
    movsd xmm4, [rbp - 32]
    subsd xmm3, xmm4
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 264]
    divsd xmm1, xmm2
    movsd [rbp - 304], xmm1    # F[2]
    
    movsd xmm1, [rbp - 208]
    movsd xmm2, [rbp - 160]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 248]
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    subsd xmm1, xmm2
    movsd xmm2, [rbp - 160]
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    movsd xmm3, [rbp - 104]
    movsd xmm4, [rbp - 40]
    subsd xmm3, xmm4
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 264]
    divsd xmm1, xmm2
    movsd [rbp - 312], xmm1    # F[3]
    
    movsd xmm1, [rbp - 216]
    movsd xmm2, [rbp - 160]
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 256]
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    subsd xmm1, xmm2
    movsd xmm2, [rbp - 160]
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    movsd xmm3, [rbp - 176]
    movsd xmm4, [rbp - 168]
    subsd xmm3, xmm4
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd xmm2, [rbp - 264]
    divsd xmm1, xmm2
    movsd [rbp - 320], xmm1    # F[4]
    
    jmp .Lstore_flux
    
.Lhlle_use_fl:
    movsd xmm1, [rbp - 184]
    movsd [rbp - 288], xmm1
    movsd xmm1, [rbp - 192]
    movsd [rbp - 296], xmm1
    movsd xmm1, [rbp - 200]
    movsd [rbp - 304], xmm1
    movsd xmm1, [rbp - 208]
    movsd [rbp - 312], xmm1
    movsd xmm1, [rbp - 216]
    movsd [rbp - 320], xmm1
    jmp .Lstore_flux
    
.Lhlle_use_fr:
    movsd xmm1, [rbp - 224]
    movsd [rbp - 288], xmm1
    movsd xmm1, [rbp - 232]
    movsd [rbp - 296], xmm1
    movsd xmm1, [rbp - 240]
    movsd [rbp - 304], xmm1
    movsd xmm1, [rbp - 248]
    movsd [rbp - 312], xmm1
    movsd xmm1, [rbp - 256]
    movsd [rbp - 320], xmm1
    jmp .Lstore_flux
    
.Lhllc_path:
    # HLLC algorithm
    movsd xmm1, [rbp - 152]    # SL
    xorpd xmm0, xmm0
    cmpsd xmm1, xmm0, 14
    movmskpd eax, xmm1
    test eax, eax
    jz .Lhllc_rest
    
    # SL >= 0: use F_L
    movsd xmm1, [rbp - 184]
    movsd [rbp - 288], xmm1
    movsd xmm1, [rbp - 192]
    movsd [rbp - 296], xmm1
    movsd xmm1, [rbp - 200]
    movsd [rbp - 304], xmm1
    movsd xmm1, [rbp - 208]
    movsd [rbp - 312], xmm1
    movsd xmm1, [rbp - 216]
    movsd [rbp - 320], xmm1
    jmp .Lstore_flux
    
.Lhllc_rest:
    # Compute qs
    movsd xmm1, [rbp - 80]     # rho_R
    movsd xmm2, [rbp - 160]    # SR
    movsd xmm3, [rbp - 88]     # u_R
    subsd xmm2, xmm3           # SR - u_R
    mulsd xmm1, xmm2           # rho_R*(SR-u_R)
    
    movsd xmm2, [rbp - 16]     # rho_L
    movsd xmm3, [rbp - 152]    # SL
    movsd xmm4, [rbp - 24]     # u_L
    subsd xmx3, xmm4           # SL - u_L
    mulsd xmm2, xmm3           # rho_L*(SL-u_L)
    
    subsd xmm1, xmm2           # rho_R*(SR-u_R) - rho_L*(SL-u_L)
    
    movsd xmm2, [rbp - 48]     # p_L
    movsd xmm3, [rbp - 112]    # p_R
    subsd xmm2, xmm3           # p_L - p_R
    addsd xmm1, xmm2
    
    movsd xmm2, [rbp - 80]
    movsd xmm3, [rbp - 160]
    movsd xmm4, [rbp - 88]
    subsd xmm3, xmm4
    mulsd xmm2, xmm3
    
    movsd xmm3, [rbp - 16]
    movsd xmm4, [rbp - 152]
    movsd xmm5, [rbp - 24]
    subsd xmm4, xmm5
    mulsd xmm3, xmm4
    
    subsd xmm2, xmm3
    divsd xmm1, xmm2
    movsd [rbp - 328], xmm1    # qs
    
    # Compute ps
    movsd xmm1, [rbp - 16]
    movsd xmm2, [rbp - 152]
    movsd xmm3, [rbp - 24]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 328]
    movsd xmm3, [rbp - 24]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 48]
    addsd xmm1, xmm2
    movsd [rbp - 336], xmm1    # ps
    
    # Check qs sign
    movsd xmm1, [rbp - 328]
    xorpd xmm0, xmm0
    cmpsd xmm1, xmm0, 13
    movmskpd eax, xmm1
    test eax, eax
    jnz .Lhllc_use_l
    
    # Check SR sign
    movsd xmm1, [rbp - 160]
    xorpd xmm0, xmm0
    cmpsd xmm1, xmm0, 14
    movmskpd eax, xmm1
    test eax, eax
    jz .Lhllc_use_r
    
.Lhllc_use_l:
    mov byte [rbp - 337], 0    # K = L
    movsd xmm1, [rbp - 152]
    movsd [rbp - 345], xmm1    # S = SL
    jmp .Lhllc_compute
    
.Lhllc_use_r:
    mov byte [rbp - 337], 1    # K = R
    movsd xmm1, [rbp - 160]
    movsd [rbp - 345], xmm1    # S = SR
    jmp .Lhllc_compute
    
.Lhllc_use_r_direct:
    movsd xmm1, [rbp - 224]
    movsd [rbp - 288], xmm1
    movsd xmm1, [rbp - 232]
    movsd [rbp - 296], xmm1
    movsd xmm1, [rbp - 240]
    movsd [rbp - 304], xmm1
    movsd xmm1, [rbp - 248]
    movsd [rbp - 312], xmm1
    movsd xmm1, [rbp - 256]
    movsd [rbp - 320], xmm1
    jmp .Lstore_flux
    
.Lhllc_compute:
    # Compute Us and F based on K
    movsd xmm1, [rbp - 345]    # S
    movsd xmm2, [rbp - 328]    # qs
    subsd xmm1, xmm2           # S - qs
    movsd [rbp - 353], xmm1    # d
    
    movzbl eax, byte [rbp - 337]
    test eax, eax
    jnz .Lhllc_use_r_state
    
    # K = L
    movsd xmm1, [rbp - 16]     # rho_L
    movsd xmm2, [rbp - 152]    # SL
    movsd xmm3, [rbp - 24]     # u_L
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 353]
    divsd xmm1, xmm2
    movsd [rbp - 361], xmm1    # Us[0]
    
    movsd xmm1, [rbp - 361]    # Us[0]
    movsd xmm2, [rbp - 328]    # qs
    mulsd xmm1, xmm2
    movsd [rbp - 369], xmm1    # Us[1]
    
    movsd xmm1, [rbp - 16]
    movsd xmm2, [rbp - 152]
    movsd xmm3, [rbp - 24]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 353]
    divsd xmm1, xmm2
    movsd xmm2, [rbp - 32]
    mulsd xmm1, xmm2
    movsd [rbp - 377], xmm1    # Us[2]
    
    movsd xmm1, [rbp - 16]
    movsd xmm2, [rbp - 152]
    movsd xmm3, [rbp - 24]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 353]
    divsd xmm1, xmm2
    movsd xmm2, [rbp - 40]
    mulsd xmm1, xmm2
    movsd [rbp - 385], xmm1    # Us[3]
    
    movsd xmm1, [rbp - 168]    # E_L
    movsd xmm2, [rbp - 152]    # SL
    movsd xmm3, [rbp - 24]     # u_L
    subsd xmm2, xmx3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 353]
    divsd xmm1, xmm2
    movsd xmm2, [rbp - 336]    # ps
    movsd xmm3, [rbp - 328]    # qs
    mulsd xmm2, xmm3
    movsd xmm3, [rbp - 48]     # p_L
    movsd xmm4, [rbp - 24]     # u_L
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 353]
    divsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 393], xmm1    # Us[4]
    
    # F = F_L + S*(Us - U_L)
    movsd xmm1, [rbp - 184]
    movsd xmm2, [rbp - 361]
    movsd xmm3, [rbp - 16]
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 152]
    mulsd xmx2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 288], xmm1
    
    movsd xmm1, [rbp - 192]
    movsd xmm2, [rbp - 369]
    movsd xmm3, [rbp - 16]
    movsd xmm4, [rbp - 24]
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 296], xmm1
    
    movsd xmm1, [rbp - 200]
    movsd xmm2, [rbp - 377]
    movsd xmm3, [rbp - 16]
    movsd xmm4, [rbp - 32]
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 304], xmm1
    
    movsd xmm1, [rbp - 208]
    movsd xmm2, [rbp - 385]
    movsd xmm3, [rbp - 16]
    movsd xmm4, [rbp - 40]
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 312], xmm1
    
    movsd xmm1, [rbp - 216]
    movsd xmm2, [rbp - 393]
    movsd xmm3, [rbp - 168]
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 152]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 320], xmm1
    
    jmp .Lstore_flux
    
.Lhllc_use_r_state:
    # K = R (similar but using R state)
    movsd xmm1, [rbp - 80]     # rho_R
    movsd xmm2, [rbp - 160]    # SR
    movsd xmm3, [rbp - 88]     # u_R
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 353]
    divsd xmm1, xmm2
    movsd [rbp - 361], xmm1    # Us[0]
    
    movsd xmm1, [rbp - 361]
    movsd xmm2, [rbp - 328]
    mulsd xmm1, xmm2
    movsd [rbp - 369], xmm1
    
    movsd xmm1, [rbp - 80]
    movsd xmm2, [rbp - 160]
    movsd xmm3, [rbp - 88]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 353]
    divsd xmm1, xmm2
    movsd xmm2, [rbp - 96]
    mulsd xmm1, xmm2
    movsd [rbp - 377], xmm1
    
    movsd xmm1, [rbp - 80]
    movsd xmm2, [rbp - 160]
    movsd xmm3, [rbp - 88]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 353]
    divsd xmm1, xmm2
    movsd xmm2, [rbp - 104]
    mulsd xmm1, xmm2
    movsd [rbp - 385], xmm1
    
    movsd xmm1, [rbp - 176]
    movsd xmm2, [rbp - 160]
    movsd xmm3, [rbp - 88]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    movsd xmm2, [rbp - 353]
    divsd xmm1, xmm2
    movsd xmm2, [rbp - 336]
    movsd xmm3, [rbp - 328]
    mulsd xmm2, xmm3
    movsd xmm3, [rbp - 112]
    movsd xmm4, [rbp - 88]
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 353]
    divsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 393], xmm1
    
    # F = F_R + S*(Us - U_R)
    movsd xmm1, [rbp - 224]
    movsd xmm2, [rbp - 361]
    movsd xmm3, [rbp - 80]
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 160]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 288], xmm1
    
    movsd xmm1, [rbp - 232]
    movsd xmm2, [rbp - 369]
    movsd xmm3, [rbp - 80]
    movsd xmm4, [rbp - 88]
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 160]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 296], xmm1
    
    movsd xmm1, [rbp - 240]
    movsd xmm2, [rbp - 377]
    movsd xmm3, [rbp - 80]
    movsd xmm4, [rbp - 96]
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 160]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 304], xmm1
    
    movsd xmm1, [rbp - 248]
    movsd xmm2, [rbp - 385]
    movsd xmm3, [rbp - 80]
    movsd xmm4, [rbp - 104]
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 160]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 312], xmm1
    
    movsd xmm1, [rbp - 256]
    movsd xmm2, [rbp - 393]
    movsd xmm3, [rbp - 176]
    subsd xmm2, xmm3
    movsd xmm3, [rbp - 160]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd [rbp - 320], xmm1
    
.Lstore_flux:
    # Store flux at index 5*f
    mov rax, r10
    imul rax, 40
    lea rax, [r9 + rax]
    
    movsd xmm1, [rbp - 288]
    movsd [rax], xmm1
    movsd xmm1, [rbp - 296]
    movsd [rax + 8], xmm1
    movsd xmm1, [rbp - 304]
    movsd [rax + 16], xmm1
    movsd xmm1, [rbp - 312]
    movsd [rax + 24], xmm1
    movsd xmm1, [rbp - 320]
    movsd [rax + 32], xmm1
    
    add r10, 1
    jmp .Lface_loop
    
.Ltiny_zero:
    # Set flux to zero
    mov rax, r10
    imul rax, 40
    lea rax, [r9 + rax]
    
    xorpd xmm0, xmm0
    movsd [rax], xmm0
    movsd [rax + 8], xmm0
    movsd [rax + 16], xmm0
    movsd [rax + 24], xmm0
    movsd [rax + 32], xmm0
    
    add r10, 1
    jmp .Lface_loop
    
.Lend_loop:
    add rsp, 512
    pop rbp
    ret
