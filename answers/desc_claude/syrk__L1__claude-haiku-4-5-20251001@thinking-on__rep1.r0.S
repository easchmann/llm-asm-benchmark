.globl syrk

syrk:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (pointer)
    # rcx = A (pointer)
    
    xor %r8, %r8        # i = 0
    
loop_i:
    cmp %rdi, %r8       # if (i >= n), done
    jge done_all
    
    xor %r9, %r9        # j = 0
    
loop_j:
    cmp %r8, %r9        # if (j > i), next i
    jg next_i
    
    pxor %xmm2, %xmm2   # sum = 0
    xor %r10, %r10      # k = 0
    
loop_k:
    cmp %rsi, %r10      # if (k >= m), done with k
    jge compute_result
    
    # Load A[i*m + k]
    mov %r8, %rax
    imul %rsi, %rax     # rax = i*m
    add %r10, %rax      # rax = i*m + k
    movsd (%rcx,%rax,8), %xmm3
    
    # Load A[j*m + k]
    mov %r9, %rax
    imul %rsi, %rax     # rax = j*m
    add %r10, %rax      # rax = j*m + k
    movsd (%rcx,%rax,8), %xmm4
    
    # Accumulate: sum += A[i*m + k] * A[j*m + k]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp loop_k
    
compute_result:
    # Calculate C index: i*n + j
    mov %r8, %rax
    imul %rdi, %rax     # rax = i*n
    add %r9, %rax       # rax = i*n + j
    
    # Load C[i*n + j]
    movsd (%rdx,%rax,8), %xmm3
    
    # Compute beta * C[i*n + j]
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    
    # Compute alpha * sum
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    
    # Store result: C[i*n + j] = beta*C[i*n+j] + alpha*sum
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdx,%rax,8)
    
    inc %r9
    jmp loop_j
    
next_i:
    inc %r8
    jmp loop_i
    
done_all:
    ret
