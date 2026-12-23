	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	testq	%rdi, %rdi
	jle	.Lreturn

	/* rbx = row size in bytes, r12 = n rounded down to 4,
	   r13 = n rounded down to 16. */
	movq	%rdi, %rbx
	shlq	$3, %rbx
	movq	%rdi, %r12
	andq	$-4, %r12
	movq	%rdi, %r13
	andq	$-16, %r13

	/*
	 * x1[i] += dot(A[i, 0:n], y_1[0:n])
	 * rax = i, r11 = current matrix row, r10 = j.
	 */
	xorl	%eax, %eax
	movq	%r9, %r11

.Lx1_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%r10d, %r10d

	cmpq	%r13, %r10
	jae	.Lx1_combine

	/* Four independent accumulators, sixteen elements per iteration. */
.Lx1_loop16:
	vmovupd	0(%r11,%r10,8), %ymm4
	vmulpd	0(%rcx,%r10,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%r11,%r10,8), %ymm4
	vmulpd	32(%rcx,%r10,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%r11,%r10,8), %ymm4
	vmulpd	64(%rcx,%r10,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%r11,%r10,8), %ymm4
	vmulpd	96(%rcx,%r10,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %r10
	cmpq	%r13, %r10
	jb	.Lx1_loop16

.Lx1_combine:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0

	cmpq	%r12, %r10
	jae	.Lx1_reduce

.Lx1_loop4:
	vmovupd	(%r11,%r10,8), %ymm4
	vmulpd	(%rcx,%r10,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %r10
	cmpq	%r12, %r10
	jb	.Lx1_loop4

.Lx1_reduce:
	/* Horizontal sum of the four double-precision lanes. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%rdi, %r10
	jae	.Lx1_store

.Lx1_scalar:
	vmovsd	(%r11,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lx1_scalar

.Lx1_store:
	vaddsd	(%rsi,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)

	incq	%rax
	addq	%rbx, %r11
	cmpq	%rdi, %rax
	jb	.Lx1_row

	/*
	 * Process the transposed product by matrix rows.  For each row j,
	 * update the contiguous vector:
	 *
	 *     x2[0:n] += A[j, 0:n] * y_2[j]
	 *
	 * This preserves increasing-j accumulation order for every x2[i].
	 * rax = j, r11 = current matrix row, r10 = i.
	 */
	xorl	%eax, %eax
	movq	%r9, %r11

.Lx2_row:
	vbroadcastsd	(%r8,%rax,8), %ymm0
	xorl	%r10d, %r10d

	cmpq	%r12, %r10
	jae	.Lx2_scalar_test

.Lx2_loop4:
	vmovupd	(%r11,%r10,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdx,%r10,8), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%r10,8)

	addq	$4, %r10
	cmpq	%r12, %r10
	jb	.Lx2_loop4

.Lx2_scalar_test:
	cmpq	%rdi, %r10
	jae	.Lx2_next_row

.Lx2_scalar:
	vmovsd	(%r11,%r10,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%r10,8)

	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lx2_scalar

.Lx2_next_row:
	incq	%rax
	addq	%rbx, %r11
	cmpq	%rdi, %rax
	jb	.Lx2_row

.Lreturn:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
