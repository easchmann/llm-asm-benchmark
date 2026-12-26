	.text
	.globl	spmv
	.type	spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     y passed on stack at 8(%rsp) on entry.
#
# Register usage:
#   rax = row index i
#   rsi = running nonzero index k
#   r11 = number of nonzeros left in current row
#   r10 = y
#   rbx, r12, r13, r14 = column-index scratch
#   ymm0, ymm6 = vector accumulators, xmm0 = scalar accumulator

spmv:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	mov	40(%rsp), %r10		# y (7th argument)

	test	%rdi, %rdi
	jle	.Ldone
	xor	%eax, %eax		# i = 0

	.p2align 4
.Lrow_loop:
	mov	(%rdx,%rax,8), %rsi	# k = rowptr[i]
	mov	8(%rdx,%rax,8), %r11
	sub	%rsi, %r11		# r11 = rowptr[i+1] - rowptr[i] (row nnz)

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulators
	vxorpd	%ymm6, %ymm6, %ymm6

	cmp	$8, %r11
	jl	.Ltry4

	# main loop: 8 nonzeros per iteration, two 4-wide accumulators
	.p2align 4
.Lloop8:
	mov	(%rcx,%rsi,8), %rbx	# col[k+0..3]
	mov	8(%rcx,%rsi,8), %r12
	mov	16(%rcx,%rsi,8), %r13
	mov	24(%rcx,%rsi,8), %r14
	vmovsd	(%r9,%rbx,8), %xmm1	# gather x[col[k+0..3]]
	vmovhpd	(%r9,%r12,8), %xmm1, %xmm1
	vmovsd	(%r9,%r13,8), %xmm2
	vmovhpd	(%r9,%r14,8), %xmm2, %xmm2
	vinsertf128 $1, %xmm2, %ymm1, %ymm1
	vmovupd	(%r8,%rsi,8), %ymm3	# val[k+0..3]
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	mov	32(%rcx,%rsi,8), %rbx	# col[k+4..7]
	mov	40(%rcx,%rsi,8), %r12
	mov	48(%rcx,%rsi,8), %r13
	mov	56(%rcx,%rsi,8), %r14
	vmovsd	(%r9,%rbx,8), %xmm4	# gather x[col[k+4..7]]
	vmovhpd	(%r9,%r12,8), %xmm4, %xmm4
	vmovsd	(%r9,%r13,8), %xmm5
	vmovhpd	(%r9,%r14,8), %xmm5, %xmm5
	vinsertf128 $1, %xmm5, %ymm4, %ymm4
	vmovupd	32(%r8,%rsi,8), %ymm7	# val[k+4..7]
	vmulpd	%ymm4, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6

	add	$8, %rsi
	sub	$8, %r11
	cmp	$8, %r11
	jge	.Lloop8

.Ltry4:
	cmp	$4, %r11
	jl	.Lreduce
	mov	(%rcx,%rsi,8), %rbx	# one 4-wide group
	mov	8(%rcx,%rsi,8), %r12
	mov	16(%rcx,%rsi,8), %r13
	mov	24(%rcx,%rsi,8), %r14
	vmovsd	(%r9,%rbx,8), %xmm1
	vmovhpd	(%r9,%r12,8), %xmm1, %xmm1
	vmovsd	(%r9,%r13,8), %xmm2
	vmovhpd	(%r9,%r14,8), %xmm2, %xmm2
	vinsertf128 $1, %xmm2, %ymm1, %ymm1
	vmovupd	(%r8,%rsi,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	add	$4, %rsi
	sub	$4, %r11

.Lreduce:
	vaddpd	%ymm6, %ymm0, %ymm0	# merge accumulators
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# horizontal sum in xmm0

	test	%r11, %r11		# 0..3 leftover nonzeros
	jle	.Lstore
	.p2align 4
.Ltail:
	mov	(%rcx,%rsi,8), %rbx
	vmovsd	(%r8,%rsi,8), %xmm2
	vmulsd	(%r9,%rbx,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	add	$1, %rsi
	sub	$1, %r11
	jne	.Ltail

.Lstore:
	vmovsd	%xmm0, (%r10,%rax,8)	# y[i] = sum
	add	$1, %rax
	cmp	%rdi, %rax
	jl	.Lrow_loop

.Ldone:
	vzeroupper
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
