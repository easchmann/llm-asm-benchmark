# spmv.S -- CSR sparse matrix times dense vector (x86-64, System V, GNU as, AT&T)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,      8(%rsp) = y  (7th arg on stack; fetched
#   before any push, since pushes would shift its slot)
#
# Inner loop: 4 nonzeros per iteration using vgatherqpd (AVX2) to fetch
# x[col[j..j+3]], multiply by val[j..j+3], accumulate in ymm0.
# Per row: horizontal reduction of ymm0, then a scalar tail for the
# remaining 0-3 nonzeros.  cp/vp (rbx/r12) run continuously through
# col/val across rows, since CSR row segments are contiguous.

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r11		# r11 = y  (must load before pushes)
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	(%rdx), %rax		# rax = rowptr[0] (not assumed 0)
	leaq	(%rcx,%rax,8), %rbx	# rbx = cp  = col + rowptr[0]
	leaq	(%r8,%rax,8), %r12	# r12 = vp  = val + rowptr[0]
	# rdi already holds nrows; used as the row counter (>= 1)

.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 4 partial sums = 0
	movq	(%rdx), %rax		# start = rowptr[i]
	movq	8(%rdx), %r10		# end   = rowptr[i+1]
	addq	$8, %rdx		# advance rowptr
	subq	%rax, %r10
	movq	%r10, %r13		# r13 = cnt = nnz in this row (maybe 0)

	cmpq	$4, %r13
	jb	.Lreduce		# fewer than 4 left: skip vector loop
.Lvec:
	vmovdqu	(%rbx), %ymm1		# 4 column indices
	vpcmpeqd	%ymm4, %ymm4, %ymm4	# all-ones mask (gather clears it)
	vgatherqpd	%ymm4, (%r9,%ymm1,8), %ymm2	# ymm2 = x[col[j..j+3]]
	vmovupd	(%r12), %ymm3		# 4 values
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rbx
	addq	$32, %r12
	subq	$4, %r13
	cmpq	$4, %r13
	jae	.Lvec

.Lreduce:				# reduce ymm0 to scalar in xmm0[0]
	vextractf128	$1, %ymm0, %xmm5
	vaddpd	%xmm5, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0

	testq	%r13, %r13
	je	.Lstore			# no remainder
.Ltail:
	movq	(%rbx), %rax		# column index of this nonzero
	vmovsd	(%r9,%rax,8), %xmm5	# x[col]
	vmulsd	(%r12), %xmm5, %xmm5	# * val
	vaddsd	%xmm5, %xmm0, %xmm0
	addq	$8, %rbx
	addq	$8, %r12
	decq	%r13
	jne	.Ltail

.Lstore:
	vmovsd	%xmm0, (%r11)		# y[i] = sum
	addq	$8, %r11
	decq	%rdi
	jne	.Lrow			# loop over all rows

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
