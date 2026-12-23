.globl syrk
syrk:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    
    mov r12, rdi        # n
    mov r13, rsi        # m
    mov r14, rdx        # C
    mov rbx, rcx        # A
    
    xor r8, r8          # i = 0
    
loop_i:
    cmp r8, r12
    jge done
    
    xor r9, r9          # j = 0
    
loop_j:
    cmp r9, r8
    jg loop_i_next
    
    # Calculate offset for C[i][j]: (i*n + j)*8
    mov rax, r8
    imul rax, r12
    add rax, r9
    shl rax, 3
    
    # Load C[i][j] and multiply by beta
    movsd xmm2, [r14 + rax]
    mulsd xmm2, xmm1
    
    # Compute dot product of A[i] and A[j]
    xorpd xmm3, xmm3    # accumulator
    xor r10, r10        # k = 0
    
loop_k:
    cmp r10, r13
    jge dot_done
    
    # Load A[i][k]
    mov rax, r8
    imul rax, r13
    add rax, r10
    shl rax, 3
    movsd xmm4, [rbx + rax]
    
    # Load A[j][k]
    mov rax, r9
    imul rax, r13
    add rax, r10
    shl rax, 3
    movsd xmm5, [rbx + rax]
    
    # Multiply and accumulate
    mulsd xmm4, xmm5
    addsd xmm3, xmm4
    
    inc r10
    jmp loop_k
    
dot_done:
    # Multiply dot product by alpha
    mulsd xmm3, xmm0
    # Add to beta * C[i][j]
    addsd xmm2, xmm3
    
    # Store result back to C[i][j]
    mov rax, r8
    imul rax, r12
    add rax, r9
    shl rax, 3
    movsd [r14 + rax], xmm2
    
    inc r9
    jmp loop_j
    
loop_i_next:
    inc r8
    jmp loop_i
    
done:
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
