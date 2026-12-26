/* dot.S - compute dot product of two double arrays */
	.globl dot
	.text

dot:
	/* System V: rdi = n, rsi = x, rdx = y */
	/* return double in xmm0 */

	/* clear accumulator */
	vxorpd	%ymm0, %ymm0, %ymm0

	/* rax = n & ~3 */
	movq	%rdi, %rax
	andq	$-4, %rax

	/* vector loop index */
	xorl	%ecx, %ecx

	/* check if we have any vector work */
	testq	%rax, %rax
	jz	.reduce

.vector_loop:
	/* load x[i..i+3] and y[i..i+3] */
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	/* advance */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.vector_loop

.reduce:
	/* reduce ymm0: sum upper half into lower */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	/* sum the two remaining lanes in xmm0 */
	vhaddpd	%xmm0, %xmm0, %xmm0
	/* now xmm0[0] = sum of all 4 partial sums */

	/* scalar tail: i = rcx, while i < n */
	cmpq	%rdi, %rcx
	jae	.done

.scalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.scalar_loop

.done:
	/* clear upper parts to avoid AVX-SSE transition penalties */
	vzeroupper
	ret
