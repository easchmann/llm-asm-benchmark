    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n
    # rsi = pointer to x
    # returns result in xmm0

    # Handle small n case with simple loop
    # For larger n, we could vectorize, but let's keep it simple
    # Actually, let's do a straightforward scalar implementation first
    # Then consider vectorization

    # Since n is at least 1, we can start with that
    # Let's use a simple loop

    # First, let's handle the case where n is small (e.g., n < 4)
    # For simplicity, let's just do a scalar loop for now
    # But we should try to vectorize for performance

    # Let me think about this more carefully.
    # We need to compute sum(x[i]^2) and then take sqrt.
    
    # Let's use SSE2/AVX for vectorization.
    # For simplicity, let's process 4 doubles at a time with AVX (256-bit)
    
    # But first, let's handle the general case with a simple approach:
    # 1. If n < 4, do scalar
    # 2. Otherwise, do vectorized 4-wide, then handle remainder

    # Actually, let me just write a clean scalar version first,
    # then optimize with SIMD.

    # Scalar approach:
    # sum = 0.0
    # for i = 0 to n-1:
    #     sum += x[i] * x[i]
    # return sqrt(sum)

    # Let's use SSE2 for the scalar operations too for consistency
    # Or we can use FPU. Let's use SSE2.

    movq    %rdi, %rcx          # rcx = n (loop counter)
    movq    %rsi, %rax          # rax = pointer to x

    # Check if n is 0 (shouldn't happen per spec, but just in case)
    testq   %rcx, %rcx
    je      .Lnorm_done

    # Initialize sum to 0.0 in xmm0
    xorps   %xmm0, %xmm0

    # Main loop
.Lnorm_loop:
    # Load x[i]
    movsd   (%rax), %xmm1
    # Compute x[i]^2
    mulsd   %xmm1, %xmm1
    # Add to sum
    addsd   %xmm1, %xmm0
    # Increment pointer
    addq    $8, %rax
    # Decrement counter
    decq    %rcx
    jne     .Lnorm_loop

.Lnorm_done:
    # Compute sqrt
    sqrtsd  %xmm0, %xmm0

    ret

    .size nrm2, .-nrm2
