#  y[i] = sum( val[k] * x[col[k]] ), for rowptr[i] <= k < rowptr[i+1]   (CSR layout)
#
#  void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y);
#
#  System V AMD64 ABI:
#      %rdi = nrows      %rsi = ncols      %rdx = rowptr     %rcx = col
#      %r8  = val        %r9  = x          16(%rbp) = y
#
#  The additions of the partial sums are issued strictly one after the other
#  in increasing k order, so the result is exactly the same as the obvious
#  scalar C code  "s += val[k] * x[col[k]]".

	.file	"spmv.S"

	.text

	.globl	spmv
	.type	spmv,@function
	.align	16
spmv:
	pushq	%rbp
	movq	%rsp, %rbp		# frame; no calls made, so no stack
					# alignment work is needed
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	16(%rbp), %r12		# r12 = y (cursor)
	movq	%rdx, %r13		# r13 = rowptr (cursor)
	movq	%rcx, %r14		# r14 = col (base)
	movq	%r8, %r15		# r15 = val (base)
	leaq	(%rdx,%rdi,8), %rbx	# rbx = &rowptr[nrows]  (stop address)
					# r9  = x (base, untouched)

.Lrow:
	cmpq	%rbx, %r13		# all rows done?  (i == nrows)
	jae	.Ldone
					# we read rowptr[i+1] at 8(%r13),
					# which is valid for every i < nrows.
	movq	(%r13), %rax		# rax = kstart = rowptr[i]
	movq	8(%r13), %r11		# r11 = kend   = rowptr[i+1]
	movq	%r11, %rdx
	subq	%rax, %rdx		# rdx = n      = number of non-zeros
	je	.Lempty			# empty row  =>  y[i] = 0.0

	movq	%rax, %r10
	shlq	$3, %r10		# r10 = 8*kstart
	leaq	(%r14,%r10), %rdi	# rdi = &col[kstart]
	leaq	(%r15,%r10), %rsi	# rsi = &val[kstart]
	pxor	%xmm0, %xmm0		# s = 0.0

	cmpq	$1, %rdx
	je	.Lsingle		# one element: no loop needed

	movq	%rdx, %r10
	shrq	$1, %r10		# n/2 pairs >= 1
.Lpair:
	movq	(%rdi), %rax		# col[k]
	movq	8(%rdi), %rcx		# col[k+1]
	movsd	(%rsi), %xmm2		# val[k]
	movsd	8(%rsi), %xmm3		# val[k+1]
	mulsd	(%r9,%rax,8), %xmm2	# t0 = val[k]   * x[col[k]]
	mulsd	(%r9,%rcx,8), %xmm3	# t1 = val[k+1] * x[col[k+1]]
	addsd	%xmm2, %xmm0		# s += t0
	addsd	%xmm3, %xmm0		# s += t1
	addq	$16, %rdi
	addq	$16, %rsi
	decq	%r10
	jnz	.Lpair

	testb	$1, %dl			# odd leftover?
	je	.Lstore
	movq	(%rdi), %rax
	movsd	(%rsi), %xmm2
	mulsd	(%r9,%rax,8), %xmm2
	addsd	%xmm2, %xmm0
	jmp	.Lstore

.Lsingle:
	movq	(%rdi), %rax		# col[k]
	movsd	(%rsi), %xmm2		# val[k]
	mulsd	(%r9,%rax,8), %xmm2	# val[k] * x[col[k]]
	addsd	%xmm2, %xmm0		# s += that product

.Lstore:
	movsd	%xmm0, (%r12)		# y[i] = s
	jmp	.Lnext

.Lempty:
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%r12)		# y[i] = +0.0

.Lnext:
	addq	$8, %r13		# advance to rowptr[i+1]
	addq	$8, %r12		# advance to y[i+1]
	jmp	.Lrow

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
