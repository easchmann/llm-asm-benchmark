.globl gesummv
.type gesummv, @function

gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = A (double * pointer)
    # rcx = B (double * pointer)
    # r8 = tmp (double * pointer)
    # r9 = x (double * pointer)
    # [rsp+8] = y (double * pointer)
    
    push %rbx
    push %r12
    
    # Retrieve y pointer from stack
    mov 24(%rsp), %r10  # r10 = y
    
    xor %r11, %r11      # i = 0 (row counter)
    
loop_rows:
    cmp %rdi, %r11      # if i >= n, done
    jge finish
    
    # Compute A[i,:] · x
    xorpd %xmm2, %xmm2  # accumulator = 0.0
    xor %r12, %r12      # j = 0
    
loop_a:
    cmp %rdi, %r12      # if j >= n, done with dot product
    jge end_a
    
    # Compute linear index: i*n + j
    mov %r11, %rax
    imul %rdi, %rax     # rax = i*n
    add %r12, %rax      # rax = i*n + j
    
    # Load A[i,j] and x[j]
    movsd (%rdx,%rax,8), %xmm3
    movsd (%r9,%r12,8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r12
    jmp loop_a
    
end_a:
    # Scale by alpha and store: tmp[i] = alpha * (A[i,:] · x)
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r8,%r11,8)
    
    # Compute B[i,:] · x
    xorpd %xmm2, %xmm2  # accumulator = 0.0
    xor %r12, %r12      # j = 0
    
loop_b:
    cmp %rdi, %r12      # if j >= n, done
    jge end_b
    
    # Compute linear index
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    
    # Load B[i,j] and x[j]
    movsd (%rcx,%rax,8), %xmm3
    movsd (%r9,%r12,8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r12
    jmp loop_b
    
end_b:
    # Compute y[i] = alpha*(A[i,:] · x) + beta*(B[i,:] · x)
    mulsd %xmm1, %xmm2         # beta * (B[i,:] · x)
    addsd (%r8,%r11,8), %xmm2  # add tmp[i] = alpha * (A[i,:] · x)
    movsd %xmm2, (%r10,%r11,8) # store result in y[i]
    
    inc %r11
    jmp loop_rows
    
finish:
    pop %r12
    pop %rbx
    ret
