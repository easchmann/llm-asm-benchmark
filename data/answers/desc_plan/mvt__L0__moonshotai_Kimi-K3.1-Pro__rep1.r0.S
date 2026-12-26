	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%r12
	pushq	%r13

	/* r13 = n & ~3, r11 = row stride in bytes. */
	movq	%rdi, %r13
	andq	$-4, %r13
	leaq	(,%rdi,8), %r11

	xorl	%r10d, %r10d		/* r = 0 */
	movq	%r9, %r12		/* current row of A */

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	vxorpd	%ymm0, %ymm0, %ymm0	/* x1 row partial sums */
	vbroadcastsd	(%r8,%r10,8), %ymm3	/* y_2[r] */
	xorl	%eax, %eax		/* c = 0 */

.Lvector_loop:
	cmpq	%r13, %rax
	jge	.Lreduce

	/* Accumulate four products for x1[r]. */
	vmovupd	(%r12,%rax,8), %ymm1
	vmovupd	(%rcx,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* Update x2[c..c+3] using y_2[r]. */
	vmovupd	(%rdx,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%rax,8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	/* Reduce the four x1 partial sums to xmm0's low lane. */
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%rdi, %rax
	jge	.Lstore_x1

	vmovsd	(%r12,%rax,8), %xmm1

	/* Add A[r*n+c] * y_1[c] to the x1 row sum. */
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	/* x2[c] += A[r*n+c] * y_2[r]. */
	vmovsd	(%rdx,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%rax,8)

	incq	%rax
	jmp	.Lscalar_loop

.Lstore_x1:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	incq	%r10
	addq	%r11, %r12
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	ret
	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
