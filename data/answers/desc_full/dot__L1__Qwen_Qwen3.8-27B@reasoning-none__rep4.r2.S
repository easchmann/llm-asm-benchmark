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

    # Initialize accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # Save registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = x
    movq    %rdx, %r13      # r13 = y

    # Compute remainder and full groups
    movq    %rbx, %r14
    andq    $3, %r14
    subq    %r14, %rbx      # rbx = n - (n % 4), number of elements in full groups

    # Number of iterations for main SIMD loop
    movq    %rbx, %r15
    shrq    $2, %r15        # r15 = rbx / 4

    # Main SIMD loop: process 4 doubles at a time
.Lsimd_loop:
    testq   %r15, %r15
    jz      .Lsimd_done

    # Load 4 doubles from x and y
    vmovupd (%r12), %ymm1
    vmovupd (%r13), %ymm2

    # Multiply and add to accumulator
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointers
    addq    $32, %r12
    addq    $32, %r13

    # Decrement
    decq    %r15
    jmp     .Lsimd_loop

.Lsimd_done:
    # Handle remaining elements (0 to 3)
    movq    %r14, %r15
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
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # Advance
    addq    $8, %r12
    addq    $8, %r13
    decq    %r15
    jmp     .Lrem_loop

.Lhandle_done:
    # Reduce ymm0 to xmm0: add upper and lower halves
    # Use vextractf128 to get the upper 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %ymm0, %ymm0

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
