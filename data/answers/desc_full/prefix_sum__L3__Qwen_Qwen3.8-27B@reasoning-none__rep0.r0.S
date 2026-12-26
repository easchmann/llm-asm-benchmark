    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V calling convention:
    # rdi = n
    # rsi = a
    # rdx = out
    # n >= 1, a and out do not overlap

    # We'll use a scalar approach with vectorized accumulation where possible.
    # However, prefix sum is inherently sequential, so we need to be careful.
    #
    # Strategy:
    # - If n is small, just do it scalar.
    # - We can use SIMD to accumulate a running sum across multiple elements,
    #   but prefix sum requires storing intermediate results.
    #
    # A practical approach: use AVX2 to process 8 longs at a time in a
    # "block" manner where within each block we compute partial prefix sums,
    # then adjust by adding the running sum from previous blocks.
    #
    # For a block of 8 elements: [x0, x1, x2, x3, x4, x5, x6, x7]
    # The prefix sums within the block are:
    #   p0 = x0
    #   p1 = x0+x1
    #   p2 = x0+x1+x2
    #   ...
    #   p7 = x0+x1+...+x7
    #
    # The total sum of the block is T = p7.
    # If the running sum before this block is S, then the actual prefix sums
    # stored should be: S+p0, S+p1, ..., S+p7.
    #
    # We can compute the prefix sums within a block using a series of shuffles
    # and adds. This is a well-known technique.
    #
    # For 8 elements in a ymm register (256 bits, 8 x 64-bit):
    # Let v = [x0, x1, x2, x3, x4, x5, x6, x7]
    #
    # Step 1: Add lane [x4..x7] to get partial sums for second half?
    # Actually, let's use the standard approach:
    #
    # v = [x0, x1, x2, x3, x4, x5, x6, x7]
    #
    # First, compute running sums within pairs:
    #   v1 = v + (v << 64 bits in some sense)
    #
    # More precisely:
    #   v1 = [x0, x0+x1, x2, x2+x3, x4, x4+x5, x6, x6+x7]
    #
    # Then:
    #   v2 = v1 + (v1 shifted by 128 bits)
    #   v2 = [x0, x0+x1, x2, x0+x1+x2+x3, x4, x4+x5, x6, x4+x5+x6+x7]
    #
    # Then:
    #   v3 = v2 + (v2 shifted by 256 bits? No, we need to be more careful)
    #
    # Let me reconsider. For 8 elements, we need 3 steps of doubling the span:
    #
    # v = [x0, x1, x2, x3, x4, x5, x6, x7]
    #
    # After step 1 (add adjacent, span 1 -> 2):
    #   tmp1 = v + (v << 8 bytes)  [shift left by 64 bits = 8 bytes]
    #   But we only want the "upper" half to be affected properly.
    #
    # Actually, let's use a cleaner method. We'll do it in three passes:
    #
    # Pass 1: compute prefix sums for groups of 2
    #   v0 = [x0, x1, x2, x3, x4, x5, x6, x7]
    #   v1 = v0 + (v0 with each 64-bit lane shifted left by 1 lane position)
    #   But this is tricky. Let's use explicit shuffles.
    #
    # Alternative: Use a simple but correct approach. For each block of 8:
    #   Load the 8 values
    #   Compute the prefix sums using a tree-like approach
    #
    # Here's a concrete plan for 8 elements in ymm:
    #   v = [x0, x1, x2, x3, x4, x5, x6, x7]
    #
    #   # Step 1: pair sums (span 2)
    #   v1 = v
    #   v1[1] += v1[0]  -> [x0, x0+x1, x2, x3, x4, x5, x6, x7]
    #   v1[3] += v1[2]  -> [x0, x0+x1, x2, x2+x3, x4, x5, x6, x7]
    #   v1[5] += v1[4]  -> [x0, x0+x1, x2, x2+x3, x4, x4+x5, x6, x7]
    #   v1[7] += v1[6]  -> [x0, x0+x1, x2, x2+x3, x4, x4+x5, x6, x6+x7]
    #
    #   # Step 2: quad sums (span 4)
    #   v2 = v1
    #   v2[2] += v2[0]  -> [x0, x0+x1, x0+x1+x2, x2+x3, ...]
    #   v2[3] += v2[1]  -> [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3, ...]
    #   v2[6] += v2[4]  -> [..., x4, x4+x5, x4+x5+x6, ...]
    #   v2[7] += v2[5]  -> [..., x4, x4+x5, x4+x5+x6, x4+x5+x6+x7]
    #
    #   # Step 3: oct sums (span 8)
    #   v3 = v2
    #   v3[4] += v3[0]  -> [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3, x0+x1+x2+x3+x4, ...]
    #   v3[5] += v3[1]
    #   v3[6] += v3[2]
    #   v3[7] += v3[3]
    #
    # This is getting complex. Let me just use a scalar loop for correctness
    # since prefix sum is inherently sequential and vectorization gains are
    # limited. But the problem says we MAY use SSE2/AVX/AVX2, not that we MUST.
    #
    # However, let me try a simpler vectorized approach for the inner loop.
    #
    # Actually, let's go with a scalar implementation first for correctness,
    # then optimize if needed. Given the constraints, a clean scalar loop
    # should be acceptable.

    # rdi = n, rsi = a, rdx = out
    # We'll use rbx as a running sum accumulator

    mov     rax, 0          # rax = running sum (initialized to 0)
    mov     rcx, rdi        # rcx = loop counter (n)

.loop:
    mov     r8, [rsi]       # r8 = a[i]
    add     rax, r8         # rax = running sum + a[i]
    mov     [rdx], rax      # out[i] = running sum
    add     rsi, 8          # a += 8
    add     rdx, 8          # out += 8
    dec     rcx             # i--
    jnz     .loop

    ret

    .size prefix_sum, .-prefix_sum
