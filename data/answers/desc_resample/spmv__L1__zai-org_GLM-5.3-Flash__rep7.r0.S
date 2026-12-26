# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     r10 = y
#
# CSR SpMV. Uses AVX2 vgatherqpd for the inner loop (4 doubles/iter,
# since the column indices are 64-bit longs), plus a scalar tail.

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	push	%rbx
	push	%r12

	xor	%rbx, %rbx			# i = 0

	# ymm5 = all ones, used to rebuild the gather mask each iteration
	vpcmpeqd %ymm5, %ymm5, %ymm5

.Lrow_loop:
	cmp	%rbx, %rdi			# i < nrows ?
	jge	.Ldone

	mov	(%rdx,%rbx,8), %rax		# rax = rowptr[i]   (k = start)
	mov	8(%rdx,%rbx,8), %r11		# r11 = rowptr[i+1] (end)

	vxorpd	%ymm6, %ymm6, %ymm6		# ymm6 = vector accumulator
	vxorpd	%xmm7, %xmm7, %xmm7		# xmm7 = scalar accumulator

	cmp	%rax, %r11
	jge	.Lcombine			# empty row -> y[i] = 0

	# r12 = start + ((end - start) / 4) * 4   (exclusive bound of flat part)
	mov	%r11, %r12
	sub	%rax, %r12
	shr	$2, %r12
	shl	$2, %r12
	add	%rax, %r12

.Lvec_loop:
	cmp	%rax, %r12
	jge	.Ltail

	# load 4 column indices (qwords)
	vmovdqu	(%rcx,%rax,8), %ymm2		# ymm2 = col[k..k+3]
	vmovapd	%ymm5, %ymm3			# ymm3 = mask (all lanes active)

	# gather x[col[k..k+3]]
	vgatherqpd %ymm0, (%r9,%ymm2,8), %ymm3

	# load val[k..k+3], multiply, accumulate
	vmovupd	(%r8,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6

	add	$4, %rax
	jmp	.Lvec_loop

.Ltail:
	cmp	%rax, %r11
	jge	.Lcombine

	mov	(%rcx,%rax,8), %rsi		# rsi = col[k]
	vmovsd	(%r8,%rax,8), %xmm1		# xmm1 = val[k]
	vmulsd	(%r9,%rsi,8), %xmm1, %xmm0	# xmm0 = val[k] * x[col[k]]
	vaddsd	%xmm0, %xmm7, %xmm7

	inc	%rax
	jmp	.Ltail

.Lcombine:
	# horizontal add of the vector accumulator into the scalar one
	vextractf128 $1, %ymm6, %xmm0
	vaddpd	%xmm0, %xmm6, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm7, %xmm7

.Lstore:
	vmovsd	%xmm7, (%r10,%rbx,8)		# y[i] = sum

	inc	%rbx
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	pop	%r12
	pop	%rbx
	ret

	.size	spmv, .-spmv
