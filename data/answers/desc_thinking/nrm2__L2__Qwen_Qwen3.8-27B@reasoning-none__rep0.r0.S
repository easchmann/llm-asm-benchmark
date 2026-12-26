	.text
	.globl nrm2
	.type nrm2, @function
nrm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# n is in %rdi, x is in %rsi
	movq	%rdi, %r12	# r12 = n
	movq	%rsi, %r13	# r13 = x pointer

	# Check if n == 0 (though problem says n >= 1, but let's be safe)
	cmpq	$0, %r12
	je	.Lzero

	# Check if n == 1
	cmpq	$1, %r12
	je	.Lone

	# We'll compute sum of squares.
	# We'll use a simple loop. For performance we could unroll, but let's start with a reasonable approach.
	# Let's use SSE2 for scalar operations since we need to accumulate.
	# Actually, we can use vectorized approach: load multiple doubles, multiply by themselves, add to accumulator.

	# Let's use a simple loop with SSE2.
	# We'll accumulate in an XMM register.

	pxor	%xmm0, %xmm0	# xmm0 = 0.0 (accumulator)

	movq	%r13, %r14	# r14 = pointer to current element
	movq	%r12, %r15	# r15 = remaining count

.Lloop:
	cmpq	$0, %r15
	je	.Ldone

	# We can process up to 4 doubles at a time using AVX (256-bit) or SSE (128-bit).
	# Let's use AVX for 4 doubles per iteration if available, but since we don't know, let's use SSE2 for 2 doubles.
	# Actually, let's just do a simple scalar-like approach with SSE for correctness.

	# Let's process 1 element at a time for simplicity, or 2 with SSE.
	# Let's do 2 doubles at a time using SSE2.

	cmpq	$1, %r15
	je	.Lone_remaining

	# Process 2 doubles at a time
	# Load 2 doubles from r14
	movapd	(%r14), %xmm1	# xmm1 = [x, x+1]
	mulpd	%xmm1, %xmm1	# xmm1 = [x^2, (x+1)^2]
	addpd	%xmm1, %xmm0	# xmm0 += xmm1

	addq	$16, %r14	# advance pointer by 16 bytes (2 doubles)
	subq	$2, %r15	# decrement count by 2
	jmp	.Lloop

.Lone_remaining:
	# Process 1 double
	movsd	(%r14), %xmm1	# xmm1 = x
	mulsd	%xmm1, %xmm1	# xmm1 = x^2
	addsd	%xmm1, %xmm0	# xmm0 += xmm1

.Ldone:
	# Now xmm0 has two accumulators: the sum in the low double and high double.
	# We need to add them together.
	movapd	%xmm0, %xmm1
	shufpd	$1, %xmm1, %xmm1  # swap so high is in low
	addpd	%xmm1, %xmm0  # now both lanes have the total sum

	# Take the low double of xmm0
	movsd	%xmm0, %xmm1
	sqrtsd	%xmm1, %xmm1	# xmm1 = sqrt(sum)

	# Return value in xmm0
	movsd	%xmm1, %xmm0

	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

.Lzero:
	pxor	%xmm0, %xmm0
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

.Lone:
	movsd	(%r13), %xmm0
	mulsd	%xmm0, %xmm0
	sqrtsd	%xmm0, %xmm0
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size nrm2, .-nrm2
	.section .note.GNU-stack,"",@progbits
