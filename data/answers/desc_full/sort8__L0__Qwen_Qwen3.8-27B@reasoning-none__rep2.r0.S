	.text
	.globl sort8
	.type sort8, @function

sort8:
	# Arguments: %rdi = n, %rsi = a
	# We need to process n/8 groups of 8 longs each.
	# n is a positive multiple of 8.
	
	movq %rsi, %rax       # rax = base pointer a
	movq %rdi, %rcx       # rcx = n
	shrq $3, %rcx         # rcx = n / 8 = number of groups

	# Loop over groups
.Louter:
	testq %rcx, %rcx
	je .Ldone
	decq %rcx

	movq %rax, %r8        # r8 = v = a + g (current group pointer)

	# Load 8 longs from v into SSE2/AVX registers.
	# We'll use AVX (256-bit) to load two doubles at a time, or use SSE2.
	# Actually, let's use SSE2 with 128-bit loads. Each load gets 2 longs.
	# We need 4 loads to get 8 longs.
	# Let's use %xmm0-%xmm3 for the 8 longs.
	# Each xmm holds 2 longs.
	
	# v[0], v[1] -> %xmm0
	movdqu 0(%r8), %xmm0
	# v[2], v[3] -> %xmm1
	movdqu 16(%r8), %xmm1
	# v[4], v[5] -> %xmm2
	movdqu 32(%r8), %xmm2
	# v[6], v[7] -> %xmm3
	movdqu 48(%r8), %xmm3

	# Now we need to perform 19 compare-and-swap operations.
	# NET array:
	# 0:  {0, 1}
	# 1:  {2, 3}
	# 2:  {4, 5}
	# 3:  {6, 7}
	# 4:  {0, 2}
	# 5:  {1, 3}
	# 6:  {4, 6}
	# 7:  {5, 7}
	# 8:  {1, 2}
	# 9:  {5, 6}
	# 10: {0, 4}
	# 11: {3, 7}
	# 12: {1, 5}
	# 13: {2, 6}
	# 14: {1, 4}
	# 15: {3, 6}
	# 16: {2, 4}
	# 17: {3, 5}
	# 18: {3, 4}

	# Let's think about how to map these to our xmm registers.
	# %xmm0: indices 0, 1
	# %xmm1: indices 2, 3
	# %xmm2: indices 4, 5
	# %xmm3: indices 6, 7

	# For operations where both indices are in the same xmm register,
	# we can use pcmpgtq and pmovmskb or similar, or we can unpack.
	# Actually, for within-register operations, we need to compare the two
	# 64-bit values within a 128-bit register and swap them if needed.
	# We can use pmaxsq (if SSE4.2) or do it manually.
	
	# Let's use a helper approach. For each pair, we'll handle it.
	# Since we can't use complex macros easily in .S, let's write each step.
	
	# Helper: compare and swap two 64-bit values in an xmm register.
	# If we have two 64-bit values in %xmm0, we want to ensure low <= high.
	# We can extract them, compare, and repack.
	# Or we can use: 
	#   movq %xmm0, %rax   (low 64 bits)
	#   pextrq $1, %xmm0, %rbx (high 64 bits) -- but pextrq to memory only in older SSE
	# Actually, in SSE2, pextrq extracts to a 32-bit register. In SSE4.1+, it can go to 64-bit.
	# Let's assume SSE4.2 is available (it's common). But to be safe, let's use a more compatible approach.
	
	# Alternative approach: Use pmovmskbq (SSE4.1) or do manual extraction.
	# Let's use a temporary register approach.
	
	# Actually, let me reconsider. We can use the following technique for within-register swap:
	# Given %xmm0 with values [lo, hi] (lo is at bytes 0-7, hi is at bytes 8-15):
	# We want to swap if lo > hi.
	# Step 1: Compare lo and hi. 
	# We can unpack the high 64 bits to the low position.
	# Let me just do it with scalar registers for clarity, since we only have 8 values and 19 ops.
	
	# Let's store the 8 values in scalar registers for the sort network.
	# This might be simpler and correct.
	
	movq %xmm0, %rax      # rax = v[0]
	pextrq $1, %xmm0, %rbx # rbx = v[1] -- wait, pextrq $1 extracts the second 64-bit word
	# Actually, in AT&T syntax with SSE2:
	# pextrq $imm8, %xmm, %reg128 extracts the 64-bit value at index imm8.
	# But the destination in SSE2 is a 32-bit GPR. In SSE4.1+, it can be 64-bit GPR.
	# Let's use movq to extract low, and for high, we can shift or use another method.
	
	# Let's just use memory or a simpler extraction.
	# Actually, let me just load each long individually from memory. It's simpler.
	
	# Reload from memory into scalar registers:
	movq 0(%r8), %r9       # r9 = v[0]
	movq 8(%r8), %r10      # r10 = v[1]
	movq 16(%r8), %r11     # r11 = v[2]
	movq 24(%r8), %r12     # r12 = v[3]
	movq 32(%r8), %r13     # r13 = v[4]
	movq 40(%r8), %r14     # r14 = v[5]
	movq 48(%r8), %r15     # r15 = v[6]
	movq 56(%r8), %rbp     # rbp = v[7] -- wait, rbp is typically frame pointer. Let's use r15 and rbx.
	
	# Let me redo the register allocation to avoid conflicts:
	# r9 = v[0], r10 = v[1], r11 = v[2], r12 = v[3]
	# r13 = v[4], r14 = v[5], r15 = v[6], r8 = v[7] -- but r8 is our base pointer!
	# Let's save the base pointer elsewhere or use different registers.
	
	# Let me use:
	# r9 = v[0], r10 = v[1], r11 = v[2], r12 = v[3]
	# r13 = v[4], r14 = v[5], r15 = v[6], rbx = v[7]
	
	movq 0(%r8), %r9
	movq 8(%r8), %r10
	movq 16(%r8), %r11
	movq 24(%r8), %r12
	movq 32(%r8), %r13
	movq 40(%r8), %r14
	movq 48(%r8), %r15
	movq 56(%r8), %rbx

	# Now perform the 19 compare-and-swap operations.
	# For each (i, j), if reg[i] > reg[j], swap them.
	
	# 0: {0, 1} -> r9, r10
	cmpq %r10, %r9
	jbe .Lcs0_done
	xchgq %r9, %r10
