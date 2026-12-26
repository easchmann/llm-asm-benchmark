/*
 * spmv — CSR sparse matrix–vector product: y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI (Linux), GNU assembler, AT&T syntax.
 *   rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
 *   r8  = val     r9  = x       8(%rsp) = y (7th argument, on the stack)
 *
 * Results are accumulated strictly in non-zero order (k = rowptr[i] .. rowptr[i+1]-1)
 * into a single double accumulator, so the summation is bit-for-bit identical to the
 * straightforward C row loop (no reassociation, no FMA). Empty rows get exactly 0.0.
 *
 * Only SSE2 is used; no calls, no callee-saved registers clobbered, no stack frame.
 */
	.text
	.globl	spmv
	.type	spmv, @function
	.p2align 4
spmv:
	mov	8(%rsp), %r10		/* y (7th argument, passed on the stack) */
	mov	%rdi, %r11		/* rows remaining = nrows */
	test	%r11, %r11
	je	.Ldone

.Lrow:					/* --- process one row --- */
	mov	8(%rdx), %rsi		/* rowptr[i+1] */
	sub	(%rdx), %rsi		/* count = rowptr[i+1] - rowptr[i]   (rsi: ncols arg no longer needed) */
	add	$8, %rdx		/* rowptr++ */
	pxor	%xmm1, %xmm1		/* acc = 0.0  (also yields y[i] = 0 for empty rows) */

	cmp	$4, %rsi		/* go through a 4-way unrolled batch loop ... */
	jb	.Ltail
.Lb4:
	mov	(%rcx), %rax		/* c0 = col[k+0] */
	movsd	(%r8), %xmm2		/* v0 = val[k+0] */
	mulsd	(%r9,%rax,8), %xmm2	/* v0 * x[c0] */
	addsd	%xmm2, %xmm1		/* acc += ... */
	mov	8(%rcx), %rax		/* c1 = col[k+1] */
	movsd	8(%r8), %xmm2
	mulsd	8(%r9,%rax,8), %xmm2
	addsd	%xmm2, %xmm1
	mov	16(%rcx), %rax		/* c2 = col[k+2] */
	movsd	16(%r8), %xmm2
	mulsd	16(%r9,%rax,8), %xmm2
	addsd	%xmm2, %xmm1
	mov	24(%rcx), %rax		/* c3 = col[k+3] */
	movsd	24(%r8), %xmm2
	mulsd	24(%r9,%rax,8), %xmm2
	addsd	%xmm2, %xmm1
	add	$32, %rcx		/* col += 4 */
	add	$32, %r8		/* val += 4 */
	sub	$4, %rsi
	cmp	$4, %rsi
	jae	.Lb4

.Ltail:					/* ... and a 1-at-a-time tail (count in 0..3) */
	test	%rsi, %rsi
	je	.Lstore
.Ltail_loop:
	mov	(%rcx), %rax
	movsd	(%r8), %xmm2
	mulsd	(%r9,%rax,8), %xmm2
	addsd	%xmm2, %xmm1
	add	$8, %rcx
	add	$8, %r8
	dec	%rsi
	jnz	.Ltail_loop

.Lstore:
	movsd	%xmm1, (%r10)		/* y[i] = acc */
	add	$8, %r10		/* y++ */
	dec	%r11
	jnz	.Lrow
.Ldone:
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
