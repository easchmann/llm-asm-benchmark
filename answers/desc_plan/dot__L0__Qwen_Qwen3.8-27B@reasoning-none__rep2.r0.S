    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    #
    # We will use AVX2 (256-bit) to process 4 doubles at a time.
    # xmm0 = return value
    # xmm1 = accumulator
    # xmm2, xmm3 = temporaries for x, y loads
    #
    # We'll use a simple approach:
    # - If n < 4, do everything in scalar loop
    # - Otherwise, process chunks of 4 with AVX, then handle remainder scalar

    # Save n in a register we can use
    mov     %rdi, %r8          # r8 = n

    # Initialize accumulator to 0.0
    vxorpd  %xmm1, %xmm1, %xmm1

    # Pointer to x and y are in %rsi and %rdx
    # We need to be careful: we'll use %rsi and %rdx as current pointers,
    # but we need to preserve the original? No, we can just advance them.

    # Check if n is at least 4
    cmp     $4, %r8
    jl      .Lscalar_start     # if n < 4, skip to scalar

    # Vector loop: process 4 doubles at a time
    # We need at least 4 elements remaining
    # Use %rcx as a counter or just use r8
    .Lvector_loop:
        # Load 4 doubles from x
        vmovapd (%rsi), %xmm2
        # Load 4 doubles from y
        vmovapd (%rdx), %xmm3
        # Multiply and accumulate
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1

        # Advance pointers by 4 * 8 = 32 bytes
        add     $32, %rsi
        add     $32, %rdx
        # Decrease remaining count by 4
        sub     $4, %r8

        # Check if we can continue vector loop
        cmp     $4, %r8
        jge     .Lvector_loop

    # Now r8 < 4, so 0, 1, 2, or 3 elements remain
    # Handle the remainder scalar

.Lscalar_start:
    # Scalar loop for remaining elements
    .Lscalar_loop:
        cmp     $0, %r8
        je      .Ldone
        # Load x[i] and y[i]
        movsd   (%rsi), %xmm2
        movsd   (%rdx), %xmm3
        # Multiply and add to accumulator
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm1
        # Advance pointers
        add     $8, %rsi
        add     $8, %rdx
        # Decrement remaining
        sub     $1, %r8
        jmp     .Lscalar_loop

.Ldone:
    # Move result to xmm0 for return
    movapd  %xmm1, %xmm0
    vzeroupper
    ret

    .size dot, .-dot
