	.text
	.globl	dot
	.type	dot, @function
dot:
	vxorpd	%ymm0, %ymm0, %ymm0

.Lvector_loop:
	cmpq	$4, %rdi
	jl	.Lreduce

	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	jmp	.Lvector_loop

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rdi, %rdi
	jz	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rdi
	jnz	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
