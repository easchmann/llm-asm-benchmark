    .text
    .globl scal
    .type scal, @function

scal:
    # System V calling convention:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (double *)
    
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq %rdi, %r12      # r12 = n
    movq %rsi, %rbx      # rbx = x pointer
    movd %xmm0, %xmm1    # xmm1 = a (scalar)
    
    # We'll process 4 doubles (32 bytes) at a time using YMM
    # First, handle the tail (remainder) to get to a multiple of 4
    movq %r12, %r13
    andq $-4, %r13       # r13 = n & ~3 (largest multiple of 4 <= n)
    
    # Set up pointer for the main loop start
    # We'll process from x + r13 to x + n first (tail), then main loop
    # Actually, let's do main loop first for the aligned part, then tail
    
    # Main loop: process n & ~3 elements
    movq %rbx, %r13      # r13 = current pointer
    movq %r12, %r14      # r14 = remaining count (we'll use r14)
    andq $-4, %r14       # r14 = number of elements in main loop (multiple of 4)
    
    # Main loop: process 4 doubles at a time
    # %r14 counts down
    # %r13 is the pointer
    # %xmm1 holds the scalar a
1:
    cmpq $0, %r14
    je 2f
    
    # Load 4 doubles (32 bytes = 256 bits)
    vmovupd (%r13), %ymm0
    # Multiply by scalar (broadcast a to all 4 lanes)
    vmulpd %xmm1, %ymm0, %ymm0
    # Store back
    vmovupd %ymm0, (%r13)
    
    addq $32, %r13       # advance pointer by 32 bytes (4 * 8)
    subq $4, %r14        # decrement count by 4
    jmp 1b
    
2:
    # Now process the tail: n - (n & ~3) elements
    # The tail starts at rbx + (r14_original * 8) where r14_original = n & ~3
    # Actually, the main loop processed (n & ~3) elements starting at rbx
    # So the tail starts at rbx + (n & ~3) * 8
    
    # Compute tail pointer
    movq %rbx, %r13
    movq %r12, %r14
    andq $-4, %r14
    leaq (,%r14,8), %r13  # r13 = rbx + (n & ~3) * 8
    
    # Tail count
    movq %r12, %r14
    andq $3, %r14          # r14 = n & 3 (0 to 3)
    
    # Process tail elements one at a time
3:
    cmpq $0, %r14
    je 4f
    
    # Load 1 double
    vmovsd (%r13), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r13)
    
    addq $8, %r13
    subq $1, %r14
    jmp 3b
    
4:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    
    ret
    
    .size scal, .-scal
