	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	# Save callee-saved registers we will use
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11

	# Set up registers
	movq %rdi, %r12       # r12 = n
	movq %rsi, %r13       # r13 = data
	movq %rdx, %r14       # r14 = nbins
	movq %rcx, %r15       # r15 = hist

	# Zero out hist[0..nbins-1]
	# Use SSE2 to zero 4 longs (32 bytes) at a time
	movq %r14, %r11
	shrq $2, %r11         # r11 = nbins / 4
	jz .Lzero_scalar_start

	pxor %xmm0, %xmm0
	movq %r11, %rax        # rax = loop counter for 32-byte chunks

.Lzero_vec_loop:
	movdqu %xmm0, 0(%r15)
	movdqu %xmm0, 32(%r15)
	addq $64, %r15
	decq %rax
	jnz .Lzero_vec_loop

.Lzero_scalar_start:
	# Handle remaining elements: nbins % 4
	movq %r14, %rax
	andq $3, %rax         # rax = nbins % 4
	jz .Lzero_done

.Lzero_tail:
	movq $0, (%r15)
	addq $8, %r15
	decq %rax
	jnz .Lzero_tail

.Lzero_done:
	# Restore r15 to point to the beginning of hist
	subq %r14, %rax       # not helpful, let's just recompute
	# Actually, we need to restore r15 to the original hist pointer
	# We saved hist in r15 but modified it. Let's save the original separately.
	# Oops, we modified r15 during zeroing. We need the original hist pointer for the main loop.
	# Let's fix: save original hist in a different register or reload.

	# Since we lost the original r15, let's restructure: use r11 for nbins/4 counting
	# and keep r15 intact for now, use a separate pointer for zeroing.

	# Actually, let me just redo this properly.

	# We need to preserve the original hist pointer. Let's use a different approach:
	# Save original hist pointer in r11, use r15 for the zeroing walk, then restore.

	# But we already clobbered r15. Let's just compute: original_hist = r15 - (nbins * 8)
	# Since we zeroed all nbins elements, r15 is now at hist + nbins*8.
	movq %r14, %rax
	imulq $8, %rax        # rax = nbins * 8
	subq %rax, %r15       # r15 = original hist pointer

	# Main loop: for i = 0; i < n; i++: hist[data[i]]++
	movq %r12, %rax       # rax = n (loop counter)
	jz .Ldone

.Lmain_loop:
	movq (%r13), %rcx     # rcx = data[i]
	incq (%r15,%rcx,8)    # hist[data[i]]++
	addq $8, %r13
	decq %rax
	jnz .Lmain_loop

.Ldone:
	# Restore callee-saved registers
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size histogram, .-histogram
