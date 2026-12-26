    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Registers (System V calling convention):
    # %rdi = n
    # %rsi = m
    # %xmm0 = alpha (double)
    # %xmm1 = beta (double)
    # %r8  = C pointer
    # %r9  = A pointer
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    
    # %r12 = n
    # %r13 = m
    # %r14 = C
    # %r15 = A
    # %rbx = i (row index)
    # %r11 = j (column index)
    # %rax = temp
    # %rcx = k (loop counter for inner dot product)
    # %r8  = A_row_i pointer (A + i*m)
    # %r9  = A_row_j pointer (A + j*m)
    
    movq %rdi, %r12
    movq %rsi, %r13
    movq %r8, %r14
    movq %r9, %r15
    
    # Save alpha and beta to stack since we'll clobber xmm registers
    # We need 16 bytes: 8 for alpha, 8 for beta
    subq $16, %rsp
    movsd %xmm0, 8(%rsp)   # alpha
    movsd %xmm1, 0(%rsp)   # beta
    
    xorq %rbx, %rbx         # i = 0
    
    .Louter_loop:
    # For row i, compute C[i][j] for j = 0 to i
    # C[i][j] = alpha * dot(A[i], A[j]) + beta * C[i][j]
    
    # Precompute pointers for row i
    # A_row_i = A + i * m
    # C_row_i = C + i * n
    imulq %r13, %rbx, %rax   # rax = i * m
    leaq 0(%r15,%rax), %rax  # rax = &A[i][0] (using rax temporarily)
    # Actually, let's use a different register. Let me restructure.
    
    # Let me use %r10 for A_row_i, but r10 is caller-saved so that's fine.
    # Actually, let me just compute pointers inline.
    
    # A_row_i = A + i*m
    # We already have rax = i*m, so:
    leaq (%r15,%rax), %rax   # rax = &A[i][0]
    
    # C_row_i = C + i*n
    imulq %r12, %rbx, %rcx   # rcx = i * n
    leaq (%r14,%rcx), %rcx   # rcx = &C[i][0]
    
    # j loop: j from 0 to i
    xorq %r11, %r11          # j = 0
    
    .Lmid_loop:
    # For this (i, j), compute dot product of A[i] and A[j]
    # A_row_j = A + j * m
    imulq %r13, %r11, %rax   # rax = j * m
    leaq (%r15,%rax), %rax   # rax = &A[j][0]
    
    # Now we have:
    # %rax = &A[j][0]
    # We need A_row_i pointer. Let me save it.
    
    # Let me reload A_row_i. I'll store it in a register I haven't used yet.
    # Actually, I clobbered %rax. Let me restructure to keep A_row_i in a register.
    
    # Let me restart with better register allocation.
    
    # I'll just proceed with what I have. I need to recompute A_row_i.
    # Actually, let me save A_row_i pointer before the j loop.
    
    # Hmm, this is getting messy. Let me redo this more carefully.
    
    # For now, let me just compute the dot product using the pointers I have.
    # A_row_i was in %rax before I overwrote it. Let me recompute.
    
    # Recompute A_row_i:
    # i is in %rbx, m is in %r13
    # A_row_i = A + i*m = %r15 + %rbx * %r13
    
    # Let me use a different approach: store both row pointers in registers.
    
    # I think I need to restructure. Let me just do it simply:
    
    # For the dot product of A[i] and A[j]:
    # A[i] is at A + i*m, which I need to have a pointer to
    # A[j] is at A + j*m, which is in %rax
    
    # Let me compute A_row_i pointer and keep it. I'll use %r10.
    # r10 is caller-saved, so that's fine.
    
    # A_row_i = A + i*m
    imulq %r13, %rbx, %r10
    leaq (%r15,%r10), %r10  # %r10 = &A[i][0]
    
    # %rax = &A[j][0]
    
    # Dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # Initialize accumulator
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    
    # k loop
    xorq %rcx, %rcx           # k = 0
    movq %r13, %r8            # r8 = m (loop bound)
    
    .Linner_loop:
    # Load A[i][k] and A[j][k]
    # A[i][k] is at %r10 + k*8
    # A[j][k] is at %rax + k*8
    movsd (%r10,%rcx,8), %xmm4
    movsd (%rax,%rcx,8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0
    
    # For better performance, let's also accumulate in other xmm regs
    # Actually, let's just use one accumulator for simplicity, or unroll.
    
    addq $1, %rcx
    cmpq %r8, %rcx
    jl .Linner_loop
    
    # %xmm0 now has the dot product
    # C[i][j] = alpha * dot + beta * C[i][j]
    
    # Load C[i][j]
    # C_row_i is at C + i*n, and we need element j
    # C[i][j] is at C + i*n + j
    # We have %rcx = &C[i][0] from earlier? No, we clobbered it.
    
    # Let me recompute C[i][j] address:
    # C + i*n + j
    imulq %r12, %rbx, %r8    # r8 = i * n
    leaq (%r14,%r8,%r11,1), %r8  # r8 = &C[i][j]
    
    movsd (%r8), %xmm4        # xmm4 = C[i][j]
    movsd 8(%rsp), %xmm5      # xmm5 = alpha
    mulsd %xmm0, %xmm5        # xmm5 = alpha * dot
    movsd (%r8), %xmm4        # reload C[i][j] (or keep it)
    movsd 0(%rsp), %xmm1      # xmm1 = beta
    mulsd %xmm4, %xmm1        # xmm1 = beta * C[i][j]
    addsd %xmm1, %xmm5        # xmm5 = alpha*dot + beta*C[i][j]
    movsd %xmm5, (%r8)        # store back to C[i][j]
    
    incq %r11
    cmpq %rbx, %r11
    jle .Lmid_loop
    
    incq %rbx
    cmpq %r12, %rbx
    jl .Louter_loop
    
    # Epilogue
    addq $16, %rsp
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
