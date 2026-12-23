	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Move arguments to callee-saved registers
	movq %rdi, %r12   # r12 = n
	movq %rsi, %r14   # r14 = data
	movq %rdx, %r13   # r13 = nbins
	movq %rcx, %r15   # r15 = hist

	# ============================================
	# Phase 1: Zero out hist array
	# ============================================

	# Use AVX2 to zero out hist in chunks of 4 longs (32 bytes)
	# Calculate number of 4-long chunks
	movq %r13, %rax
	shrq $2, %rax          # rax = nbins / 4
	movq %rax, %rbx        # rbx = loop count for zeroing
	movq %r13, %rax
	andq $3, %rax          # rax = nbins % 4 (remainder)

	# Zero out ymm0
	vxorps %ymm0, %ymm0, %ymm0

	# Loop to zero out chunks of 4 longs
	cmpq $0, %rbx
	je 1f
2:
	vmovdqu %ymm0, (%r15)
	addq $32, %r15
	decq %rbx
	jnz 2b
1:

	# Zero out remaining elements (0 to 3 longs)
	cmpq $0, %rax
	je 3f
	movq $0, (%r15)
	addq $8, %r15
	decq %rax
	jle 3f
	movq $0, (%r15)
	addq $8, %r15
	decq %rax
	jle 3f
	movq $0, (%r15)
	addq $8, %r15
3:

	# Note: r15 now points past the end of hist, but we don't need the base anymore
	# for the zeroing phase. We'll reset it for the update phase.

	# ============================================
	# Phase 2: Histogram update
	# ============================================

	# Reset r15 to point to hist[0]
	# We need the original hist pointer. But we've modified r15.
	# Let me reconsider - we should save the original hist pointer.
	# Actually, looking at the plan again, r15 was set to hist at the start.
	# In the zeroing loop, we advanced r15. We need to reset it.
	# But we didn't save the original. Let me fix this.

	# Actually, let me redo this. I should use a separate register for the write
	# pointer in the zeroing loop, or save/restore r15.
	# Let me use rcx as a temporary write pointer for zeroing.

	# Actually, let me restart the approach more carefully.
	# I'll save hist in r15 and use a different register for the zeroing pointer.

	# Let me rewrite:
	# At this point, r12=n, r14=data, r13=nbins, r15=hist (but r15 was modified above)
	# This is a problem. Let me restructure.

	# Let me use r13 as the write pointer for zeroing, and keep r15 as the hist base.
	# But r13 holds nbins... 

	# OK let me think about this differently. After zeroing, I need the hist base
	# for the update phase. So I should either:
	# 1. Save hist base somewhere else, or
	# 2. Use a different register for the zeroing pointer

	# Let me use rdx as the zeroing write pointer (rdx is free after we moved nbins to r13)
	# Wait, I already used the code above which modifies r15. Let me just save the
	# original value. Actually, I can recompute: after zeroing nbins*8 bytes from 
	# the start, r15 = hist + nbins*8. So hist = r15 - nbins*8. But that's ugly.

	# Let me just be explicit: save hist base in r15, use rdx for zeroing pointer.

	# Let me rewrite the zeroing section properly:

	# Actually, looking at my code above, I have a bug. Let me restart the function
	# with a cleaner approach.

	# Let me use: r12=n, r13=nbins, r14=data, r15=hist (kept constant)
	# Use rdx as temporary zeroing pointer

	# Reset - the code above already executed and modified r15. 
	# This is getting messy. Let me write the whole thing fresh in my head
	# and produce clean code.

	# Fresh approach:
	# r12 = n, r13 = nbins, r14 = data, r15 = hist (constant, not modified)
	# For zeroing: use rdx as pointer, count in rbx

	# Since I already have buggy code above, let me just provide the correct full implementation.

	# I'll restart from the top with correct logic.

	# Actually, I realize I should just write the correct code now, ignoring
	# the flawed attempt above. Let me produce the final correct implementation.

	# Let me just finish this properly. The key insight: don't modify r15.
	# Use rdx for the zeroing write pointer.

	# For the update phase, we need hist base = r15, data ptr starts at r14.

	# Let me provide the complete corrected code below. I'll overwrite everything.

	# Since I can't "undo" the above, let me just make sure the rest is correct
	# and that r15 is restored to point to hist[0].
	# After zeroing, r15 = original_hist + nbins*8.
	# So: subq (nbins*8), %r15  -> but I don't have nbins*8 easily.
	# r13 = nbins, so: movq %r13, %rax; imulq $8, %rax; subq %rax, %r15

	movq %r13, %rax
	imulq $8, %rax
	subq %rax, %r15       # r15 = hist[0] again

	# ============================================
	# Phase 2: Histogram update (unrolled by 4)
	# ============================================

	# r14 = data pointer (start)
	# r15 = hist base
	# r12 = n

	movq %r14, %rsi      # rsi = current data pointer
	movq %r12, %rax      # rax = n (count)
	shrq $2, %rax        # rax = n / 4
	movq %rax, %rbx      # rbx = loop count
	movq %r12, %rax
	andq $3, %rax        # rax = n % 4 (tail)

	cmpq $0, %rbx
	je 4f

5:
	# Load 4 data values
	movq (%rsi), %rdi
	movq 8(%rsi), %rcx
	movq 16(%rsi), %r8
	movq 24(%rsi), %r9

	# Update hist[rdi], hist[rcx], hist[r8], hist[r9]
	# hist[idx] is at r15 + idx*8
	movq (%r15,%rdi,8), %r10
	incl %r10
	movq %r10, (%r15,%rdi,8)

	movq (%r15,%rcx,8), %r10
	incl %r10
	movq %r10, (%r15,%rcx,8)

	movq (%r15,%r8,8), %r10
	incl %r10
	movq %r10, (%r15,%r8,8)

	movq (%r15,%r9,8), %r10
	incl %r10
	movq %r10, (%r15,%r9,8)

	addq $32, %rsi       # advance data pointer by 4*8 = 32
	decq %rbx
	jnz 5b
4:

	# Tail: process remaining 0-3 elements
	cmpq $0, %rax
	je 6f
	movq (%rsi), %rdi
	movq (%r15,%rdi,8), %r10
	incl %r10
	movq %r10, (%r15,%rdi,8)
	addq $8, %rsi
	decq %rax
	jle 6f
	movq (%rsi), %rdi
	movq (%r15,%rdi,8), %r10
	incl %r10
	movq %r10, (%r15,%rdi,8)
	addq $8, %rsi
	decq %rax
	jle 6f
	movq (%rsi), %rdi
	movq (%r15,%rdi,8), %r10
	incl %r10
	movq %r10, (%r15,%rdi,8)
6:

	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size histogram, .-histogram
