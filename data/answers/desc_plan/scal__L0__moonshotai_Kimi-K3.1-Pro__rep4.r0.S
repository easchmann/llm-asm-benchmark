	.text
	.globl	scal
	.type	scal, @function
scal:
	# RCX = vector_end = n rounded down to a multiple of 4.
	movq	%rdi, %rcx
	andq	$-4, %rcx
	xorl	%eax, %eax

	testq	%rcx, %rcx
	je	.Ltail_test

	# Keep the scalar multiplier in XMM0 for the tail.
	vbroadcastsd	%xmm0, %ymm1

.Lvector_loop:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jne	.Lvector_loop

.Ltail_test:
	cmpq	%rdi, %rax
	jge	.Ldone

.Ltail_loop:
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
