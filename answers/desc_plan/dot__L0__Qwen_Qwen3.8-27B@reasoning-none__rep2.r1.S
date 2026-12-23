    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    #
    # We will use AVX (256-bit) to process 4 doubles at a time.
    # Return value in xmm0
    #
    # Register usage:
    #   %r8 = remaining count (n)
    #   %xmm1 = accumulator
    #   %xmm2, %xmm3 = temporaries
    #   %rsi, %rdx = current pointers (callee-saved, but we don't need to save them
    #                 since the ABI allows modifying them? Actually, in SysV AMD64,
    #                 %rsi, %rdi, %rbx, %rsp, %rbp, %r12-r15 are callee-saved.
    #                 Wait: %rdi, %rsi, %rdx are CALLER-saved. So we can use them freely.

    # Save n in a register we can use
    mov     %rdi, %r8          # r8 = n

    # Initialize accumulator to 0.0
    vxorpd  %xmm1, %xmm1, %xmm1

    # Check if n is at least 4
    cmp     $4, %r8
    jl      .Lscalar_start     # if n < 4, skip to scalar

    # Vector loop: process 4 doubles at a time
    .Lvector_loop:
        # Load 4 doubles from x into ymm2
        vmovapd (%rsi), %ymm2
        # Load 4 doubles from y into ymm3
        vmovapd (%rdx), %ymm3
        # Multiply and accumulate: ymm1 += ymm2 * ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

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
