	.text
	.globl dot
dot:
	xorpd	%xmm0, %xmm0
	test	%rdi, %rdi
	jle	.Ldone
	mov	%rdi, %rcx
	vzeroupper
.Lloop:
	vmovsd	0(%rsi), %xmm1
	vmovsd	0(%rdx), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rsi
	add	$8, %rdx
	dec	%rcx
	jnz	.Lloop
.Ldone:
	ret
