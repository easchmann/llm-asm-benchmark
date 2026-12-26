.globl dot
dot:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # rdi = n, rsi = x, rdx = y
    movq %rdi, %rbx          # rbx = n (for later use)
    
    # Compute n_full = n & ~3  (floor(n/4)*4)
    movq %rdi, %rcx
    andq $-4, %rcx           # rcx = n_full
    movq %rcx, %r12          # r12 = n_full (elements in vector loop)
    
    # Compute rem = n & 3
    movq %rdi, %r13
    andq $3, %r13            # r13 = rem (0..3)
    
    # Initialize accumulator vector to zero
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Check if vector loop is needed
    testq %rcx, %rcx
    jz .scalar_loop          # if n_full == 0, skip vector loop
    
    # Vector loop setup
    movq %rsi, %rax          # rax = x (moving pointer)
    movq %rdx, %rcx          # rcx = y (moving pointer)
    shrq $2, %r12            # r12 = number of full vector iterations (n_full/4)
    
.vector_loop:
    vmovupd (%rax), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $32, %rax
    addq $32, %rcx
    decq %r12
    jnz .vector_loop
    
    # Update original pointers to point past vector-processed elements
    movq %rax, %rsi
    movq %rcx, %rdx
    
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
.scalar_loop:
    # Handle remaining elements (0 to 3)
    testq %r13, %r13
    jz .done
    
.scalar_iter:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %r13
    jnz .scalar_iter
    
.done:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret
