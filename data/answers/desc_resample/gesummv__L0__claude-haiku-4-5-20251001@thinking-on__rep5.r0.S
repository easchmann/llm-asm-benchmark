.globl gesummv
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    push %r12
    
    xor %r10, %r10
    
.loop_i:
    cmp %rdi, %r10
    jge .done
    
    # Initialize tmp[i] and y[i] to 0.0
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    
    xor %r12, %r12
    
.loop_j:
    cmp %rdi, %r12
    jge .end_loop_j
    
    # Compute index for A[i*n+j] and B[i*n+j]
    mov %r10, %r13
    imul %rdi, %r13         # r13 = i*n
    add %r12, %r13          # r13 = i*n+j
    
    # Load A[i*n+j], B[i*n+j], and x[j]
    movsd (%rsi, %r13, 8), %xmm4
    movsd (%rdx, %r13, 8), %xmm5
    movsd (%r8, %r12, 8), %xmm6
    
    # tmp[i] += A[i*n+j] * x[j]
    movsd %xmm4, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm2
    
    # y[i] += B[i*n+j] * x[j]
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm3
    
    inc %r12
    jmp .loop_j
    
.end_loop_j:
    # y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    
    addsd %xmm4, %xmm7
    
    # Store results
    movsd %xmm2, (%rcx, %r10, 8)
    movsd %xmm7, (%r9, %r10, 8)
    
    inc %r10
    jmp .loop_i
    
.done:
    pop %r12
    ret
