	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	movq	%rdi, %rax
	andq	$-4, %rax
	vbroadcastsd	%xmm0, %ymm0
	xorl	%ecx, %ecx

.Lvector_test:
	cmpq	%rax, %rcx
	jae	.Lscalar_test
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rcx,8)
	incq	%rcx
	jmp	.Lscalar_test

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
