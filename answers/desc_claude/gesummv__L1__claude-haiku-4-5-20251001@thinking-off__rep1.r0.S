.globl gesummv
.p2align 4
gesummv:
    # Arguments:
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
    movsd %xmm0, -8(%rsp)   # save alpha on stack
    movsd %xmm1, -16(%rsp)  # save beta on stack
    sub $32, %rsp
    
    mov %rsi, %r13          # r13 = A
    mov %rdx, %rbx          # rbx = B
    # rcx = tmp (already set)
    # r8 = x (already set)
    # r9 = y (already set)
    
    xor %r10, %r10          # r10 = i = 0
    
.loop_i:
    cmp %r10, %r12
    jle .done
    
    # Compute tmp[i] = sum of A[i][j] * x[j]
    xorpd %xmm2, %xmm2      # tmp_sum = 0.0
    xor %r11, %r11          # j = 0
    
.loop_j_tmp:
    cmp %r11, %r12
    jle .end_loop_j_tmp
    
    # A[i][j] = A[i*n + j]
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm3  # xmm3 = A[i][j]
    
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
    cmp %r11, %r12
    jle .end_loop_j_y
    
    # B[i][j] = B[i*n + j]
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%rbx,%rax,8), %xmm3  # xmm3 = B[i][j]
    
    # x[j]
    movsd (%r8,%r11,8), %xmm4   # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3          # xmm3 = B[i][j] * x[j]
    addsd %xmm3, %xmm2          # y_sum += B[i][j] * x[j]
    
    inc %r11
    jmp .loop_j_y
    
.end_loop_j_y:
    # y[i] = alpha * tmp[i] + beta * y[i]
    # tmp[i] is in xmm2 now, need to reload for clarity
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
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
