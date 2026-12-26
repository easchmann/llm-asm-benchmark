.globl gesummv
gesummv:
    # Arguments (System V AMD64):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    push %r12
    push %r13
    
    # Main loop over rows
    xor %r10, %r10              # i = 0
    
outer_loop:
    cmp %r10, %rdi
    jge done
    
    # Initialize accumulators
    pxor %xmm2, %xmm2           # sum_a = 0
    pxor %xmm3, %xmm3           # sum_b = 0
    
    # Compute row offset
    mov %r10, %rax
    imul %rdi, %rax             # rax = i * n
    
    lea (%rsi, %rax, 8), %r12   # r12 = &A[i*n]
    lea (%rdx, %rax, 8), %r13   # r13 = &B[i*n]
    
    xor %r11, %r11              # j = 0
    
inner_loop:
    cmp %r11, %rdi
    jge inner_done
    
    # Load A[i*n+j], B[i*n+j], x[j]
    movsd (%r12, %r11, 8), %xmm4
    movsd (%r13, %r11, 8), %xmm5
    movsd (%r8, %r11, 8), %xmm6
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm4
    mulsd %xmm6, %xmm5
    
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm3
    
    inc %r11
    jmp inner_loop
    
inner_done:
    # Store tmp[i]
    movsd %xmm2, (%rcx, %r10, 8)
    
    # Compute y[i] = alpha * tmp[i] + beta * y_sum
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4          # alpha * sum_a
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5          # beta * sum_b
    
    addsd %xmm5, %xmm4
    
    # Store y[i]
    movsd %xmm4, (%r9, %r10, 8)
    
    inc %r10
    jmp outer_loop
    
done:
    pop %r13
    pop %r12
    ret
