.globl gesummv
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    test %rdi, %rdi         # check if n <= 0
    jle .return
    
    xor %rax, %rax          # i = 0
    
.row_loop:
    cmp %rax, %rdi          # check if i >= n
    jle .return
    
    xorpd %xmm2, %xmm2      # sum_A = 0
    xorpd %xmm3, %xmm3      # sum_B = 0
    
    xor %r10, %r10          # j = 0
    
.col_loop:
    cmp %r10, %rdi          # check if j >= n
    jle .col_end
    
    # Compute linear index: i*n + j
    mov %rax, %r11
    imul %rdi, %r11         # r11 = i * n
    add %r10, %r11          # r11 = i * n + j
    
    # sum_A += A[i][j] * x[j]
    movsd (%rsi,%r11,8), %xmm4  # xmm4 = A[i][j]
    movsd (%r8,%r10,8), %xmm5   # xmm5 = x[j]
    mulsd %xmm5, %xmm4          # xmm4 *= x[j]
    addsd %xmm4, %xmm2          # sum_A += xmm4
    
    # sum_B += B[i][j] * x[j]
    movsd (%rdx,%r11,8), %xmm4  # xmm4 = B[i][j]
    mulsd %xmm5, %xmm4          # xmm4 *= x[j]
    addsd %xmm4, %xmm3          # sum_B += xmm4
    
    inc %r10
    jmp .col_loop
    
.col_end:
    # tmp[i] = sum_A
    movsd %xmm2, (%rcx,%rax,8)
    
    # y[i] = alpha * sum_A + beta * sum_B
    movsd %xmm2, %xmm4      # xmm4 = sum_A
    mulsd %xmm0, %xmm4      # xmm4 = alpha * sum_A
    movsd %xmm3, %xmm5      # xmm5 = sum_B
    mulsd %xmm1, %xmm5      # xmm5 = beta * sum_B
    addsd %xmm5, %xmm4      # xmm4 = alpha * sum_A + beta * sum_B
    movsd %xmm4, (%r9,%rax,8)
    
    inc %rax
    jmp .row_loop
    
.return:
    ret
