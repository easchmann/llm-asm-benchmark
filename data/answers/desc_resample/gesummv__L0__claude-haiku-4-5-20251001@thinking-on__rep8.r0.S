.text
.globl gesummv

gesummv:
    # Calling convention (System V AMD64):
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %rbx      # rbx = n
    mov %rsi, %r12      # r12 = A
    mov %rdx, %r13      # r13 = B
    
    test %rbx, %rbx
    jle .done
    
    xor %r10, %r10      # i = 0
    
.loop_i:
    cmp %rbx, %r10
    jge .done
    
    pxor %xmm2, %xmm2   # xmm2 = 0.0 (tmp sum accumulator)
    pxor %xmm3, %xmm3   # xmm3 = 0.0 (y sum accumulator)
    
    xor %r11, %r11      # j = 0
    
.loop_j:
    cmp %rbx, %r11
    jge .end_j
    
    # Calculate row-major index: idx = i*n + j
    mov %r10, %rax
    imul %rbx, %rax
    add %r11, %rax
    
    # tmp[i] += A[i*n + j] * x[j]
    movsd (%r12,%rax,8), %xmm4   # xmm4 = A[idx]
    movsd (%r8,%r11,8), %xmm5    # xmm5 = x[j]
    mulsd %xmm5, %xmm4           # xmm4 *= xmm5
    addsd %xmm4, %xmm2           # xmm2 += xmm4
    
    # y[i] += B[i*n + j] * x[j]
    movsd (%r13,%rax,8), %xmm4   # xmm4 = B[idx]
    mulsd %xmm5, %xmm4           # xmm4 *= xmm5 (xmm5 still has x[j])
    addsd %xmm4, %xmm3           # xmm3 += xmm4
    
    inc %r11
    jmp .loop_j
    
.end_j:
    # Store tmp[i]
    movsd %xmm2, (%rcx,%r10,8)
    
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm0, %xmm4           # xmm4 = alpha
    mulsd %xmm2, %xmm4           # xmm4 *= xmm2
    movsd %xmm1, %xmm5           # xmm5 = beta
    mulsd %xmm3, %xmm5           # xmm5 *= xmm3
    addsd %xmm5, %xmm4           # xmm4 += xmm5
    movsd %xmm4, (%r9,%r10,8)    # Store y[i]
    
    inc %r10
    jmp .loop_i
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    ret
