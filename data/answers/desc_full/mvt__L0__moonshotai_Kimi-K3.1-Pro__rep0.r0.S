	.text
	.globl	mvt
	.type	mvt, @function
	.p2align	4
mvt:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* x1 */
	movq	%rdx, %r14		/* x2 */
	movq	%rcx, %r15		/* y_1 */
	movq	%r9, %rbx		/* A */
	leaq	(, %r12, 8), %rbp	/* row stride in bytes */

	movq	%r12, %r9
	andq	$-4, %r9		/* n rounded down to a multiple of 4 */

	/*
	 * Walk A once, row by row.  Besides computing the x1 dot product,
	 * row i supplies A[i,*] * y_2[i] to every element of x2.  This is
	 * the j=i iteration of the second loop in the original algorithm.
	 */
	xorl	%r10d, %r10d		/* i */
	movq	%rbx, %r11		/* current row of A */

.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	/* four dot-product accumulators */
	vbroadcastsd (%r8, %r10, 8), %ymm4
	xorl	%eax, %eax		/* j */

.Lvector_loop:
	cmpq	%r9, %rax
	jae	.Lhorizontal_sum

	vmovupd	(%r11, %rax, 8), %ymm2	/* A[i,j .. j+3] */

	/* Accumulate A[i,j] * y_1[j] for x1[i]. */
	vmulpd	(%r15, %rax, 8), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	/* x2[j .. j+3] += A[i,j .. j+3] * y_2[i]. */
	vmovupd	(%r14, %rax, 8), %ymm1
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r14, %rax, 8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lhorizontal_sum:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%r12, %rax
	jae	.Lfinish_row

	vmovsd	(%r11, %rax, 8), %xmm2

	vmulsd	(%r15, %rax, 8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	vmulsd	%xmm4, %xmm2, %xmm2
	vaddsd	(%r14, %rax, 8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14, %rax, 8)

	incq	%rax
	jmp	.Lscalar_loop

.Lfinish_row:
	vaddsd	(%r13, %r10, 8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13, %r10, 8)

	incq	%r10
	addq	%rbp, %r11
	cmpq	%r12, %r10
	jb	.Lrow_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
