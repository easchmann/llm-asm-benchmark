# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product:
#   for (long i = 0; i < nrows; i++) {
#       double s = 0.0;
#       for (long k = rowptr[i]; k < rowptr[i+1]; k++)
#           s += val[k] * x[col[k]];
#       y[i] = s;
#   }
#
# System V AMD64 args:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x,
#   y = first stack argument at 8(%rsp) on entry.

	.text
	.globl spmv
	.type  spmv, @function
spmv:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# y pointer (stack argument, now at 48(%rsp) after 5 pushes)
	mov	48(%rsp), %r10

	mov	%rdi, %r11		# r11 = nrows
	xor	%ebx, %ebx		# rbx = i = 0

.Lrow_loop:
	cmp	%r11, %rbx
	jge	.Ldone
	mov	(%rdx,%rbx,8), %r12	# r12 = rowptr[i]     (k start)
	mov	8(%rdx,%rbx,8), %r13	# r13 = rowptr[i + 1] (k end)
	pxor	%xmm0, %xmm0		# accumulator s = 0.0
	mov	%r12, %r14		# r14 = k

	cmp	%r13, %r14
	jge	.Lstore			# empty row

.Lk_loop:
	mov	(%rcx,%r14,8), %r15	# r15 = col[k]
	movsd	(%r9,%r15,8), %xmm1	# x[col[k]]
	movsd	(%r8,%r14,8), %xmm2	# val[k]
	mulsd	%xmm1, %xmm2		# val[k] * x[col[k]]
	addsd	%xmm2, %xmm0		# s += ...
	inc	%r14
	cmp	%r13, %r14
	jl	.Lk_loop

.Lstore:
	movsd	%xmm0, (%r10,%rbx,8)	# y[i] = s
	inc	%rbx
	jmp	.Lrow_loop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	spmv, .-spmv
