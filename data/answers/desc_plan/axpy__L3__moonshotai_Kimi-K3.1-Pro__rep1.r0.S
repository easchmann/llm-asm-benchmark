	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	movq	%rdi, %rcx
	andq	$-4, %rcx
	xorl	%eax, %eax
	vbroadcastsd	%xmm0, %ymm1

	testq	%rcx, %rcx
	je	.Lscalar_test

	.p2align 4
.Lvector_loop:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rdx,%rax,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdx,%rax,8)

	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvector_loop

.Lscalar_test:
	cmpq	%rdi, %rax
	jae	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%rdx,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%rax,8)

	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
