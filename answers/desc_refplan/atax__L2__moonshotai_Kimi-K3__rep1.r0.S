	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#  rdi = m, rsi = n, rdx = A (row pointer), rcx = x, r8 = y, r9 = tmp
#  r10 = column index j, r11 = n & -4 (end of 4-wide vector part)
#  Only caller-saved registers are used; the stack is not touched.

atax:
	movq	%rsi, %r11
	andq	$-4, %r11		# r11 = n rounded down to a multiple of 4

	# ---- clear y (initial contents are undefined) ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d		# j = 0
.Lclr4:
	cmpq	%r11, %r10
	jge	.Lclr1
	vmovupd	%ymm0, (%r8,%r10,8)	# y[j..j+3] = 0
	addq	$4, %r10
	jmp	.Lclr4
.Lclr1:
	cmpq	%rsi, %r10
	jge	.Lclr_done
	vmovsd	%xmm0, (%r8,%r10,8)	# y[j] = 0
	addq	$1, %r10
	jmp	.Lclr1
.Lclr_done:

	# ---- loop over the m rows of A ----
.Lrow:
	testq	%rdi, %rdi
	jle	.Lend			# no rows left

	# dot product s = sum_j A[i][j] * x[j]; 4 partial sums in ymm0
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d		# j = 0
.Ldot4:
	cmpq	%r11, %r10
	jge	.Ldot_hsum
	vmovupd	(%rdx,%r10,8), %ymm1	# A[i][j..j+3]
	vmovupd	(%rcx,%r10,8), %ymm2	# x[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot4
.Ldot_hsum:
	vextractf128	$1, %ymm0, %xmm1 # reduce 4 lanes to a scalar sum
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ldot1:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1	# A[i][j]
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1 # * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0	# s += A[i][j] * x[j]
	addq	$1, %r10
	jmp	.Ldot1
.Ldot_done:
	vmovsd	%xmm0, (%r9)		# tmp[i] = s

	# y[j] += A[i][j] * s for all j
	vbroadcastsd	(%r9), %ymm1	# broadcast s to 4 lanes
	xorl	%r10d, %r10d		# j = 0
.Lupd4:
	cmpq	%r11, %r10
	jge	.Lupd1
	vmovupd	(%rdx,%r10,8), %ymm2	# A[i][j..j+3]
	vmulpd	%ymm1, %ymm2, %ymm2	# * s
	vmovupd	(%r8,%r10,8), %ymm3	# y[j..j+3]
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%r10,8)	# y[j..j+3] += A[i][j..j+3] * s
	addq	$4, %r10
	jmp	.Lupd4
.Lupd1:
	cmpq	%rsi, %r10
	jge	.Lupd_done
	vmovsd	(%rdx,%r10,8), %xmm2	# A[i][j]
	vmulsd	%xmm1, %xmm2, %xmm2	# * s (low lane of broadcast)
	vmovsd	(%r8,%r10,8), %xmm3	# y[j]
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%r10,8)	# y[j] += A[i][j] * s
	addq	$1, %r10
	jmp	.Lupd1
.Lupd_done:
	leaq	(%rdx,%rsi,8), %rdx	# advance A by one row (n doubles)
	addq	$8, %r9			# advance tmp pointer
	decq	%rdi			# one row done
	jmp	.Lrow

.Lend:
	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
