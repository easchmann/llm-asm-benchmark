/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR sparse matrix - dense vector multiply, y = A * x.
 *
 * System V AMD64 calling convention:
 *   rdi = nrows
 *   rsi = ncols
 *   rdx = rowptr   (nrows+1 longs)
 *   rcx = col      (longs, column indices)
 *   r8  = val      (doubles)
 *   r9  = x        (doubles, ncols elements)
 *   [rsp+8] = y    (doubles, nrows elements, output only)
 *
 * Since the CSR nonzeros are stored contiguously across rows, the col/val
 * pointers are simply advanced row by row; the number of nonzeros advanced
 * for row i equals rowptr[i+1] - rowptr[i], which lands the pointers exactly
 * at the start of row i+1 (empty rows are handled automatically).
 *
 * The inner loop keeps alternating scalar multiply-accumulate operations in
 * flight using two independent accumulators (broken dependency chain), and
 * is unrolled by two. Register r11 is reused as scratch after the row end
 * has been consumed.
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	push	%rbx			/* callee-saved, used for y pointer      */
	mov	16(%rsp), %rbx		/* y (7th argument, on the stack)        */

	test	%rdi, %rdi
	jz	.Ldone

.Lrow_loop:
	mov	(%rdx), %r10		/* r10 = rowptr[i]     (start)           */
	mov	8(%rdx), %r11		/* r11 = rowptr[i+1]   (end)             */
	add	$8, %rdx		/* advance rowptr to entry i+1           */

	mov	%r11, %rsi
	sub	%r10, %rsi		/* rsi = nonzeros in this row            */

	xorps	%xmm5, %xmm5		/* acc0 = 0.0                            */
	xorps	%xmm6, %xmm6		/* acc1 = 0.0                            */
	test	%rsi, %rsi
	jz	.Lstore			/* empty row: y[i] = 0                   */

	test	$1, %rsi		/* odd nonzero count?                    */
	jz	.Lpairs
	/* --- odd singleton iteration ----------------------------------- */
	mov	(%rcx), %rax		/* rax = col[k]                          */
	movsd	(%r8), %xmm0		/* xmm0 = val[k]                         */
	mulsd	(%r9,%rax,8), %xmm0	/* xmm0 = val[k] * x[col[k]]             */
	addsd	%xmm0, %xmm5
	add	$8, %rcx
	add	$8, %r8
	dec	%rsi

.Lpairs:
	cmp	$2, %rsi
	jb	.Lcombine		/* nothing (left) to pair up             */
.Lpair_loop:
	mov	(%rcx), %rax		/* rax = col[k]                          */
	mov	8(%rcx), %r11		/* r11 = col[k+1]                        */
	movsd	(%r8), %xmm0		/* xmm0 = val[k]                         */
	movsd	8(%r8), %xmm1		/* xmm1 = val[k+1]                       */
	mulsd	(%r9,%rax,8), %xmm0	/* val[k]   * x[col[k]]                  */
	mulsd	(%r9,%r11,8), %xmm1	/* val[k+1] * x[col[k+1]]                */
	addsd	%xmm0, %xmm5		/* independent accumulator 0             */
	addsd	%xmm1, %xmm6		/* independent accumulator 1             */
	add	$16, %rcx
	add	$16, %r8
	sub	$2, %rsi
	ja	.Lpair_loop

.Lcombine:
	addsd	%xmm6, %xmm5		/* fold second accumulator               */

.Lstore:
	movsd	%xmm5, (%rbx)		/* y[i] = row sum                        */
	add	$8, %rbx		/* advance y to row i+1                  */
	dec	%rdi
	jnz	.Lrow_loop

.Ldone:
	pop	%rbx
	ret
	.size	spmv, .-spmv
