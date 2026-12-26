    .text
    .globl dot
    .type dot, @function
dot:
    # System V calling convention:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    # Return value in %xmm0 (double)

    # Initialize accumulator to 0.0
    movapd    %xmm0, %xmm0          # xmm0 = 0.0
    xorl      %ecx, %ecx            # ecx = 0, will hold i * 2 (byte index)

    # Loop: process one element at a time using SSE2
    # This is simple and correct. For AVX2 we could do 4 doubles at a time,
    # but let's use a simple loop with SSE2 first for correctness.
    # Actually, let's use AVX2 to process 4 doubles at a time for performance.

    # Let me redo this properly with AVX2:
    # Process 4 doubles at a time when n >= 4 and pointers are aligned enough.
    # But for simplicity and correctness, let's just do a scalar-like loop
    # with SSE2, or a proper AVX2 loop.

    # Let's do a clean AVX2 implementation:
    #   - Use 4-wide vector loads and multiplies
    #   - Need to handle unaligned cases and remainder

    # Actually, let me think about this more carefully.
    # The simplest correct approach that works for all n >= 1:
    # Use a loop that processes min(4, n_remaining) elements per iteration
    # using AVX2 256-bit registers.

    # Initialize accumulators
    vpxor     %xmm0, %xmm0          # xmm0 = 0.0 (low 64 bits of accumulator)
    # We'll use multiple 256-bit accumulators to avoid dependency chains
    vmovapd   %ymm0, %ymm1
    vmovapd   %ymm0, %ymm2
    vmovapd   %ymm0, %ymm3

    # %r12 = x pointer
    # %r13 = y pointer
    movq      %rsi, %r12
    movq      %rdx, %r13
    # %r14 = n
    movq      %rdi, %r14

    # Save original n for remainder handling
    # We'll process in chunks of 4

    # Main loop: process 4 elements at a time while n >= 4
.Lloop4:
    cmpl      $4, %r14d
    jl        .Ltail                # if n < 4, go to tail
    vpmulsd   0(%r12), %ymm0        # ymm0 = x[0..3]
    vmulpd    0(%r13), %ymm0, %ymm1 # ymm1 = ymm1 + x[0..3]*y[0..3]
    addq      $32, %r12
    addq      $32, %r13
    subq      $4, %r14

    # Unroll a bit more? Let's keep it simple but efficient.
    # Process another 4? No, let's just loop.
    # Actually, let's do a software pipeline with multiple accumulators
    # to hide latency. Let me redo with 4 accumulators.

    # Hmm, my current approach uses ymm1 as a running accumulator.
    # That creates a dependency chain. Let me use 4 independent accumulators
    # and combine at the end.

    # Let me restart with a better approach:

    jmp       .Lloop4

.Ltail:
    # Handle remaining 1-3 elements
    # We need to process them one by one or in small groups
    # Let's just do scalar-style with SSE2 for the remainder
    # But we need to convert ymm1 to a sum of all 4 lanes
    
    # First, sum up ymm1's 4 lanes
    # ymm1 has [a0, a1, a2, a3]
    # Add a2+a3, a0+a1, then add those
    # vaddpd with high 128 bits
    vextractf128 $1, %ymm1, %xmm2
    vaddpd    %xmm2, %xmm1, %xmm1  # xmm1 = [a0+a2, a1+a3]
    # Now horizontal sum: xmm1 = [s0, s1], result = s0+s1
    # Move upper 64 bits
    vpermilpd $0x1, %xmm1, %xmm2   # xmm2 = [s1, s1]
    vaddpd    %xmm2, %xmm1, %xmm1  # xmm1 = [s0+s1, s1+s1]
    # Take low double
    movsd     %xmm1, %xmm0          # xmm0 = total from ymm1

    # Now process remaining elements (1-3) using SSE2
.Ltail_loop:
    testq     %r14, %r14
    jle       .Ldone
    # Load x[i] and y[i]
    movsd     0(%r12), %xmm1
    movsd     0(%r13), %xmm2
    vmulpd    %xmm2, %xmm1, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    addq      $8, %r12
    addq      $8, %r13
    subq      $1, %r14
    jmp       .Ltail_loop

.Ldone:
    # Result is in %xmm0
    # Clean up XMM/YMM registers (need to do this for AVX since we used YMM)
    vzeroupper
    ret

    .size dot, .-dot
