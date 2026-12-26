.globl syrk
syrk:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (pointer to n x n matrix)
    # rcx = A (pointer to n x m matrix)
    
    xor r8, r8              # i = 0
    
.loop_i:
    cmp r8, rdi             # while i < n
    jge .done
    
    xor r9, r9              # j = 0
    
.loop_j:
    cmp r9, r8              # while j <= i (lower triangle)
    jg .next_i
    
    # Calculate index for C[i*n + j]
    mov rax, r8
    imul rax, rdi
    add rax, r9
    
    # Load C[i*n + j] and scale by beta
    movsd xmm2, [rdx + rax*8]
    mulsd xmm2, xmm1
    
    # Initialize accumulator for dot product
    xorpd xmm3, xmm3
    
    xor r10, r10            # k = 0
    
.loop_k:
    cmp r10, rsi            # while k < m
    jge .done_k
    
    # Load A[i*m + k]
    mov rax, r8
    imul rax, rsi
    add rax, r10
    movsd xmm4, [rcx + rax*8]
    
    # Load A[j*m + k]
    mov rax, r9
    imul rax, rsi
    add rax, r10
    movsd xmm5, [rcx + rax*8]
    
    # Accumulate product
    mulsd xmm4, xmm5
    addsd xmm3, xmm4
    
    inc r10
    jmp .loop_k
    
.done_k:
    # Scale dot product by alpha and add to scaled C value
    mulsd xmm3, xmm0
    addsd xmm2, xmm3
    
    # Store result back to C[i*n + j]
    mov rax, r8
    imul rax, rdi
    add rax, r9
    movsd [rdx + rax*8], xmm2
    
    inc r9
    jmp .loop_j
    
.next_i:
    inc r8
    jmp .loop_i
    
.done:
    ret
