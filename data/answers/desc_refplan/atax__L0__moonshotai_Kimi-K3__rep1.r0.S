	.text
	.globl	atax
	.type	atax, @function
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# rdi = m, rsi = n, rdx = A (row pointer), rcx = x, r8 = y, r9 = tmp
# r10 = column index j, r11 = n & -4 (end of 4-wide vector part)
atax:
	movq	%rsi, %r11
	andq	$-4, %r11		# r11 = n rounded down to a multiple of 4

	# ---- y[0..n-1] = 0.0 ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%r10, %r10
.Lclear_vec:
	cmpq	%r11, %r10
	jae	.Lclear_tail
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_vec
.Lclear_tail:
	cmpq	%rsi, %r10
	jae	.Lclear_done
	vmovsd	%xmm0, (%r8,%r10,8)
	incq	%r10
	jmp	.Lclear_tail
.Lclear_done:

	# ---- for each row i: rdx = A + 8*n*i, r9 = tmp + i ----
.Lrow:
	# s = dot(A[i][0..n-1], x[0..n-1])
	vxorpd	%ymm0, %ymm0, %ymm0	# 4-lane accumulator
	xorq	%r10, %r10
.Ldot_vec:
	cmpq	%r11, %r10
	jae	.Ldot_hsum
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	(%rcx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_hsum:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# add high 128 bits onto low
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# add lane 1 onto lane 0
.Ldot_tail:
	cmpq	%rsi, %r10
	jae	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Ldot_tail
.Ldot_done:
	vmovsd	%xmm0, (%r9)		# tmp[i] = s

	# y[j] += A[i][j] * s for all j
	vbroadcastsd	(%r9), %ymm2	# splat s into 4 lanes
	xorq	%r10, %r10
.Lupd_vec:
	cmpq	%r11, %r10
	jae	.Lupd_tail
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	(%r8,%r10,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_tail:
	cmpq	%rsi, %r10
	jae	.Lupd_done
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1	# low lane of xmm2 is s
	vaddsd	(%r8,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r10,8)
	incq	%r10
	jmp	.Lupd_tail
.Lupd_done:
	leaq	(%rdx,%rsi,8), %rdx	# advance A row pointer by 8*n
	addq	$8, %r9			# advance tmp pointer
	decq	%rdi
	jne	.Lrow

	vzeroupper
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
