.globl bicg
.type bicg, @function
bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rsp + 8] = r (after function call, before any prologue)
    
    push r12
    mov r12, [rsp + 16]  # r12 = r pointer
    
    # Compute q = A * p
    xor r10, r10         # r10 = i (row index)
    
.q_loop_i:
    cmp r10, rsi
    jge .q_done
    
    vxorpd ymm0, ymm0, ymm0  # ymm0 = accumulator for 4 doubles
    vxorpd xmm3, xmm3, xmm3  # xmm3 = accumulator for remainder
    
    # Calculate row offset: rax = i*m
    mov rax, r10
    imul rax, rdi
    
    xor r11, r11         # r11 = j (column index)
    
.q_loop_j:
    # Check if we have at least 4 elements left
    mov r13, rdi
    sub r13, r11         # r13 = m - j
    cmp r13, 4
    jl .q_scalar_loop
    
    # Load 4 elements from A and p, multiply, and accumulate
    mov r13, rax
    add r13, r11         # r13 = i*m + j
    
    vmovupd ymm1, [rdx + r13*8]
    vmovupd ymm2, [r9 + r11*8]
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    
    add r11, 4
    jmp .q_loop_j
    
.q_scalar_loop:
    cmp r11, rdi
    jge .q_end_j
    
    mov r13, rax
    add r13, r11         # r13 = i*m + j
    
    movsd xmm1, [rdx + r13*8]
    mulsd xmm1, [r9 + r11*8]
    addsd xmm3, xmm1
    
    inc r11
    jmp .q_scalar_loop
    
.q_end_j:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1  # xmm0 = [a+c, b+d]
    movapd xmm1, xmm0
    unpckhpd xmm1, xmm0      # xmm1 = [b+d, b+d]
    addsd xmm0, xmm1         # xmm0[0] = a+c+b+d
    
    # Add the remainder
    addsd xmm0, xmm3
    
    # Store q[i]
    movsd [r8 + r10*8], xmm0
    
    inc r10
    jmp .q_loop_i
    
.q_done:
    # Compute s = A^T * r
    xor r10, r10         # r10 = j (column index)
    
.s_loop_j:
    cmp r10, rdi
    jge .s_done
    
    vxorpd xmm0, xmm0, xmm0  # xmm0 = accumulator
    
    xor r11, r11         # r11 = i (row index)
    
.s_loop_i:
    cmp r11, rsi
    jge .s_end_i
    
    # Calculate address of A[i*m + j]
    mov rax, r11
    imul rax, rdi        # rax = i*m
    add rax, r10         # rax = i*m + j
    
    movsd xmm1, [rdx + rax*8]
    mulsd xmm1, [r12 + r11*8]
    addsd xmm0, xmm1
    
    inc r11
    jmp .s_loop_i
    
.s_end_i:
    # Store s[j]
    movsd [rcx + r10*8], xmm0
    
    inc r10
    jmp .s_loop_j
    
.s_done:
    pop r12
    ret
.size bicg, . - bicg
