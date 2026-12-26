.globl spark_riemann
.align 16
spark_riemann:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, [rsp+8] = flux
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 512
    
    # Save arguments on stack
    mov r9, [rbp+16]      # flux pointer
    movsd [rsp], xmm0     # tiny at [rsp]
    mov [rsp+8], r8       # hybrid at [rsp+8]
    
    xor r10d, r10d        # face counter
    
.face_loop:
    cmp r10d, edi
    jge .faces_done
    
    # Calculate byte offsets: 7 doubles per cell = 56 bytes
    mov eax, r10d
    imul eax, 56
    
    # L state from qp[7*f]: base = rdx + eax
    # R state from qm[7*(f+1)]: base = rsi + eax + 56
    
    lea r11, [rdx + rax]
    lea r12, [rsi + rax + 56]
    
    # Load L state (indices 0-6: rho, u, v, w, p, gamma, eps)
    movsd xmm1, [r11]        # rho_L
    movsd xmm2, [r11 + 8]    # u_L
    movsd xmm3, [r11 + 16]   # v_L
    movsd xmm4, [r11 + 24]   # w_L
    movsd xmm5, [r11 + 32]   # p_L
    movsd xmm6, [r11 + 40]   # gamma_L
    movsd xmm7, [r11 + 48]   # eps_L
    
    # Load R state
    movsd xmm8, [r12]        # rho_R
    movsd xmm9, [r12 + 8]    # u_R
    movsd xmm10, [r12 + 16]  # v_R
    movsd xmm11, [r12 + 24]  # w_R
    movsd xmm12, [r12 + 32]  # p_R
    movsd xmm13, [r12 + 40]  # gamma_R
    movsd xmm14, [r12 + 48]  # eps_R
    
    # Save states for later use
    movsd [rsp+16], xmm1     # rho_L
    movsd [rsp+24], xmm2     # u_L
    movsd [rsp+32], xmm3     # v_L
    movsd [rsp+40], xmm4     # w_L
    movsd [rsp+48], xmm5     # p_L
    movsd [rsp+56], xmm6     # gamma_L
    movsd [rsp+64], xmm7     # eps_L
    
    movsd [rsp+72], xmm8     # rho_R
    movsd [rsp+80], xmm9     # u_R
    movsd [rsp+88], xmm10    # v_R
    movsd [rsp+96], xmm11    # w_R
    movsd [rsp+104], xmm12   # p_R
    movsd [rsp+112], xmm13   # gamma_R
    movsd [rsp+120], xmm14   # eps_R
    
    # Check tiny condition
    movsd xmm0, [rsp]        # tiny
    xorpd xmm15, xmm15      # zero
    
    # Zero flux if any density or pressure is in (0, tiny)
    mov r13d, 0              # flag: use zero flux
    
    # Check rho_L: if (0 < rho_L < tiny) set flag
    ucomisd xmm1, xmm15      # rho_L vs 0
    jle .check_pL
    ucomisd xmm1, xmm0       # rho_L vs tiny
    jge .check_pL
    mov r13d, 1
    
.check_pL:
    # Check p_L: if (0 < p_L < tiny) set flag
    ucomisd xmm5, xmm15      # p_L vs 0
    jle .check_rhoR
    ucomisd xmm5, xmm0       # p_L vs tiny
    jge .check_rhoR
    mov r13d, 1
    
.check_rhoR:
    # Check rho_R: if (0 < rho_R < tiny) set flag
    ucomisd xmm8, xmm15      # rho_R vs 0
    jle .check_pR
    ucomisd xmm8, xmm0       # rho_R vs tiny
    jge .check_pR
    mov r13d, 1
    
.check_pR:
    # Check p_R: if (0 < p_R < tiny) set flag
    ucomisd xmm12, xmm15     # p_R vs 0
    jle .tiny_check_done
    ucomisd xmm12, xmm0      # p_R vs tiny
    jge .tiny_check_done
    mov r13d, 1
    
