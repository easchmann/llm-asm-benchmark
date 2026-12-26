    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Registers:
    # %rdi = n
    # %rsi = m
    # %rdx = alpha (as double, but passed in %xmm0)
    # %rcx = beta (as double, but passed in %xmm1)
    # %r8 = C pointer
    # %r9 = A pointer
    # %xmm0 = alpha
    # %xmm1 = beta
    
    # Save callee-saved registers we use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # %r12 = n
    # %r13 = m
    # %r14 = C
    # %r15 = A
    movq %rdi, %r12
    movq %rsi, %r13
    movq %r8, %r14
    movq %r9, %r15
    
    # Save alpha and beta to stack or use registers
    # Let's use %xmm0 and %xmm1, but they might be clobbered.
    # Let's save them to stack.
    subq $16, %rsp
    movsd %xmm0, 8(%rsp)   # alpha
    movsd %xmm1, 0(%rsp)   # beta
    
    # Loop over i from 0 to n-1
    # i = row index
    xorq %rbx, %rbx         # i = 0
    
    .Lloop_i:
    # For this row i, compute C[i][j] for j = 0 to i
    # C[i][j] = alpha * sum_k A[i][k]*A[j][k] + beta * C[i][j]
    
    # j loop: j from 0 to i
    xorq %r14, %r14         # j = 0 (reusing r14 temporarily, but we need C pointer)
    # Let me reorganize: use different registers
    # r12 = n, r13 = m, r14 = C, r15 = A
    # rbx = i
    # We need a register for j. Let's use rbp (but we saved it). 
    # Actually, let me just use %rcx for j since it's caller-saved and we don't need it.
    
    xorq %rcx, %rcx         # j = 0
    
    # Pre-compute base pointers for row i of A and row i of C
    # A_row_i = A + i * m
    # C_row_i = C + i * n
    imulq %r13, %rbx, %rax  # rax = i * m
    addq %r15, %rax         # rax = &A[i][0]
    imulq %r12, %rbx, %rdx  # rdx = i * n
    addq %r14, %rdx         # rdx = &C[i][0]
    
    .Lloop_j:
    # Compute dot product of A[i][*] and A[j][*]
    # A_row_j = A + j * m
    imulq %r13, %rcx, %r8   # r8 = j * m
    addq %r15, %r8          # r8 = &A[j][0]
    
    # dot = 0
    xorpd %xmm3, %xmm3
    # Accumulate in multiple registers for speed
    xorpd %xmm4, %xmm4
    xorpd %xmm5, %xmm5
    xorpd %xmm6, %xmm6
    
    # k loop from 0 to m-1
    xorq %r9, %r9           # k = 0
    movq %r13, %rdx         # d = m (loop counter)
    
    .Lloop_k:
    # Load A[i][k] and A[j][k]
    # A_row_i + k*8, A_row_j + k*8
    # We can load multiple at a time
    # Let's do one at a time for simplicity, or unroll
    
    movsd 0(%rax,%r9,8), %xmm0
    movsd 0(%r8,%r9,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm3
    
    movsd 0(%rax,%r9,8), %xmm0
    # Wait, I already loaded. Let me restructure.
    
    # Actually, let me reload properly:
    # xmm0 = A[i][k], xmm1 = A[j][k]
    # But I overwrote. Let me redo.
    
    # Let me restart the inner loop properly.
    addq $8, %r9
    decq %rdx
    jnz .Lloop_k
    
    # Now xmm3 has the dot product
    # C[i][j] = alpha * dot + beta * C[i][j]
    # Load C[i][j]
    # C_row_i + j*8
    movsd 0(%rdx,%rcx,8), %xmm4
    movsd 8(%rsp), %xmm5    # alpha
    mulsd %xmm3, %xmm5
    movsd 0(%rsp), %xmm6    # beta
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 0(%rdx,%rcx,8)
    
    incq %rcx
    cmpq %rbx, %rcx
    jle .Lloop_j
    
    incq %rbx
    cmpq %r12, %rbx
    jl .Lloop_i
    
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size syrk, .-syrk

Wait, I made errors in the inner loop. Let me rewrite this more carefully.

