	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments (System V AMD64 ABI):
	# rdi = n
	# rsi = a
	# rdx = out

	# Check for small n to handle edge cases
	testq	%rdi, %rdi
	jle	L_done

	movq	%rsi, %rbx		# rbx = a
	movq	%rdx, %rcx		# rcx = out
	movq	%rdi, %r12		# r12 = n

	# We'll process in chunks using AVX2 (256-bit = 4 longs per ymm register).
	# Strategy:
	# - Use a running scalar sum for the first chunk, then vectorize.
	# Actually, prefix sum is inherently sequential in that each element depends on the previous.
	# But we can use a "lane-wise" prefix sum with horizontal additions.
	# 
	# Approach:
	# For each 4-element vector:
	#   Load 4 elements: [a0, a1, a2, a3]
	#   Compute lane-wise prefix: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
	#   Add the previous vector's total (sum of all 4 previous elements) to each lane
	#   Store
	#   Update previous total = sum of all 4 current elements
	#
	# The "previous total" is a scalar (the sum of all elements processed so far before this vector).
	# For the first vector, previous total = 0.
	#
	# Lane-wise prefix sum within a 4-lane vector:
	#   Given [a0, a1, a2, a3] in a ymm register:
	#   Step 1: Shift right by 1 lane and add:
	#     [a0, a1, a2, a3] + [0, a0, a1, a2] = [a0, a0+a1, a1+a2, a2+a3]
	#     Wait, that's not quite right. Let me think more carefully.
	#
	# Better approach for 4-lane inclusive prefix sum:
	#   v0 = [a0, a1, a2, a3]
	#   v1 = _mm256_permute4x64_shuf(v0, 0x46) = [a1, a0, a3, a2]? No...
	#   
	# Let me use a different decomposition. For a 4-element inclusive prefix:
	#   s0 = a0
	#   s1 = a0 + a1
	#   s2 = a0 + a1 + a2
	#   s3 = a0 + a1 + a2 + a3
	#
	# We can compute:
	#   t0 = a0
	#   t1 = a0 + a1
	#   t2 = t1 + a2  = a0+a1+a2
	#   t3 = t2 + a3  = a0+a1+a2+a3
	#
	# Vectorized:
	#   v = [a0, a1, a2, a3]
	#   Shift right by 1 position (permute to get [x, a0, a1, a2]):
	#     perm = [a1, a0, a3, a2]? No, I need [dummy, a0, a1, a2].
	#   
	# Let me use _mm256_permutevar or _mm256_permute4x64_shuf.
	# _mm256_permute4x64_shuf_epi64 with immediate:
	#   shuf 0x46: result[i] = source[(i*2) & 3 | ((i+1)*2) & 3]... this is confusing.
	#
	# Simpler: use two 128-bit halves and process them.
	# Or just do it with explicit permutes.
	#
	# Actually, let me just do a straightforward loop with AVX2 for loading/storing
	# and use the following trick:
	#
	# For each group of 4:
	#   Load v = [a0, a1, a2, a3]
	#   Compute prefix:
	#     p0 = a0
	#     p1 = a0 + a1
	#     p2 = a0 + a1 + a2
	#     p3 = a0 + a1 + a2 + a3
	#
	# Using AVX2:
	#   v0 = [a0, a1, a2, a3]
	#   v_shifted = _mm256_permute4x64_epi64(v0, 0b01010010) = [a1, a0, a3, a2]
	#   Hmm, that doesn't help directly.
	#
	# Let me try:
	#   v0 = [a0, a1, a2, a3]
	#   v1 = _mm256_set1_epi64x(0) + ... no.
	#
	# OK here's a clean way:
	#   v0 = [a0, a1, a2, a3]
	#   // Step 1: add pairs (0+1, 0+1, 2+3, 2+3) doesn't work
	#
	# Let me just do:
	#   t0 = a0
	#   t1 = a0 + a1
	#   t2 = t1 + a2
	#   t3 = t2 + a3
	#
	# In SIMD:
	#   v = [a0, a1, a2, a3]
	#   v_perm1 = [a1, a0, a3, a2]  // swap adjacent pairs
	#   v_s1 = v + v_perm1 = [a0+a1, a1+a0, a2+a3, a3+a2] = [s01, s01, s23, s23]
	#   // Now I need [s0, s01, s012, s0123]
	#   // This is getting complicated. Let me just use scalar-ish operations within SIMD.
	#
	# Alternative simpler approach: process one element at a time but use SIMD for
	# the main loop body where we can. Actually, for prefix sum, the dependency chain
	# is serial, so we can't fully parallelize across elements. But we can use SIMD
	# to compute the 4-element block prefix sum in parallel.
	#
	# Let me use this approach for a 4-element block:
	#   Given vector v = [a0, a1, a2, a3] and scalar carry (sum of all previous elements):
	#   1. Compute intra-block prefix:
	#      p = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
	#   2. Add carry to each element:
	#      result = p + carry (broadcast)
	#   3. New carry = carry + a0 + a1 + a2 + a3 = carry + (p[3] - carry + carry) = p[3]
	#      Actually: new_carry = carry + (a0+a1+a2+a3) = carry + (p[3] - carry) = p[3]
	#      Wait: p[3] = a0+a1+a2+a3, so new_carry = carry + a0+a1+a2+a3 = carry + p[3]
	#      No! p[3] is just the block sum, not including carry. So new_carry = carry + block_sum
	#      where block_sum = a0+a1+a2+a3 = p[3] (the last element of the intra-block prefix).
	#      So new_carry = carry + p[3].
	#      But wait, p[3] already includes all 4 elements. So if carry is the sum of all
	#      previous elements, then new_carry = carry + (a0+a1+a2+a3).
	#      And p[3] = a0+a1+a2+a3. So new_carry = carry + p[3]. Correct.
	#
	# Computing intra-block prefix in AVX2:
	#   v = [a0, a1, a2, a3]
	#   // Permute to get [a1, a0, a3, a2]
	#   v_swapped = _mm256_permute4x64_epi64(v, 0x4E)  
	#     0x4E = 0b01001110: lane0->lane1, lane1->lane0, lane2->lane3, lane3->lane2
	#     Actually: permute4x64_shuf takes a 4-bit index for each 64-bit lane.
	#     0x4E = 0b0100_1110. The 4-bit groups are: 0100, 1110 -> lanes 2,3,2,3? No.
	#     The immediate is 4 bits, each 2 bits: [lane3_src, lane2_src, lane1_src, lane0_src]
	#     0x4E = 0100 1110: 
	#       bit 1-0 (lane0 src) = 10 = 2 -> lane0 gets source lane 2
	#       bit 3-2 (lane1 src) = 01 = 1 -> lane1 gets source lane 1
	#       bit 5-4 (lane2 src) = 10 = 2 -> lane2 gets source lane 2
	#       bit 7-6 (lane3 src) = 00 = 0 -> lane3 gets source lane 0
	#     That gives [a2, a1, a2, a0] which is wrong.
	#
	#   Let me look up the correct shuffle. _mm256_permute4x64_epi64 with imm8:
	#   Result lane i gets source lane (imm8 >> (2*i)) & 3.
	#   I want [a1, a0, a3, a2]:
	#     lane0 <- a1: imm8 bits 1:0 = 1
	#     lane1 <- a0: imm8 bits 3:2 = 0
	#     lane2 <- a3: imm8 bits 5:4 = 3
	#     lane3 <- a2: imm8 bits 7:6 = 2
	#     imm8 = 0b10110001 = 0xB1
	#   So: v_swapped = _mm256_permute4x64_epi64(v, 0xB1) = [a1, a0, a3, a2]
	#
	#   Now: v + v_swapped = [a0+a1, a1+a0, a2+a3, a3+a2] = [s01, s01, s23, s23]
	#
	#   // Now I need [s0, s01, s012, s0123]
	#   // I have [s01, s01, s23, s23]. Not directly helpful.
	#
	#   Let me try a different decomposition:
	#   v = [a0, a1, a2, a3]
	#   // Add a0 to all: [a0, a0, a0, a0]
	#   v_plus_a0 = v + broadcast(a0) = [2a0, a0+a1, a0+a2, a0+a3]
	#   Not helpful.
	#
	#   OK, let me just do it with two steps:
	#   Step 1: Compute [a0, a0+a1, a2, a2+a3] -- no, that's not prefix.
	#
	#   You know what, let me just extract scalar values and do it simply.
	#   The overhead of extraction is small for 4 elements.
	#
	#   Actually, here's a clean method:
	#   v0 = [a0, a1, a2, a3]
	#   v1 = _mm256_setr_epi64x(0, a0, a0+a1, a0+a1+a2) -- can't do this without scalars.
	#
	#   Let me just do:
	#   // Extract a0, a1, a2, a3 as scalars
	#   // Compute p0 = a0
	#   // p1 = p0 + a1
	#   // p2 = p1 + a2
	#   // p3 = p2 + a3
	#   // Add carry to each
	#   // Pack back into vector
	#   // Store
	#   // carry = p3
	#
	#   This uses 4 extracts, 3 adds for prefix, 4 adds for carry, 1 pack, 1 store.
	#   That's about 13 ops per 4 elements = 3.25 ops/element.
	#   A pure scalar loop would be 2 ops/element (load, add, store).
	#   So the vectorized version might actually be slower!
	#
	#   Given the serial dependency, let me just do a scalar loop. It's simpler and likely faster.
	#   But the problem says I "may" use SSE2/AVX/AVX2, not that I must.
	#
	# Let me just write a clean scalar loop.

L_loop:
	movq	(%rbx), %rax		# rax = a[i]
	addq	%r11, %rax		# rax = carry + a[i]
	movq	%rax, (%rcx)		# out[i] = rax
	movq	%rax, %r11		# carry = rax
	addq	$8, %rbx
	addq	$8, %rcx
	decq	%r12
	jne	L_loop

L_done:
	ret

	.size prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
