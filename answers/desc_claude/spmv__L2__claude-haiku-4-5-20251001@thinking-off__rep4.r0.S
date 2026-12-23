/* x86-64 assembly implementation of sparse matrix-vector multiplication (SpMV)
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
 * rsp+8 = y (stack argument)
 */

.section .text
.globl spmv
.type spmv, @function

spmv:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	/* Get y pointer from stack */
	mov 16(%rbp), %r10          /* r10 = y */
	
	/* rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y */
	
	/* Check if nrows <= 0 */
	cmp $0, %rdi
	jle .done
	
	/* r11 = current row index (0 to nrows-1) */
	xor %r11, %r11              /* r11 = 0 */
	
.row_loop:
	cmp %r11, %rdi               /* while row < nrows */
	jle .done
	
	/* Get row start and end indices */
	mov (%rdx,%r11,8), %r12      /* r12 = rowptr[row] */
	mov 8(%rdx,%r11,8), %r13     /* r13 = rowptr[row+1] */
	
	/* Initialize accumulator for this row */
	xorpd %xmm0, %xmm0           /* xmm0 = 0.0 (double) */
	
	/* Check if row is empty */
	cmp %r12, %r13
	jle .empty_row
	
	/* r14 = current non-zero index */
	mov %r12, %r14
	
.nnz_loop:
	cmp %r14, %r13               /* while nnz_idx < row_end */
	jle .row_done
	
	/* Get column index */
	mov (%rcx,%r14,8), %r15      /* r15 = col[nnz_idx] */
	
	/* Load value and x[col] */
	movsd (%r8,%r14,8), %xmm1    /* xmm1 = val[nnz_idx] */
	movsd (%r9,%r15,8), %xmm2    /* xmm2 = x[col] */
	
	/* Multiply and accumulate */
	mulsd %xmm2, %xmm1           /* xmm1 = val[nnz_idx] * x[col] */
	addsd %xmm1, %xmm0           /* xmm0 += val[nnz_idx] * x[col] */
	
	/* Next non-zero */
	inc %r14
	jmp .nnz_loop
	
.row_done:
	/* Store result in y[row] */
	movsd %xmm0, (%r10,%r11,8)   /* y[row] = xmm0 */
	
	/* Next row */
	inc %r11
	jmp .row_loop
	
.empty_row:
	/* Store 0.0 in y[row] for empty rows */
	movsd %xmm0, (%r10,%r11,8)
	inc %r11
	jmp .row_loop
	
.done:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

.size spmv, .-spmv
