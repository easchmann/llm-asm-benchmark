	.text
	.globl	spmv
	.type	spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, [rsp+8] = y
spmv:
	movq	8(%rsp), %r10		# r10 = y (read stack arg before push)
	pushq	%rbx			# rbx = row end (callee-saved)

	xorl	%esi, %esi		# i = 0 (recycle ncols register)
	testq	%rdi, %rdi
	jle	.Ldone			# nrows <= 0: nothing to do

.Lrow:
	movq	(%rdx,%rsi,8), %r11	# k   = rowptr[i]
	movq	8(%rdx,%rsi,8), %rbx	# end = rowptr[i+1]

	vxorpd	%ymm1, %ymm1, %ymm1	# vector accumulator = 0

	# vend = k + ((end - k) & -4): bound of the 4-wide vector loop
	movq	%rbx, %rax
	subq	%r11, %rax
	andq	$-4, %rax
	addq	%r11, %rax

# --- vector loop: 4 nonzeros per iteration, while k < vend ---
.Lvec:
	cmpq	%rax, %r11
	jge	.Lreduce
	vmovdqu	(%rcx,%r11,8), %ymm0		# col[k..k+3] (64-bit indices)
	vpcmpeqd %ymm3, %ymm3, %ymm3		# gather mask = all ones
	vpxor	%ymm2, %ymm2, %ymm2		# clear gather destination
	vgatherqpd %ymm3, (%r9,%ymm0,8), %ymm2	# x[col[k..k+3]]
	vmovupd	(%r8,%r11,8), %ymm4		# val[k..k+3]
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1		# accumulate products
	addq	$4, %r11
	jmp	.Lvec

# --- horizontal reduction: ymm1 (4 partial sums) -> xmm1 low lane ---
.Lreduce:
	vextractf128 $1, %ymm1, %xmm0
	vaddpd	%xmm0, %xmm1, %xmm1		# fold high 128 bits in
	vunpckhpd %xmm1, %xmm1, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1		# fold lane 1 into lane 0

# --- scalar tail: remaining (count & 3) nonzeros, while k < end ---
.Ltail:
	cmpq	%rbx, %r11
	jge	.Lstore
	movq	(%rcx,%r11,8), %rax		# col[k]
	vmovsd	(%r9,%rax,8), %xmm0		# x[col[k]]
	vmulsd	(%r8,%r11,8), %xmm0, %xmm0	# * val[k]
	vaddsd	%xmm0, %xmm1, %xmm1
	incq	%r11
	jmp	.Ltail

.Lstore:
	vmovsd	%xmm1, (%r10,%rsi,8)	# y[i] = row sum
	incq	%rsi
	cmpq	%rdi, %rsi
	jl	.Lrow

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
