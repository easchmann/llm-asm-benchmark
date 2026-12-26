/*
 * spmv — CSR sparse matrix–vector product: y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI (Linux), GNU assembler, AT&T syntax:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, 8(%rsp) = y (7th argument, on the stack)
 *
 * Per row, nonzeros are processed strictly in index order
 * k = rowptr[i] .. rowptr[i+1]-1 and folded into one scalar double
 * accumulator, so the summation is bit-for-bit identical to a
 * straightforward C row loop. Empty rows produce exactly 0.0.
 *
 * IMPORTANT: in the unrolled loop the offsets j*8 apply only to the
 * packed col[]/val[] arrays (addressed by position k). The x[] element
 * is addressed by the column index stored in col[], so its reference
 * (%r9,%rax,8) must carry NO extra offset.
 *
 * Only SSE2 is used; no calls, no callee-saved registers clobbered.
 */
	.text
	.globl	spmv
	.type	spmv, @function
	.p2align 4
spmv:
	mov	8(%rsp), %r10		/* r10 = y (7th argument, on the stack) */
	mov	%rdi, %r11		/* r11 = rows remaining */
	test	%r11, %r11
	je	.Ldone

.Lrow:					/* ---- process one row ---- */
	mov	8(%rdx), %rsi		/* rsi = rowptr[i+1] */
	sub	(%rdx), %rsi		/* rsi = count = rowptr[i+1] - rowptr[i] */
	add	$8, %rdx		/* rowptr++ (rsi held ncols, no longer needed) */
	pxor	%xmm1, %xmm1		/* acc = 0.0 (also gives y[i] = 0 for empty rows) */

	cmp	$4, %rsi		/* process count through a 4-way batch loop ... */
	jb	.Ltail
.Lb4:
	mov	(%rcx), %rax		/* c0 = col[k+0] */
	movsd	(%r8), %xmm2		/* v0 = val[k+0] */
	mulsd	(%r9,%rax,8), %xmm2	/* v0 * x[c0]      <- no offset on x */
	addsd	%xmm2, %xmm1		/* acc += v0 * x[c0] */
	mov	8(%rcx), %rax		/* c1 = col[k+1] */
	movsd	8(%r8), %xmm2		/* v1 = val[k+1] */
	mulsd	(%r9,%rax,8), %xmm2	/* v1 * x[c1]      <- no offset on x */
	addsd	%xmm2, %xmm1
	mov	16(%rcx), %rax		/* c2 = col[k+2] */
	movsd	16(%r8), %xmm2		/* v2 = val[k+2] */
	mulsd	(%r9,%rax,8), %xmm2	/* v2 * x[c2]      <- no offset on x */
	addsd	%xmm2, %xmm1
	mov	24(%rcx), %rax		/* c3 = col[k+3] */
	movsd	24(%r8), %xmm2		/* v3 = val[k+3] */
	mulsd	(%r9,%rax,8), %xmm2	/* v3 * x[c3]      <- no offset on x */
	addsd	%xmm2, %xmm1
	add	$32, %rcx		/* col += 4 */
	add	$32, %r8		/* val += 4 */
	sub	$4, %rsi
	cmp	$4, %rsi
	jae	.Lb4

.Ltail:					/* ... and a 1-at-a-time tail (count = 0..3) */
	test	%rsi, %rsi
	je	.Lstore
.Ltail_loop:
	mov	(%rcx), %rax		/* c = col[k] */
	movsd	(%r8), %xmm2		/* v = val[k] */
	mulsd	(%r9,%rax,8), %xmm2	/* v * x[c] */
	addsd	%xmm2, %xmm1		/* acc += v * x[c] */
	add	$8, %rcx		/* col++ */
	add	$8, %r8			/* val++ */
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
