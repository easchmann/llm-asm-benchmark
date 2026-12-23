	.text
	.globl	atax
	.type	atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V arguments:
 *	%rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
 *
 * Register allocation after the prologue:
 *	%r12 = m, %r13 = n, %r14 = A, %r15 = x, %rbx = y, %r9 = tmp
 *	%rsi = row stride in bytes (n*8)
 *	%r10 = n rounded down to a multiple of 4 (vector bound)
 *	%r8  = i (row index), %r11 = j (column index)
 *	%rax = current A row pointer, %rdi = tmp cursor
 *	%ymm0 = dot-product accumulator / zero register
 *	%ymm1, %ymm2 = loads and products, %ymm3 = broadcast tmp[i]
 */
atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* A */
	movq	%rcx, %r15		/* x */
	movq	%r8,  %rbx		/* y */
	/* %r9 already holds tmp */

	leaq	(,%r13,8), %rsi		/* row stride = n * 8 bytes */
	movq	%r13, %r10
	andq	$-4, %r10		/* n rounded down to multiple of 4 */

/* ------------------------------------------------------------------ */
/* Phase 1: tmp[0..m-1] = A * x                                        */
/* ------------------------------------------------------------------ */
	xorl	%r8d, %r8d		/* i = 0 */
	movq	%r14, %rax		/* rax = &A[0][0] */
	movq	%r9,  %rdi		/* rdi = &tmp[0] */
.Lp1_outer:
	cmpq	%r12, %r8		/* i < m ? */
	jge	.Lp1_done
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator = 0 */
	xorl	%r11d, %r11d		/* j = 0 */
.Lp1_vec:
	cmpq	%r10, %r11		/* j < n4 ? */
	jge	.Lp1_fold
	vmovupd	(%rax,%r11,8), %ymm1	/* A[i][j..j+3] */
	vmulpd	(%r15,%r11,8), %ymm1, %ymm1	/* * x[j..j+3] */
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Lp1_vec
.Lp1_fold:
	/* reduce ymm0 to one scalar in xmm0 */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* add lanes */
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* add high double */
.Lp1_tail:
	cmpq	%r13, %r11		/* j < n ? */
	jge	.Lp1_store
	vmovsd	(%rax,%r11,8), %xmm1	/* A[i][j] */
	vmulsd	(%r15,%r11,8), %xmm1, %xmm1	/* * x[j] */
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	jmp	.Lp1_tail
.Lp1_store:
	vmovsd	%xmm0, (%rdi)		/* tmp[i] = row dot product */
	addq	$8, %rdi		/* next tmp element */
	addq	%rsi, %rax		/* next matrix row */
	incq	%r8
	jmp	.Lp1_outer
.Lp1_done:

/* ------------------------------------------------------------------ */
/* Initialize y[0..n-1] = 0 (incoming contents undefined)              */
/* ------------------------------------------------------------------ */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r11d, %r11d		/* j = 0 */
.Lz_vec:
	cmpq	%r10, %r11
	jge	.Lz_tail
	vmovupd	%ymm0, (%rbx,%r11,8)
	addq	$4, %r11
	jmp	.Lz_vec
.Lz_tail:
	cmpq	%r13, %r11
	jge	.Lz_done
	vmovsd	%xmm0, (%rbx,%r11,8)
	incq	%r11
	jmp	.Lz_tail
.Lz_done:

/* ------------------------------------------------------------------ */
/* Phase 2: y = A^T * tmp, done row-wise: y[j] += tmp[i] * A[i][j]     */
/* ------------------------------------------------------------------ */
	xorl	%r8d, %r8d		/* i = 0 */
	movq	%r14, %rax		/* rax = &A[0][0] */
	movq	%r9,  %rdi		/* rdi = &tmp[0] */
.Lp2_outer:
	cmpq	%r12, %r8		/* i < m ? */
	jge	.Lp2_done
	/* broadcast tmp[i] to all four lanes of ymm3 */
	vmovsd	(%rdi), %xmm3		/* xmm3 = [t, 0] */
	vunpcklpd	%xmm3, %xmm3, %xmm3	/* xmm3 = [t, t] */
	vinsertf128	$1, %xmm3, %ymm3, %ymm3	/* ymm3 = [t, t, t, t] */
	xorl	%r11d, %r11d		/* j = 0 */
.Lp2_vec:
	cmpq	%r10, %r11		/* j < n4 ? */
	jge	.Lp2_tail
	vmovupd	(%rax,%r11,8), %ymm1	/* A[i][j..j+3] */
	vmulpd	%ymm3, %ymm1, %ymm1	/* t * A[i][j..j+3] */
	vmovupd	(%rbx,%r11,8), %ymm2	/* y[j..j+3] */
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbx,%r11,8)	/* store updated y block */
	addq	$4, %r11
	jmp	.Lp2_vec
.Lp2_tail:
	cmpq	%r13, %r11		/* j < n ? */
	jge	.Lp2_next
	vmovsd	(%rax,%r11,8), %xmm1	/* A[i][j] */
	vmulsd	%xmm3, %xmm1, %xmm1	/* t * A[i][j] (low double) */
	vmovsd	(%rbx,%r11,8), %xmm2	/* y[j] */
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx,%r11,8)	/* store updated y[j] */
	incq	%r11
	jmp	.Lp2_tail
.Lp2_next:
	addq	$8, %rdi		/* next tmp element */
	addq	%rsi, %rax		/* next matrix row */
	incq	%r8
	jmp	.Lp2_outer
.Lp2_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
