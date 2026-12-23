.globl syrk
syrk:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, r8 = C, r9 = A
    
    # For i from 0 to n-1
    xor r10, r10         # i = 0
.Li:
    cmp r10, rdi
    jge .Ldone_i
    
    # For j from 0 to i (inclusive)
    xor r11, r11         # j = 0
.Lj:
    cmp r11, r10
    jg .Ldone_j
    
    # Compute dot product of A[i] and A[j]
    xorpd xmm2, xmm2    # accumulator = 0.0
    
    # A[i] base offset: r10 * m * 8
    mov rax, r10
    imul rax, rsi
    shl rax, 3
    mov r12, rax         # r12 = offset to A[i][0]
    
    # A[j] base offset: r11 * m * 8
    mov rax, r11
    imul rax, rsi
    shl rax, 3
    mov r13, rax         # r13 = offset to A[j][0]
    
    # Compute dot product: process 2 doubles at a time
    xor r14, r14         # k = 0
.Lk:
    lea rax, [r14 + 2]
    cmp rax, rsi
    jg .Lk_remainder
    
    # Load 2 elements from A[i] and A[j]
    movupd xmm3, [r9 + r12 + r14*8]
    movupd xmm4, [r9 + r13 + r14*8]
    
    # Multiply and accumulate
    mulpd xmm3, xmm4
    addpd xmm2, xmm3
    
    add r14, 2
    jmp .Lk
    
.Lk_remainder:
    # Handle remaining elements (0 or 1)
    cmp r14, rsi
    jge .Ldone_k
    
    movsd xmm3, [r9 + r12 + r14*8]
    movsd xmm4, [r9 + r13 + r14*8]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r14
    jmp .Lk_remainder
    
.Ldone_k:
    # Sum the two doubles in xmm2 into the lower double
    movapd xmm3, xmm2
    unpckhpd xmm3, xmm3
    addsd xmm2, xmm3
    
    # Load C[i][j]
    mov rax, r10
    imul rax, rdi
    add rax, r11
    shl rax, 3           # offset to C[i][j]
    movsd xmm3, [r8 + rax]
    
    # Compute: alpha * xmm2 + beta * xmm3
    mulsd xmm2, xmm0    # xmm2 = alpha * (A[i] · A[j])
    mulsd xmm3, xmm1    # xmm3 = beta * C[i][j]
    addsd xmm2, xmm3    # xmm2 = result
    
    # Store back to C[i][j]
    movsd [r8 + rax], xmm2
    
    inc r11
    jmp .Lj
    
.Ldone_j:
    inc r10
    jmp .Li
    
.Ldone_i:
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
