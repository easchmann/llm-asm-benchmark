	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12

	/* Keep n in %r12.  %rdi is the largest multiple of 4 not exceeding n. */
	movq	%rdi, %r12
	movq	%r12, %rdi
	andq	$-4, %rdi

	/*
	 * x1[i] += dot(A[i, 0:n], y_1[0:n])
	 * %r10 = current row of A, %r11 = &x1[i], %rax = rows remaining.
	 */
	movq	%r9, %r10
	movq	%rsi, %r11
	movq	%r12, %rax

.Lx1_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%ebx, %ebx

.Lx1_vector:
	cmpq	%rdi, %rbx
	jge	.Lx1_reduce
	vmovupd	(%r10,%rbx,8), %ymm1
	vmulpd	(%rcx,%rbx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rbx
	jmp	.Lx1_vector

.Lx1_reduce:
	/* Reduce the four double-precision accumulators to one scalar. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lx1_scalar:
	cmpq	%r12, %rbx
	jge	.Lx1_store
	vmovsd	(%r10,%rbx,8), %xmm1
	vmulsd	(%rcx,%rbx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rbx
	jmp	.Lx1_scalar

.Lx1_store:
	vaddsd	(%r11), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)
	addq	$8, %r11
	leaq	(%r10,%r12,8), %r10
	decq	%rax
	jne	.Lx1_row

	/*
	 * Process A one row j at a time:
	 *     x2[i] += A[j,i] * y_2[j], for every i.
	 * This traverses both A and x2 contiguously.
	 */
	movq	%r9, %r10		/* current row of A */
	movq	%r8, %r11		/* current y_2[j] */
	movq	%r12, %rax		/* rows remaining */

.Lx2_row:
	vbroadcastsd	(%r11), %ymm0
	xorl	%ebx, %ebx

.Lx2_vector:
	cmpq	%rdi, %rbx
	jge	.Lx2_scalar
	vmovupd	(%r10,%rbx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdx,%rbx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rbx,8)
	addq	$4, %rbx
	jmp	.Lx2_vector

.Lx2_scalar:
	cmpq	%r12, %rbx
	jge	.Lx2_next_row
	vmovsd	(%r10,%rbx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx,%rbx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rbx,8)
	incq	%rbx
	jmp	.Lx2_scalar

.Lx2_next_row:
	addq	$8, %r11
	leaq	(%r10,%r12,8), %r10
	decq	%rax
	jne	.Lx2_row

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
