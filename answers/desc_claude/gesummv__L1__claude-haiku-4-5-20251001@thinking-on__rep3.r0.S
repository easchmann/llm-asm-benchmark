.globl gesummv

gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A (pointer)
    # rdx = B (pointer)
    # rcx = tmp (pointer)
    # r8 = x (pointer)
    # r9 = y (pointer)
    
    push r12
    
    cmp rdi, 0
    jle .done
    
    xor r10, r10        # i = 0
    
.loop_i:
    cmp r10, rdi
    jge .done
    
    # Calculate row base: i * n (in element units)
    mov rax, r10
    imul rax, rdi
    
    # ===== tmp[i] = sum_j A[i][j] * x[j] =====
    xorpd xmm7, xmm7    # sum accumulator
    xor r11, r11        # j = 0
    
    # Precompute address of A[i*n]
    lea r12, [rsi + rax*8]
    
.sum_A:
    cmp r11, rdi
    jge .sum_A_done
    
    # Load A[i*n + j]
    movsd xmm2, [r12 + r11*8]
    
    # Load x[j]
    movsd xmm3, [r8 + r11*8]
    
    # Multiply and accumulate
    mulsd xmm2, xmm3
    addsd xmm7, xmm2
    
    inc r11
    jmp .sum_A
    
.sum_A_done:
    # Store tmp[i]
    movsd [rcx + r10*8], xmm7
    
    # ===== y[i] = sum_j B[i][j] * x[j] =====
    xorpd xmm7, xmm7    # sum accumulator
    xor r11, r11        # j = 0
    
    # Precompute address of B[i*n]
    lea r12, [rdx + rax*8]
    
.sum_B:
    cmp r11, rdi
    jge .sum_B_done
    
    # Load B[i*n + j]
    movsd xmm2, [r12 + r11*8]
    
    # Load x[j]
    movsd xmm3, [r8 + r11*8]
    
    # Multiply and accumulate
    mulsd xmm2, xmm3
    addsd xmm7, xmm2
    
    inc r11
    jmp .sum_B
    
.sum_B_done:
    # Now xmm7 = sum_j B[i][j] * x[j]
    
    # Load tmp[i]
    movsd xmm2, [rcx + r10*8]
    
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    mulsd xmm2, xmm0    # xmm2 = alpha * tmp[i]
    mulsd xmm7, xmm1    # xmm7 = beta * y[i]
    addsd xmm2, xmm7    # xmm2 = alpha * tmp[i] + beta * y[i]
    
    # Store y[i]
    movsd [r9 + r10*8], xmm2
    
    # Next iteration
    inc r10
    jmp .loop_i
    
.done:
    pop r12
    ret
