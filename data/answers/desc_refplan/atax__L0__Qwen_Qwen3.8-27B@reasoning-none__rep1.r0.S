.text
.globl atax
.type atax, @function
atax:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Save registers we will use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # r12 = m (row count)
    # r13 = n (column count)
    # r14 = A pointer
    # r15 = x pointer
    # rdi = y pointer
    # rsi = tmp pointer
    # rdx = current row pointer in A

    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # x
    # rdi = y, rsi = tmp

    # Step 1: Clear y (n doubles)
    # rdi = y pointer, r13 = n
    # We'll use a loop to zero out y
    xorq %rax, %rax      # rax = 0 (index)
    vzeroupper           # Clear YMM registers (no-op if not using YMM yet, but good practice)
    
    # Actually, let's zero y with a simple loop
    # y[j] = 0.0 for j = 0..n-1
    leaq 0(,%rax,8), %rdx   # dummy, just to use rdx temporarily? No, let me reorganize.
    
    # Let me use a cleaner approach:
    # Zero y: loop over n elements
    xorl %ecx, %ecx        # counter = 0
    # We'll store zeros in y[0..n-1]
    # Use a vector approach where possible, but simple scalar loop is fine for clarity
    # Actually, let's do a simple loop
    # r8 = y pointer (original argument), but we need to keep track
    # Wait, rdi and rsi were overwritten. Let me re-plan.
    
    # Let me restart the register allocation more carefully.
    # Save all argument registers first to callee-saved registers.
    
    # Actually, let me just use the original registers and be careful.
    
    # Let me redo this cleanly.
    # I'll use:
    # - rbx, r12-r15 for callee-saved values
    # - rdi, rsi, rdx, rcx, r8, r9 for the arguments (but I'll copy them)
    
    # Copy arguments to callee-saved registers:
    # r12 = m
    # r13 = n  
    # r14 = A
    # r15 = x
    # rbx = y
    # r14? No, let me use:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # rsi = tmp (we can keep this or copy to another)
    # Actually tmp is in rsi originally, but we need it. Let me copy.
    
    # Let me just copy everything to safe registers.
    # m -> r12
    # n -> r13
    # A -> r14
    # x -> r15
    # y -> rbx
    # tmp -> r12? No, r12 is m.
    
    # Let me use:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # r12 is m, so tmp needs another. Let me use rbp? No, rbp is special.
    # Let me use:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # rsi = tmp (keep in rsi, it's caller-saved but we won't clobber it until we need to)
    
    # Actually, let me just copy the arguments we need:
    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # x
    movq %r8, %rbx       # y
    # rsi = tmp, keep as is
    
    # Now zero y[0..n-1]
    # rdi = index
    xorq %rdi, %rdi      # index = 0
    testq $0, %r13       # if n == 0, skip (but n >= 1)
    je .Lzero_y_done
    
    .Lzero_y_loop:
    movsd (%rbx,%rdi,8), %xmm0   # dummy to avoid issues, actually just store zero
    # Let's just store zero
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rdi,8)
    incq %rdi
    cmpq %r13, %rdi
    jl .Lzero_y_loop
    .Lzero_y_done:
    
    # Now the main loop: for i = 0 to m-1
    # rdi = i (row index)
    xorq %rdi, %rdi
    
    testq $0, %r12
    je .Ldone
    
    .Lrow_loop:
    # Compute tmp[i] = sum(A[i][j] * x[j]) for j = 0..n-1
    # r12 = row start in A: A + i * n * 8
    # Let's compute row offset
    # rdx = A + i * n * 8
    movq %r13, %rax
    mulq %rdi              # rdx:rax = r13 * rdi
    leaq (%r14,%rdx,8), %rdx   # rdx = A + i*n*8
    
    # tmp_ptr = tmp + i * 8
    leaq (%rsi,%rdi,8), %rcx   # rcx = tmp[i] pointer
    
    # Sum = 0
    vxorpd %xmm0, %xmm0, %xmm0   # xmm0 = sum
    
    # Inner loop for dot product: j = 0 to n-1
    xorq %rax, %rax        # j = 0
    testq $0, %r13
    je .Lrow_dot_done
    
    .Lrow_dot_loop:
    # rdx = A[i][j], r15 = x
    # load A[i][j]
    movsd (%rdx,%rax,8), %xmm1
    # load x[j]
    movsd (%r15,%rax,8), %xmm2
    # multiply and add
    vmulpd %xmm2, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    incq %rax
    cmpq %r13, %rax
    jl .Lrow_dot_loop
    .Lrow_dot_done:
    
    # Store sum to tmp[i]
    movsd %xmm0, (%rcx)
    
    # Now y[j] += A[i][j] * tmp[i] for j = 0..n-1
    # Load tmp[i]
    movsd (%rcx), %xmm0    # xmm0 = tmp[i]
    
    # Loop over j
    xorq %rax, %rax        # j = 0
    testq $0, %r13
    je .Lrow_y_update_done
    
    .Lrow_y_update_loop:
    # load A[i][j]
    movsd (%rdx,%rax,8), %xmm1
    # multiply by tmp[i]
    vmulpd %xmm0, %xmm1, %xmm1
    # load y[j]
    movsd (%rbx,%rax,8), %xmm2
    # add
    vaddpd %xmm1, %xmm2, %xmm2
    # store y[j]
    movsd %xmm2, (%rbx,%rax,8)
    incq %rax
    cmpq %r13, %rax
    jl .Lrow_y_update_loop
    .Lrow_y_update_done:
    
    # Next row
    incq %rdi
    cmpq %r12, %rdi
    jl .Lrow_loop
    
    .Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size atax, .-atax
