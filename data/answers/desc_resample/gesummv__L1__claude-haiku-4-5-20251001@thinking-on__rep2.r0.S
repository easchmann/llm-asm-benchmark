.globl gesummv
gesummv:
    pushq %rbx
    
    xorq %r10, %r10        # i = 0
    
.L_loop_rows:
    cmpq %rdi, %r10        # if i >= n, exit
    jge .L_end_rows
    
    xorpd %xmm2, %xmm2     # tmp_sum = 0
    xorpd %xmm3, %xmm3     # y_sum = 0
    
    movq %r10, %rax
    imulq %rdi, %rax       # rax = i * n (row offset)
    
    xorq %r11, %r11        # j = 0
    
.L_loop_cols:
    cmpq %rdi, %r11        # if j >= n, exit inner loop
    jge .L_end_cols
    
    movq %rax, %rbx
    addq %r11, %rbx        # rbx = i*n + j (element index)
    
    # Load matrix elements
    movsd (%rsi,%rbx,8), %xmm4   # A[i*n + j]
    movsd (%rdx,%rbx,8), %xmm5   # B[i*n + j]
    movsd (%r8,%r11,8), %xmm6    # x[j]
    
    # Accumulate: tmp_sum += A[i][j] * x[j]
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm2
    
    # Accumulate: y_sum += B[i][j] * x[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    
    incq %r11
    jmp .L_loop_cols
    
.L_end_cols:
    # Store tmp[i] = tmp_sum
    movsd %xmm2, (%rcx,%r10,8)
    
    # Compute y[i] = alpha * tmp[i] + beta * y_sum
    mulsd %xmm0, %xmm2            # xmm2 = alpha * tmp[i]
    mulsd %xmm1, %xmm3            # xmm3 = beta * y_sum
    addsd %xmm3, %xmm2            # xmm2 = alpha * tmp[i] + beta * y_sum
    movsd %xmm2, (%r9,%r10,8)     # y[i] = result
    
    incq %r10
    jmp .L_loop_rows
    
.L_end_rows:
    popq %rbx
    ret
