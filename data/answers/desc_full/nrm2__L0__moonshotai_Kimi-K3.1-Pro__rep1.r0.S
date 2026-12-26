	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	xorpd	%xmm0, %xmm0
	testq	%rdi, %rdi
	jle	.Lfinish

	.p2align 4
.Lloop:
	movsd	(%rsi), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rsi
	decq	%rdi
	jne	.Lloop

.Lfinish:
	sqrtsd	%xmm0, %xmm0
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
