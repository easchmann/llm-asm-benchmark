.globl gesummv
.text
gesummv:
    # System V AMD64 ABI argument passing:
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (const double *)
    # rdx = B (const double *)
    # rcx = tmp (double *)
    # r8 = x (const double *)
    # r9 = y (double *)
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    
    # Save alpha and beta for use in outer loop
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    
    xor %r12, %r12         # i = 0 (outer loop counter)
    
.L_outer_loop:
    cmp %rdi, %r12
    jge .L_outer_loop_end
    
    pxor %xmm2, %xmm2      # sum_a = 0.0
    pxor %xmm3, %xmm3      # sum_b = 0.0
    
    xor %r13, %r13         # j = 0 (inner loop counter)
    
.L_inner_loop:
    cmp %rdi, %r13
    jge .L_inner_loop_end
    
    # Compute index: r14 = i*n + j
    mov %r12, %r14
    imul %rdi, %r14        # r14 = i*n
    add %r13, %r14         # r14 = i*n + j
    
    # Compute sum_a += A[i*n+j] * x[j]
    movsd 0(%rsi,%r14,8), %xmm4   # xmm4 = A[i*n+j]
    movsd 0(%r8,%r13,8), %xmm5    # xmm5 = x[j]
    mulsd %xmm5, %xmm4            # xmm4 = A[i*n+j] * x[j]
    addsd %xmm4, %xmm2            # sum_a += xmm4
    
    # Compute sum_b += B[i*n+j] * x[j]
    movsd 0(%rdx,%r14,8), %xmm4   # xmm4 = B[i*n+j]
    mulsd %xmm5, %xmm4            # xmm4 = B[i*n+j] * x[j]
    addsd %xmm4, %xmm3            # sum_b += xmm4
    
    inc %r13
    jmp .L_inner_loop
    
.L_inner_loop_end:
    # Store tmp[i] = sum_a
    movsd %xmm2, 0(%rcx,%r12,8)
    
    # Compute y[i] = alpha * tmp[i] + beta * sum_b
    movsd %xmm6, %xmm0            # xmm0 = alpha
    movsd %xmm7, %xmm1            # xmm1 = beta
    mulsd %xmm2, %xmm0            # xmm0 = alpha * sum_a
    mulsd %xmm3, %xmm1            # xmm1 = beta * sum_b
    addsd %xmm1, %xmm0            # xmm0 = alpha*sum_a + beta*sum_b
    
    # Store y[i]
    movsd %xmm0, 0(%r9,%r12,8)
    
    inc %r12
    jmp .L_outer_loop
    
.L_outer_loop_end:
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    ret
