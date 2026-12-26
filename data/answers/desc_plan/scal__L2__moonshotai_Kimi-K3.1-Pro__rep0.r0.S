	.text
	.globl	scal
	.type	scal, @function
scal:
	# RDX = m = n rounded down to a multiple of four.
	movq	%rdi, %rdx
	andq	$-4, %rdx

	# RCX = i = 0; YMM1 = [a, a, a, a].
	xorl	%ecx, %ecx
	vbroadcastsd	%xmm0, %ymm1

	testq	%rdx, %rdx
	je	.Ltail

	# Process four doubles per iteration.
	.p2align	4
.Lvector_loop:
	vmovupd	(%rsi,%rcx,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%rcx,8)
	addq	$4, %rcx
	cmpq	%rdx, %rcx
	jb	.Lvector_loop

	# Process the remaining zero to three elements.
.Ltail:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%rcx,8)
	incq	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
