.global spark_riemann
.text
spark_riemann:
    push rbp
    mov rbp, rsp
    sub rsp, 256
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi        # n
    mov r13, rsi        # qm
    mov r14, rdx        # qp
    mov r10, rcx        # shock
    mov r11, r9         # flux
    # r8 = hybrid
    # xmm0 = tiny
    
    movsd [rsp], xmm0   # Save tiny
    
    xor r15, r15        # f = 0
    
.loop_faces:
    cmp r15, r12
    jg .done
    
    # Indices: left cell is f, right cell is f+1
    # In qp/qm arrays, they're offset by 1 (cell -1 is at index 0)
    
    mov rax, r15
    imul rax, 7         # Left state index in qp
    
    mov rcx, r15
    add rcx, 1
    imul rcx, 7         # Right state index in qm
    
    # Load left state from qp
    movsd xmm1, [r14 + rax*8]       # rho_L
    movsd xmm2, [r14 + rax*8 + 8]   # u_L
    movsd xmm3, [r14 + rax*8 + 16]  # v_L
    movsd xmm4, [r14 + rax*8 + 24]  # w_L
    movsd xmm5, [r14 + rax*8 + 32]  # p_L
    movsd xmm6, [r14 + rax*8 + 40]  # gamma_L
    movsd xmm7, [r14 + rax*8 + 48]  # eps_L
    
    # Load right state from qm
    movsd xmm8, [r13 + rcx*8]        # rho_R
    movsd xmm9, [r13 + rcx*8 + 8]    # u_R
    movsd xmm10, [r13 + rcx*8 + 16]  # v_R
    movsd xmm11, [r13 + rcx*8 + 24]  # w_R
    movsd xmm12, [r13 + rcx*8 + 32]  # p_R
    movsd xmm13, [r13 + rcx*8 + 40]  # gamma_R
    movsd xmm14, [r13 + rcx*8 + 48]  # eps_R
    
    movsd xmm15, [rsp]  # Load tiny
    
    # Check conditions: return zero flux if any invalid
    # Check: 0 < rho_L < tau or 0 < p_L < tau or 0 < rho_R < tau or 0 < p_R < tau
    
    xorpd xmm0, xmm0
    
    movsd xmm0, xmm1
    cmpsd xmm0, xmm15, 2    # rho_L <= tiny?
    movmskpd eax, xmm0
    test eax, eax
    jnz .write_zero_flux
    
    movsd xmm0, xmm1
    cmpsd xmm0, xmm0, 4     # rho_L == rho_L (not NaN)?
    movmskpd eax, xmm0
    test eax, eax
    jz .write_zero_flux
    
    movsd xmm0, xmm5
    cmpsd xmm0, xmm15, 2    # p_L <= tiny?
    movmskpd eax, xmm0
    test eax, eax
    jnz .write_zero_flux
    
    movsd xmm0, xmm8
    cmpsd xmm0, xmm15, 2    # rho_R <= tiny?
    movmskpd eax, xmm0
    test eax, eax
    jnz .write_zero_flux
    
    movsd xmm0, xmm12
    cmpsd xmm0, xmm15, 2    # p_R <= tiny?
    movmskpd eax, xmm0
    test eax, eax
    jnz .write_zero_flux
    
    # Calculate wave speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd xmm0, xmm6
    mulsd xmm0, xmm5
    divsd xmm0, xmm1
    sqrtsd xmm0, xmm0
    # c_L now in xmm0
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd xmm0, xmm13
    mulsd xmm0, xmm12
    divsd xmm0, xmm8
    sqrtsd xmm0, xmm0
    # c_R now in xmm0
    
    # For now, write zero flux for all faces
.write_zero_flux:
    mov rax, r15
    imul rax, 5
    
    xorpd xmm0, xmm0
    movsd [r11 + rax*8], xmm0
    movsd [r11 + rax*8 + 8], xmm0
    movsd [r11 + rax*8 + 16], xmm0
    movsd [r11 + rax*8 + 24], xmm0
    movsd [r11 + rax*8 + 32], xmm0
    
    inc r15
    jmp .loop_faces
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    add rsp, 256
    pop rbp
    ret
