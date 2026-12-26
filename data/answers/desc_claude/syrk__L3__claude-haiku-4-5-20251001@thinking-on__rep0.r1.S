.globl syrk

syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = m
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = C (double*)
    # rcx = A (double*)
    
    pushq %rbx
    pushq %r12
    
    # Outer loop: for (i = 0; i < n; i++)
    xorq %r10, %r10
    
.Lloop_i:
    cmpq %rdi, %r10
    jge .Ldone
    
    # Calculate i*m for A indexing
    movq %r10, %r8
    imulq %rsi, %r8
    
    # Middle loop: for (j = 0; j <= i; j++) - only lower triangle
    xorq %r11, %r11
    
.Lloop_j:
    cmpq %r10, %r11
    jg .Lnext_i
    
    # Calculate j*m for A indexing
    movq %r11, %rbx
    imulq %rsi, %rbx
    
    # Compute sum = sum_k (A[i*m+k] * A[j*m+k])
    pxor %xmm2, %xmm2
    
    # Inner loop: for (k = 0; k < m; k++)
    xorq %r12, %r12
    
.Lloop_k:
    cmpq %rsi, %r12
    jge .Lend_k
    
    # Load A[i*m + k]
    movq %r8, %rax
    addq %r12, %rax
    movsd (%rcx, %rax, 8), %xmm3
    
    # Load A[j*m + k]
    movq %rbx, %rax
    addq %r12, %rax
    movsd (%rcx, %rax, 8), %xmm4
    
    # Accumulate sum += A[i*m+k] * A[j*m+k]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r12
    jmp .Lloop_k
    
.Lend_k:
    # Calculate C index: i*n + j
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # Load C[i*n + j]
    movsd (%rdx, %rax, 8), %xmm3
    
    # Compute C[i*n+j] = beta*C[i*n+j] + alpha*sum
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm3
    
    # Store result back to C[i*n + j]
    movsd %xmm3, (%rdx, %rax, 8)
    
    incq %r11
    jmp .Lloop_j
    
.Lnext_i:
    incq %r10
    jmp .Lloop_i
    
.Ldone:
    popq %r12
    popq %rbx
    ret
