.globl gesummv
.type gesummv, @function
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
    
    push %rbp
    mov %rsp, %rbp
    
    xor %rax, %rax              # i = 0 (row counter)
    
.L_row_loop:
    cmp %rax, %rdi              # if i >= n, exit
    jle .L_done
    
    mov %rax, %r10
    imul %rdi, %r10             # r10 = i * n (row start index)
    
    xorpd %xmm2, %xmm2          # sum_A = 0
    xorpd %xmm3, %xmm3          # sum_B = 0
    
    xor %r11, %r11              # j = 0 (column counter)
    
.L_col_loop:
    cmp %r11, %rdi              # if j >= n, exit inner loop
    jle .L_col_done
    
    lea (%r10,%r11), %r12       # r12 = i*n + j (linear index)
    
    movsd (%rsi,%r12,8), %xmm4  # xmm4 = A[i*n+j]
    movsd (%rdx,%r12,8), %xmm5  # xmm5 = B[i*n+j]
    movsd (%r8,%r11,8), %xmm6   # xmm6 = x[j]
    
    mulsd %xmm6, %xmm4          # xmm4 = A[i*n+j] * x[j]
    mulsd %xmm6, %xmm5          # xmm5 = B[i*n+j] * x[j]
    addsd %xmm4, %xmm2          # sum_A += A[i*n+j] * x[j]
    addsd %xmm5, %xmm3          # sum_B += B[i*n+j] * x[j]
    
    inc %r11
    jmp .L_col_loop
    
.L_col_done:
    # tmp[i] = sum_A
    movsd %xmm2, (%rcx,%rax,8)
    
    # y[i] = alpha * tmp[i] + beta * sum_B
    movsd %xmm0, %xmm4          # xmm4 = alpha
    mulsd %xmm2, %xmm4          # xmm4 = alpha * tmp[i]
    movsd %xmm1, %xmm5          # xmm5 = beta
    mulsd %xmm3, %xmm5          # xmm5 = beta * sum_B
    addsd %xmm5, %xmm4          # xmm4 = alpha * tmp[i] + beta * sum_B
    movsd %xmm4, (%r9,%rax,8)   # y[i] = result
    
    inc %rax
    jmp .L_row_loop
    
.L_done:
    pop %rbp
    ret
