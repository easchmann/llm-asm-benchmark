.text
.globl ni_flattening

ni_flattening:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to state array)
    # rdx = flat (pointer to output array)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    cmp rdi, 0
    jle .done
    
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = q
    mov r14, rdx        # r14 = flat
    xor r15, r15        # r15 = i (loop counter)
    
    lea rax, [rip + .eta]
    movsd xmm15, [rax]  # xmm15 = eta = 1e-99
    
.loop:
    cmp r15, r12
    jge .done
    
    # Load pressures: p_{i-2}, p_{i-1}, p_i, p_{i+1}, p_{i+2}
    # Pressure is at offset 4*8 in the 7-double cell structure
    
    # p_{i-2}: cell index (i-2), array offset (i-2+2) = i
    mov rax, r15
    sub rax, 2
    add rax, 2          # = r15
    imul rax, rax, 7    # rax = 7*i
    movsd xmm0, [r13 + rax*8 + 32]  # p_{i-2}
    
    # p_{i-1}: cell index (i-1), array offset i+1
    mov rax, r15
    sub rax, 1
    add rax, 2          # rax = r15 + 1
    imul rax, rax, 7
    movsd xmm1, [r13 + rax*8 + 32]  # p_{i-1}
    
    # p_i: cell index i, array offset i+2
    mov rax, r15
    add rax, 2
    imul rax, rax, 7
    movsd xmm2, [r13 + rax*8 + 32]  # p_i
    
    # p_{i+1}: cell index (i+1), array offset i+3
    mov rax, r15
    add rax, 1
    add rax, 2          # rax = r15 + 3
    imul rax, rax, 7
    movsd xmm3, [r13 + rax*8 + 32]  # p_{i+1}
    
    # p_{i+2}: cell index (i+2), array offset i+4
    mov rax, r15
    add rax, 2
    add rax, 2          # rax = r15 + 4
    imul rax, rax, 7
    movsd xmm4, [r13 + rax*8 + 32]  # p_{i+2}
    
    # Load velocities: u_{i-1}, u_i, u_{i+1}
    # x-velocity is at offset 1*8
    
    # u_{i-1}: array offset i+1
    mov rax, r15
    add rax, 1
    imul rax, rax, 7
    movsd xmm5, [r13 + rax*8 + 8]   # u_{i-1}
    
    # u_i: array offset i+2
    mov rax, r15
    add rax, 2
    imul rax, rax, 7
    movsd xmm6, [r13 + rax*8 + 8]   # u_i
    
    # u_{i+1}: array offset i+3
    mov rax, r15
    add rax, 3
    imul rax, rax, 7
    movsd xmm7, [r13 + rax*8 + 8]   # u_{i+1}
    
    # Load gamma_i (index 5, offset 5*8 = 40)
    mov rax, r15
    add rax, 2
    imul rax, rax, 7
    movsd xmm8, [r13 + rax*8 + 40]  # gamma_i
    
    # Compute Delta p_i = |p_{i+1} - p_{i-1}|
    movsd xmm9, xmm3
    subsd xmm9, xmm1    # xmm9 = p_{i+1} - p_{i-1}
    
    # Compute absolute value
    movsd xmm10, xmm9
    lea rax, [rip + .sign_mask]
    movsd xmm11, [rax]
    andpd xmm10, xmm11
    movsd xmm11, xmm9
    xorpd xmm9, xmm9
    subsd xmm9, xmm11
    maxsd xmm10, xmm9
    movsd xmm11, xmm10  # xmm11 = |p_{i+1} - p_{i-1}|
    
    # Compute |p_{i+2} - p_{i-2}|
    movsd xmm9, xmm4
    subsd xmm9, xmm0    # xmm9 = p_{i+2} - p_{i-2}
    
    movsd xmm10, xmm9
    andpd xmm10, xmm11
    xorpd xmm9, xmm9
    subsd xmm9, xmm10
    maxsd xmm10, xmm9   # xmm10 = |p_{i+2} - p_{i-2}|
    
    # Compute max(eta, |p_{i+2} - p_{i-2}|)
    maxsd xmm10, xmm15  # max with eta
    
    # Compute b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    movsd xmm9, xmm11
    divsd xmm9, xmm10   # xmm9 = b_i
    
    # Compute Z_i = Delta p_i / (gamma_i * p_i)
    movsd xmm10, xmm8
    mulsd xmm10, xmm2   # gamma_i * p_i
    movsd xmm12, xmm11
    divsd xmm12, xmm10  # xmm12 = Z_i
    
    # Compute a_i = max(0, min(1, (0.85 - b_i) / (0.85 - 0.75)))
    lea rax, [rip + .const_085]
    movsd xmm10, [rax]
    subsd xmm10, xmm9   # 0.85 - b_i
    
    lea rax, [rip + .const_01]
    movsd xmm13, [rax]
    divsd xmm10, xmm13  # divide by 0.1
    
    xorpd xmm13, xmm13
    maxsd xmm10, xmm13  # max(0, ...)
    
    lea rax, [rip + .const_1]
    movsd xmm13, [rax]
    minsd xmm10, xmm13  # min(1, ...)
    
    # xmm10 = a_i
    
    # Check if u_{i+1} < u_i
    comisd xmm7, xmm6   # compare u_{i+1} with u_i
    jae .set_one        # if u_{i+1} >= u_i, f_i = 1
    
    # u_{i+1} < u_i, compute f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25)))
    lea rax, [rip + .const_075]
    movsd xmm13, [rax]
    subsd xmm13, xmm12  # 0.75 - Z_i
    
    lea rax, [rip + .const_05]
    movsd xmm14, [rax]
    divsd xmm13, xmm14  # divide by 0.5
    
    lea rax, [rip + .const_1]
    movsd xmm14, [rax]
    minsd xmm13, xmm14  # min(1, ...)
    
    maxsd xmm10, xmm13  # max(a_i, ...)
    
    jmp .store_result
    
.set_one:
    lea rax, [rip + .const_1]
    movsd xmm10, [rax]
    
.store_result:
    movsd [r14 + r15*8], xmm10
    
    inc r15
    jmp .loop
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
.eta:
    .double 1e-99
.const_085:
    .double 0.85
.const_075:
    .double 0.75
.const_05:
    .double 0.5
.const_01:
    .double 0.1
.const_1:
    .double 1.0
.sign_mask:
    .quad 0x8000000000000000
