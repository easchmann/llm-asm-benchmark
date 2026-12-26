.globl gesummv
.text
.align 16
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
    push %rbx
    push %r12
    push %r13
    
    # Save arguments
    mov %rdi, %r12          # r12 = n
    movsd %xmm0, -8(%rbp)   # [rbp-8] = alpha
    movsd %xmm1, -16(%rbp)  # [rbp-16] = beta
    mov %rsi, %r13          # r13 = A
    mov %rdx, %rbx          # rbx = B
    # rcx = tmp (already in place)
    # r8 = x (already in place)
    # r9 = y (already in place)
    
    xor %r10, %r10          # r10 = i (loop counter)
    
    # Main loop over rows
.L_row_loop:
    cmp %r10, %r12
    jle .L_done
    
    # Initialize accumulators for tmp[i] and y[i]
    pxor %xmm2, %xmm2       # xmm2 = 0 (tmp accumulator)
    pxor %xmm3, %xmm3       # xmm3 = 0 (y accumulator)
    
    xor %r11, %r11          # r11 = j (inner loop counter)
    
    # Inner loop over columns
.L_col_loop:
    cmp %r11, %r12
    jge .L_col_loop_end
    
    # Load A[i][j]
    mov %r10, %rax
    imul %r12, %rax         # rax = i*n
    add %r11, %rax          # rax = i*n + j
    movsd (%r13,%rax,8), %xmm4  # xmm4 = A[i][j]
    
    # Load B[i][j]
    mov %r10, %rax
    imul %r12, %rax         # rax = i*n
    add %r11, %rax          # rax = i*n + j
    movsd (%rbx,%rax,8), %xmm5  # xmm5 = B[i][j]
    
    # Load x[j]
    movsd (%r8,%r11,8), %xmm6  # xmm6 = x[j]
    
    # tmp[i] += A[i][j] * x[j]
    movsd %xmm4, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm2
    
    # y[i] += B[i][j] * x[j]
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm3
    
    inc %r11
    jmp .L_col_loop
    
.L_col_loop_end:
    # Store tmp[i]
    movsd %xmm2, (%rcx,%r10,8)
    
    # Calculate final y[i] = alpha * tmp[i] + beta * y[i]
    movsd -8(%rbp), %xmm0   # xmm0 = alpha
    movsd -16(%rbp), %xmm1  # xmm1 = beta
    
    movsd %xmm2, %xmm4      # xmm4 = tmp[i]
    mulsd %xmm0, %xmm4      # xmm4 = alpha * tmp[i]
    
    mulsd %xmm1, %xmm3      # xmm3 = beta * y[i]
    
    addsd %xmm4, %xmm3      # xmm3 = alpha * tmp[i] + beta * y[i]
    
    # Store y[i]
    movsd %xmm3, (%r9,%r10,8)
    
    inc %r10
    jmp .L_row_loop
    
.L_done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
