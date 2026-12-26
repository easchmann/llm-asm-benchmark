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
	subq	$16, %rsp

	/* Save the scalar arguments and establish the fixed registers. */
	movsd	%xmm0, -48(%rbp)	/* alpha */
	movsd	%xmm1, -56(%rbp)	/* beta  */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	24(%rbp), %r14		/* x */
	movq	16(%rbp), %r15		/* w */
	leaq	(,%rdi,8), %rbx		/* row stride = 8*n */
	movq	%rdi, %r11
	andq	$-4, %r11		/* Nv = n & ~3 */

	/*
	 * Pass 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j].
	 * rsi is the current row pointer; rdi is i.
	 */
	movq	%r13, %rsi
	xorl	%edi, %edi
.Lpass1_row:
	vbroadcastsd	(%rdx,%rdi,8), %ymm0	/* u1[i] */
	vbroadcastsd	(%r8,%rdi,8), %ymm1	/* u2[i] */
	xorl	%r10d, %r10d		/* j */

.Lpass1_vector_test:
	cmpq	%r11, %r10
	jae	.Lpass1_scalar_test
	vmovupd	(%rcx,%r10,8), %ymm2
	vmovupd	(%r9,%r10,8), %ymm3
	vmovupd	(%rsi,%r10,8), %ymm4
	vmulpd	%ymm2, %ymm0, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%r10,8)
	addq	$4, %r10
	jmp	.Lpass1_vector_test

.Lpass1_scalar_test:
	cmpq	%r12, %r10
	jae	.Lpass1_row_done
	vmovsd	(%rcx,%r10,8), %xmm2
	vmovsd	(%r9,%r10,8), %xmm3
	vmovsd	(%rsi,%r10,8), %xmm4
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%r10,8)
	incq	%r10
	jmp	.Lpass1_scalar_test

.Lpass1_row_done:
	incq	%rdi
	addq	%rbx, %rsi
	cmpq	%r12, %rdi
	jb	.Lpass1_row

	/*
	 * Pass 2: x[i] += beta * sum_j A[j][i]*y[j].
	 * Vectorize across four adjacent output columns.
	 */
	movq	32(%rbp), %rdx		/* y */
	vbroadcastsd	-56(%rbp), %ymm15	/* beta */
	xorl	%edi, %edi		/* i */

.Lpass2_vector_test:
	cmpq	%r11, %rdi
	jae	.Lpass2_scalar_test
	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r13,%rdi,8), %rsi	/* &A[0][i] */
	xorl	%r10d, %r10d		/* j */

.Lpass2_vector_inner:
	vmovupd	(%rsi), %ymm1
	vbroadcastsd	(%rdx,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	%rbx, %rsi
	incq	%r10
	cmpq	%r12, %r10
	jb	.Lpass2_vector_inner

	vmovupd	(%r14,%rdi,8), %ymm1
	vmulpd	%ymm15, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r14,%rdi,8)
	addq	$4, %rdi
	jmp	.Lpass2_vector_test

.Lpass2_scalar_test:
	cmpq	%r12, %rdi
	jae	.Lpass3_begin
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r13,%rdi,8), %rsi	/* &A[0][i] */
	xorl	%r10d, %r10d		/* j */

.Lpass2_scalar_inner:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%rbx, %rsi
	incq	%r10
	cmpq	%r12, %r10
	jb	.Lpass2_scalar_inner

	vmulsd	-56(%rbp), %xmm0, %xmm0
	vaddsd	(%r14,%rdi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rdi,8)
	incq	%rdi
	jmp	.Lpass2_scalar_test

	/* Pass 3: x[i] += z[i]. */
.Lpass3_begin:
	movq	40(%rbp), %rcx		/* z */
	xorl	%edi, %edi

.Lpass3_vector_test:
	cmpq	%r11, %rdi
	jae	.Lpass3_scalar_test
	vmovupd	(%r14,%rdi,8), %ymm0
	vmovupd	(%rcx,%rdi,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rdi,8)
	addq	$4, %rdi
	jmp	.Lpass3_vector_test

.Lpass3_scalar_test:
	cmpq	%r12, %rdi
	jae	.Lpass4_begin
	vmovsd	(%r14,%rdi,8), %xmm0
	vaddsd	(%rcx,%rdi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rdi,8)
	incq	%rdi
	jmp	.Lpass3_scalar_test

	/*
	 * Pass 4: w[i] += alpha * sum_j A[i][j]*x[j].
	 * rsi is the current A row pointer.
	 */
.Lpass4_begin:
	movq	%r13, %rsi
	xorl	%edi, %edi		/* i */

.Lpass4_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d		/* j */

.Lpass4_vector_test:
	cmpq	%r11, %r10
	jae	.Lpass4_reduce
	vmovupd	(%rsi,%r10,8), %ymm1
	vmovupd	(%r14,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Lpass4_vector_test

.Lpass4_reduce:
	/* Reduce [a,b,c,d] to a+b+c+d in the low scalar lane. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lpass4_scalar_test:
	cmpq	%r12, %r10
	jae	.Lpass4_row_done
	vmovsd	(%rsi,%r10,8), %xmm1
	vmulsd	(%r14,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Lpass4_scalar_test

.Lpass4_row_done:
	vmulsd	-48(%rbp), %xmm0, %xmm0
	vaddsd	(%r15,%rdi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rdi,8)
	incq	%rdi
	addq	%rbx, %rsi
	cmpq	%r12, %rdi
	jb	.Lpass4_row

	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
