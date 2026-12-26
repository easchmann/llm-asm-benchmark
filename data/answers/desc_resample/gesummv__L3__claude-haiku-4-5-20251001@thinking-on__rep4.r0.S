.globl gesummv
gesummv:
    xor %rax, %rax      # i = 0
    
.L_outer_loop:
    cmp %rdi, %rax      # compare i with n
    jge .L_done         # if (i >= n) exit
    
    xorpd %xmm2, %xmm2 # sum_a = 0.0
    xorpd %xmm3, %xmm3 # sum_b = 0.0
    
    xor %r10, %r10      # j = 0
    
.L_inner_loop:
    cmp %rdi, %r10      # compare j with n
    jge .L_inner_done   # if (j >= n) exit inner loop
    
    # Compute byte offset for matrices: r11 = (i * n + j) * 8
    mov %rax, %r11      # r11 = i
    imul %rdi, %r11     # r11 = i * n
    add %r10, %r11      # r11 = i * n + j
    imul $8, %r11       # r11 = (i * n + j) * 8
    
    # Load A[i,j], x[j], B[i,j]
    movsd (%rsi,%r11), %xmm4   # xmm4 = A[i,j]
    movsd (%r8,%r10,8), %xmm5  # xmm5 = x[j]
    movsd (%rdx,%r11), %xmm6   # xmm6 = B[i,j]
    
    # Accumulate sum_a += A[i,j] * x[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    # Accumulate sum_b += B[i,j] * x[j]
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3
    
    inc %r10
    jmp .L_inner_loop
    
.L_inner_done:
    # xmm2 = sum_a = A[i,:] · x
    # xmm3 = sum_b = B[i,:] · x
    
    # tmp[i] = alpha * sum_a
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm4, (%rcx,%rax,8)
    
    # y[i] = alpha * sum_a + beta * sum_b
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r9,%rax,8)
    
    inc %rax
    jmp .L_outer_loop
    
.L_done:
    ret
