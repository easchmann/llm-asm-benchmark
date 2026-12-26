.globl gesummv
.type gesummv, @function

gesummv:
    # Arguments (System V calling convention):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    # Handle edge case: n < 1
    cmp $0, %rdi
    jle .L_end
    
    xor %r10, %r10          # i = 0
    
.L_outer_loop:
    cmp %r10, %rdi
    jle .L_end
    
    # Initialize tmp[i] = 0.0 and y[i] = 0.0
    xorpd %xmm2, %xmm2      # tmp_acc = 0.0
    xorpd %xmm3, %xmm3      # y_acc = 0.0
    
    xor %r11, %r11          # j = 0
    
.L_inner_loop:
    cmp %r11, %rdi
    jle .L_inner_done
    
    # Calculate indices: A[i*n + j] and B[i*n + j]
    # A offset: (i*n + j) * 8
    mov %r10, %rax
    imul %rdi, %rax         # i*n
    add %r11, %rax          # i*n + j
    shl $3, %rax            # (i*n + j) * 8
    
    # Load x[j]
    mov %r11, %r12
    shl $3, %r12            # j * 8
    movsd (%r8, %r12), %xmm4    # x[j]
    
    # tmp[i] += A[i*n + j] * x[j]
    movsd (%rsi, %rax), %xmm5   # A[i*n + j]
    mulsd %xmm4, %xmm5          # A[i*n + j] * x[j]
    addsd %xmm5, %xmm2          # tmp_acc += ...
    
    # y[i] += B[i*n + j] * x[j]
    movsd (%rdx, %rax), %xmm5   # B[i*n + j]
    mulsd %xmm4, %xmm5          # B[i*n + j] * x[j]
    addsd %xmm5, %xmm3          # y_acc += ...
    
    inc %r11
    jmp .L_inner_loop
    
.L_inner_done:
    # Store tmp[i]
    mov %r10, %rax
    shl $3, %rax            # i * 8
    movsd %xmm2, (%rcx, %rax)
    
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm2, %xmm5      # load tmp[i]
    mulsd %xmm0, %xmm5      # alpha * tmp[i]
    mulsd %xmm1, %xmm3      # beta * y[i]
    addsd %xmm3, %xmm5      # alpha * tmp[i] + beta * y[i]
    
    # Store y[i]
    movsd %xmm5, (%r9, %rax)
    
    inc %r10
    jmp .L_outer_loop
    
.L_end:
    ret
