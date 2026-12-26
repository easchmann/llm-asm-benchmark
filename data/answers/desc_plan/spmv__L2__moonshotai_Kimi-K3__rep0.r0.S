# spmv.S -- y = M x, sparse matrix in CSR format
# x86-64, System V AMD64, GNU assembler (AT&T syntax)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments: rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#            r8 = val, r9 = x, [rsp+8] = y (7th argument)
#
# Register use in the body:
#   rdi = nrows (loop bound)      rsi = i (row counter; ncols unneeded)
#   rdx = rowptr                  rcx = col
#   r8  = val                     r9  = x
#   r10 = y                       r11 = rowptr[i+1] (end of current row)
#   rax = k (nonzero index)       rbx = scratch (k+4, then col[k])
#   ymm0 = 4x double accumulator, xmm1 = scalar remainder accumulator
#   ymm2 = gathered col indices,  ymm3 = gather mask (all ones)
#   ymm4 = gathered x[col[k]],    ymm5 = val / products, xmm2 = scratch

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r10			# r10 = y (7th arg, load before any push)
	pushq	%rbx				# save the only callee-saved reg we use
	xorl	%esi, %esi			# i = 0 (rsi free: ncols is not needed)
	movq	(%rdx), %rax			# k = rowptr[0] (running row start)

	# Outer loop over rows; nrows >= 1, and the invariant rax == rowptr[i]
	# holds on entry to each iteration (scalar loop ends with rax == r11).
.Lrow_loop:
	movq	8(%rdx,%rsi,8), %r11		# r11 = rowptr[i+1] = end of row i
	vxorpd	%ymm0, %ymm0, %ymm0		# vector accumulator = 0
	vxorpd	%xmm1, %xmm1, %xmm1		# scalar accumulator = 0

	# ---- 4-wide AVX2 loop over the nonzeros of row i ----
.Lvec_test:
	leaq	4(%rax), %rbx			# rbx = k+4
	cmpq	%r11, %rbx
	jg	.Lscalar_test			# fewer than 4 elements remain
	vmovdqu	(%rcx,%rax,8), %ymm2		# ymm2 = col[k..k+3]
	vpcmpeqd %ymm3, %ymm3, %ymm3		# rebuild all-ones mask (gather clears it)
	vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4	# ymm4 = x[col[k..k+3]]
	vmovupd	(%r8,%rax,8), %ymm5		# ymm5 = val[k..k+3]
	vmulpd	%ymm4, %ymm5, %ymm5		# products
	vaddpd	%ymm5, %ymm0, %ymm0		# accumulate
	addq	$4, %rax
	jmp	.Lvec_test

	# ---- scalar SSE/AVX remainder: 0..3 leftover nonzeros of row i ----
.Lscalar_test:
	cmpq	%r11, %rax
	jge	.Lreduce			# k >= end: row finished
	movq	(%rcx,%rax,8), %rbx		# rbx = col[k]
	vmovsd	(%r9,%rbx,8), %xmm2		# xmm2 = x[col[k]]
	vmulsd	(%r8,%rax,8), %xmm2, %xmm2	# xmm2 = val[k] * x[col[k]]
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$1, %rax
	jmp	.Lscalar_test

	# ---- horizontal reduction of ymm0, merge remainder, store y[i] ----
.Lreduce:					# rax == r11 = next row's start
	vextractf128 $1, %ymm0, %xmm2		# xmm2 = lanes 2,3
	vaddpd	%xmm2, %xmm0, %xmm0		# [s0+s2, s1+s3]
	vunpckhpd %xmm0, %xmm0, %xmm2		# xmm2 low = s1+s3
	vaddsd	%xmm2, %xmm0, %xmm0		# full vector sum in low lane
	vaddsd	%xmm1, %xmm0, %xmm0		# + scalar remainder
	vmovsd	%xmm0, (%r10,%rsi,8)		# y[i] = sum

	addq	$1, %rsi
	cmpq	%rdi, %rsi
	jl	.Lrow_loop			# while i < nrows

	vzeroupper				# avoid AVX->SSE transition penalties
	popq	%rbx
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
