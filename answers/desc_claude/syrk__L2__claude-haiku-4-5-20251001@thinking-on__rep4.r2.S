.globl syrk
syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    
    # For i from 0 to n-1
    xorq %r10, %r10
.Li:
    cmpq %rdi, %r10
    jge .Ldone_i
    
    # For j from 0 to i (inclusive)
    xorq %r11, %r11
.Lj:
    cmpq %r10, %r11
    jg .Ldone_j
    
    # Compute dot product of A[i] and A[j]
    xorpd %xmm2, %xmm2
    
    # A[i] base address: rcx + i*m*8
    movq %r10, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r12
    
    # A[j] base address: rcx + j*m*8
    movq %r11, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r13
    
    # Compute dot product: process 2 doubles at a time
    xorq %r14, %r14
.Lk:
    leaq 2(%r14), %rax
    cmpq %rsi, %rax
    jg .Lk_remainder
    
    # Load 2 elements from A[i] and A[j]
    movupd (%r12,%r14,8), %xmm3
    movupd (%r13,%r14,8), %xmm4
    
    # Multiply and accumulate
    mulpd %xmm4, %xmm3
    addpd %xmm3, %xmm2
    
    addq $2, %r14
    jmp .Lk
    
.Lk_remainder:
    cmpq %rsi, %r14
    jge .Ldone_k
    
    movsd (%r12,%r14,8), %xmm3
    movsd (%r13,%r14,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r14
    jmp .Lk_remainder
    
.Ldone_k:
    # Sum the two doubles in xmm2 into the lower double
    movapd %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    
    # Load C[i][j]
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    shlq $3, %rax
    movsd (%rdx,%rax), %xmm3
    
    # Compute: alpha * dot + beta * C[i][j]
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    
    # Store back to C[i][j]
    movsd %xmm2, (%rdx,%rax)
    
    incq %r11
    jmp .Lj
    
.Ldone_j:
    incq %r10
    jmp .Li
    
.Ldone_i:
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
