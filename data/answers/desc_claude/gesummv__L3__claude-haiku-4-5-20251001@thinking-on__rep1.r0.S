.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Parameters (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A (pointer)
    # rcx = B (pointer)
    # r8 = tmp (pointer, not used here)
    # r9 = x (pointer)
    # rsp+8 = y (pointer)
    
    push r12
    
    mov rax, [rsp + 16]  # Load y pointer
    
    test rdi, rdi
    jle .end
    
    xor r10, r10         # i = 0
    
.loop_i:
    cmp r10, rdi
    jge .end
    
    xorpd xmm2, xmm2     # sum_a = 0.0
    xorpd xmm3, xmm3     # sum_b = 0.0
    
    xor r11, r11         # j = 0
    
.loop_j:
    cmp r11, rdi
    jge .end_j
    
    # Compute index = i*n + j
    mov r12, r10
    imul r12, rdi
    add r12, r11
    
    # Load x[j]
    movsd xmm4, [r9 + r11*8]
    
    # Load A[i*n + j] and B[i*n + j]
    movsd xmm5, [rdx + r12*8]
    movsd xmm6, [rcx + r12*8]
    
    # Multiply by x[j] and accumulate
    mulsd xmm5, xmm4     # A[i*n + j] * x[j]
    mulsd xmm6, xmm4     # B[i*n + j] * x[j]
    addsd xmm2, xmm5     # sum_a += A[i*n + j] * x[j]
    addsd xmm3, xmm6     # sum_b += B[i*n + j] * x[j]
    
    inc r11
    jmp .loop_j
    
.end_j:
    # Scale by alpha and beta
    mulsd xmm2, xmm0     # sum_a *= alpha
    mulsd xmm3, xmm1     # sum_b *= beta
    addsd xmm2, xmm3     # sum_a += sum_b
    
    # Store result in y[i]
    movsd [rax + r10*8], xmm2
    
    inc r10
    jmp .loop_i
    
.end:
    pop r12
    ret