.Lcs0_done:

	# 1: {2, 3} -> r11, r12
	cmpq %r12, %r11
	jbe .Lcs1_done
	xchgq %r11, %r12
.Lcs1_done:

	# 2: {4, 5} -> r13, r14
	cmpq %r14, %r13
	jbe .Lcs2_done
	xchgq %r13, %r14
.Lcs2_done:

	# 3: {6, 7} -> r15, rbx
	cmpq %rbx, %r15
	jbe .Lcs3_done
	xchgq %r15, %rbx
.Lcs3_done:

	# 4: {0, 2} -> r9, r11
	cmpq %r11, %r9
	jbe .Lcs4_done
	xchgq %r9, %r11
.Lcs4_done:

	# 5: {1, 3} -> r10, r12
	cmpq %r12, %r10
	jbe .Lcs5_done
	xchgq %r10, %r12
.Lcs5_done:

	# 6: {4, 6} -> r13, r15
	cmpq %r15, %r13
	jbe .Lcs6_done
	xchgq %r13, %r15
.Lcs6_done:

	# 7: {5, 7} -> r14, rbx
	cmpq %rbx, %r14
	jbe .Lcs7_done
	xchgq %r14, %rbx
.Lcs7_done:

	# 8: {1, 2} -> r10, r11
	cmpq %r11, %r10
	jbe .Lcs8_done
	xchgq %r10, %r11
.Lcs8_done:

	# 9: {5, 6} -> r14, r15
	cmpq %r15, %r14
	jbe .Lcs9_done
	xchgq %r14, %r15
.Lcs9_done:

	# 10: {0, 4} -> r9, r13
	cmpq %r13, %r9
	jbe .Lcs10_done
	xchgq %r9, %r13
.Lcs10_done:

	# 11: {3, 7} -> r12, rbx
	cmpq %rbx, %r12
	jbe .Lcs11_done
	xchgq %r12, %rbx
.Lcs11_done:

	# 12: {1, 5} -> r10, r14
	cmpq %r14, %r10
	jbe .Lcs12_done
	xchgq %r10, %r14
.Lcs12_done:

	# 13: {2, 6} -> r11, r15
	cmpq %r15, %r11
	jbe .Lcs13_done
	xchgq %r11, %r15
.Lcs13_done:

	# 14: {1, 4} -> r10, r13
	cmpq %r13, %r10
	jbe .Lcs14_done
	xchgq %r10, %r13
.Lcs14_done:

	# 15: {3, 6} -> r12, r15
	cmpq %r15, %r12
	jbe .Lcs15_done
	xchgq %r12, %r15
.Lcs15_done:

	# 16: {2, 4} -> r11, r13
	cmpq %r13, %r11
	jbe .Lcs16_done
	xchgq %r11, %r13
.Lcs16_done:

	# 17: {3, 5} -> r12, r14
	cmpq %r14, %r12
	jbe .Lcs17_done
	xchgq %r12, %r14
.Lcs17_done:

	# 18: {3, 4} -> r12, r13
	cmpq %r13, %r12
	jbe .Lcs18_done
	xchgq %r12, %r13
.Lcs18_done:

	# Store back:
	movq %r9, 0(%r8)
	movq %r10, 8(%r8)
	movq %r11, 16(%r8)
	movq %r12, 24(%r8)
	movq %r13, 32(%r8)
	movq %r14, 40(%r8)
	movq %r15, 48(%r8)
	movq %rbx, 56(%r8)

	# Advance to next group
	addq $64, %rax         # 8 * 8 bytes = 64 bytes

	jmp .Louter

.Ldone:
	ret
	.size sort8, .-sort8
