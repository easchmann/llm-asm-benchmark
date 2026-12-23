# ---------------------------------------------------------------------------
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix - dense vector product, y = A * x.
#
# System V AMD64 registers on entry:
#   rdi = nrows        rsi = ncols (unused here)
#   rdx = rowptr       rcx = col        r8  = val
#   r9  = x            [rsp+8] = y      (first stack argument)
#
# Register usage inside the kernel:
#   rdi - rows remaining
#   rdx - walks rowptr[] so that 8(%rdx) is rowptr[i+1]
#   rsi - base pointer of col[]
#   rcx - current position in col[] (walks the nonzeros)
#   r8  - current position in val[] (walks the nonzeros)
#   r9  - x[]
#   r10 - end pointer of the current row's segment in col[]
#   r11 - current output slot in y[]
#   rax - scratch (column indices)
#   xmm0/xmm3 - two partial accumulators, combined at end of each row
# ---------------------------------------------------------------------------
	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r11		# y
	movq	%rcx, %rsi		# rsi = base of col[] (ncols not needed)

.Lrow_loop:
	movq	8(%rdx), %rax		# rowptr[i+1]
	leaq	(%rsi,%rax,8), %r10	# one-past-end pointer of col[] for row i
	pxor	%xmm0, %xmm0		# accumulator A
	pxor	%xmm3, %xmm3		# accumulator B

.Linner:				# process two nonzeros per iteration
	movq	%r10, %rax
	subq	%rcx, %rax		# bytes of nonzeros left in this row
	cmpq	$16, %rax
	jb	.Ltail

	movq	(%rcx), %rax		# col[k]
	movsd	(%r9,%rax,8), %xmm1	# x[col[k]]
	movsd	(%r8), %xmm2		# val[k]
	mulsd	%xmm2, %xmm1
	movq	8(%rcx), %rax		# col[k+1]
	addsd	%xmm1, %xmm0
	movsd	8(%r8), %xmm2		# val[k+1]
	movsd	(%r9,%rax,8), %xmm1	# x[col[k+1]]
	mulsd	%xmm2, %xmm1
	addq	$16, %rcx
	addq	$16, %r8
	addsd	%xmm1, %xmm3
	jmp	.Linner

.Ltail:					# odd leftover element, if any
	cmpq	%r10, %rcx
	jae	.Lrow_end
	movq	(%rcx), %rax		# col[k]
	movsd	(%r9,%rax,8), %xmm1	# x[col[k]]
	mulsd	(%r8), %xmm1		# * val[k]
	addsd	%xmm1, %xmm0
	addq	$8, %rcx
	addq	$8, %r8
	jmp	.Ltail

.Lrow_end:
	addsd	%xmm3, %xmm0		# A += B
	movsd	%xmm0, (%r11)		# y[i] = sum
	addq	$8, %r11		# advance y
	addq	$8, %rdx		# next rowptr entry
	decq	%rdi
	jne	.Lrow_loop
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
