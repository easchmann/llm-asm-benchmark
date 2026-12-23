# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Computes y = M * x where M is a CSR sparse matrix.
# GNU assembler, AT&T syntax, x86-64 System V.

	.text
	.globl spmv
spmv:
	# Register usage (System V):
	#   rdi = nrows
	#   rsi = ncols (unused by algorithm, kept for signature)
	#   rdx = rowptr
	#   rcx = col
	#   r8  = val
	#   r9  = x
	#   [rsp+8] = y (7th argument)

	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13

	mov	8(%rbp), %r13          # r13 = y  (output pointer)

	xor	%r12, %r12             # r12 = row index i = 0

	test	%rdi, %rdi
	jz	.Ldone

.Lrow_loop:
	# load rowptr[i] and rowptr[i+1]
	mov	(%rdx,%r12,8), %rsi    # rsi = rowptr[i]  (start)
	mov	8(%rdx,%r12,8), %rax   # rax = rowptr[i+1] (end)

	cmp	%rax, %rsi
	jae	.Lempty_row            # empty row -> y[i] = 0

	# accumulate sum of val[k] * x[col[k]] for k in [start, end)
	pxor	%xmm0, %xmm0           # xmm0 = accumulator (scalar double)

.Lnz_loop:
	# load column index
	mov	(%rcx,%rsi,8), %rbx    # rbx = col[k]

	# load x[col[k]]
	movsd	(%r9,%rbx,8), %xmm1

	# load val[k] and multiply
	mulsd	(%r8,%rsi,8), %xmm1

	# accumulate
	addsd	%xmm1, %xmm0

	inc	%rsi
	cmp	%rax, %rsi
	jb	.Lnz_loop

	movsd	%xmm0, (%r13,%r12,8)   # y[i] = sum
	jmp	.Lnext_row

.Lempty_row:
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%r13,%r12,8)   # y[i] = 0.0

.Lnext_row:
	inc	%r12
	cmp	%rdi, %r12
	jb	.Lrow_loop

.Ldone:
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	spmv, .-spmv
