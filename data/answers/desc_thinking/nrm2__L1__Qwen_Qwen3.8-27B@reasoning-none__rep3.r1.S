    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n (long, count)
    # rsi = x (const double *)
    # Returns double in xmm0

    # Check if n == 0 (though spec says n >= 1, handle just in case)
    testq %rdi, %rdi
    je  .done

    # Initialize sum to 0 in xmm0
    # We'll accumulate using SSE2 vector operations for speed.
    # Use two accumulators to avoid dependencies? For simplicity, one is fine.
    xorpd %xmm0, %xmm0      # xmm0 = 0.0 + 0.0i (both lanes zero)

    # Set up pointers and count
    movq %rsi, %rax         # rax = current pointer to x
    movq %rdi, %rcx         # rcx = remaining count

    # Main loop: process 4 doubles at a time using AVX (if aligned or unaligned)
    # Actually, let's use AVX (256-bit) for 4 doubles at a time.
    # AVX allows 4 doubles per register.
    # We need to check for alignment? AVX works on unaligned loads (vmovupd).
    # Let's process 4 at a time while we have at least 4 elements.

    # Check for 4-at-a-time loop
    cmpq $4, %rcx
    jl  .tail

.L_avx_loop:
    # Load 4 doubles from rax into ymm0
    # Use vmovupd (unaligned load) to be safe
    vmovupd %ymm0, (%rax)
    
    # Square each element
    vmulpd %ymm0, %ymm0, %ymm0
    
    # Add to accumulator
    # We need a separate accumulator register
    # Let's use ymm1 as accumulator
    # Initialize ymm1 to 0 before loop if not done
    # Actually, we should initialize ymm1 to 0 at start
    
    # For now, add to ymm0? No, we need accumulator.
    # Let's restructure: use ymm1 as accumulator
    # We didn't initialize ymm1 yet. Let's do that before the loop.
    
    # This is getting complicated. Let's use a simpler approach:
    # Use 256-bit operations with a proper accumulator.
    
    # Revised plan:
    # 1. Initialize ymm0 to 0 (sum)
    # 2. Loop: load 4, square, add to ymm0
    # 3. After loop, sum the 4 elements of ymm0
    # 4. Take sqrt
    
    # Let's restart with this cleaner approach.
    
    .size nrm2, .-nrm2
    # The above .size is wrong, it should be at the end.
    
    # Let me rewrite the entire function cleanly.
    
    # Scratch: I'll just write a correct simple scalar version to ensure correctness,
    # then optimize if needed. But the requirements allow SSE2/AVX.
    
    # Correct scalar version:
    # xorpd %xmm0, %xmm0
    # loop:
    #   movsd (%rax), %xmm1
    #   mulsd %xmm1, %xmm1
    #   addsd %xmm1, %xmm0
    #   addq $8, %rax
    #   decq %rcx
    #   jnz loop
    # sqrtpd %xmm0, %xmm0
    # ret
    
    # This is correct and simple. Let's use this.

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Returns double in xmm0

    testq %rdi, %rdi
    je  .done

    xorpd %xmm0, %xmm0      # sum = 0.0
    movq %rsi, %rax         # rax = pointer
    movq %rdi, %rcx         # rcx = count

.L_scalar_loop:
    movsd (%rax), %xmm1     # load x[i]
    mulsd %xmm1, %xmm1      # x[i] * x[i]
    addsd %xmm1, %xmm0      # sum += x[i]*x[i]
    addq $8, %rax           # next element
    decq %rcx
    jnz .L_scalar_loop

.L_sqrt:
    sqrtpd %xmm0, %xmm0     # sqrt(sum)
    ret

.done:
    xorpd %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
