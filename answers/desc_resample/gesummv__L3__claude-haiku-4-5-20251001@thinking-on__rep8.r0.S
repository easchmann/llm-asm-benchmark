.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp (unused)
    # r8 = x
    # r9 = y
    
    push %r12
    
    mov %rdi, %r10              # r10 = n
    xor %r11, %r11              # r11 = i (outer loop counter)
    
.loop_i:
    cmp %r10, %r11
    jge .done
    
    xorpd %xmm2, %xmm2          # xmm2 = accumulator for (A*x)[i]
    xorpd %xmm3, %xmm3          # xmm3 = accumulator for (B*x)[i]
    xor %r12, %r12              # r12 = j (inner loop counter)
    
.loop_j:
    cmp %r10, %r12
    jge .store
    
    # Compute index i*n + j
    mov %r11, %rax
    imul %r10, %rax             # rax = i*n
    add %r12, %rax              # rax = i*n + j
    
    # Load A[i,j] and B[i,j]
    movsd (%rsi,%rax,8), %xmm4
    movsd (%rdx,%rax,8), %xmm5
    
    # Load x[j]
    mov %r12, %rax
    movsd (%r8,%rax,8), %xmm6
    
    # Accumulate (A*x)[i]
    movsd %xmm4, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm2
    
    # Accumulate (B*x)[i]
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm3
    
    inc %r12
    jmp .loop_j
    
.store:
    # Compute y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
    mulsd %xmm0, %xmm2          # xmm2 = alpha * (A*x)[i]
    mulsd %xmm1, %xmm3          # xmm3 = beta * (B*x)[i]
    addsd %xmm3, %xmm2          # xmm2 = final result
    
    # Store y[i]
    mov %r11, %rax
    movsd %xmm2, (%r9,%rax,8)
    
    inc %r11
    jmp .loop_i
    
.done:
    pop %r12
    ret
