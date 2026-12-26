	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	/* The seventh argument, r, is passed on the stack. */
	movq	8(%rsp), %r10

	pushq	%rbx
	pushq	%r12
	pushq	%r13

	/*
	 * Registers:
	 *   rdi = m                 rsi = n
	 *   rdx = current A row     rcx = s
	 *   r8  = current q element r9  = p
	 *   r10 = current r element
	 */

	/* Initialize all elements of s to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rcx, %rax
	movq	%rdi, %r11

	cmpq	$4, %r11
	jb	.Lzero_scalar_test

.Lzero_vector:
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %r11
	cmpq	$4, %r11
	jae	.Lzero_vector

.Lzero_scalar_test:
	testq	%r11, %r11
	jz	.Lzero_done

.Lzero_scalar:
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%r11
	jnz	.Lzero_scalar

.Lzero_done:
	/* Row stride in bytes and number of rows remaining. */
	movq	%rdi, %r12
	shlq	$3, %r12
	movq	%rsi, %r13

.Lrow_loop:
	movq	%rdx, %rbx		/* Base of the current row of A. */

	/* ymm6 accumulates four partial dot products for q[i]. */
	vxorpd	%ymm6, %ymm6, %ymm6
	/* xmm7 accumulates the scalar tail of the dot product. */
	vxorpd	%xmm7, %xmm7, %xmm7
	/* Broadcast r[i] for the s[j] += A[i,j] * r[i] updates. */
	vbroadcastsd	(%r10), %ymm5

	xorl	%eax, %eax		/* Byte offset within the row. */
	movq	%rdi, %r11		/* Elements left in this row. */

	cmpq	$4, %r11
	jb	.Lrow_scalar_test

.Lrow_vector:
	/* Load four adjacent elements of the current row. */
	vmovupd	(%rbx,%rax), %ymm1

	/* Accumulate q[i] += A[i,j] * p[j]. */
	vmulpd	(%r9,%rax), %ymm1, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6

	/* Accumulate s[j] += A[i,j] * r[i]. */
	vmovupd	(%rcx,%rax), %ymm3
	vmulpd	%ymm5, %ymm1, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax)

	addq	$32, %rax
	subq	$4, %r11
	cmpq	$4, %r11
	jae	.Lrow_vector

.Lrow_scalar_test:
	testq	%r11, %r11
	jz	.Lreduce_q

.Lrow_scalar:
	vmovsd	(%rbx,%rax), %xmm1

	/* Scalar tail of q[i]. */
	vmulsd	(%r9,%rax), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm7, %xmm7

	/* Scalar tail of the s update. */
	vmovsd	(%rcx,%rax), %xmm3
	vmulsd	%xmm5, %xmm1, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax)

	addq	$8, %rax
	decq	%r11
	jnz	.Lrow_scalar

.Lreduce_q:
	/*
	 * Horizontally sum ymm6.  After vaddpd, xmm0 contains
	 * (lane0 + lane2, lane1 + lane3).
	 */
	vextractf128	$1, %ymm6, %xmm0
	vaddpd	%xmm0, %xmm6, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

	addq	$8, %r8			/* Next q[i]. */
	addq	$8, %r10		/* Next r[i]. */
	addq	%r12, %rdx		/* Next row of A. */
	decq	%r13
	jnz	.Lrow_loop

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
