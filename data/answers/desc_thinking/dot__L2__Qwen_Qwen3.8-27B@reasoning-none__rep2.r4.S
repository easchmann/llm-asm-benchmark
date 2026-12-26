    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments (System V AMD64):
    #   %rdi = n (long)
    #   %rsi = x (const double *)
    #   %rdx = y (const double *)
    # Return value in %xmm0

    # Save arguments
    movq    %rdi, %rax         # n
    movq    %rsi, %r8          # x pointer
    movq    %rdx, %r9          # y pointer

    # Initialize accumulator to zero
    xorps   %xmm0, %xmm0

    # Process elements in chunks of 4 using SSE2 128-bit operations
    # We'll use a simple scalar loop with unrolling for clarity and correctness
    # Actually, let's use a vectorized approach with 4 doubles at a time using SSE2
    
    # For simplicity and correctness, let's use a straightforward scalar loop
    # This ensures correctness at the cost of speed
    
    # Load n
    movq    %rdi, %rcx         # counter
    
    .Lloop:
        # Load x[i]
        movsd   8*(%r8, %rcx, 8), %xmm1
        # Load y[i]
        movsd   8*(%r9, %rcx, 8), %xmm2
        # Multiply
        mulsd   %xmm1, %xmm2
        # Add to accumulator
        addsd   %xmm2, %xmm0
        
        # Increment counter
        incq    %rcx
        # Loop if not done
        cmpq    %rax, %rcx
        jl      .Lloop
    
    ret

    .size dot, .-dot
