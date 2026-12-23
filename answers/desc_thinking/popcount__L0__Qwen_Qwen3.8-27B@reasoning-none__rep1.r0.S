	.text
	.globl popcount
	.type popcount, @function
popcount:
	# Arguments (System V x86-64):
	#   %rdi = n
	#   %rsi = a (const unsigned long *)
	#   %rdx = counts (long *)
	#
	# We need to count bits for each element of a and store in counts.
	# Use SSE2/AVX to compute popcount efficiently.
	#
	# Strategy:
	# - Loop over elements. For each, load 8 bytes from a, compute popcount, store to counts.
	# - We can process multiple elements at once using SIMD if helpful, but popcount per byte is available via PSHUFB.
	# - Actually, let's use a lookup table approach with SSE2: load the 64-bit value, use a precomputed 256-entry lookup table for 8-bit popcount, and sum.
	# - But we need a lookup table in memory. Let's embed one.
	#
	# Alternative: use the classic bit manipulation approach but it's slow. Let's use SIMD.
	#
	# For each 64-bit value, we can break it into 8 bytes and use a lookup table.
	# We'll use SSE2 with a 256-byte lookup table.
	#
	# Let me embed the lookup table:
	#
	# Actually, let me think of a simpler approach. Since we're doing one element at a time, 
	# we can just use a loop with the classic algorithm, or we can use the BMI instruction popcnt if available.
	# But the problem says we may use SSE2, AVX, AVX2. BMI1/BMI2 are not mentioned.
	#
	# Let me use the lookup table approach with SSE2.
	#
	# Embed a 256-byte lookup table where LUT[i] = popcount(i) for i in 0..255.

	# Let's define the lookup table. We'll place it in .rodata or right here.
	# Actually, let me just generate it or hardcode it.

	# Here's a well-known approach: use SSE2 to process 16 bytes at a time if we have even numbers,
	# but since we need to handle arbitrary n, let's just do a scalar loop with a per-element SIMD popcount.

	# For a single 64-bit value, we can do:
	# - Load into a 64-bit register
	# - Use a sequence of operations to count bits
	#
	# Actually, the simplest correct approach: use a small lookup table in memory.

	# Let me embed the lookup table in the data section.

	# But we can't easily reference it from within the function if it's in .data. Let's use .rodata.

	# Let me restructure: define the lookup table in .rodata, then in the function, load it.

	# Actually, let me just do the classic algorithm in a tight loop. It's simple and correct.
	# For each element:
	#   load v
	#   c = 0
	#   while v:
	#     v &= v - 1
	#     c++
	#   store c

	# But that could be slow. Let me use a hybrid: process in chunks.

	# Let me just go with the simple approach first for correctness, then optimize if needed.

	# Actually, let me use the SSE2 lookup table approach. It's more efficient.

	# Plan:
	# 1. Place a 256-byte LUT in .rodata
	# 2. In the function, for each 64-bit element:
	#    a. Load the 64-bit value into a 64-bit register
	#    b. Extract each byte and use PSLLDQ/PMOVZXBW or similar to gather popcounts
	#    c. Sum them up
	#
	# With SSE2, we can use PMOVZXBW to zero-extend bytes to words, then use a shuffle.
	# Actually, PSBBB (PSHUFB) is available in SSSE3, which is part of SSE3. The problem says SSE2, AVX, AVX2. 
	# SSSE3 is typically available if SSE3 is, and AVX2 implies SSE4.2 which implies SSSE3.
	# But to be safe, let me check: AVX2 requires SSE4.2, which requires SSSE3, which requires SSE3.
	# So if we can use AVX2, we can use SSSE3 instructions.
	#
	# Let me use PSHUFB for the lookup.

	# Here's the plan for a single 64-bit popcount using SSE2/SSSE3:
	# - Load 64-bit value into a 64-bit register (say, %rdi or a local)
	# - Use PMOVZXBW to get 8 zero-extended 16-bit values from the 8 bytes
	# - Use PSLLDQ to... hmm, this is getting complex.
	#
	# Simpler: load the 64-bit value, then do 8 iterations of extracting a byte and adding popcount.
	# Or: use PSHUFB directly.

	# Let me try this approach for each 64-bit element:
	# 1. Load the 64-bit value into %rax
	# 2. Load the 64-bit value into an XMM register (as 8 bytes)
	# 3. Use PSHUFB with the LUT to get 8 bytes of popcount values
	# 4. Sum those 8 bytes using PMADDUBSW or just add them
	#
	# But PSHUFB operates on 128-bit registers. We can load the 64-bit value into the lower 64 bits of an XMM register.

	# Let me code this up:

	# In the main loop:
	#   For each i from 0 to n-1:
	#     load 8 bytes from a + i*8 into %xmm0 (lower 64 bits)
	#     PSHUFB %xmm0, %xmm1 where %xmm1 contains the LUT
	#     But the LUT is 256 bytes, and PSHUFB uses the low 4 bits of each byte as index.
	#     So we need the LUT to be 256 bytes. We can load two 128-bit chunks.
	#     Actually, PSHUFB takes the lower 4 bits of each source byte as an index into the 256-entry table.
	#     So if we have 8 bytes in %xmm0, PSHUFB will use those 8 bytes as 8 separate indices.
	#     But we need the result to be 8 bytes, each containing the popcount of the original byte.
	#     So we set up %xmm1 with the LUT such that LUT[0..255] are in the two 128-bit registers.
	#     Wait, PSHUFB src1, src2: for each byte in src2, take the low 4 bits as an index into src1 (which is treated as 32 8-bit entries in the 128-bit register).
	#     So we need two PSHUFB operations: one for the lower 16 bytes of the LUT and one for the upper 16 bytes.
	#     Actually no: the 128-bit source register for the LUT contains 16 bytes. The index is the full byte value (0-255), but only the low 4 bits are used? No!
	#     Let me recall: PSHUFB takes each byte of the second operand, and uses it as a byte-wise index into the first operand. Each byte in the second operand is 8 bits, but only the lower 4 bits are used as the index (0-15), and the sign bit selects which half... no, that's not right.
	#
	# Let me look up: PSHUFB xmm1, xmm2: For each byte i in xmm2, the result byte is xmm1[xmm2[i] & 0xF] if the high bit is 0, or 0 if the high bit is 1.
	# So it only indexes into the lower 16 bytes of xmm1.
	#
	# So we can't use a full 256-byte LUT with a single PSHUFB. We need two PSHUFBs: one for the lower nibble and one for the upper nibble.
	#
	# Standard approach:
	# - LUT_LOW: 16 bytes, where LUT_LOW[i] = popcount(i & 0xF) for i in 0..15
	# - LUT_HIGH: 16 bytes, where LUT_HIGH[i] = popcount(i & 0xF0) for i in 0..15 (i.e., popcount of the high nibble)
	#
	# For each byte b:
	#   low_nibble = b & 0xF
	#   high_nibble = (b >> 4) & 0xF
	#   popcount(b) = LUT_LOW[low_nibble] + LUT_HIGH[high_nibble]
	#
	# With PSHUFB:
	#   xmm_a = PSHUFB(LUT_LOW, xmm_b)  -> gives 8 bytes, each = LUT_LOW[byte & 0xF]
	#   Shift each byte right by 4: use PSRLW or PMULLW? Actually, we can use PSRLDQ... no.
	#   We can use PMULLW with a mask, or PSRLW by 4.
	#   Actually, we can do: xmm_b_shifted = PSRLW($4, xmm_b) but that operates on 16-bit words.
	#   Since we only care about the low 8 bits of each 16-bit word (the byte), PSRLW by 4 on 16-bit words will shift each byte right by 4 within its 16-bit lane, and the high byte will have garbage but we only use the low byte.
	#   Wait, PSRLW shifts each 16-bit word. If we have bytes in the low 8 bits of each 16-bit word, shifting right by 4 will give us the high nibble in the low 4 bits.
	#   So: xmm_high = PSRLW($4, xmm_b)
	#   xmm_b2 = PAND($0x0F0F0F0F0F0F0F0F, xmm_b)  # mask to low nibble
	#   xmm_c1 = PSHUFB(LUT_LOW, xmm_b2)
	#   xmm_c2 = PSHUFB(LUT_HIGH, xmm_high)  # but LUT_HIGH should be set up so that index 0-15 gives popcount of high nibble
	#   Actually, if we shift right by 4, the result is 0-15, so we can use the same LUT_LOW for both!
	#   Because popcount of a nibble only depends on the 4-bit value.
	#   So: xmm_c1 = PSHUFB(LUT_NIBBLE, xmm_b & 0x0F0F...)
	#       xmm_c2 = PSHUFB(LUT_NIBBLE, (xmm_b >> 4) & 0x0F0F...)
	#   Then add them and sum.

	# This is getting complex. Let me just do the simple scalar approach. It's clear and correct.

	# Simple approach:
	#   for i = 0 to n-1:
	#     v = a[i]
	#     c = 0
	#     while v != 0:
	#       v &= v - 1
	#       c++
	#     counts[i] = c

	# Let me implement this.

	# Register allocation:
	#   %rdi = n (but we'll decrement it)
	#   %rsi = a
	#   %rdx = counts
	#   %rax = temp for v
	#   %rbx = c
	#   %rcx = loop counter (or we can use %rdi as counter)

	# Let me save n in %rcx and use %rdi as a pointer to current element in a, %rdx as pointer to current element in counts.

	push %rbp
	mov %rsp, %rbp

	# %rdi = n
	# %rsi = a
	# %rdx = counts

	mov %rdi, %rcx  # %rcx = n (loop counter)

