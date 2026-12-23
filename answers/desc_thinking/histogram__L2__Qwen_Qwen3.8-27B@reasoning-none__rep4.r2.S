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
	# We need to zero nbins * 8 bytes.
	# Use SSE2 to zero in 16-byte chunks (2 longs each).

	# Save the original nbins for the tail check
	movq	%r13, %rax
	testq	%rax, %rax
	je	.Lstart_count		# if nbins == 0, skip (though spec says >= 1)

	# Zero the histogram
	# We'll zero floor(nbins/2) 16-byte chunks, then handle the odd remainder if any.
	movq	%rax, %rcx		# rcx = nbins / 2 (number of 16-byte chunks)
	shrq	%rcx, 1

	movq	%r12, %rdi		# rdi = hist pointer

	# Zero the 16-byte chunks
	cmpq	$0, %rcx
	jle	.Lzero_odd_check

.Lzero_loop:
	movups	%xmm0, (%rdi)
	addq	$16, %rdi
	decq	%rcx
	jne	.Lzero_loop

.Lzero_odd_check:
	# If nbins is odd, zero the last single 8-byte element
	movq	%r13, %rax
	testq	$1, %rax
	je	.Lstart_count
	movq	$0, (%rdi)

.Lstart_count:
	# Now count: for i in 0..n-1: hist[data[i]]++
	movq	%r15, %rcx		# rcx = n
	testq	%rcx, %rcx
	jle	.Lend

	movq	%r14, %rsi		# rsi = data pointer

.Lcount_loop:
	movq	(%rsi), %rax		# rax = data[i]
	addq	$8, %rsi
	# hist[rax]++
	# Use a load-add-store
	movq	(%r12, %rax, 8), %rdx
	addq	$1, %rdx
	movq	%rdx, (%r12, %rax, 8)
	decq	%rcx
	jne	.Lcount_loop

.Lend:
	ret

	.size histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
