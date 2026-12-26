.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    test %rdi, %rdi
    jle .done
    
    xor %r10, %r10  # i = 0
    
.outer_loop:
    cmp %r10, %rdi
    jge .done
    
    # tmp[i] = 0.0, y[i] = 0.0
    pxor %xmm2, %xmm2  # tmp_sum
    pxor %xmm3, %xmm3  # y_sum
    
    # Compute i*n for indexing
    mov %r10, %r11
    imul %rdi, %r11    # r11 = i * n
    
    # Inner loop: j from 0 to n, process 2 at a time
    xor %r12, %r12     # j = 0
    
.inner_loop_vec:
    lea (%r12, 2), %r13
    cmp %r13, %rdi
    jl .inner_loop_scalar
    
    # Load x[j] and x[j+1]
    movupd (%r8, %r12, 8), %xmm4
    
    # Load A[i*n+j] and A[i*n+j+1]
    mov %r11, %r14
    add %r12, %r14
    movupd (%rsi, %r14, 8), %xmm5
    
    # tmp[i] += A[...] * x[...]
    mulpd %xmm4, %xmm5
    addpd %xmm5, %xmm2
    
    # Load B[i*n+j] and B[i*n+j+1]
    movupd (%rdx, %r14, 8), %xmm6
    
    # y[i] += B[...] * x[...]
    mulpd %xmm4, %xmm6
    addpd %xmm6, %xmm3
    
    add $2, %r12
    jmp .inner_loop_vec
    
.inner_loop_scalar:
    cmp %r12, %rdi
    jge .inner_done
    
    # Load x[j]
    movsd (%r8, %r12, 8), %xmm4
    
    # Load A[i*n+j]
    mov %r11, %r14
    add %r12, %r14
    movsd (%rsi, %r14, 8), %xmm5
    
    # tmp[i] += A[i*n+j] * x[j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    # Load B[i*n+j]
    movsd (%rdx, %r14, 8), %xmm6
    
    # y[i] += B[i*n+j] * x[j]
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm3
    
    inc %r12
    jmp .inner_loop_scalar
    
.inner_done:
    # Reduce xmm2 and xmm3 (horizontal sum of two 64-bit elements)
    haddpd %xmm2, %xmm2
    haddpd %xmm3, %xmm3
    
    # Store tmp[i]
    movsd %xmm2, (%rcx, %r10, 8)
    
    # y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    
    # Store y[i]
    movsd %xmm4, (%r9, %r10, 8)
    
    inc %r10
    jmp .outer_loop
    
.done:
    ret
