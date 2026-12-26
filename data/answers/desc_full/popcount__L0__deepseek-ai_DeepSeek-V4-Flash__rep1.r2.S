    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n
    # rsi = a
    # rdx = counts
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r8           # r8 = n (remaining count)
    xorq %r9, %r9            # r9 = index
    
    # Precompute constant masks for SSE2 popcount
    # Load constants properly into both 64-bit lanes
    movq $0x5555555555555555, %rax
    movq %rax, %xmm0
    punpcklqdq %xmm0, %xmm0  # duplicate to upper lane
    movdqa %xmm0, %xmm15      # mask1 = 0x5555...
    
    movq $0x3333333333333333, %rax
    movq %rax, %xmm0
    punpcklqdq %xmm0, %xmm0
    movdqa %xmm0, %xmm14      # mask2 = 0x3333...
    
    movq $0x0F0F0F0F0F0F0F0F, %rax
    movq %rax, %xmm0
    punpcklqdq %xmm0, %xmm0
    movdqa %xmm0, %xmm13      # mask3 = 0x0F0F...
    
    movq $0x00FF00FF00FF00FF, %rax
    movq %rax, %xmm0
    punpcklqdq %xmm0, %xmm0
    movdqa %xmm0, %xmm12      # mask4 = 0x00FF...
    
    movq $0x0000FFFF0000FFFF, %rax
    movq %rax, %xmm0
    punpcklqdq %xmm0, %xmm0
    movdqa %xmm0, %xmm11      # mask5 = 0x0000FFFF...
    
    # Main loop - process 2 elements at a time using SSE2
    cmpq $2, %r8
    jl .Lscalar_loop
    
.Lvector_loop:
    # Load 2 unsigned long values
    movdqu (%rsi,%r9,8), %xmm0
    
    # Popcount for both 64-bit lanes using standard algorithm
    # Step 1: count bits in pairs
    movdqa %xmm0, %xmm1
    psrlq $1, %xmm1
    pand %xmm15, %xmm1
    psubq %xmm1, %xmm0
    
    # Step 2: count bits in nibbles
    movdqa %xmm0, %xmm1
    psrlq $2, %xmm1
    pand %xmm14, %xmm1
    pand %xmm14, %xmm0
    paddq %xmm1, %xmm0
    
    # Step 3: count bits in bytes
    movdqa %xmm0, %xmm1
    psrlq $4, %xmm1
    pand %xmm13, %xmm1
    pand %xmm13, %xmm0
    paddq %xmm1, %xmm0
    
    # Step 4: count bits in 16-bit blocks
    movdqa %xmm0, %xmm1
    psrlq $8, %xmm1
    pand %xmm12, %xmm1
    pand %xmm12, %xmm0
    paddq %xmm1, %xmm0
    
    # Step 5: count bits in 32-bit blocks
    movdqa %xmm0, %xmm1
    psrlq $16, %xmm1
    pand %xmm11, %xmm1
    pand %xmm11, %xmm0
    paddq %xmm1, %xmm0
    
    # Step 6: final sum for each 64-bit block
    movdqa %xmm0, %xmm1
    psrlq $32, %xmm1
    paddq %xmm1, %xmm0
    
    # Store results
    movdqu %xmm0, (%rdx,%r9,8)
    
    addq $2, %r9
    subq $2, %r8
    cmpq $2, %r8
    jge .Lvector_loop
    
.Lscalar_loop:
    # Handle remaining elements (0 or 1)
    testq %r8, %r8
    jz .Ldone
    
    movq (%rsi,%r9,8), %rax
    # Count bits in %rax using the same algorithm as vector version
    movq %rax, %r10
    
    # Step 1
    movq %r10, %rcx
    shrq $1, %rcx
    andq $0x5555555555555555, %rcx
    subq %rcx, %r10
    
    # Step 2
    movq %r10, %rcx
    shrq $2, %rcx
    andq $0x3333333333333333, %rcx
    andq $0x3333333333333333, %r10
    addq %rcx, %r10
    
    # Step 3
    movq %r10, %rcx
    shrq $4, %rcx
    andq $0x0F0F0F0F0F0F0F0F, %rcx
    andq $0x0F0F0F0F0F0F0F0F, %r10
    addq %rcx, %r10
    
    # Step 4
    movq %r10, %rcx
    shrq $8, %rcx
    andq $0x00FF00FF00FF00FF, %rcx
    andq $0x00FF00FF00FF00FF, %r10
    addq %rcx, %r10
    
    # Step 5
    movq %r10, %rcx
    shrq $16, %rcx
    andq $0x0000FFFF0000FFFF, %rcx
    andq $0x0000FFFF0000FFFF, %r10
    addq %rcx, %r10
    
    # Step 6
    movq %r10, %rcx
    shrq $32, %rcx
    addq %rcx, %r10
    
    # Store result
    movq %r10, (%rdx,%r9,8)
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    
    .size popcount, .-popcount
