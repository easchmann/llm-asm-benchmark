.globl atax
atax:
    # rdi = m
    # rsi = n
    # rdx = A (m x n matrix, row-major)
    # rcx = x (n-length vector)
    # r8 = y (n-length vector, output)
    # r9 = tmp (m-length vector, scratch)
    
    # Compute tmp = A * x
    # tmp[i] = sum_j A[i*n + j] * x[j]
    
    xorq %r10, %r10
.L_loop_i_1:
    cmpq %rdi, %r10
    jge .L_loop_i_1_end
    
    pxor %xmm0, %xmm0
    xorq %r11, %r11
    
.L_loop_j_1:
    cmpq %rsi, %r11
    jge .L_loop_j_1_end
    
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd (%rdx, %rax, 8), %xmm1
    movsd (%rcx, %r11, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .L_loop_j_1
    
.L_loop_j_1_end:
    movsd %xmm0, (%r9, %r10, 8)
    incq %r10
    jmp .L_loop_i_1
    
.L_loop_i_1_end:
    
    # Compute y = A^T * tmp
    # y[j] = sum_i A[i*n + j] * tmp[i]
    
    xorq %r10, %r10
.L_loop_j_2:
    cmpq %rsi, %r10
    jge .L_loop_j_2_end
    
    pxor %xmm0, %xmm0
    xorq %r11, %r11
    
.L_loop_i_2:
    cmpq %rdi, %r11
    jge .L_loop_i_2_end
    
    movq %r11, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movsd (%rdx, %rax, 8), %xmm1
    movsd (%r9, %r11, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .L_loop_i_2
    
.L_loop_i_2_end:
    movsd %xmm0, (%r8, %r10, 8)
    incq %r10
    jmp .L_loop_j_2
    
.L_loop_j_2_end:
    ret
