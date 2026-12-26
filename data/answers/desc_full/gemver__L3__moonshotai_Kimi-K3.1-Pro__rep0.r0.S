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

	/*
	 * Entry arguments:
	 *   n = rdi, alpha = xmm0, beta = xmm1
	 *   A = rsi, u1 = rdx, v1 = rcx, u2 = r8, v2 = r9
	 *   w = 16(rbp), x = 24(rbp), y = 32(rbp), z = 40(rbp)
	 */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	24(%rbp), %r14		/* x */
	movq	16(%rbp), %r15		/* w */

	movq	%r12, %rbx
	andq	$-4, %rbx		/* largest multiple of 4 <= n */

	vbroadcastsd	%xmm0, %ymm15	/* alpha */
	vbroadcastsd	%xmm1, %ymm14	/* beta */

	/*
	 * A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
	 */
	movq	%r13, %rsi		/* current A row */
	xorl	%r10d, %r10d		/* i */
.La_row:
	vbroadcastsd	(%rdx,%r10,8), %ymm4
	vbroadcastsd	(%r8,%r10,8), %ymm5
	xorl	%r11d, %r11d		/* j */

.La_vector:
	cmpq	%rbx, %r11
	jae	.La_scalar
	vmovupd	(%rcx,%r11,8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	(%r9,%r11,8), %ymm1
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rsi,%r11,8), %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%r11,8)
	addq	$4, %r11
	jmp	.La_vector

.La_scalar:
	cmpq	%r12, %r11
	jae	.La_next_row
	vmovsd	(%rcx,%r11,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	(%r9,%r11,8), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rsi,%r11,8), %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r11,8)
	incq	%r11
	jmp	.La_scalar

.La_next_row:
	incq	%r10
	leaq	(%rsi,%r12,8), %rsi
	cmpq	%r12, %r10
	jb	.La_row

	/*
	 * x[i] += beta * sum_j A[j,i]*y[j].
	 *
	 * Traverse A by rows.  For row j, scale y[j] by beta once and
	 * update all contiguous elements of x.
	 */
	movq	32(%rbp), %rdx		/* y */
	movq	%r13, %rsi		/* current A row */
	xorl	%r10d, %r10d		/* j */
.Lx_row:
	vbroadcastsd	(%rdx,%r10,8), %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4	/* beta*y[j] */
	xorl	%r11d, %r11d		/* i */

.Lx_vector:
	cmpq	%rbx, %r11
	jae	.Lx_scalar
	vmovupd	(%rsi,%r11,8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	(%r14,%r11,8), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r14,%r11,8)
	addq	$4, %r11
	jmp	.Lx_vector

.Lx_scalar:
	cmpq	%r12, %r11
	jae	.Lx_next_row
	vmovsd	(%rsi,%r11,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	(%r14,%r11,8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r14,%r11,8)
	incq	%r11
	jmp	.Lx_scalar

.Lx_next_row:
	incq	%r10
	leaq	(%rsi,%r12,8), %rsi
	cmpq	%r12, %r10
	jb	.Lx_row

	/* x[i] += z[i] */
	movq	40(%rbp), %rcx		/* z */
	xorl	%r11d, %r11d
.Lz_vector:
	cmpq	%rbx, %r11
	jae	.Lz_scalar
	vmovupd	(%r14,%r11,8), %ymm0
	vmovupd	(%rcx,%r11,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%r11,8)
	addq	$4, %r11
	jmp	.Lz_vector

.Lz_scalar:
	cmpq	%r12, %r11
	jae	.Lw_initialize
	vmovsd	(%r14,%r11,8), %xmm0
	vaddsd	(%rcx,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%r11,8)
	incq	%r11
	jmp	.Lz_scalar

	/*
	 * w[i] += alpha * sum_j A[i,j]*x[j]
	 */
.Lw_initialize:
	movq	%r13, %rsi		/* current A row */
	xorl	%r10d, %r10d		/* i */
.Lw_row:
	vxorpd	%ymm0, %ymm0, %ymm0	/* four partial sums */
	xorl	%r11d, %r11d		/* j */

.Lw_vector:
	cmpq	%rbx, %r11
	jae	.Lw_reduce
	vmovupd	(%rsi,%r11,8), %ymm1
	vmovupd	(%r14,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Lw_vector

.Lw_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lw_scalar:
	cmpq	%r12, %r11
	jae	.Lw_store
	vmovsd	(%rsi,%r11,8), %xmm1
	vmulsd	(%r14,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	jmp	.Lw_scalar

.Lw_store:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	(%r15,%r10,8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15,%r10,8)

	incq	%r10
	leaq	(%rsi,%r12,8), %rsi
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
