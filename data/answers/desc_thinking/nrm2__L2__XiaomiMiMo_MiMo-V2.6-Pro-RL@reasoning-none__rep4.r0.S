    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    pushq   %rbp
    movq    %rsp, %rbp

    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double *)

    # Since n >= 1, we know we have at least one element.
    # Initialize accumulators with the first element of x.
    vmovsd  (%rsi), %xmm0          # Load x[0] into xmm0 (accumulator)
    vmulsd  %xmm0, %xmm0, %xmm0    # xmm0 = x[0]^2
    
    # Decrement n since we processed x[0]
    decq    %rdi
    
    # Check if any elements remain
    jz      .L_compute_sqrt        # If n == 0 (after decrement), we are done

    # Advance x pointer
    addq    $8, %rsi

.L_loop:
    # Process elements using 256-bit AVX registers (4 doubles at a time)
    # Check if we have at least 4 elements remaining
    cmpq    $4, %rdi
    jb      .L_tail_scalar         # Jump if less than 4 remaining

    # Store current scalar sum into xmm7 for safe-keeping in 128-bit lane
    vmovsd  %xmm0, %xmm7

    # Load 4 doubles
    vmovupd (%rsi), %ymm1

    # Square the values
    vmulpd  %ymm1, %ymm1, %ymm1

    # Horizontally sum the 4 squares in ymm1 into the lower 128 bit (xmm1)
    # 1. Extract upper 128 bits into xmm2
    vextractf128 $1, %ymm1, %xmm2
    # 2. Add upper to lower
    vaddpd  %xmm1, %xmm2, %xmm1
    # 3. Unpack/add to sum pairs: sum = (a+b, c+d, ...)
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1   # xmm1 lower 64 bits now holds sum of 4 squares

    # Add to main accumulator (stored in xmm7)
    vaddsd  %xmm7, %xmm1, %xmm0

    # Update pointer and counter
    addq    $32, %rsi
    subq    $4, %rdi

    jmp     .L_loop

.L_tail_scalar:
    # Process remaining elements using scalar SSE2 instructions
    testq   %rdi, %rdi
    jz      .L_compute_sqrt

.L_scalar_loop:
    vmovsd  (%rsi), %xmm1      # Load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1 # Square
    vaddsd  %xmm1, %xmm0, %xmm0 # Add to accumulator

    addq    $8, %rsi
    decq    %rdi
    jnz     .L_scalar_loop

.L_compute_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0  # result = sqrt(sum of squares)

    popq    %rbp
    ret
    .size nrm2, .-nrm2
