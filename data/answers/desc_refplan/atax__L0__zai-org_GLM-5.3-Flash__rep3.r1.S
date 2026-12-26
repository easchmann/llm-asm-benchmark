# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
# AVX (256-bit, 4 doubles per vector), no AVX-512, no calls.

	.text
	.globl atax
	.type atax, @function
atax:
	# r11 = n rounded down to a multiple of 4 (end of vector part)
	movq	%rsi, %r11
	andq	$-4, %r11

	# ---- Clear y (initial contents undefined) ----
	xorl	%r10d, %r10d
	vxorpd	%ymm0, %ymm0, %ymm0
.Lzero_y_vec:
	cmpq	%r11, %r10
	jae	.Lzero_y_tail
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lzero_y_vec
.Lzero_y_tail:
	cmpq	%rsi, %r10
	jae	.Lzero_y_done
	vmovsd	%xmm0, (%r8,%r10,8)
	incq	%r10
	jmp	.Lzero_y_tail
.Lzero_y_done:

.Lrow_loop:
	# rdx = A + 8*n*i, r9 = tmp + i, rdi = rows remaining

	# ---- Dot product s = sum_j A[i][j] * x[j] ----
	vxorpd	%ymm0, %ymm0, %ymm0	# four-lane accumulator
	xorl	%r10d, %r10d		# j = 0
.Ldot_vec:
	cmpq	%r11, %r10
	jae	.Ldot_reduce
	vmovupd	(%rdx,%r10,8), %ymm1	# A[i][j..j+3]
	vmovupd	(%rcx,%r10,8), %ymm2	# x[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_reduce:
	# reduce the four lanes: [a0 a1 a2 a3] -> a0+a1+a2+a3
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = [a2 a3]
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [a0+a2, a1+a3]
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 low lane = a1+a3
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 low lane = total sum
.Ldot_tail:
	cmpq	%rsi, %r10
	jae	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1	# A[i][j]
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Ldot_tail
.Ldot_done:
	vmovsd	%xmm0, (%r9)		# tmp[i] = s

	# ---- y[j] += A[i][j] * s ----
	vbroadcastsd	(%r9), %ymm4	# broadcast s to all four lanes
	xorl	%r10d, %r10d
.Lup_vec:
	cmpq	%r11, %r10
	jae	.Lup_tail
	vmovupd	(%rdx,%r10,8), %ymm1	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	(%r8,%r10,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lup_vec
.Lup_tail:
	cmpq	%rsi, %r10
	jae	.Lrow_end
	vmovsd	(%rdx,%r10,8), %xmm1	# A[i][j]
	vmulsd	%xmm4, %xmm1, %xmm1	# * s
	vaddsd	(%r8,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r10,8)
	incq	%r10
	jmp	.Lup_tail
.Lrow_end:
	lea	(%rdx,%rsi,8), %rdx	# advance to next row of A
	addq	$8, %r9			# advance tmp pointer
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size atax, .-atax
