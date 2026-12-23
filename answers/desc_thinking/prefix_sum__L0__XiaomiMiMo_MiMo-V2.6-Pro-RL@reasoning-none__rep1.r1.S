	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	/* rdi = n, rsi = a, rdx = out */

	xorl	%eax, %eax
	movq	%rsi, %r8
	movq	%rdx, %r9

.Lmain_loop:
	cmpq	$4, %rdi
	jl	.Ltail

	vmovdqu	(%r8), %ymm1

	/* ymm3 = [0, x0, 0, x2] (shift left 8 bytes per 128-bit half) */
	vpslldq	$8, %ymm1, %ymm3
	vpaddq	%ymm3, %ymm1, %ymm1
	/* ymm1 = [x0, x0+x1, x2, x2+x3] */

	/* xmm2 = [x0, x0+x1] */
	vextracti128	$0, %ymm1, %xmm2
	/* xmm2 = [x0+x1, x0+x1] */
	vpunpckhqdq	%xmm2, %xmm2, %xmm2

	/* ymm2 = [0, 0, x0+x1, x0+x1] */
	vpxor	%xmm0, %xmm0, %xmm0
	vinserti128	$1, %xmm2, %ymm0, %ymm2

	vpaddq	%ymm2, %ymm1, %ymm1
	/* ymm1 = block prefix sums */

	/* add running scalar total broadcast to all lanes */
	vpbroadcastq	%rax, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1

	vmovdqu	%ymm1, (%r9)

	/* running total = last lane stored */
	vextracti128	$1, %ymm1, %xmm2
	vpextrq	$1, %xmm2, %rax

	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %rdi
	jmp	.Lmain_loop

.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone

.Ltail_loop:
	movq	(%r8), %r10
	addq	%r10, %rax
	movq	%rax, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rdi
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
