.globl syrk

syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = m
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = C (double*)
    # rcx = A (double*)
    
    push rbx
    push r12
    
    # Outer loop: for (i = 0; i < n; i++)
    xor r10, r10
    
.Lloop_i:
    cmp r10, rdi
    jge .Ldone
    
    # Calculate i*m for A indexing
    mov r8, r10
    imul r8, rsi
    
    # Middle loop: for (j = 0; j <= i; j++) - only lower triangle
    xor r11, r11
    
.Lloop_j:
    cmp r11, r10
    jg .Lnext_i
    
    # Calculate j*m for A indexing
    mov rbx, r11
    imul rbx, rsi
    
    # Compute sum = sum_k (A[i*m+k] * A[j*m+k])
    pxor xmm2, xmm2
    
    # Inner loop: for (k = 0; k < m; k++)
    xor r12, r12
    
.Lloop_k:
    cmp r12, rsi
    jge .Lend_k
    
    # Load A[i*m + k]
    mov rax, r8
    add rax, r12
    movsd xmm3, [rcx + rax*8]
    
    # Load A[j*m + k]
    mov rax, rbx
    add rax, r12
    movsd xmm4, [rcx + rax*8]
    
    # Accumulate sum += A[i*m+k] * A[j*m+k]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r12
    jmp .Lloop_k
    
.Lend_k:
    # Calculate C index: i*n + j
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load C[i*n + j]
    movsd xmm3, [rdx + rax*8]
    
    # Compute C[i*n+j] = beta*C[i*n+j] + alpha*sum
    mulsd xmm3, xmm1
    mulsd xmm2, xmm0
    addsd xmm3, xmm2
    
    # Store result back to C[i*n + j]
    movsd [rdx + rax*8], xmm3
    
    inc r11
    jmp .Lloop_j
    
.Lnext_i:
    inc r10
    jmp .Lloop_i
    
.Ldone:
    pop r12
    pop rbx
    ret
