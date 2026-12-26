.globl syrk

syrk:
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A
    
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    # Save alpha and beta on stack
    movsd [rsp], xmm0       # [rsp] = alpha
    movsd [rsp+8], xmm1     # [rsp+8] = beta
    
    push rbx
    push r12
    push r13
    
    mov r12, rdi            # r12 = n
    mov r13, rsi            # r13 = m
    mov rbx, rdx            # rbx = C
    # rcx = A (already set)
    
    xor r8, r8              # r8 = i
    
.loop_i:
    cmp r8, r12
    jge .done
    
    xor r9, r9              # r9 = j
    
.loop_j:
    cmp r9, r8
    jg .next_i
    
    # Compute C[i][j] index: i*n + j
    mov rax, r8
    imul rax, r12
    add rax, r9
    
    # Load C[i][j]
    movsd xmm2, [rbx + rax*8]
    
    # Compute dot product: sum_k A[i][k] * A[j][k]
    xorpd xmm3, xmm3        # xmm3 = sum
    
    xor r10, r10            # r10 = k
    
.loop_k:
    cmp r10, r13
    jge .end_k
    
    # A[i][k] index: i*m + k
    mov rax, r8
    imul rax, r13
    add rax, r10
    movsd xmm4, [rcx + rax*8]
    
    # A[j][k] index: j*m + k
    mov rax, r9
    imul rax, r13
    add rax, r10
    movsd xmm5, [rcx + rax*8]
    
    mulsd xmm4, xmm5
    addsd xmm3, xmm4
    
    inc r10
    jmp .loop_k
    
.end_k:
    # Compute: beta * C[i][j] + alpha * sum
    movsd xmm0, [rsp]       # xmm0 = alpha
    movsd xmm1, [rsp+8]     # xmm1 = beta
    
    mulsd xmm3, xmm0        # xmm3 = alpha * sum
    mulsd xmm2, xmm1        # xmm2 = beta * C[i][j]
    addsd xmm2, xmm3        # xmm2 = result
    
    # Store result back to C[i][j]
    mov rax, r8
    imul rax, r12
    add rax, r9
    movsd [rbx + rax*8], xmm2
    
    inc r9
    jmp .loop_j
    
.next_i:
    inc r8
    jmp .loop_i
    
.done:
    pop r13
    pop r12
    pop rbx
    add rsp, 32
    pop rbp
    ret
