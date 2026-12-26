.globl cholesky
cholesky:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi          # r12 = n
    mov r13, rsi          # r13 = A
    xor r14d, r14d        # r14 = j = 0
    
.L_j_loop:
    cmp r14, r12
    jge .L_return_success
    
    # Calculate d = A[j*n + j]
    mov rax, r14
    imul rax, r12
    add rax, r14
    movsd xmm0, [r13 + rax*8]
    
    # For k from 0 to j-1: d -= A[j*n + k] * A[j*n + k]
    xor r15d, r15d
    
.L_k_loop_j:
    cmp r15, r14
    jge .L_k_loop_j_done
    
    mov rax, r14
    imul rax, r12
    add rax, r15
    movsd xmm1, [r13 + rax*8]
    mulsd xmm1, xmm1
    subsd xmm0, xmm1
    
    inc r15
    jmp .L_k_loop_j
    
.L_k_loop_j_done:
    # Check if d > 0
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jbe .L_return_failure
    
    # d = sqrt(d)
    sqrtsd xmm0, xmm0
    
    # Store A[j*n + j] = d
    mov rax, r14
    imul rax, r12
    add rax, r14
    movsd [r13 + rax*8], xmm0
    
    # For i from j+1 to n-1
    lea r15, [r14 + 1]
    
.L_i_loop:
    cmp r15, r12
    jge .L_i_loop_done
    
    # Calculate s = A[i*n + j]
    mov rax, r15
    imul rax, r12
    add rax, r14
    movsd xmm1, [r13 + rax*8]
    
    # For k from 0 to j-1: s -= A[i*n + k] * A[j*n + k]
    xor rcx, rcx
    
.L_k_loop_i:
    cmp rcx, r14
    jge .L_k_loop_i_done
    
    mov rax, r15
    imul rax, r12
    add rax, rcx
    movsd xmm2, [r13 + rax*8]
    
    mov rax, r14
    imul rax, r12
    add rax, rcx
    movsd xmm3, [r13 + rax*8]
    
    mulsd xmm2, xmm3
    subsd xmm1, xmm2
    
    inc rcx
    jmp .L_k_loop_i
    
.L_k_loop_i_done:
    # A[i*n + j] = s / d
    divsd xmm1, xmm0
    
    # Store back to A[i*n + j]
    mov rax, r15
    imul rax, r12
    add rax, r14
    movsd [r13 + rax*8], xmm1
    
    inc r15
    jmp .L_i_loop
    
.L_i_loop_done:
    inc r14
    jmp .L_j_loop
    
.L_return_success:
    xor eax, eax
    jmp .L_exit
    
.L_return_failure:
    mov eax, r14d
    add eax, 1
    
.L_exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
