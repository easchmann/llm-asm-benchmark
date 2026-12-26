    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    # Returns: %xmm0

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up pointers and counters
    movq    %rdi, %r14      # r14 = n (remaining count)
    movq    %rsi, %r12      # r12 = x pointer
    movq    %rdx, %r13      # r13 = y pointer

    # Compute k = n / 4, r = n % 4
    movq    %rdi, %rax
    shrq    $2, %rax        # rax = k = n/4
    andq    $3, %r14        # r14 = r = n%4

    # Initialize accumulator %ymm0 to zero
    vpxor   %ymm0, %ymm0, %ymm0

    # Main vectorized loop: process 4 doubles per iteration
    testq   %rax, %rax
    jz      1f              # skip if k == 0

.Lmain_loop:
    vmovapd (%r12), %ymm1
    vmovapd (%r13), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %r12
    addq    $32, %r13
    decq    %rax
    jnz     .Lmain_loop

1:
    # Handle remainder: r14 elements (0 to 3)
    # Scalar loop for remaining elements
    testq   %r14, %r14
    jz      2f

.Lremainder_loop:
    vmovsd  (%r12), %xmm1
    vmovsd  (%r13), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $8, %r12
    addq    $8, %r13
    decq    %r14
    jnz     .Lremainder_loop

2:
    # At this point, %ymm0 holds [s0, s1, s2, s3] from the vector loop
    # and %xmm0 holds the scalar remainder sum (which may be 0.0 if no remainder)
    # We need to add all 4 elements of %ymm0 to %xmm0.
    #
    # Extract high 128 bits: %xmm1 = [s2, s3]
    vextractf128 $1, %ymm0, %xmm1

    # Add low and high: %xmm0 = [s0+s2, s1+s3]
    vaddpd  %ymm0, %xmm1, %xmm0

    # Now %xmm0 = [s0+s2, s1+s3]
    # Swap to get %xmm1 = [s1+s3, s0+s2]
    vshufpd $0x1, %xmm0, %xmm1

    # Add element 0: (s0+s2) + (s1+s3)
    vaddsd  %xmm1, %xmm0, %xmm0

    # Cleanup
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
