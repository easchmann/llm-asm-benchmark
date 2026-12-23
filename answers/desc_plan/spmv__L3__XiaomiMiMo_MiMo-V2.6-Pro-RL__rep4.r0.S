/*
 * spmv - sparse matrix-vector multiply in CSR format (y = A*x)
 *
 * System V AMD64 ABI:
 *   %rdi = nrows, %rsi = ncols, %rdx = rowptr, %rcx = col,
 *   %r8  = val,  %r9 = x,  y = 7th argument on the stack (8(%rsp)).
 *
 * Per row:  y[i] = sum_j val[j] * x[col[j]],  j in [rowptr[i], rowptr[i+1]).
 * Four nonzeros at a time are processed with AVX2 (vgatherqpd), the remaining
 * 0..3 elements with scalar SSE2.  Empty rows simply store 0.0.
 */

	.file	"spmv.s"
	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function
spmv:
	# ---- prologue -------------------------------------------------
	movq	8(%rsp), %r11		# y  (7th argument, read before pushing)
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%r11, %r12		# r12 = running pointer into y
	movq	%rdx, %r13		# r13 = running pointer into rowptr
	movq	%rcx, %r14		# r14 = base of col
	movq	%r8,  %r15		# r15 = base of val
	# %r9 = base of x (unchanged), %rdi = rows still to process

.Lrow:
	movq	0(%r13), %rax		# start = rowptr[i]
	movq	8(%r13), %r10		# end   = rowptr[i+1]   (in bounds: nrows+1 entries)
	addq	$8, %r13
	subq	$1, %rdi

	leaq	(%r14, %rax, 8), %rcx	# &col[start]
	leaq	(%r15, %rax, 8), %r8	# &val[start]
	subq	%rax, %r10		# nnz = end - start

	movq	%r10, %rsi
	shrq	$2, %rsi		# n4 = number of full 4-element chunks
	andq	$3, %r10		# nt = leftover elements (0..3)
	movq	%r10, %rdx

	vxorpd	%ymm0,  %ymm0,  %ymm0	# vector accumulator (4 lanes)
	vxorpd	%xmm10, %xmm10, %xmm10	# scalar tail accumulator

	testq	%rsi, %rsi
	jz	.Ltail

	.p2align 4
.Lvec:					# 4 nonzeros per iteration
	vmovdqu	(%rcx), %ymm2		# 4 column indices
	vpcmpeqd %ymm3, %ymm3, %ymm3	# mask = all ones (gather zeroes it)
	vgatherqpd %ymm3, (%r9, %ymm2, 8), %ymm4	# 4 elements of x
	vmovupd	(%r8), %ymm1		# 4 values
	vmulpd	%ymm4, %ymm1, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$32, %rcx
	addq	$32, %r8
	subq	$1, %rsi
	jnz	.Lvec

.Ltail:					# 0..3 leftover nonzeros, scalar
	testq	%rdx, %rdx
	jz	.Lreduce

	.p2align 4
.Ltailloop:
	movq	(%rcx), %rax		# column index
	vmovsd	(%r9, %rax, 8), %xmm11	# x[col]
	vmovsd	(%r8), %xmm12		# val
	vmulsd	%xmm12, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	addq	$8, %rcx
	addq	$8, %r8
	subq	$1, %rdx
	jnz	.Ltailloop

.Lreduce:
	vhaddpd	%ymm0, %ymm0, %ymm5	# [a0+a1, a0+a1, a2+a3, a2+a3]
	vextractf128 $1, %ymm5, %xmm6	# [a2+a3, ...]
	vaddsd	%xmm6, %xmm5, %xmm5	# a0+a1+a2+a3
	vaddsd	%xmm10, %xmm5, %xmm5	# plus scalar tail (0.0 for empty rows)
	vmovsd	%xmm5, (%r12)		# y[i]
	addq	$8, %r12

	testq	%rdi, %rdi
	jnz	.Lrow

	# ---- epilogue -------------------------------------------------
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
