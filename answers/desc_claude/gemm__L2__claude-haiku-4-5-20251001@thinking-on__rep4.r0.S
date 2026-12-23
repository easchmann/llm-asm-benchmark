.globl gemm
gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni (input dimension)
    # rsi = nj (output dimension)
    # rdx = nk (inner dimension)
    # xmm0 = alpha (scaling factor for A*B)
    # xmm1 = beta (scaling factor for C)
    # rcx = pointer to C matrix
    # r8 = pointer to A matrix
    # r9 = pointer to B matrix
    #
    # Computes: C = alpha * A * B + beta * C
    # Where A is ni x nk, B is nk x nj, C is ni x nj (all row-major)
    
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    
    # Loop over rows of A (and C)
    xor rbx, rbx            # i = 0
    
.L_i_loop:
    cmp rbx, rdi
    jge .L_i_done
    
    # Pre-compute i*nk for accessing A
    mov rax, rbx
    imul rax, rdx
    mov r13, rax            # r13 = i*nk
    
    # Pre-compute i*nj for accessing C
    mov rax, rbx
    imul rax, rsi
    mov r14, rax            # r14 = i*nj
    
    # Loop over columns of B (and C)
    xor r12, r12            # j = 0
    
.L_j_loop:
    cmp r12, rsi
    jge .L_j_done
    
    # Compute address of C[i,j] and load it
    mov rax, r14
    add rax, r12
    movsd xmm2, [rcx + rax*8]
    
    # Multiply by beta
    mulsd xmm2, xmm1
    
    # Inner loop: sum over k
    xor r10, r10            # k = 0
    
.L_k_loop:
    cmp r10, rdx
    jge .L_k_done
    
    # Load A[i*nk + k]
    mov rax, r13
    add rax, r10
    movsd xmm3, [r8 + rax*8]
    
    # Load B[k*nj + j]
    mov rax, r10
    imul rax, rsi
    add rax, r12
    movsd xmm4, [r9 + rax*8]
    
    # Compute alpha * A[i,k] * B[k,j]
    mulsd xmm3, xmm4
    mulsd xmm3, xmm0
    
    # Add to accumulated value
    addsd xmm2, xmm3
    
    # Next k
    inc r10
    jmp .L_k_loop
    
.L_k_done:
    # Store result back to C[i,j]
    mov rax, r14
    add rax, r12
    movsd [rcx + rax*8], xmm2
    
    # Next j
    inc r12
    jmp .L_j_loop
    
.L_j_done:
    # Next i
    inc rbx
    jmp .L_i_loop
    
.L_i_done:
    # Restore callee-saved registers
    pop r14
    pop r13
    pop r12
    pop rbx
    
    ret
