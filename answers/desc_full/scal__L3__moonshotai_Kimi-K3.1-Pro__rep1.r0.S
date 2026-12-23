	.text
	.globl	scal
	.type	scal, @function
scal:
	# Duplicate a into both lanes of xmm0: [a, a].
	unpcklpd	%xmm0, %xmm0

	# Process two doubles per iteration.
	movq	%rdi, %rcx
	shrq	$1, %rcx
	jz	.Ltail

	.p2align 4
.Lloop:
	movupd	(%rsi), %xmm1
	mulpd	%xmm0, %xmm1
	movupd	%xmm1, (%rsi)
	addq	$16, %rsi
	decq	%rcx
	jne	.Lloop

.Ltail:
	# Handle the final element when n is odd.
	testq	$1, %rdi
	jz	.Ldone
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rsi)

.Ldone:
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
