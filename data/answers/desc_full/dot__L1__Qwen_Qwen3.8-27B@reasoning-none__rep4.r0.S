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
    xorps   %xmm0, %xmm0

    # Loop: process one element at a time
    # We could unroll or use SIMD, but let's keep it simple with scalar first
    # Actually, let's use SIMD for efficiency

    # Save registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = x
    movq    %rdx, %r13      # r13 = y

    # Handle the case with AVX2: process 4 doubles at a time
    # Use YMM registers (256 bits = 4 doubles)

    # First, handle remainder if n is not a multiple of 4
    # But it's easier to just do a simple loop

    # Let's do a simple scalar loop first for clarity, or use a SIMD approach

    # SIMD approach with AVX2:
    # Process 4 elements at a time using vfmadd231pd or vmulpd + vaddpd

    # Check if we can use AVX2 (assumed available per problem statement)

    # Let's use a simple loop with SIMD:
    # Initialize accumulator in YMM
    vzeroaps %ymm0

    # Process full groups of 4
    # Compute how many groups of 4 we can process
    movq    %rbx, %r14
    andq    $3, %r14
    subq    %r14, %rbx      # rbx = n - (n % 4), number of elements in full groups

    # Main loop: process 4 doubles at a time
    movq    %rbx, %r15
    shrq    $2, %r15        # r15 = rbx / 4, number of iterations

    # Main SIMD loop
.Lsimd_loop:
    testq   %r15, %r15
    jz      .Lsimd_done

    # Load 4 doubles from x and y
    vmovupd %ymm1, (%r12)
    vmovupd %ymm2, (%r13)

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

    # Process remaining elements one at a time or in smaller groups
    # For simplicity, process them one by one using scalar
    .Lrem_loop:
        testq   %r15, %r15
        jz      .Lhandle_done

        # Load one double from x and y
        movsd   %xmm1, (%r12)
        movsd   %xmm2, (%r13)

        # Multiply and add
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0

        # Advance
        addq    $8, %r12
        addq    $8, %r13
        decq    %r15
        jmp     .Lrem_loop

    .Lhandle_done:
    # Now %xmm0 has the lower 128 bits of %ymm0, but we need to reduce the YMM accumulator
    # Reduce ymm0 to xmm0: add the upper and lower halves

    # Extract upper half
    vmovhlps    %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0

    # Result is in %xmm0

    # Restore registers
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret
    .size dot, .-dot