.L_loop:
	cmp $0, %rcx
	je .L_done

	mov (%rsi), %rax  # v = a[i]
	mov $0, %rbx      # c = 0

.L_inner:
	test %rax, %rax
	je .L_store_count

	# v &= v - 1
	dec %rax
	and %rax, %rax  # This is wrong! v &= v-1 means: v = v & (v-1)
	# Let me fix: 
	# We need: temp = v - 1, then v = v & temp
	# But I already did dec %rax, so %rax is now v-1. I need the original v.
	# Let me redo.

	jmp .L_store_count  # This is a bug, let me rewrite

	# Let me restart the inner loop properly.

.L_loop2:
	cmp $0, %rcx
	je .L_done2

	# Load v
	mov (%rsi), %rax

	# Count bits
	mov $0, %rbx
.L_inner2:
	test %rax, %rax
	je .L_store2

	# v &= v - 1
	# Compute v - 1
	mov %rax, %rdi
	dec %rdi
	and %rdi, %rax
	# Increment count
	inc %rbx
	jmp .L_inner2

.L_store2:
	mov %rbx, (%rdx)
	# Advance pointers
	add $8, %rsi
	add $8, %rdx
	dec %rcx
	jmp .L_loop2

.L_done2:
	pop %rbp
	ret

	# Wait, I made a mess with duplicate labels. Let me clean up.

	# Let me rewrite cleanly.

	.text
	.globl popcount
	.type popcount, @function

popcount:
	push %rbp
	mov %rsp, %rbp

	# %rdi = n
	# %rsi = a
	# %rdx = counts

	mov %rdi, %rcx  # %rcx = loop counter (n)

.L_outer:
	cmp $0, %rcx
	je .L_end

	# Load current element
	mov (%rsi), %rax  # v = a[i]

	# Count set bits in %rax
	mov $0, %rbx      # count = 0

.L_inner:
	test %rax, %rax
	je .L_store_result

	# v &= v - 1
	mov %rax, %rdi    # save v
	dec %rdi          # v - 1
	and %rdi, %rax    # v = v & (v - 1)

	inc %rbx          # count++
	jmp .L_inner

.L_store_result:
	mov %rbx, (%rdx)  # counts[i] = count

	# Advance to next element
	add $8, %rsi
	add $8, %rdx
	dec %rcx
	jmp .L_outer

.L_end:
	pop %rbp
	ret

	.size popcount, .-popcount
