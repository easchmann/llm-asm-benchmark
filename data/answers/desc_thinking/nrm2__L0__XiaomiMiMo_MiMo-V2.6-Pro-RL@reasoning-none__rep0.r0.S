    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double *)

    # Initialize accumulator: sum = 0
    vpxor   %ymm0, %ymm0, %ymm0       # ymm0 = 0 (accumulator for 4 doubles)

    # Move vector pointer to a mutable register
    movq    %rsi, %rdx                # rdx = current pointer to x

    # Check if n is large enough for AVX (at least 4 elements)
    cmpq    $4, %rdi
    jl      .check_scalar

    # Align the pointer to 32 bytes
    # We need to handle 1, 2, or 3 elements to get to alignment.
    # If n < 3, we must be careful not to overshoot.
    # If n >= 4, we can safely process.
    
    movq    %rdx, %rcx
    andq    $3, %rcx                  # rcx = x & 3 (number of doubles to align)
    jz      .aligned_loop             # Already aligned if 0

    # Process remaining elements to reach alignment
    # Since n >= 4, we can use a vector load that might cross the boundary
    # (this is safe on x86 hardware for normal RAM, though slow if crossing page)
    # However, standard safe practice is scalar loop for alignment prologue.
    
    # Simple scalar loop for alignment count
    movq    %rcx, %r8                 # r8 = loop counter
.align_prologue:
    vmovsd  (%rdx), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0   # xmm0 += x * x (using scalar part of xmm0)
    addq    $8, %rdx
    decq    %r8
    jnz     .align_prologue
    
.aligned_loop:
    # Main AVX loop
    # Check if we have at least 4 elements left
    subq    $4, %rdi
    jl      .loop_cleanup
    
.run_avx:
    vmovapd (%rdx), %ymm1             # Load 4 doubles
    vfmadd231pd %ymm1, %ymm1, %ymm0   # acc += x * x
    addq    $32, %rdx
    subq    $4, %rdi
    jge     .run_avx

.loop_cleanup:
    # Restore rdi to the remaining count
    addq    $4, %rdi                  # rdi was -k, now 4-k
    
    # Horizontal addition of ymm0
    # ymm0 = [a, b, c, d] (conceptually, actually contiguous in memory layout)
    # We want to sum them all.
    
    # Reduce ymm0 to xmm0
    # Extract upper 128 bits (c, d) and add to lower (a, b)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0       # xmm0 = [a+c, b+d]
    
    # Horizontal add within xmm
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [a+c+b+d, a+c+b+d]
    
    # Convert AVX down to scalar SSE if requested (just semantics, registers overlap)
    cmpq    $0, %rdi
    je      .done

.check_scalar:
    # Scalar loop for remaining elements (n < 4 or remainder)
    # Note: xmm0 currently holds the sum.
.scalar_loop:
    vmovsd  (%rdx), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0
    addq    $8, %rdx
    decq    %rdi
    jnz     .scalar_loop

.done:
    vsqrtsd %xmm0, %xmm0, %xmm0       # result = sqrt(sum)
    ret

    .size nrm2, .-nrm2
