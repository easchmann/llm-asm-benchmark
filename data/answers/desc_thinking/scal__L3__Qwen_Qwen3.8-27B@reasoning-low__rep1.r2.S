	.globl scal
scal:
	# %rdi = n, %xmm0 = a, %rsi = x
	movq	%rdi, %rcx
	andq	$1, %rcx
	shrq	$1, %rdi

.Lloop:
	movupd	0(%rsi), %xmm1
	mulpd	%xmm0, %xmm1
	movupd	%xmm1, 0(%rsi)
	addq	$16, %rsi
	decq	%rdi
	jne	.Lloop

	testq	%rcx, %rcx
	jz	.Ldone
	movsd	0(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 0(%rsi)
.Ldone:
	ret
