	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
#   rdi = m, rsi = n, rdx = A (current row), rcx = x, r8 = y, r9 = tmp[i]
#   r10 = column index j
#   r11 = n rounded down to a multiple of 4 (n & -4)

atax:
	movq	%rsi, %r11
	andq	$-4, %r11		# r11 = n & -4

	# ---- y[0..n-1] = 0 ----
	xorq	%r10, %r10		# j = 0
	vxorpd	%ymm0, %ymm0, %ymm0	# zero vector
.Lclear_vec:
	cmpq	%r11, %r10
	jae	.Lclear_scalar
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rsi, %r10
	jae	.Lrow_check
	vmovsd	%xmm0, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lclear_scalar

	# ---- for each row i ----
.Lrow_check:
	testq	%rdi, %rdi		# rows remaining?
	jz	.Lreturn

	# s = sum_j A[i][j] * x[j]
	xorq	%r10, %r10		# j = 0
	vxorpd	%ymm1, %ymm1, %ymm1	# 4 partial sums
.Ldot_vec:
	cmpq	%r11, %r10
	jae	.Ldot_hsum
	vmovupd	(%rdx,%r10,8), %ymm2
	vmulpd	(%rcx,%r10,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_hsum:
	vextractf128 $1, %ymm1, %xmm2	# fold 4 lanes into one scalar
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1	# xmm1 = s
.Ldot_scalar:
	cmpq	%rsi, %r10
	jae	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	(%rcx,%r10,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$1, %r10
	jmp	.Ldot_scalar
.Ldot_done:
	vmovsd	%xmm1, (%r9)		# tmp[i] = s

	# y[j] += A[i][j] * s  for all j
	vbroadcastsd (%r9), %ymm3	# s in all 4 lanes
	xorq	%r10, %r10		# j = 0
.Lupd_vec:
	cmpq	%r11, %r10
	jae	.Lupd_scalar
	vmovupd	(%rdx,%r10,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	(%r8,%r10,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %r10
	jae	.Lrow_next
	vmovsd	(%rdx,%r10,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	(%r8,%r10,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lupd_scalar
.Lrow_next:
	leaq	(%rdx,%rsi,8), %rdx	# A += n (next row)
	addq	$8, %r9			# tmp++
	subq	$1, %rdi		# rows remaining--
	jmp	.Lrow_check

.Lreturn:
	vzeroupper
	ret

	.size	atax, .-atax
