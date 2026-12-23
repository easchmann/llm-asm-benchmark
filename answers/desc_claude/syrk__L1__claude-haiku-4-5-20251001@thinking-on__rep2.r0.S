.globl syrk
syrk:
    // Arguments (System V AMD64 ABI):
    // rdi = n
    // rsi = m
    // xmm0 = alpha
    // xmm1 = beta
    // rdx = C (pointer)
    // rcx = A (pointer)
    
    push r12
    sub rsp, 16
    
    // Save alpha and beta on stack
    movsd [rsp], xmm0
    movsd [rsp + 8], xmm1
    
    // Check for empty matrices
    test rdi, rdi
    jz .return
    test rsi, rsi
    jz .return
    
    // Outer loop: i from 0 to n-1
    xor r8, r8
.loop_i:
    cmp r8, rdi
    jge .return
    
    // Inner loop: j from 0 to i
    xor r9, r9
.loop_j:
    cmp r9, r8
    jg .next_i
    
    // Compute addresses of A[i][0] and A[j][0]
    mov r10, r8
    imul r10, rsi
    lea r10, [rcx + r10*8]  // r10 = &A[i][0]
    
    mov r11, r9
    imul r11, rsi
    lea r11, [rcx + r11*8]  // r11 = &A[j][0]
    
    // Compute dot product of A[i] and A[j]
    xorpd xmm2, xmm2       // sum = 0
    xor r12, r12            // k = 0
.loop_k:
    cmp r12, rsi
    jge .k_end
    
    movsd xmm3, [r10 + r12*8]  // A[i][k]
    mulsd xmm3, [r11 + r12*8]  // A[i][k] * A[j][k]
    addsd xmm2, xmm3           // sum += product
    
    inc r12
    jmp .loop_k
    
.k_end:
    // Compute address of C[i][j]
    mov r10, r8
    imul r10, rdi
    add r10, r9
    lea r10, [rdx + r10*8]  // r10 = &C[i][j]
    
    // Update C[i][j] = beta * C[i][j] + alpha * sum
    movsd xmm3, [r10]           // xmm3 = C[i][j]
    movsd xmm4, [rsp + 8]       // xmm4 = beta
    mulsd xmm3, xmm4            // xmm3 = beta * C[i][j]
    
    movsd xmm4, [rsp]           // xmm4 = alpha
    mulsd xmm2, xmm4            // xmm2 = alpha * sum
    
    addsd xmm3, xmm2            // xmm3 = result
    movsd [r10], xmm3           // C[i][j] = result
    
    inc r9
    jmp .loop_j
    
.next_i:
    inc r8
    jmp .loop_i
    
.return:
    add rsp, 16
    pop r12
    ret
