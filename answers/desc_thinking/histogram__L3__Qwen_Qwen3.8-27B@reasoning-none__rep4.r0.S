	.text
	.globl histogram
	.type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# Save arguments
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = data
	movq	%rdx, %r14		# r14 = nbins
	movq	%rcx, %rbx		# rbx = hist

	# Zero out hist[0..nbins-1]
	vpxor	%ymm0, %ymm0, %ymm0

	movq	%rbx, %r15		# r15 = current pointer for zeroing

	# Compute number of full 4-element (32-byte) groups
	movq	%r14, %rax
	shr	%rax, 2
	movq	%rax, %r10

	# Zero out full groups
	decq	%r10
	jl	.zero_tail
.zero_loop:
	vmovdqa	%ymm0, (%r15)
	addq	$32, %r15
	decq	%r10
	jae	.zero_loop
.zero_tail:
	# Zero out remaining elements
	movq	%r14, %rax
	andq	$3, %rax
	jz	.zero_done
.zero_tail_loop:
	movq	$0, (%r15)
	addq	$8, %r15
	decq	%rax
	jnz	.zero_tail_loop
.zero_done:

	# Now rbx still points to hist start (we used r15 as cursor)
	# Actually rbx was set to hist and we didn't modify it. Good.
	# r15 now points past the zeroed region.

	# Count phase: iterate over data[0..n-1]
	movq	%r12, %rax		# rax = n
	jz	.done

	# r13 = data pointer
	# rbx = hist pointer
	# We'll use a simple loop

.count_loop:
	movq	(%r13), %r8
	addq	$8, %r13
	movq	%r8, %r11
	shlq	$3, %r11
	movq	(%rbx,%r11), %r10
	addq	$1, %r10
	movq	%r10, (%rbx,%r11)
	decq	%rax
	jnz	.count_loop

.done:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size histogram, .-histogram
