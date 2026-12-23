	.text
	.globl	scal
scal:
	# rdi = n, xmm0 = a, rsi = x
	# Handle odd/even split: process pairs using SSE
	movq	%rdi, %rcx	# rcx = n
	andq	$1, %rcx	# rcx = n & 1 (remainder)
	shrq	$1, %rdi	# rdi = n / 2 (number of pairs)

	# If no pairs, skip to tail
	testq	%rdi, %rdi
	je	.Ltail

	# Broadcast a into xmm1 (both positions)
	movsd	%xmm0, %xmm1	# xmm1 low = a
	unpcklpd %xmm0, %xmm1	# xmm1 = [a, a]

.Lloop:
	movupd	(%rsi), %xmm2	# load 2 doubles
	mulpd	%xmm1, %xmm2	# scale by a
	movupd	%xmm2, (%rsi)	# store back
	addq	$16, %rsi	# advance pointer by 16 bytes
	decq	%rdi
	jnz	.Lloop

.Ltail:
	testq	%rcx, %rcx
	je	.Ldone
	# Process the last element if n is odd
	movsd	(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%rsi)

.Ldone:
	ret
