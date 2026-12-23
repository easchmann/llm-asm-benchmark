.globl gesummv
.text
gesummv:
    # Arguments (System V x86-64 calling convention):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A (pointer to n x n matrix, row-major)
    # rdx = B (pointer to n x n matrix, row-major)
    # rcx = tmp (pointer to n-element vector)
    # r8 = x (pointer to n-element vector)
    # r9 = y (pointer to n-element vector, output)
    
    xor %r10, %r10      # i = 0 (row counter)
    
.row_loop:
    # Loop condition: while i < n
    cmp %rdi, %r10
    jge .return
    
    # Initialize accumulators for this row
    xorpd %xmm2, %xmm2  # tmp_sum = 0.0
    xorpd %xmm3, %xmm3  # y_sum = 0.0
    
    xor %r11, %r11      # j = 0 (column counter)
    
.col_loop:
    # Loop condition: while j < n
    cmp %rdi, %r11
    jge .row_done
    
    # Load x[j]
    movsd (%r8, %r11, 8), %xmm4
    
    # Calculate linear index for A[i][j] and B[i][j]
    # index = i * n + j
    mov %r10, %rax
    imul %rdi, %rax      # rax = i * n
    add %r11, %rax       # rax = i * n + j
    
    # Load A[i][j] and B[i][j]
    movsd (%rsi, %rax, 8), %xmm5   # xmm5 = A[i][j]
    movsd (%rdx, %rax, 8), %xmm6   # xmm6 = B[i][j]
    
    # tmp_sum += A[i][j] * x[j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    # y_sum += B[i][j] * x[j]
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm3
    
    inc %r11
    jmp .col_loop
    
.row_done:
    # Store tmp[i] = tmp_sum
    movsd %xmm2, (%rcx, %r10, 8)
    
    # Compute y[i] = alpha * tmp[i] + beta * y_sum
    movsd %xmm2, %xmm4         # xmm4 = tmp[i]
    mulsd %xmm0, %xmm4         # xmm4 = alpha * tmp[i]
    mulsd %xmm1, %xmm3         # xmm3 = beta * y_sum
    addsd %xmm3, %xmm4         # xmm4 = alpha * tmp[i] + beta * y_sum
    
    # Store y[i]
    movsd %xmm4, (%r9, %r10, 8)
    
    inc %r10
    jmp .row_loop
    
.return:
    ret
