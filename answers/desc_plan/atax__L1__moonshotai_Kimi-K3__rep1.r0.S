	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register use after setup:
#   rax = 8*n              (byte length of one row)
#   rsi = 8*(n & ~3)       (byte offset end of 4-wide vector part)
#   rdx = running row pointer (row i starts here)
#   rcx = x, r8 = y, r9 = tmp (unchanged)
#   rdi = m, r10 = i, r11 = byte offset of j within a row

atax:
	# compute strides
	movq	%rsi, %rax		# rax = n
	shlq	$3, %rax		# rax = 8*n
	andq	$-4, %rsi		# rsi = n & ~3
	shlq	$3, %rsi		# rsi = 8*(n & ~3)

	# ---- Phase A: y[0..n-1] = 0 ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r11d, %r11d
.Lzero_vec:
	cmpq	%rsi, %r11
	jae	.Lzero_scalar
	vmovupd	%ymm0, (%r8,%r11)
	addq	$32, %r11
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%rax, %r11
	jae	.Lzero_done
	vmovq	%xmm0, (%r8,%r11)
	addq	$8, %r11
	jmp	.Lzero_scalar
.Lzero_done:

	# ---- Phase B: loop over rows ----
	xorl	%r10d, %r10d		# i = 0
.Lrow:
	# 5a. dot product t = sum_j A[i][j] * x[j]
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator
	xorl	%r11d, %r11d
.Ldot_vec:
	cmpq	%rsi, %r11
	jae	.Ldot_reduce
	vmovupd	(%rdx,%r11), %ymm2	# A[i][j..j+3]
	vmovupd	(%rcx,%r11), %ymm3	# x[j..j+3]
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$32, %r11
	jmp	.Ldot_vec
.Ldot_reduce:
	# horizontal sum of ymm1 into low double of xmm1
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
.Ldot_scalar:				# remaining n % 4 columns
	cmpq	%rax, %r11
	jae	.Ldot_store
	vmovsd	(%rdx,%r11), %xmm2
	vmulsd	(%rcx,%r11), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$8, %r11
	jmp	.Ldot_scalar
.Ldot_store:
	vmovsd	%xmm1, (%r9,%r10,8)	# tmp[i] = t

	# 5b. rank-1 update y[j] += A[i][j] * t
	vbroadcastsd %xmm1, %ymm4	# all 4 lanes = t (low lane also = t)
	xorl	%r11d, %r11d
.Lupd_vec:
	cmpq	%rsi, %r11
	jae	.Lupd_scalar
	vmovupd	(%r8,%r11), %ymm5	# y[j..j+3]
	vmovupd	(%rdx,%r11), %ymm6	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm6, %ymm6	# A * t
	vaddpd	%ymm6, %ymm5, %ymm5	# y + A*t
	vmovupd	%ymm5, (%r8,%r11)
	addq	$32, %r11
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rax, %r11
	jae	.Lrow_done
	vmovsd	(%rdx,%r11), %xmm6	# A[i][j]
	vmulsd	%xmm4, %xmm6, %xmm6	# A[i][j] * t
	vaddsd	(%r8,%r11), %xmm6, %xmm6	# y[j] + A[i][j]*t
	vmovsd	%xmm6, (%r8,%r11)
	addq	$8, %r11
	jmp	.Lupd_scalar
.Lrow_done:
	addq	%rax, %rdx		# advance to next row of A
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow

	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
