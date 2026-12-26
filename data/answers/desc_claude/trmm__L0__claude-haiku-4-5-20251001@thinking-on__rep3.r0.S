.globl trmm
trmm:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B
    
    pushq %rbp
    movq %rsp, %rbp
    
    # Check if m <= 0 or n <= 0
    cmpq $0, %rdi
    jle .L_done
    cmpq $0, %rsi
    jle .L_done
    
    xorq %r8, %r8   # i = 0
    
.L_i_loop:
    cmpq %rdi, %r8
    jge .L_done
    
    xorq %r9, %r9   # j = 0
    
.L_j_loop:
    cmpq %rsi, %r9
    jge .L_i_next
    
    # Calculate array index for B[i*n + j]
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    
    # Load B[i*n + j]
    movsd (%rcx, %rax, 8), %xmm1
    
    # k = i + 1
    movq %r8, %r10
    incq %r10
    
.L_k_loop:
    cmpq %rdi, %r10
    jge .L_k_done
    
    # Calculate array index for A[k*m + i]
    movq %r10, %r11
    imulq %rdi, %r11
    addq %r8, %r11
    
    # Load A[k*m + i]
    movsd (%rdx, %r11, 8), %xmm2
    
    # Calculate array index for B[k*n + j]
    movq %r10, %r11
    imulq %rsi, %r11
    addq %r9, %r11
    
    # Load B[k*n + j]
    movsd (%rcx, %r11, 8), %xmm3
    
    # xmm1 += xmm2 * xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r10
    jmp .L_k_loop
    
.L_k_done:
    # Store B[i*n + j] = alpha * B[i*n + j]
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rcx, %rax, 8)
    
    incq %r9
    jmp .L_j_loop
    
.L_i_next:
    incq %r8
    jmp .L_i_loop
    
.L_done:
    popq %rbp
    ret
