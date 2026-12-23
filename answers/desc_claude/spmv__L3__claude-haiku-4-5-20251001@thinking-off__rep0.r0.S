/* Sparse matrix-vector multiplication (SpMV) in CSR format
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col, 
 *           const double *val, const double *x, double *y)
 * 
 * Arguments (System V AMD64 ABI):
 * rdi = nrows
 * rsi = ncols
 * rdx = rowptr
 * rcx = col
 * r8  = val
 * r9  = x
 * rsp+8 = y (on the stack after call)
 */

	.text
	.globl spmv
	.type spmv, @function

spmv:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp		/* Align stack to 16 bytes and make room for local var */
	
	/* Get y from the stack (at rsp+48 after all pushes and sub) */
	mov	56(%rsp), %r10	/* r10 = y */
	
	/* Handle edge case: nrows <= 0 */
	test	%rdi, %rdi
	jle	.L_return
	
	/* r11 = 0 (row index) */
	xor	%r11, %r11
	
.L_row_loop:
	cmp	%r11, %rdi
	jle	.L_return
	
	/* Get row start and end indices from rowptr */
	mov	(%rdx, %r11, 8), %r12	/* r12 = rowptr[row] */
	mov	8(%rdx, %r11, 8), %r13	/* r13 = rowptr[row+1] */
	
	/* Initialize y[row] = 0.0 */
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%r10, %r11, 8)
	
	/* Check if row is empty */
	cmp	%r12, %r13
	jle	.L_next_row
	
	/* Process nonzeros in this row */
	mov	%r12, %r14		/* r14 = current nonzero index */
	pxor	%xmm1, %xmm1	/* xmm1 = accumulator (starts at 0.0) */
	
.L_nz_loop:
	cmp	%r14, %r13
	jle	.L_accumulate_done
	
	/* Get column index: col[nz_idx] */
	mov	(%rcx, %r14, 8), %r15	/* r15 = col[nz_idx] */
	
	/* Get value: val[nz_idx] */
	movsd	(%r8, %r14, 8), %xmm2	/* xmm2 = val[nz_idx] */
	
	/* Get x[col[nz_idx]] */
	movsd	(%r9, %r15, 8), %xmm3	/* xmm3 = x[col[nz_idx]] */
	
	/* Multiply and accumulate */
	mulsd	%xmm3, %xmm2		/* xmm2 = val[nz_idx] * x[col[nz_idx]] */
	addsd	%xmm2, %xmm1		/* xmm1 += xmm2 */
	
	inc	%r14
	jmp	.L_nz_loop
	
.L_accumulate_done:
	/* Store result in y[row] */
	movsd	%xmm1, (%r10, %r11, 8)
	
.L_next_row:
	inc	%r11
	jmp	.L_row_loop
	
.L_return:
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size spmv, .-spmv
