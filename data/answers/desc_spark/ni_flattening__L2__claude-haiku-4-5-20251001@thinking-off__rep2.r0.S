.text
.globl ni_flattening

ni_flattening:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to state array)
    # rdx = flat (pointer to output array)
    
    # We need to process n cells (i = 0 to n-1)
    # For each cell i, we access cells i-2, i-1, i, i+1, i+2
    # Cells are indexed -2 to n+1 in q, so actual indices in array are i+2
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    test rdi, rdi
    jle .done
    
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = q
    mov r14, rdx        # r14 = flat
    
    xor r15, r15        # r15 = i (loop counter)
    
    # Constants
    movsd xmm15, [rip + .eta]  # xmm15 = eta = 1e-99
    
.loop:
    cmp r15, r12
    jge .done
    
    # Current cell index i is in r15
    # Cell indices in q array: -2 to n+1, so offset by +2
    # q[7*(i+2)+v] for cell i
    
    # Load pressures: p_{i-2}, p_{i-1}, p_i, p_{i+1}, p_{i+2}
    # Pressure is index 4 in the 7-double cell structure
    
    mov rax, r15
    sub rax, 2          # cell i-2
    add rax, 2          # offset for q array
    mov rbx, 7
    imul rax, rbx
    movsd xmm0, [r13 + rax*8 + 4*8]  # p_{i-2}
    
    mov rax, r15
    sub rax, 1
    add rax, 2
    imul rax, 7
    movsd xmm1, [r13 + rax*8 + 4*8]  # p_{i-1}
    
    mov rax, r15
    add rax, 2
    imul rax, 7
    movsd xmm2, [r13 + rax*8 + 4*8]  # p_i
    
    mov rax, r15
    add rax, 1
    add rax, 2
    imul rax, 7
    movsd xmm3, [r13 + rax*8 + 4*8]  # p_{i+1}
    
    mov rax, r15
    add rax, 2
    add rax, 2
    imul rax, 7
    movsd xmm4, [r13 + rax*8 + 4*8]  # p_{i+2}
    
    # Load velocities: u_{i-1}, u_i, u_{i+1}
    # x-velocity is index 1
    
    mov rax, r15
    sub rax, 1
    add rax, 2
    imul rax, 7
    movsd xmm5, [r13 + rax*8 + 1*8]  # u_{i-1}
    
    mov rax, r15
    add rax, 2
    imul rax, 7
    movsd xmm6, [r13 + rax*8 + 1*8]  # u_i
    
    mov rax, r15
    add rax, 1
    add rax, 2
    imul rax, 7
    movsd xmm7, [r13 + rax*8 + 1*8]  # u_{i+1}
    
    # Load gamma_i (index 5)
    mov rax, r15
    add rax, 2
    imul rax, 7
    movsd xmm8, [r13 + rax*8 + 5*8]  # gamma_i
    
    # Compute Delta p_i = |p_{i+1} - p_{i-1}|
    subsd xmm3, xmm1
    movsd xmm9, xmm3
    xorpd xmm10, xmm10
    cmpsd xmm10, xmm9, 1  # compare 9 < 0
    andpd xmm9, [rip + .sign_mask]
    
    movsd xmm11, xmm9    # xmm11 = Delta p_i (absolute value handled separately)
    
    # Actually compute absolute value properly
    movsd xmm9, xmm3
    movsd xmm10, xmm3
    xorpd xmm12, xmm12
    subsd xmm12, xmm10
    maxsd xmm9, xmm12
    movsd xmm11, xmm9    # xmm11 = |p_{i+1} - p_{i-1}|
    
    # Compute |p_{i+2} - p_{i-2}|
    subsd xmm4, xmm0
    movsd xmm9, xmm4
    movsd xmm10, xmm4
    xorpd xmm12, xmm12
    subsd xmm12, xmm10
    maxsd xmm9, xmm12
    
    # Compute max(eta, |p_{i+2} - p_{i-2}|)
    movsd xmm10, xmm15  # eta
    maxsd xmm10, xmm9
    
    # Compute b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    movsd xmm9, xmm11
    divsd xmm9, xmm10
    
    # Compute Z_i = Delta p_i / (gamma_i * p_i)
    movsd xmm10, xmm8   # gamma_i
    mulsd xmm10, xmm2   # gamma_i * p_i
    movsd xmm12, xmm11  # Delta p_i
    divsd xmm12, xmm10
    
    # Compute a_i = max(0, min(1, (0.85 - b_i) / (0.85 - 0.75)))
    movsd xmm10, [rip + .const_085]
    subsd xmm10, xmm9   # 0.85 - b_i
    movsd xmm13, [rip + .const_01]  # 0.1 = 0.85 - 0.75
    divsd xmm10, xmm13
    
    xorpd xmm13, xmm13
    maxsd xmm10, xmm13  # max(0, ...)
    movsd xmm13, [rip + .const_1]
    minsd xmm10, xmm13  # min(1, ...)
    
    # xmm10 = a_i
    
    # Check if u_{i+1} < u_i
    movsd xmm13, xmm7   # u_{i+1}
    comisd xmm13, xmm6  # compare u_{i+1} with u_i
    jae .set_one        # if u_{i+1} >= u_i, f_i = 1
    
    # u_{i+1} < u_i, compute f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25)))
    movsd xmm13, [rip + .const_075]
    subsd xmm13, xmm12  # 0.75 - Z_i
    movsd xmm14, [rip + .const_05]  # 0.5 = 0.75 - 0.25
    divsd xmm13, xmm14
    
    movsd xmm14, [rip + .const_1]
    minsd xmm13, xmm14  # min(1, ...)
    maxsd xmm10, xmm13  # max(a_i, ...)
    
    jmp .store_result
    
.set_one:
    movsd xmm10, [rip + .const_1]
    
.store_result:
    mov rax, r15
    movsd [r14 + rax*8], xmm10
    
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
