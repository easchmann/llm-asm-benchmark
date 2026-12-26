	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the frequently used arguments in callee-saved registers. */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	16(%rbp), %r15		/* w */
	movq	24(%rbp), %r14		/* x */
	movq	32(%rbp), %rbx		/* y */

	/* Number of elements handled by each full AVX vector-loop pass. */
	movq	%r12, %rdi
	andq	$-4, %rdi

	vbroadcastsd	%xmm0, %ymm14	/* alpha */
	vbroadcastsd	%xmm1, %ymm15	/* beta */

	/*
	 * A[i,j] += u1[i] * v1[j] + u2[i] * v2[j]
	 */
	xorl	%r10d, %r10d		/* i */
	movq	%r13, %r11		/* current row of A */
.Lupdate_row:
	vbroadcastsd	(%rdx,%r10,8), %ymm0	/* u1[i] */
	vbroadcastsd	(%r8,%r10,8), %ymm1	/* u2[i] */
	xorl	%eax, %eax		/* j */

.Lupdate_vector:
	cmpq	%rdi, %rax
	jae	.Lupdate_tail

	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)

	addq	$4, %rax
	jmp	.Lupdate_vector

.Lupdate_tail:
	cmpq	%r12, %rax
	jae	.Lupdate_next_row

	vmovsd	(%r11,%rax,8), %xmm4
	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)

	incq	%rax
	jmp	.Lupdate_tail

.Lupdate_next_row:
	leaq	(%r11,%r12,8), %r11
	incq	%r10
	cmpq	%r12, %r10
	jb	.Lupdate_row

	/*
	 * Accumulate A^T*y into x.  Iterating over rows of A keeps all
	 * matrix accesses contiguous.  For each x[i], contributions are
	 * still accumulated in increasing order of the A row index.
	 */
	xorl	%r10d, %r10d		/* row j of A */
	movq	%r13, %r11
.Lx_row:
	vmovsd	(%rbx,%r10,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0	/* beta * y[j] */
	vbroadcastsd	%xmm0, %ymm0
	xorl	%eax, %eax		/* column/element i */

.Lx_vector:
	cmpq	%rdi, %rax
	jae	.Lx_tail

	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r14,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lx_vector

.Lx_tail:
	cmpq	%r12, %rax
	jae	.Lx_next_row

	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r14,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r14,%rax,8)

	incq	%rax
	jmp	.Lx_tail

.Lx_next_row:
	leaq	(%r11,%r12,8), %r11
	incq	%r10
	cmpq	%r12, %r10
	jb	.Lx_row

	/* x[i] += z[i] */
	movq	40(%rbp), %rdx		/* z */
	xorl	%eax, %eax
.Lz_vector:
	cmpq	%rdi, %rax
	jae	.Lz_tail

	vmovupd	(%r14,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lz_vector

.Lz_tail:
	cmpq	%r12, %rax
	jae	.Lw_begin

	vmovsd	(%r14,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)

	incq	%rax
	jmp	.Lz_tail

	/*
	 * w[i] += alpha * dot(A[i,:], x)
	 */
.Lw_begin:
	xorl	%r10d, %r10d		/* i */
	movq	%r13, %r11
.Lw_row:
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector dot-product accumulator */
	xorl	%eax, %eax		/* j */

.Lw_vector:
	cmpq	%rdi, %rax
	jae	.Lw_reduce

	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	(%r14,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lw_vector

.Lw_reduce:
	/* Reduce the four double-precision lanes to a scalar in xmm0. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lw_tail:
	cmpq	%r12, %rax
	jae	.Lw_finish_row

	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%r14,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rax
	jmp	.Lw_tail

.Lw_finish_row:
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	(%r15,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%r10,8)

	leaq	(%r11,%r12,8), %r11
	incq	%r10
	cmpq	%r12, %r10
	jb	.Lw_row

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
