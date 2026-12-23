	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	/* rdi = n, rsi = a, rdx = out */
	pushq	%rbp
	movq	%rsp, %rbp

	xorl	%eax, %eax
	movq	%rsi, %r8
	movq	%rdx, %r9

.Lmain_loop:
	cmpq	$4, %rdi
	jl	.Ltail

	vmovdqu	(%r8), %ymm1

	/* Shift left 8 bytes per 128-bit half */
	vpslldq	$8, %ymm1, %ymm3
	vpaddq	%ymm3, %ymm1, %ymm1

	/* Extract lower 128 bits */
	vextracti128	$0, %ymm1, %xmm2

	/* Broadcast high qword of xmm2 to both qwords */
	vpunpckhqdq	%xmm2, %xmm2, %xmm2

	/* Zero ymm0 and insert xmm2 into upper half */
	vpxor	%ymm0, %ymm0, %ymm0
	vinserti128	$1, %xmm2, %ymm0, %ymm2

	vpaddq	%ymm2, %ymm1, %ymm1

	/* add running scalar total to all lanes */
	vpbroadcastq	%rax, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1

	vmovdqu	%ymm1, (%r9)

	/* running total = last element of the block */
	movq	24(%r9), %rax

	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %rdi
	jmp	.Lmain_loop

.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone

.Ltail_loop:
	movq	(%r8), %rcx
	addq	%rcx, %rax
	movq	%rax, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rdi
	jnz	.Ltail_loop

.Ldone:
	popq	%rbp
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
