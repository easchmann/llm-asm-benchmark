	.text
	.globl	atax
	.type	atax, @function
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# r10 = column index j, r11 = n & -4 (end of vector part)
atax:
	# r11 = n rounded down to a multiple of 4
	movq	%rsi, %r11
	andq	$-4, %r11

	# ---- set every element of y to 0 ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d			# j = 0
.Lclear_vec:
	cmpq	%r11, %r10
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rsi, %r10
	jge	.Lclear_done
	vmovsd	%xmm0, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lclear_scalar
.Lclear_done:

	# ---- row loop: rdi rows remaining, rdx = &A[i][0], r9 = &tmp[i] ----
.Lrow:
	# dot product s = sum_j A[i][j] * x[j]
	vxorpd	%ymm0, %ymm0, %ymm0		# 4 partial sums
	xorl	%r10d, %r10d			# j = 0
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_hsum
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	(%rcx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_hsum:
	# fold the 4 lanes of ymm0 into the low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
.Ldot_scalar:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %r10
	jmp	.Ldot_scalar
.Ldot_done:
	# tmp[i] = s
	vmovsd	%xmm0, (%r9)
	# broadcast s to all 4 lanes
	vbroadcastsd	(%r9), %ymm1

	# y[j] += A[i][j] * s for all j
	xorl	%r10d, %r10d			# j = 0
.Lupd_vec:
	cmpq	%r11, %r10
	jge	.Lupd_scalar
	vmovupd	(%rdx,%r10,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r8,%r10,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %r10
	jge	.Lupd_done
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r8,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lupd_scalar
.Lupd_done:

	# advance to the next row
	leaq	(%rdx,%rsi,8), %rdx		# rdx += 8*n
	addq	$8, %r9				# r9  = &tmp[i+1]
	decq	%rdi
	jg	.Lrow

	vzeroupper
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
