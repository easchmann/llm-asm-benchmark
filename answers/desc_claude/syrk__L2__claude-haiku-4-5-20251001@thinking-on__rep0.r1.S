.globl syrk
syrk:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (pointer to n x n matrix)
    # rcx = A (pointer to n x m matrix)
    
    xorq %r8, %r8              # i = 0
    
.loop_i:
    cmpq %rdi, %r8             # i - n
    jge .done                  # if i >= n, exit
    
    xorq %r9, %r9              # j = 0
    
.loop_j:
    cmpq %r8, %r9              # j - i
    jg .next_i                 # if j > i, go to next i
    
    # Calculate index for C[i*n + j]
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    
    # Load C[i*n + j] and scale by beta
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Initialize accumulator for dot product
    xorpd %xmm3, %xmm3
    
    xorq %r10, %r10            # k = 0
    
.loop_k:
    cmpq %rsi, %r10            # k - m
    jge .done_k                # if k >= m, exit
    
    # Load A[i*m + k]
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movsd (%rcx,%rax,8), %xmm4
    
    # Load A[j*m + k]
    movq %r9, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movsd (%rcx,%rax,8), %xmm5
    
    # Accumulate product
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r10
    jmp .loop_k
    
.done_k:
    # Scale dot product by alpha and add to scaled C value
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    
    # Store result back to C[i*n + j]
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd %xmm2, (%rdx,%rax,8)
    
    incq %r9
    jmp .loop_j
    
.next_i:
    incq %r8
    jmp .loop_i
    
.done:
    ret
