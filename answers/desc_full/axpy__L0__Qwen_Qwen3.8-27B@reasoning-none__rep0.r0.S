# axpy: y[i] = a * x[i] + y[i] for i in 0..n-1
# System V x86-64 calling convention:
#   %rdi = n (long)
#   %rsi = a (double, passed in xmm0)
#   %rdx = x (const double*)
#   %rcx = y (double*)
#
# We use SSE2 (and optionally AVX/AVX2 via runtime detection would be complex,
# so we'll stick with SSE2 which is universally available and handles doubles well).
#
# Strategy:
# - Load 'a' from xmm0 into a register
# - Loop through elements using vector loads/stores where possible
# - Handle remainder with scalar operations

    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = n
    # %rsi = a (in xmm0)
    # %rdx = x
    # %rcx = y

    # Move arguments to more convenient registers
    movq    %rdi, %r12      # r12 = n
    movq    %rdx, %r13      # r13 = x
    movq    %rcx, %r14      # r14 = y

    # Save 'a' from xmm0 to a scalar register
    # We'll use xmm0 for 'a' throughout, but let's also keep it safe
    # Actually, let's copy a to a dedicated register
    # In SSE, we can move between xmm registers
    # Let's use xmm15 or just keep a in a dedicated spot

    # Store a in xmm0 (it's already there from the caller)
    # But we need to preserve it. Let's just use xmm0 as 'a'.

    # If n is small, just do scalar
    cmpq    $1, %r12
    jle     .done

    # We'll process in chunks. SSE2 can handle 4 doubles at a time (256 bits with AVX2, 128 bits with SSE2).
    # With SSE2, we can load 2 doubles at a time. Let's use a simple approach:
    # Process 4 doubles at a time using two SSE loads (or one AVX load if available).
    # To keep it portable and simple, let's use SSE2 with 2 doubles per iteration.
    #
    # Actually, let's use a cleaner approach:
    # Use SSE2 to process 2 doubles at a time.
    # For the remaining elements, use scalar.

    # Let's use a different strategy for better performance:
    # Process 4 doubles at a time using AVX if available, otherwise 2 with SSE2.
    # Since we can't do runtime CPU feature detection easily in assembly,
    # let's just use SSE2 for portability.

    # Process in chunks of 2 doubles using SSE2
    # Each iteration handles 2 elements

    # r15 will be our loop counter (number of elements remaining)
    movq    %r12, %r15      # r15 = n

.L_loop_start:
    cmpq    $2, %r15
    jl      .L_scalar_done  # if less than 2 elements left, go to scalar handling

    # Load 2 doubles from x: x[r13], x[r13+8]
    # r13 points to current x position
    # r14 points to current y position

    movapd  (%r13), %xmm1       # xmm1 = x[0], x[1]
    addq    $16, %r13            # advance x by 2 doubles (16 bytes)

    # Load 2 doubles from y: y[0], y[1]
    movapd  (%r14), %xmm2       # xmm2 = y[0], y[1]
    addq    $16, %r14            # advance y by 2 doubles (16 bytes)

    # Compute a * x[i] + y[i]
    # xmm0 contains 'a'
    mulsd   %xmm0, %xmm1         # Not quite - mulsd multiplies one double
    # We need to multiply both elements of xmm1 by a
    # In SSE2, we can broadcast a to both lanes
    # Or we can use: movhlps or just do two mulsd

    # Better: broadcast a to a vector register
    # Let's use a dedicated approach:
    # Create a vector with a in both double lanes
    # We can use: movsd to load a scalar, then shufpd to duplicate
    # Or simpler: since xmm0 has 'a' as a scalar in the low 64 bits,
    # we can do:
    #   movapd %xmm0, %xmm3  (xmm3 = a, a) - no, xmm0 only has a in low 64
    #
    # Let's use:
    #   movhpd to get high 64 bits? No.
    #
    # Simpler approach: just do two scalar multiplies and adds, or use
    # the fact that we can broadcast.
    #
    # Use:
    #   movapd %xmm0, %xmm3
    #   unpcklpd %xmm3, %xmm3  -- no, that unpacks low with low
    #
    # Correct broadcast:
    #   movhpd %xmm0, %xmm3  -- high 64 of xmm0 (which is 0) into xmm3? No.
    #
    # Let me think. xmm0 contains 'a' in the low 64 bits (bits 0-63), and the high 64 bits (bits 64-127) are undefined/zero depending on how it was loaded.
    #
    # To broadcast a to both double lanes:
    #   movapd  %xmm0, %xmm3      # xmm3 = [a, ?]
    #   shufpd  $0, %xmm3, %xmm3  # xmm3 = [a, a, a, a]? No, shufpd with 0 gives [elem0, elem0, elem1, elem1]
    #   Actually shufpd $0 means: take element 0 for both output elements in each 128-bit word
    #   So shufpd $0, %xmm3, %xmm3 gives [a, a] in both halves? Let me recall:
    #   shufpd $imm8, src, dst:
    #     bit 0-1: select which source element goes to dst element 0
    #     bit 2-3: select which source element goes to dst element 1
    #     bit 4-5: select which source element goes to dst element 2
    #     bit 6-7: select which source element goes to dst element 3
    #   For $0: all bits are 0, so all elements come from element 0.
    #   So shufpd $0, %xmm3, %xmm3 => [elem0, elem0, elem0, elem0] = [a, a, a, a]
    #   But we only care about the low 128 bits, which would be [a, a]. 

    movapd  %xmm0, %xmm3
    shufpd  $0, %xmm3, %xmm3     # xmm3 = [a, a]

    mulpd   %xmm3, %xmm1         # xmm1 = a * x[0], a * x[1]
    addpd   %xmm2, %xmm1         # xmm1 = a * x[0] + y[0], a * x[1] + y[1]

    # Store result back to y
    movapd  %xmm1, (-16)(%r14)   # store back since we already advanced r14

    # Update remaining count
    subq    $2, %r15
    jmp     .L_loop_start

.L_scalar_done:
    # Handle remaining 0 or 1 element(s)
    cmpq    $1, %r15
    jne     .L_cleanup            # if 0 remaining, done
    # if 1 remaining
    movsd   (%r13), %xmm1         # xmm1 = x[i]
    addq    $8, %r13
    mulsd   %xmm0, %xmm1         # xmm1 = a * x[i]
    movsd   (%r14), %xmm2         # xmm2 = y[i]
    addsd   %xmm2, %xmm1         # xmm1 = a * x[i] + y[i]
    movsd   %xmm1, (%r14)         # store back
    addq    $8, %r14

.L_cleanup:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size axpy, .-axpy
