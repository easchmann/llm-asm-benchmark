/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n -> rdi,  a -> xmm0,  x -> rdx
 * Computes x[i] = a * x[i] for i = 0 .. n-1 (n >= 1).
 */

	.section	.note.GNU-stack,"",@progbits

	.text
	.p2align	4
	.globl	scal
	.type	scal, @function
scal:
	# Broadcast the scalar a into all four lanes of ymm7.
	vbroadcastsd	%xmm0, %ymm7

	# Need at least 4 elements to use the 256-bit path.
	cmpq	$4, %rdi
	jb	.Lscalar

	# Peel at most 3 elements so that x becomes 32-byte aligned.
	# (If x can never be 32-byte aligned, we simply peel until fewer
	#  than 4 elements remain and finish with the scalar loop.)
.Lpeel:
	testb	$31, %dl
	jz	.Lvector
	vmulsd	(%rdx), %xmm7, %xmm1
	vmovsd	%xmm1, (%rdx)
	addq	$8, %rdx
	decq	%rdi
	cmpq	$4, %rdi
	jae	.Lpeel
	# Here 1 <= rdi <= 3: fall through to the scalar loop.

	.p2align	4
.Lscalar:				# rdx = current element, rdi = remaining
	vmulsd	(%rdx), %xmm7, %xmm1
	vmovsd	%xmm1, (%rdx)
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscalar
	vzeroupper
	ret

	.p2align	4
.Lvector:				# x is 32-byte aligned here, rdi >= 4
	movq	%rdi, %rax
	shrq	$2, %rax		# vector iterations = n / 4
.Lvloop:
	vmulpd	(%rdx), %ymm7, %ymm1
	vmovapd	%ymm1, (%rdx)
	addq	$32, %rdx
	decq	%rax
	jnz	.Lvloop
	andq	$3, %rdi		# leftover 0..3 elements
	jnz	.Lscalar
	vzeroupper
	ret

	.size	scal, .-scal
