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

    # We'll process 4 doubles at a time using SSE2 for the main loop
    # and handle the remainder with scalar operations.

    # Number of full groups of 4
    movq    %rax, %rcx
    shrq    $2, %rcx           # n / 4

    # Vectorized loop: process 4 doubles at a time
    .Lvec_loop:
        # Load 4 doubles from x
        movupd  (%r8), %xmm1
        # Load 4 doubles from y
        movupd  (%r9), %xmm2
        # Multiply element-wise
        mulpd   %xmm1, %xmm2
        # Add to accumulator
        addpd   %xmm2, %xmm0
        # Advance pointers by 4 doubles (32 bytes)
        addq    $32, %r8
        addq    $32, %r9
        # Decrement counter
        decq    %rcx
        jnz     .Lvec_loop

    # Now process remaining elements (0-3)
    # Recompute how many remain: n mod 4
    movq    %rax, %rcx
    andq    $3, %rcx           # n % 4

    .Lscalar_loop:
        # Load x[i]
        movsd   (%r8), %xmm1
        # Load y[i]
        movsd   (%r9), %xmm2
        # Multiply
        mulsd   %xmm1, %xmm2
        # Add to accumulator (low 64 bits)
        addsd   %xmm2, %xmm0
        # Advance pointers by 1 double (8 bytes)
        addq    $8, %r8
        addq    $8, %r9
        # Decrement counter
        decq    %rcx
        jnz     .Lscalar_loop

    # The result is in the low 64 bits of %xmm0.
    # However, we've been adding to both halves of %xmm0.
    # We need to sum the two halves.
    # Move the high 64 bits to %xmm1 and add.
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    # Return value is in %xmm0
    ret

    .size dot, .-dot
