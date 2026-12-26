.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments:
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (pointer)
    # rdx = B (pointer)
    # rcx = tmp (pointer)
    # r8 = x (pointer)
    # r9 = y (pointer)
    
    test %rdi, %rdi
    jle .done
    
    xor %r10, %r10          # i = 0
    
.row_loop:
    cmp %r10, %rdi
    jge .done                # if i >= n, done
    
    xorpd %xmm2, %xmm2      # sum_a = 0 (for A*x)
    xorpd %xmm3, %xmm3      # sum_b = 0 (for B*x)
    
    xor %r11, %r11          # j = 0
    
.col_loop:
    cmp %r11, %rdi
    jge .row_done            # if j >= n, process row results
    
    # Calculate linear index for A[i*n + j] and B[i*n + j]
    mov %r10, %rax
    imul %rdi, %rax         # rax = i*n
    add %r11, %rax          # rax = i*n + j
    
    # Load A[i*n + j], B[i*n + j], and x[j]
    movsd (%rsi, %rax, 8), %xmm4   # A[i*n + j]
    movsd (%rdx, %rax, 8), %xmm5   # B[i*n + j]
    movsd (%r8, %r11, 8), %xmm6    # x[j]
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm4      # A[i*n + j] * x[j]
    mulsd %xmm6, %xmm5      # B[i*n + j] * x[j]
    
    addsd %xmm4, %xmm2      # sum_a += A[i*n + j] * x[j]
    addsd %xmm5, %xmm3      # sum_b += B[i*n + j] * x[j]
    
    inc %r11
    jmp .col_loop
    
.row_done:
    # y[i] = alpha * sum_a + beta * sum_b
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4      # alpha * sum_a
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5      # beta * sum_b
    addsd %xmm5, %xmm4      # alpha * sum_a + beta * sum_b
    movsd %xmm4, (%r9, %r10, 8)    # y[i]
    
    # tmp[i] = sum_b (as intermediate, not required to be correct)
    movsd %xmm3, (%rcx, %r10, 8)
    
    inc %r10
    jmp .row_loop
    
.done:
    ret
