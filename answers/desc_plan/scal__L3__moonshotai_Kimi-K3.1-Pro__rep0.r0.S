	.text
	.globl	scal
	.type	scal, @function
scal:
	xorl	%eax, %eax
	movq	%rdi, %rcx
	andq	$-4, %rcx
	vbroadcastsd	%xmm0, %ymm1

	cmpq	%rcx, %rax
	jae	.Ltail_test

	.p2align	4
.Lvector_loop:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvector_loop

.Ltail_test:
	cmpq	%rdi, %rax
	jae	.Ldone

	.p2align	4
.Lscalar_loop:
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