.tiny_check_done:
    test r13d, r13d
    jnz .zero_flux
    
    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd xmm0, xmm6         # gamma_L
    mulsd xmm0, xmm5         # gamma_L * p_L
    divsd xmm0, xmm1         # / rho_L
    sqrtsd xmm0, xmm0
    movsd [rsp+128], xmm0    # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd xmm0, xmm13        # gamma_R
    mulsd xmm0, xmm12        # gamma_R * p_R
    divsd xmm0, xmm8         # / rho_R
    sqrtsd xmm0, xmm0
    movsd [rsp+136], xmm0    # c_R
    
    movsd xmm0, [rsp+128]    # c_L
    movsd xmm1, [rsp+136]    # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd xmm0, [rsp+24]     # u_L
    subsd xmm0, [rsp+128]    # u_L - c_L
    movsd xmm1, [rsp+80]     # u_R
    subsd xmm1, [rsp+136]    # u_R - c_R
    minsd xmm0, xmm1
    movsd [rsp+144], xmm0    # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd xmm0, [rsp+24]     # u_L
    addsd xmm0, [rsp+128]    # u_L + c_L
    movsd xmm1, [rsp+80]     # u_R
    addsd xmm1, [rsp+136]    # u_R + c_R
    maxsd xmm0, xmm1
    movsd [rsp+152], xmm0    # S_R
    
    # Determine if use HLLE
    mov eax, [rsp+8]         # hybrid
    mov ebx, [rcx + r10*8]   # shock[f]
    or eax, [rcx + r10*8 + 8] # shock[f+1]
    and eax, ebx
    cmp [rsp+8], 0
    je .use_hllc
    test eax, eax
    jz .use_hllc
    
    # Use HLLE
    movsd xmm0, [rsp+144]    # S_L
    movsd xmm1, [rsp+152]    # S_R
    xorpd xmm2, xmm2
    ucomisd xmm0, xmm2       # S_L vs 0
    jg .hlle_left
    ucomisd xmm1, xmm2       # S_R vs 0
    jl .hlle_right
    
    # Middle case: (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    jmp .compute_hlle
    
.hlle_left:
    # F_L
    jmp .store_flux
    
.hlle_right:
    # F_R
    jmp .store_flux
    
.compute_hlle:
    # Compute HLLE flux
    jmp .store_flux
    
.use_hllc:
    # Compute HLLC flux
    # E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    movsd xmm0, [rsp+24]     # u_L
    mulsd xmm0, xmm0         # u_L^2
    movsd xmm1, [rsp+32]     # v_L
    mulsd xmm1, xmm1         # v_L^2
    addsd xmm0, xmm1
    movsd xmm1, [rsp+40]     # w_L
    mulsd xmm1, xmm1         # w_L^2
    addsd xmm0, xmm1         # |u_L|^2
    mulsd xmm0, [rsp+16]     # rho_L * |u_L|^2
    movsd xmm1, xmm0
    movsd xmm0, 0.5
    mulsd xmm1, xmm0         # 0.5 * rho_L * |u_L|^2
    addsd xmm1, [rsp+64]     # + eps_L
    movsd [rsp+160], xmm1    # E_L
    
    # E_R = 0.5 * rho_R * |u_R|^2 + eps_R
    movsd xmm0, [rsp+80]     # u_R
    mulsd xmm0, xmm0         # u_R^2
    movsd xmm1, [rsp+88]     # v_R
    mulsd xmm1, xmm1         # v_R^2
    addsd xmm0, xmm1
    movsd xmm1, [rsp+96]     # w_R
    mulsd xmm1, xmm1         # w_R^2
    addsd xmm0, xmm1         # |u_R|^2
    mulsd xmm0, [rsp+72]     # rho_R * |u_R|^2
    movsd xmm1, xmm0
    movsd xmm0, 0.5
    mulsd xmm1, xmm0         # 0.5 * rho_R * |u_R|^2
    addsd xmm1, [rsp+120]    # + eps_R
    movsd [rsp+168], xmm1    # E_R
    
    # Compute F_L and F_R fluxes
    # F_L[0] = rho_L * u_L
    movsd xmm0, [rsp+16]     # rho_L
    mulsd xmm0, [rsp+24]     # * u_L
    movsd [rsp+176], xmm0    # F_L[0]
    
    # F_L[1] = rho_L * u_L^2 + p_L
    movsd xmm0, [rsp+24]     # u_L
    mulsd xmm0, xmm0         # u_L^2
    mulsd xmm0, [rsp+16]     # rho_L * u_L^2
    addsd xmm0, [rsp+48]     # + p_L
    movsd [rsp+184], xmm0    # F_L[1]
    
    # F_L[2] = rho_L * u_L * v_L
    movsd xmm0, [rsp+16]     # rho_L
    mulsd xmm0, [rsp+24]     # * u_L
    mulsd xmm0, [rsp+32]     # * v_L
    movsd [rsp+192], xmm0    # F_L[2]
    
    # F_L[3] = rho_L * u_L * w_L
    movsd xmm0, [rsp+16]     # rho_L
    mulsd xmm0, [rsp+24]     # * u_L
    mulsd xmm0, [rsp+40]     # * w_L
    movsd [rsp+200], xmm0    # F_L[3]
    
    # F_L[4] = (E_L + p_L) * u_L
    movsd xmm0, [rsp+160]    # E_L
    addsd xmm0, [rsp+48]     # + p_L
    mulsd xmm0, [rsp+24]     # * u_L
    movsd [rsp+208], xmm0    # F_L[4]
    
    # F_R similarly
    movsd xmm0, [rsp+72]     # rho_R
    mulsd xmm0, [rsp+80]     # * u_R
    movsd [rsp+216], xmm0    # F_R[0]
    
    movsd xmm0, [rsp+80]     # u_R
    mulsd xmm0, xmm0         # u_R^2
    mulsd xmm0, [rsp+72]     # rho_R * u_R^2
    addsd xmm0, [rsp+104]    # + p_R
    movsd [rsp+224], xmm0    # F_R[1]
    
    movsd xmm0, [rsp+72]     # rho_R
    mulsd xmm0, [rsp+80]     # * u_R
    mulsd xmm0, [rsp+88]     # * v_R
    movsd [rsp+232], xmm0    # F_R[2]
    
    movsd xmm0, [rsp+72]     # rho_R
    mulsd xmm0, [rsp+80]     # * u_R
    mulsd xmm0, [rsp+96]     # * w_R
    movsd [rsp+240], xmm0    # F_R[3]
    
    movsd xmm0, [rsp+168]    # E_R
    addsd xmm0, [rsp+104]    # + p_R
    mulsd xmm0, [rsp+80]     # * u_R
    movsd [rsp+248], xmm0    # F_R[4]
    
    # Compute q*
    movsd xmm0, [rsp+72]     # rho_R
    movsd xmm1, [rsp+80]     # u_R
    movsd xmm2, [rsp+152]    # S_R
    subsd xmm2, xmm1         # S_R - u_R
    mulsd xmm0, xmm2         # rho_R * (S_R - u_R)
    movsd xmm2, [rsp+16]     # rho_L
    movsd xmm3, [rsp+24]     # u_L
    movsd xmm4, [rsp+144]    # S_L
    subsd xmm4, xmm3         # S_L - u_L
    mulsd xmm2, xmm4         # rho_L * (S_L - u_L)
    subsd xmm0, xmm2         # rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
    movsd xmm1, [rsp+48]     # p_L
    movsd xmm2, [rsp+104]    # p_R
    subsd xmm1, xmm2         # p_L - p_R
    addsd xmm0, xmm1         # numerator
    
    movsd xmm1, [rsp+72]     # rho_R
    movsd xmm2, [rsp+152]    # S_R
    movsd xmm3, [rsp+80]     # u_R
    subsd xmm2, xmm3         # S_R - u_R
    mulsd xmm1, xmm2         # rho_R * (S_R - u_R)
    movsd xmm2, [rsp+16]     # rho_L
    movsd xmm3, [rsp+144]    # S_L
    movsd xmm4, [rsp+24]     # u_L
    subsd xmm3, xmm4         # S_L - u_L
    mulsd xmx2, xmx3         # rho_L * (S_L - u_L)
    subsd xmm1, xmm2         # denominator
    divsd xmm0, xmm1         # q*
    movsd [rsp+256], xmm0    # q*
    
    # Determine which regime
    movsd xmm0, [rsp+144]    # S_L
    xorpd xmm1, xmm1
    ucomisd xmm0, xmm1       # S_L vs 0
    jge .hllc_left_regime
    
    movsd xmm0, [rsp+256]    # q*
    ucomisd xmm0, xmm1       # q* vs 0
    jge .hllc_middle_left
    
    movsd xmm0, [rsp+152]    # S_R
    ucomisd xmm0, xmm1       # S_R vs 0
    jge .hllc_middle_right
    
    # Right regime: F_R
    jmp .store_flux
    
