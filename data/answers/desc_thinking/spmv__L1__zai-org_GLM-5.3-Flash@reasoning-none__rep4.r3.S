/*
 * spmv -- compressed sparse row (CSR) matrix-vector product.
 *
 *   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *             const double *val, const double *x, double *y);
 *
 * Computes y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]].
 * Empty rows produce 0.0; the initial contents of y are ignored.
 *
 * GNU as, AT&T syntax, x86-64 System V ABI.  Scalar kernel, unrolled
 * four-wide with four independent accumulators (SSE2 only).
 *
 * Register map:
 *   %rdi = rows left    %rdx = &rowptr[i]     %rsi = nk (nonzeros left)
 *   %rcx = col base     %r8  = val base       %r9  = x
 *   %r10 = &val[k]      %r11 = &col[k]        %r12 = &y[i] (callee-saved)
 *   %rax = index scratch    %xmm0..3 = row accumulators    %xmm4 = scratch
 */

	.text
	.globl	spmv
	.type	spmv, @function
	.p2align 4
spmv:
	pushq	%r12			/* callee-saved */
	movq	16(%rsp), %r12		/* %r12 = y (7th argument, on the stack:
					   entry: 0(%rsp)=retaddr, 8(%rsp)=y;
					   after one push: 16(%rsp)=y) */

	testq	%rdi, %rdi		/* defensive: nrows == 0 -> nothing */
	jz	.Lout

.Lrow:					/* ---- row i: %rdx -> &rowptr[i] ---- */
	movq	(%rdx), %rax		/* k0 = rowptr[i] */
	movq	8(%rdx), %rsi		/* k1 = rowptr[i+1] */
	addq	$8, %rdx		/* advance ONE long: rowptr[i+1] is the
					   next row's k0 (do NOT skip by 16!) */
	subq	%rax, %rsi		/* nk = k1 - k0 */
	leaq	(%rcx,%rax,8), %r11	/* r11 = &col[k0]   (long = 8 bytes) */
	leaq	(%r8,%rax,8), %r10	/* r10 = &val[k0]   (double = 8 bytes) */

	xorpd	%xmm0, %xmm0		/* four independent accumulators */
	xorpd	%xmm1, %xmm1
	xorpd	%xmm2, %xmm2
	xorpd	%xmm3, %xmm3

	.p2align 4
.L4:					/* ---- 4 nonzeros per iteration ---- */
	cmpq	$4, %rsi
	jb	.Ltail

	movsd	(%r10), %xmm4		/* val[k] */
	movq	(%r11), %rax		/* col[k] */
	mulsd	(%r9,%rax,8), %xmm4	/* val[k] * x[col[k]] */
	addsd	%xmm4, %xmm0

	movsd	8(%r10), %xmm4
	movq	8(%r11), %rax
	mulsd	(%r9,%rax,8), %xmm4
	addsd	%xmm4, %xmm1

	movsd	16(%r10), %xmm4
	movq	16(%r11), %rax
	mulsd	(%r9,%rax,8), %xmm4
	addsd	%xmm4, %xmm2

	movsd	24(%r10), %xmm4
	movq	24(%r11), %rax
	mulsd	(%r9,%rax,8), %xmm4
	addsd	%xmm4, %xmm3

	addq	$32, %r11		/* 4 longs */
	addq	$32, %r10		/* 4 doubles */
	subq	$4, %rsi
	jmp	.L4

	.p2align 4
.Ltail:					/* ---- 0..3 nonzeros left ---- */
	testq	%rsi, %rsi
	jz	.Ldone
.Ltail1:
	movsd	(%r10), %xmm4
	movq	(%r11), %rax
	mulsd	(%r9,%rax,8), %xmm4
	addsd	%xmm4, %xmm0
	addq	$8, %r11
	addq	$8, %r10
	decq	%rsi
	jnz	.Ltail1

.Ldone:					/* total = a0 + a1 + a2 + a3 */
	addsd	%xmm1, %xmm0
	addsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%r12)		/* y[i] */
	addq	$8, %r12

	decq	%rdi			/* next row */
	jnz	.Lrow

.Lout:
	popq	%r12
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack, "", @progbits
