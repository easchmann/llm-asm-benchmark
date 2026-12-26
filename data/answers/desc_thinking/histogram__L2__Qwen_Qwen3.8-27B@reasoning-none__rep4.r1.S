	.text
	.globl histogram
	.type histogram, @function

histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Save arguments
	movq	%rdi, %r15		# r15 = n
	movq	%rsi, %r14		# r14 = data
	movq	%rdx, %r13		# r13 = nbins
	movq	%rcx, %r12		# r12 = hist

	# Zero out the histogram: hist[0..nbins-1] = 0
	movq	%r13, %rax		# rax = nbins
	cmpq	$0, %rax
	jle	.Lstart_count	# if nbins <= 0, skip zeroing (though nbins >= 1 per spec)

	# r12 = hist base
	# Zero in chunks of 2 longs (16 bytes) using SSE2
	movq	%rax, %rcx		# rcx = nbins
	movq	%r12, %rdi		# rdi = hist pointer for zeroing

	# Number of 16-byte chunks = nbins / 2
	shrq	%rax, 1		# rax = nbins / 2

	jmp	.Lzero_first

.Lzero_loop:
	movups	%xmm0, 16(%rdi)
	addq	$16, %rdi
	decq	%rax
	jne	.Lzero_loop
	# After loop, we've written nbins/2 chunks starting at offset 16
	# So we've covered indices 2..nbins/2*2-1
	# We still need to zero index 0 if nbins >= 1
	# But we skipped the first 16 bytes. Let's handle the first chunk before the loop.

.Lzero_first:
	movups	%xmm0, (%rdi)
	addq	$16, %rdi
	decq	%rax
	jle	.Lzero_tail

.Lzero_loop:
	movups	%xmm0, (%rdi)
	addq	$16, %rdi
	decq	%rax
	jne	.Lzero_loop

.Lzero_tail:
	# If nbins is odd, zero one more element
	movq	%r13, %rax
	testq	$1, %rax
	je	.Lstart_count
	movq	$0, (%rdi)

.Lstart_count:
	# Now count: for i in 0..n-1: hist[data[i]]++
	movq	%r15, %rcx		# rcx = n
	cmpq	$0, %rcx
	jle	.Lend

	movq	%r14, %rsi		# rsi = data pointer

.Lcount_loop:
	movq	(%rsi), %rax		# rax = data[i]
	addq	$8, %rsi
	# hist[rax]++
	# Use a load-add-store
	movq	%r12, %rbx		# rbx = hist
	movq	(%rbx, %rax, 8), %rdx
	addq	$1, %rdx
	movq	%rdx, (%rbx, %rax, 8)
	decq	%rcx
	jne	.Lcount_loop

.Lend:
	ret

	.size histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
