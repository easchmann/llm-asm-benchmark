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
    
    # We'll process 4 elements at a time using AVX2
    movq %rdi, %rcx          # rcx = n (loop counter)
    xorq %r8, %r8            # r8 = index
    
    # Precompute mask with 0x0F0F0F0F... pattern for nibble counts
    movl $0x0F0F0F0F, %r9d
    vmovq %r9, %xmm0
    vpbroadcastd %xmm0, %ymm14
    
    # Mask for extracting low bytes (0x00FF00FF...)
    movl $0x00FF00FF, %r9d
    vmovq %r9, %xmm0
    vpbroadcastd %xmm0, %ymm13
    
    # Shift amount: 4
    movl $4, %r9d
    vmovq %r9, %xmm0
    vpbroadcastd %xmm0, %ymm12
    
    # Mask for extracting 16-bit halves (0x0000FFFF...)
    movl $0x0000FFFF, %r9d
    vmovq %r9, %xmm0
    vpbroadcastd %xmm0, %ymm11
    
    # Shift amount: 16
    movl $16, %r9d
    vmovq %r9, %xmm0
    vpbroadcastd %xmm0, %ymm10
    
    # Shift amount: 32
    movl $32, %r9d
    vmovq %r9, %xmm0
    vpbroadcastd %xmm0, %ymm9
    
    # 1, 2, 4, 8 constants for addition
    vpcmpeqd %ymm8, %ymm8, %ymm8    # all ones
    vpandn %ymm8, %ymm8, %ymm7      # zero, for later
    
    # Main loop - process 4 elements at a time
    cmpq $4, %rcx
    jl .Lscalar_loop
    
.Lvector_loop:
    # Load 4 unsigned long values
    vmovdqu (%rsi,%r8,8), %ymm0
    
    # Popcount using divide and conquer approach
    
    # Step 1: Sum adjacent bits (bit pairs)
    vpsrlq $1, %ymm0, %ymm1
    vpand %ymm1, %ymm14, %ymm1      # mask with 0x5555555555555555 (0x0F... doesn't work for 64-bit)
    # Actually we need a different mask for 64-bit - let's use 0x5555555555555555
    # Reload masks properly
    
    # We'll use a different approach - process each 64-bit lane separately
    # Use the standard bit-counting algorithm
    
    # Reload proper masks for 64-bit
    movq $0x5555555555555555, %r10
    vmovq %r10, %xmm0
    vpbroadcastq %xmm0, %ymm15
    
    movq $0x3333333333333333, %r10
    vmovq %r10, %xmm0
    vpbroadcastq %xmm0, %ymm14
    
    movq $0x0F0F0F0F0F0F0F0F, %r10
    vmovq %r10, %xmm0
    vpbroadcastq %xmm0, %ymm13
    
    movq $0x00FF00FF00FF00FF, %r10
    vmovq %r10, %xmm0
    vpbroadcastq %xmm0, %ymm12
    
    movq $0x0000FFFF0000FFFF, %r10
    vmovq %r10, %xmm0
    vpbroadcastq %xmm0, %ymm11
    
    # Now do the popcount for each 64-bit lane
    vpsrlq $1, %ymm0, %ymm1
    vpand %ymm1, %ymm15, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0
    
    vpsrlq $2, %ymm0, %ymm1
    vpand %ymm1, %ymm14, %ymm1
    vpand %ymm0, %ymm14, %ymm0
    vpaddq %ymm1, %ymm0, %ymm0
    
    vpsrlq $4, %ymm0, %ymm1
    vpand %ymm1, %ymm13, %ymm1
    vpand %ymm0, %ymm13, %ymm0
    vpaddq %ymm1, %ymm0, %ymm0
    
    vpsrlq $8, %ymm0, %ymm1
    vpand %ymm1, %ymm12, %ymm1
    vpand %ymm0, %ymm12, %ymm0
    vpaddq %ymm1, %ymm0, %ymm0
    
    vpsrlq $16, %ymm0, %ymm1
    vpand %ymm1, %ymm11, %ymm1
    vpand %ymm0, %ymm11, %ymm0
    vpaddq %ymm1, %ymm0, %ymm0
    
    vpsrlq $32, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpandq %ymm15, %ymm0, %ymm0   # mask with 0x00000000FFFFFFFF
    
    # Store results
    vmovdqu %ymm0, (%rdx,%r8,8)
    
    addq $4, %r8
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lvector_loop
    
.Lscalar_loop:
    # Handle remaining elements (0-3)
    movq %rcx, %r9
    testq %r9, %r9
    jz .Ldone
    
.Lscalar_each:
    movq (%rsi,%r8,8), %rax
    # Count bits in %rax
    xorl %r10d, %r10d    # count = 0
.Lcount_loop:
    testq %rax, %rax
    jz .Lstore
    leaq -1(%rax), %rcx
    andq %rcx, %rax
    incl %r10d
    jmp .Lcount_loop
    
.Lstore:
    movq %r10, (%rdx,%r8,8)
    incq %r8
    decq %r9
    jnz .Lscalar_each
    
.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    
    .size popcount, .-popcount
