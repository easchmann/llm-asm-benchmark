.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments (System V x86-64 calling convention):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    push %r12
    
    # Phase 1: Compute tmp = A * x
    # tmp[i] = sum(A[i*n + j] * x[j] for j in 0..n-1)
    xor %r10, %r10        # i = 0
    
.L_tmp_i_loop:
    cmp %r10, %rdi
    jge .L_tmp_done
    
    xorpd %xmm2, %xmm2    # accumulator = 0.0
    xor %r11, %r11        # j = 0
    
.L_tmp_j_loop:
    cmp %r11, %rdi
    jge .L_tmp_j_done
    
    # Compute index i*n + j
    mov %r10, %r12
    imul %rdi, %r12       # r12 = i * n
    add %r11, %r12        # r12 = i * n + j
    
    # Load A[i*n + j]
    movsd (%rsi, %r12, 8), %xmm3
    # Load x[j]
    movsd (%r8, %r11, 8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .L_tmp_j_loop
    
.L_tmp_j_done:
    # Store tmp[i]
    movsd %xmm2, (%rcx, %r10, 8)
    
    inc %r10
    jmp .L_tmp_i_loop
    
.L_tmp_done:
    
    # Phase 2: Compute y = alpha * tmp + beta * B * x
    xor %r10, %r10        # i = 0
    
.L_y_i_loop:
    cmp %r10, %rdi
    jge .L_y_done
    
    xorpd %xmm2, %xmm2    # accumulator for B*x = 0.0
    xor %r11, %r11        # j = 0
    
.L_y_j_loop:
    cmp %r11, %rdi
    jge .L_y_j_done
    
    # Compute index i*n + j
    mov %r10, %r12
    imul %rdi, %r12       # r12 = i * n
    add %r11, %r12        # r12 = i * n + j
    
    # Load B[i*n + j]
    movsd (%rdx, %r12, 8), %xmm3
    # Load x[j]
    movsd (%r8, %r11, 8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .L_y_j_loop
    
.L_y_j_done:
    # Compute y[i] = alpha * tmp[i] + beta * (B*x)[i]
    movsd (%rcx, %r10, 8), %xmm3   # xmm3 = tmp[i]
    mulsd %xmm0, %xmm3             # xmm3 = alpha * tmp[i]
    
    movsd %xmm2, %xmm4             # xmm4 = (B*x)[i]
    mulsd %xmm1, %xmm4             # xmm4 = beta * (B*x)[i]
    
    addsd %xmm4, %xmm3             # xmm3 = alpha*tmp[i] + beta*(B*x)[i]
    movsd %xmm3, (%r9, %r10, 8)    # y[i] = result
    
    inc %r10
    jmp .L_y_i_loop
    
.L_y_done:
    pop %r12
    ret
.size gesummv, .-gesummv
