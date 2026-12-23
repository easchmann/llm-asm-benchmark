    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Returns in xmm0

    # Save callee-saved registers we will use
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # n
    movq %rsi, %r13      # x

    # Initialize sum to 0.0
    xorps %xmm0, %xmm0

    # We'll process 8 doubles at a time (using AVX2 to load two YMM registers? No, let's use SSE2 with unrolling, or use AVX with 4 doubles per iteration)
    # Let's use a simple approach with SSE2, processing one double at a time for clarity, but that's slow.
    # Let's use AVX to process 4 doubles at a time.
    # Actually, let's use a scalar loop for simplicity and correctness, but we can unroll.
    # For simplicity and to ensure correctness, let's do a scalar loop.
    
    # Actually, let's do a proper unrolled loop with SSE2 processing 2 doubles at a time.
    # But even simpler: just do a scalar loop.
    
    # Let's do a scalar loop for correctness first, then optimize.
    
    movq $0, %r14       # index i = 0
    jmp 2f

1:
    # Load x[i]
    movsd (%r13, %r14, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r14
    cmpq %r12, %r14
    jl 1b

2:
    # Now xmm0 contains the sum of squares
    sqrtsd %xmm0, %xmm0

    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size nrm2, .-nrm2
