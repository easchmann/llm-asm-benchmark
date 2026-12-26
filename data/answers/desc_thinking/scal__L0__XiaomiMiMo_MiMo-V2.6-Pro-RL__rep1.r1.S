/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI (Linux):
 *   n  -> %rdi    (1st INTEGER-class argument)
 *   a  -> %xmm0   (1st SSE-class argument)
 *   x  -> %rsi    (2nd INTEGER-class argument)   <-- NOTE: rsi, not rdx
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 */

	.section	.note.GNU-stack,"",@progbits

	.text
	.p2align	4
	.globl	scal
	.type	scal, @function
scal:
	# Defensive: nothing to do if n <= 0.
	testq	%rdi, %rdi
	jle	.Ldone

	# Broadcast a into all four lanes; xmm7 part of ymm7 is used by the
	# scalar tail as well.
	vbroadcastsd	%xmm0, %ymm7

	# ----------------------------------------------------------------
	# Peel scalar elements until x is 32-byte aligned, or fewer than 4
	# elements remain.
	# ----------------------------------------------------------------
	.p2align	4
.Lpeel:
	cmpq	$4, %rdi
	jb	.Ltail			# only 1..3 elements left
	testq	$31, %rsi
	jz	.Lvector		# already 32-byte aligned
	vmulsd	(%rsi), %xmm7, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jmp	.Lpeel

	# ----------------------------------------------------------------
	# Vector loop: here rdi >= 4 and %rsi is 32-byte aligned.
	# ----------------------------------------------------------------
	.p2align	4
.Lvector:
	movq	%rdi, %rcx
	shrq	$2, %rcx		# rcx = n / 4 >= 1
.Lvloop:
	vmulpd	(%rsi), %ymm7, %ymm1
	vmovapd	%ymm1, (%rsi)
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lvloop

	andq	$3, %rdi		# 0..3 elements left
	jz	.Ldone

	# ----------------------------------------------------------------
	# Scalar tail: rdi >= 1, %rsi points at the next element.
	# ----------------------------------------------------------------
	.p2align	4
.Ltail:
	vmulsd	(%rsi), %xmm7, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jnz	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal
