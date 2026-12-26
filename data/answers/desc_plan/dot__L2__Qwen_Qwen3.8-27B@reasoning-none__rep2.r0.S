    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    #
    # Return: xmm0

    # Initialize accumulator ymm0 to zero
    vpxor ymm0, ymm0, ymm0

    # Main loop: process 4 doubles at a time while n >= 4
    # Use rdi as the remaining count.
    # We need to check n >= 4 before each iteration.

    .Lloop_check:
    cmpq $4, %rdi
    jl .Ltail            # if n < 4, go to tail

    .Lloop_body:
    # Load 4 doubles from x and y (unaligned)
    vmovupd ymm1, (%rsi)
    vmovupd ymm2, (%rdx)

    # Multiply and accumulate
    vmulpd ymm3, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm3

    # Advance pointers by 32 bytes (4 * 8)
    addq $32, %rsi
    addq $32, %rdx

    # Decrement n by 4
    subq $4, %rdi

    # Loop back
    jmp .Lloop_check

    # Tail: process remaining 0..3 elements
.Ltail:
    # rdi now contains 0, 1, 2, or 3
    # If rdi == 0, skip
    testq $1, %rdi
    je .Ltail_done       # If odd, we'll handle at least 1; but let's just do a simple loop

    # Simple scalar tail loop
.Ltail_loop:
    testq $0, %rdi
    je .Ltail_done

    # Load and multiply
    movsd %xmm1, (%rsi)
    movsd %xmm2, (%rdx)
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Ltail_loop

.Ltail_done:
    # Now reduce ymm0 (4 doubles) to xmm0 (1 double)
    # ymm0 contains [a0, a1, a2, a3]
    # Step 1: Extract upper 128 bits
    vextractf128 %xmm1, %ymm0, 1   # xmm1 = [a2, a3]

    # Get lower 128 bits into xmm2
    vmovdqu %xmm2, %xmm0          # xmm2 = [a0, a1]

    # Add pairwise: xmm2 = [a0+a2, a1+a3]
    vaddpd %xmm2, %xmm2, %xmm1

    # Now reduce the two doubles in xmm2 to one
    # xmm2 = [s0, s1] where s0 = a0+a2, s1 = a1+a3
    # Use movhlps to duplicate s1
    movhlps %xmm3, %xmm2          # xmm3 = [s1, s1]

    # Add: xmm2 = [s0+s1, s1+s1]
    addsd %xmm3, %xmm2

    # Result is in the low double of xmm2
    vmovsd %xmm0, %xmm2

    # Clear YMM upper halves
    vzeroupper

    ret

    .size dot, .-dot
