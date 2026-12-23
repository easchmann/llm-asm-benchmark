.globl syrk
syrk:
    # Arguments:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    
    push rbx
    push r12
    push r13
    
    mov r8, rdi        # r8 = n
    mov r9, rsi        # r9 = m
    
    xor r10, r10       # i = 0
    
.loop_i:
    cmp r10, r8
    jge .done
    
    xor r11, r11       # j = 0
    
.loop_j:
    cmp r11, r10
    jg .next_i
    
    # Compute pointers to A[i*m] and A[j*m]
    mov rax, r10
    imul rax, r9
    lea r12, [rcx + rax*8]  # r12 = &A[i*m]
    
    mov rax, r11
    imul rax, r9
    lea r13, [rcx + rax*8]  # r13 = &A[j*m]
    
    # Compute dot product: sum_k A[i*m+k] * A[j*m+k]
    vxorpd ymm2, ymm2, ymm2  # sum = 0
    
    xor rax, rax        # k = 0
    mov rbx, r9
    shr rbx, 2          # rbx = m / 4 (number of 4-element chunks)
    
    test rbx, rbx
    jz .remainder
    
.loop_k_vec:
    vmovupd ymm3, [r12 + rax*8]  # Load 4 doubles from A[i]
    vmovupd ymm4, [r13 + rax*8]  # Load 4 doubles from A[j]
    vmulpd ymm3, ymm3, ymm4      # Multiply element-wise
    vaddpd ymm2, ymm2, ymm3      # Accumulate products
    
    add rax, 4
    dec rbx
    jnz .loop_k_vec
    
.remainder:
    mov rbx, r9
    and rbx, 3          # rbx = m % 4 (remaining elements)
    
.loop_k_scalar:
    test rbx, rbx
    jz .end_k
    
    movsd xmm3, [r12 + rax*8]
    movsd xmm4, [r13 + rax*8]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    dec rbx
    inc rax
    jmp .loop_k_scalar
    
.end_k:
    # Reduce ymm2 (4 doubles) to scalar in xmm2
    vextractf128 xmm3, ymm2, 1  # Extract upper 128 bits
    addpd xmm2, xmm3            # Add: [a+c, b+d]
    movhlps xmm3, xmm2          # Extract high double
    addsd xmm2, xmm3            # Final sum
    
    # Calculate C[i][j] index
    mov rax, r10
    imul rax, r8
    add rax, r11
    
    # Load C[i][j]
    movsd xmm3, [rdx + rax*8]
    
    # Compute: beta * C[i][j] + alpha * sum
    mulsd xmm3, xmm1
    mulsd xmm2, xmm0
    addsd xmm3, xmm2
    
    # Store C[i][j]
    movsd [rdx + rax*8], xmm3
    
    inc r11
    jmp .loop_j
    
.next_i:
    inc r10
    jmp .loop_i
    
.done:
    pop r13
    pop r12
    pop rbx
    ret
