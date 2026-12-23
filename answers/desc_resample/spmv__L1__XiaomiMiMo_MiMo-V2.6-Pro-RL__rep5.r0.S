	.file	"spmv.S"
	.text
	.globl	spmv
	.type	spmv, @function

# void spmv(long nrows, long ncols,
#           const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR SpMV:   y[i] = sum_{k = rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
# System V AMD64 argument registers:
#   %rdi = nrows          %rsi = ncols (unused here)
#   %rdx = rowptr         %rcx = col
#   %r8  = val            %r9  = x
#   y (7th argument) at 8(%rsp) on entry
#
# Persistent register map inside the loop nest:
#   %rdi = rows remaining
#   %rdx = pointer to the current rowptr[i]
#   %rcx = col base,  %r8 = val base,  %r9 = x base
#   %r15 = y pointer (advanced by 8 per row)
#
# Row-local register map:
#   %rax = k (index of the current nonzero)
#   %rsi = remaining nonzero count of the current row
#   %r10, %r11, %rbx, %r12 = fetched column indices
#   %xmm0..%xmm3 = temporary products
#   %xmm4..%xmm7 = four independent accumulators (breaks the ADD latency chain)
#
# Only SSE2 instructions are used, no external calls, and %rbx/%r12/%r15 are
# saved and restored, so the function may be called from anywhere.

spmv:
	movq	8(%rsp), %r15		# r15 = y (7th argument)

	pushq	%rbx
	pushq	%r12
	pushq	%r15

	.p2align 4
.Lrow_start:
	movq	(%rdx), %rax		# k    = rowptr[i]
	movq	8(%rdx), %rsi		# kend = rowptr[i+1]
	addq	$8, %rdx		# rowptr pointer moves to rowptr[i+1]
	subq	%rax, %rsi		# %rsi = number of nonzeros in row i

	pxor	%xmm4, %xmm4		# acc0 = +0.0
	jle	.Lrow_store		# empty row -> y[i] = 0.0

	pxor	%xmm5, %xmm5
	pxor	%xmm6, %xmm6
	pxor	%xmm7, %xmm7

	cmpq	$4, %rsi
	jl	.Ltail_entry

# ---- main loop: 4 nonzeros per iteration -------------------------------
	.p2align 4
.Lloop_4:
	movq	(%rcx,%rax,8), %r10	# col[k+0]
	movq	8(%rcx,%rax,8), %r11	# col[k+1]
	movq	16(%rcx,%rax,8), %rbx	# col[k+2]
	movq	24(%rcx,%rax,8), %r12	# col[k+3]

	movsd	(%r9,%r10,8), %xmm0	# x[col[k+0]]
	movsd	(%r9,%r11,8), %xmm1	# x[col[k+1]]
	movsd	(%r9,%rbx,8), %xmm2	# x[col[k+2]]
	movsd	(%r9,%r12,8), %xmm3	# x[col[k+3]]

	mulsd	(%r8,%rax,8), %xmm0	# val[k+0] * x[col[k+0]]
	mulsd	8(%r8,%rax,8), %xmm1
	mulsd	16(%r8,%rax,8), %xmm2
	mulsd	24(%r8,%rax,8), %xmm3

	addsd	%xmm0, %xmm4
	addsd	%xmm1, %xmm5
	addsd	%xmm2, %xmm6
	addsd	%xmm3, %xmm7

	addq	$4, %rax
	subq	$4, %rsi
	cmpq	$4, %rsi
	jge	.Lloop_4

# ---- scalar tail: 0 .. 3 nonzeros -------------------------------------
.Ltail_entry:
	testq	%rsi, %rsi
	jle	.Lrow_combine

	.p2align 4
.Ltail_loop:
	movq	(%rcx,%rax,8), %r10	# col[k]
	movsd	(%r9,%r10,8), %xmm0	# x[col[k]]
	mulsd	(%r8,%rax,8), %xmm0	# val[k] * x[col[k]]
	addsd	%xmm0, %xmm4
	addq	$1, %rax
	subq	$1, %rsi
	jg	.Ltail_loop

# ---- combine accumulators and store the result ------------------------
.Lrow_combine:
	addsd	%xmm5, %xmm4
	addsd	%xmm6, %xmm4
	addsd	%xmm7, %xmm4

.Lrow_store:
	movsd	%xmm4, (%r15)		# y[i] = sum (or 0.0 for an empty row)
	addq	$8, %r15
	decq	%rdi
	jnz	.Lrow_start

	popq	%r15
	popq	%r12
	popq	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
