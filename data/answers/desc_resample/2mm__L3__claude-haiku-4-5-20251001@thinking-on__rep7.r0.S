.globl mm2
mm2:
    push rbp
    mov rbp, rsp
    
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load arguments from stack
    mov r10, [rbp + 16]  # B
    mov r11, [rbp + 24]  # C
    mov r12, [rbp + 32]  # D
    
    # Register mapping:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # r10 = B
    # r11 = C
    # r12 = D
    
    # Step 1: Compute tmp = alpha * A * B
    # For each (i,j): tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xor r13, r13  # i = 0
loop_i1:
    cmp r13, rdi
    jge done_i1
    
    xor r14, r14  # j = 0
loop_j1:
    cmp r14, rsi
    jge done_j1
    
    xorpd xmm2, xmm2  # accumulator = 0
    
    xor r15, r15  # k = 0
loop_k1:
    cmp r15, rdx
    jge done_k1
    
    # Load A[i][k] from A + (i*nk + k)*8
    mov rax, r13
    imul rax, rdx
    add rax, r15
    movsd xmm3, [r9 + rax*8]
    
    # Load B[k][j] from B + (k*nj + j)*8
    mov rax, r15
    imul rax, rsi
    add rax, r14
    movsd xmm4, [r10 + rax*8]
    
    # Accumulate: xmm2 += xmm3 * xmm4
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp loop_k1
    
done_k1:
    # Scale by alpha
    mulsd xmm2, xmm0
    
    # Store in tmp[i][j] at tmp + (i*nj + j)*8
    mov rax, r13
    imul rax, rsi
    add rax, r14
    movsd [r8 + rax*8], xmm2
    
    inc r14
    jmp loop_j1
    
done_j1:
    inc r13
    jmp loop_i1
    
done_i1:
    
    # Step 2: Compute D = beta * D + tmp * C
    # For each (i,l): D[i][l] = beta * D[i][l] + sum_j(tmp[i][j] * C[j][l])
    xor r13, r13  # i = 0
loop_i2:
    cmp r13, rdi
    jge done_i2
    
    xor r14, r14  # l = 0
loop_l:
    cmp r14, rcx
    jge done_l
    
    # Load D[i][l] from D + (i*nl + l)*8
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd xmm2, [r12 + rax*8]
    
    # Scale by beta
    mulsd xmm2, xmm1
    
    # Add sum of tmp[i][j] * C[j][l]
    xor r15, r15  # j = 0
loop_j2:
    cmp r15, rsi
    jge done_j2
    
    # Load tmp[i][j] from tmp + (i*nj + j)*8
    mov rax, r13
    imul rax, rsi
    add rax, r15
    movsd xmm3, [r8 + rax*8]
    
    # Load C[j][l] from C + (j*nl + l)*8
    mov rax, r15
    imul rax, rcx
    add rax, r14
    movsd xmm4, [r11 + rax*8]
    
    # Accumulate: xmm2 += xmm3 * xmm4
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r15
    jmp loop_j2
    
done_j2:
    # Store D[i][l] = xmm2 at D + (i*nl + l)*8
    mov rax, r13
    imul rax, rcx
    add rax, r14
    movsd [r12 + rax*8], xmm2
    
    inc r14
    jmp loop_l
    
done_l:
    inc r13
    jmp loop_i2
    
done_i2:
    
    # Restore callee-saved registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    pop rbp
    ret
