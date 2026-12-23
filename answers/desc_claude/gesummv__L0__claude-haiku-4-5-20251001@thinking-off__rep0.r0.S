.global gesummv

.text
gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    # Preserve callee-saved registers
    push %rbx
    push %r12
    push %r13
    
    # Handle n <= 0
    cmp $0, %rdi
    jle .L_done
    
    # r12 = n
    mov %rdi, %r12
    
    # r13 = i (loop counter)
    xor %r13, %r13
    
.L_outer_loop:
    cmp %r12, %r13
    jge .L_done
    
    # Initialize tmp[i] = 0.0 and y[i] = 0.0
    xorpd %xmm2, %xmm2      # tmp accumulator = 0.0
    xorpd %xmm3, %xmm3      # y accumulator = 0.0
    
    # r10 = j (inner loop counter)
    xor %r10, %r10
    
.L_inner_loop:
    cmp %r12, %r10
    jge .L_inner_done
    
    # Calculate A[i*n + j]
    # rax = i*n + j
    mov %r13, %rax
    imul %r12, %rax
    add %r10, %rax
    
    # Load A[i*n + j]
    movsd (%rsi, %rax, 8), %xmm4
    
    # Load x[j]
    movsd (%r8, %r10, 8), %xmm5
    
    # tmp[i] += A[i*n + j] * x[j]
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm2
    
    # Load B[i*n + j]
    movsd (%rdx, %rax, 8), %xmm7
    
    # y[i] += B[i*n + j] * x[j]
    movsd %xmm7, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3
    
    # j++
    inc %r10
    jmp .L_inner_loop
    
.L_inner_done:
    # y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm0, %xmm4      # alpha
    movsd %xmm1, %xmm5      # beta
    
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6      # alpha * tmp[i]
    
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7      # beta * y[i]
    
    addsd %xmm7, %xmm6      # alpha * tmp[i] + beta * y[i]
    
    # Store y[i]
    movsd %xmm6, (%r9, %r13, 8)
    
    # Store tmp[i]
    movsd %xmm2, (%rcx, %r13, 8)
    
    # i++
    inc %r13
    jmp .L_outer_loop
    
.L_done:
    # Restore callee-saved registers
    pop %r13
    pop %r12
    pop %rbx
    ret
