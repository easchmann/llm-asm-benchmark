    .globl dot
    .text
    .p2align 4
    .type dot, @function
dot:
    # Parameters:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    # Return value in %xmm0

    # Save callee-saved registers we use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14      # r14 = n
    movq    %rsi, %r12      # r12 = x
    movq    %rdx, %r13      # r13 = y

    # Initialize accumulator to 0
    vxorpd %xmm0, %xmm0, %xmm0

    # Compute remainder and full groups of 4
    movq    %r14, %r15
    andq    $3, %r15
    subq    %r15, %r14      # r14 = n - (n % 4), number of elements in full groups of 4

    # Number of iterations for main SIMD loop
    movq    %r14, %r15
    shrq    $2, %r15        # r15 = r14 / 4

    # Main SIMD loop: process 4 doubles at a time
.Lsimd_loop:
    testq   %r15, %r15
    jz      .Lsimd_done

    # Load 4 doubles from x and y
    vmovupd (%r12), %xmm1
    vmovupd (%r13), %xmm2

    # Multiply and add to accumulator
    vmulpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Advance pointers
    addq    $32, %r12
    addq    $32, %r13

    # Decrement
    decq    %r15
    jmp     .Lsimd_loop

.Lsimd_done:
    # Handle remaining elements (0 to 3)
    # We saved the remainder in... wait, let's recalculate
    # Actually, we need to process the remaining (n - (n/4)*4) elements
    # Let me restructure: we already advanced r12 and r13 by 32*(n/4)
    # So now we need to process n % 4 more elements

    # Compute remainder
    movq    %rdi, %r15
    andq    $3, %r15        # r15 = n % 4

    testq   %r15, %r15
    jz      .Lhandle_done

    # Process remaining elements one at a time
.Lrem_loop:
    testq   %r15, %r15
    jz      .Lhandle_done

    # Load one double from x and y
    movsd   (%r12), %xmm1
    movsd   (%r13), %xmm2

    # Multiply and add
    vmulpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Advance
    addq    $8, %r12
    addq    $8, %r13
    decq    %r15
    jmp     .Lrem_loop

.Lhandle_done:
    # Result is in %xmm0

    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret
    .size dot, .-dot
