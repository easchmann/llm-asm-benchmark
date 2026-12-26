.globl gesummv
.p2align 4
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    # xmm0 = alpha
    # xmm1 = beta
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    # Save alpha and beta on stack
    movsd %xmm0, -8(%rbp)   # alpha
    movsd %xmm1, -16(%rbp)  # beta
    
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    xor %r10, %r10          # i = 0
    
.loop_i:
    cmp %rdi, %r10
    jge .done
    
    # Compute tmp[i] = sum of A[i][j] * x[j]
    xorpd %xmm2, %xmm2      # tmp_sum = 0.0
    xor %r11, %r11          # j = 0
    
.loop_j_tmp:
    cmp %rdi, %r11
    jge .end_loop_j_tmp
    
    # A[i][j] = A[i*n + j]
    mov %r10, %rax
    imul %rdi, %rax         # rax = i * n
    add %r11, %rax          # rax = i * n + j
    movsd (%rsi,%rax,8), %xmm3  # xmm3 = A[i][j]
    
    # x[j]
    movsd (%r8,%r11,8), %xmm4   # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3          # xmm3 = A[i][j] * x[j]
    addsd %xmm3, %xmm2          # tmp_sum += A[i][j] * x[j]
    
    inc %r11
    jmp .loop_j_tmp
    
.end_loop_j_tmp:
    # Store tmp[i]
    movsd %xmm2, (%rcx,%r10,8)
    
    # Compute y[i] = sum of B[i][j] * x[j]
    xorpd %xmm2, %xmm2      # y_sum = 0.0
    xor %r11, %r11          # j = 0
    
.loop_j_y:
    cmp %rdi, %r11
    jge .end_loop_j_y
    
    # B[i][j] = B[i*n + j]
    mov %r10, %rax
    imul %rdi, %rax         # rax = i * n
    add %r11, %rax          # rax = i * n + j
    movsd (%rdx,%rax,8), %xmm3  # xmm3 = B[i][j]
    
    # x[j]
    movsd (%r8,%r11,8), %xmm4   # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3          # xmm3 = B[i][j] * x[j]
    addsd %xmm3, %xmm2          # y_sum += B[i][j] * x[j]
    
    inc %r11
    jmp .loop_j_y
    
.end_loop_j_y:
    # y[i] = alpha * tmp[i] + beta * y[i]
    movsd (%rcx,%r10,8), %xmm3  # xmm3 = tmp[i]
    movsd -8(%rbp), %xmm4       # xmm4 = alpha
    movsd -16(%rbp), %xmm5      # xmm5 = beta
    
    mulsd %xmm4, %xmm3          # xmm3 = alpha * tmp[i]
    mulsd %xmm5, %xmm2          # xmm2 = beta * y_sum
    addsd %xmm2, %xmm3          # xmm3 = alpha * tmp[i] + beta * y_sum
    
    # Store y[i]
    movsd %xmm3, (%r9,%r10,8)
    
    inc %r10
    jmp .loop_i
    
.done:
    add $32, %rsp
    pop %rbp
    ret
