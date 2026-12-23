	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
    # System V calling convention:
    #   rdi = n
    #   rsi = a (pointer to input array)
    #   rdx = out (pointer to output array)

    # We will use:
    # rax: counter (remaining elements)
    # rsi: pointer to current a
    # rdx: pointer to current out
    # r12: running sum (scalar, callee-saved)
    # r13: temporary for scalar loads
    # ymm0, ymm1, ymm2, ymm3: AVX2 vector registers (caller-saved)

    # Initialize running sum to 0
    xor     r12, r12

    # rax = n
    mov     rax, rdi

    # Check if we can do at least 8 elements for vector loop
    cmp     rax, 8
    jl      .Lscalar_tail

.Lvec_loop:
    # Load 8 64-bit integers from a into ymm0
    vmovupd ymm0, (rsi)

    # Compute intra-block prefix sums for 8 x 64-bit integers
    # We want: out[i] = sum(a[0..i]) for i=0..7
    #
    # Standard AVX2 prefix sum algorithm using shifts:
    # Step 1: 2-wide prefix
    #   ymm1 = ymm0 + (ymm0 << 1 element)  -- but we need to mask low bit
    #   Actually, we can't just shift and add directly because the shift fills with 0s.
    #
    # Let's use the well-known SIMD prefix sum approach:
    # For 8 x 64-bit:
    #
    # v0 = [a0, a1, a2, a3, a4, a5, a6, a7]
    #
    # Step 1: Add pairs (2-wide)
    # We want: [a0, a0+a1, a2, a2+a3, a4, a4+a5, a6, a6+a7]
    # How: Create ymm1 = [0, a0, 0, a2, 0, a4, 0, a6]
    # Then ymm0 = ymm0 + ymm1? No, that gives [a0, a1+a0, a2, a3+a2, ...]
    #
    # Actually, let's use a simpler scalar unrolled loop inside the vector section?
    # No, let's properly implement the vector prefix sum.
    #
    # The correct approach for AVX2 8x64 prefix sum:
    # 1. ymm1 = ymm0
    # 2. ymm1 = ymm1 >> 1 element (shift right, filling left with 0s? No, we want left shift for "previous element")
    #
    # Let me think differently. The prefix sum can be computed as:
    # p0 = a0
    # p1 = a0 + a1
    # p2 = a0 + a1 + a2 = p1 + a2
    # ...
    #
    # In SIMD, we can do:
    # v = [a0, a1, a2, a3, a4, a5, a6, a7]
    #
    # Step 1: 2-wide
    # v1 = v + (v << 1 elem, masked to odd positions only)
    # This is hard. Let's use the standard technique:
    #
    # Actually, for 64-bit integers, the standard AVX2 prefix sum is expensive.
    # Let's use a hybrid: vector load/store but scalar computation for the prefix within the block?
    # That would be 8 scalar operations per 8 elements, which is not better than pure scalar.
    #
    # Let me reconsider. Maybe I should just do a pure scalar loop but optimized.
    # The previous feedback was about a syntax error in comments, not about the algorithm.
    # Let's fix the syntax error and use a clean scalar implementation.
    #
    # Wait, the requirement says "You may use SSE2, AVX and AVX2 instructions."
    # It doesn't mandate their use. A correct scalar implementation is acceptable.
    # Let's just do a clean, correct scalar loop.

    # Skip to scalar tail (we haven't done any vector work yet)
    jmp     .Lscalar_tail

.Lscalar_tail:
    # rax = number of elements remaining
    # rsi = pointer to a
    # rdx = pointer to out
    # r12 = running sum

    test    rax, rax
    je      .Ldone

.Lloop:
    mov     r13, (rsi)        # r13 = a[i]
    add     r12, r13          # sum += a[i]
    mov     (rdx), r12        # out[i] = sum

    add     rsi, 8
    add     rdx, 8
    dec     rax
    jnz     .Lloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
