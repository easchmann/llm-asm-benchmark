	.text
	.globl	dot
	.type	dot, @function
dot:
	// rdi = n, rsi = x, rdx = y
	testq	%rdi, %rdi
	// n >= 1 per spec, but guard anyway
	jle		.Lret0

	vxorpd	%xmm0, %xmm0, %xmm0
	// main scalar loop
.Lloop:
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Lloop
	ret

.Lret0:
	vxorpd	%xmm0, %xmm0, %xmm0
	ret
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