.hllc_left_regime:
    # F_L
    jmp .store_flux
    
.hllc_middle_left:
    # F_L + S_L * (U*_L - U_L)
    jmp .store_flux
    
.hllc_middle_right:
    # F_R + S_R * (U*_R - U_R)
    jmp .store_flux
    
.zero_flux:
    # Store 5 zeros
    xorpd xmm0, xmm0
    mov rax, r9
    mov ebx, r10d
    imul ebx, 40            # 5 * 8 bytes per face
    movsd [rax + rbx], xmm0
    movsd [rax + rbx + 8], xmm0
    movsd [rax + rbx + 16], xmm0
    movsd [rax + rbx + 24], xmm0
    movsd [rax + rbx + 32], xmm0
    jmp .next_face
    
.store_flux:
    # Store computed flux
    # Use F_L for now
    mov rax, r9
    mov ebx, r10d
    imul ebx, 40
    movsd xmm0, [rsp+176]
    movsd [rax + rbx], xmm0
    movsd xmm0, [rsp+184]
    movsd [rax + rbx + 8], xmm0
    movsd xmm0, [rsp+192]
    movsd [rax + rbx + 16], xmm0
    movsd xmm0, [rsp+200]
    movsd [rax + rbx + 24], xmm0
    movsd xmm0, [rsp+208]
    movsd [rax + rbx + 32], xmm0
    
.next_face:
    add r10d, 1
    jmp .face_loop
    
.faces_done:
    add rsp, 512
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
