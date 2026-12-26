# ---------------------------------------------------------------------------
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
#   y = alpha * A * x + beta * B * x
#
# A, B are n x n, row-major (element (i,j) at i*n + j).
# tmp, x, y are vectors of length n.  tmp is scratch (final contents not
# checked), y is written only.  The arrays do not overlap, n >= 1.
#
# System V AMD64 argument mapping (INTEGER and SSE classes are counted
# separately, so there are no stack arguments):
#   rdi = n          xmm0 = alpha
#   rsi = A          xmm1 = beta
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# Implementation: for every row two dot products with x are computed.
# The inner loop processes 16 elements per iteration (4 groups of 4 doubles)
# using 4 accumulator banks per matrix; a scalar loop (bounded by 15
# elements) finishes the row.  Only caller-saved registers are used and no
# function is called.  Only AVX / SSE2 instructions are used.
# ---------------------------------------------------------------------------

	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align	4
gesummv:
	movq	%rdi, %r11		# r11 = rows left
	movq	%rdi, %rax
	salq	$3, %rax		# rax = 8*n : byte stride of a row and
					#       exclusive end of the scalar tail
	movq	%rax, %rdi
	andq	$-128, %rdi		# rdi = byte end of the 16-wide loop
					#       (8*(n & ~15))

	# xmm0 (alpha) and xmm1 (beta) stay untouched until the very end.

.Lrow:
	xorl	%r10d, %r10d		# r10 = byte offset inside the row

	vxorpd	%ymm2, %ymm2, %ymm2	# A-row accumulators (4 banks x 4 lanes)
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6	# B-row accumulators (4 banks x 4 lanes)
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9

	cmpq	%rdi, %r10
	jae	.Lreduce		# short row: only scalar tail

	.p2align	4
.Lvec:
	# ---- group 0 -------------------------------------------------------
	vmovupd	(%r8,%r10,1), %ymm12		# x[j+0..3]
	vmovupd	(%rsi,%r10,1), %ymm10		# A row
	vmulpd	%ymm12, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmovupd	(%rdx,%r10,1), %ymm11		# B row
	vmulpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm6, %ymm6

	# ---- group 1 -------------------------------------------------------
	vmovupd	32(%r8,%r10,1), %ymm12
	vmovupd	32(%rsi,%r10,1), %ymm10
	vmulpd	%ymm12, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm3, %ymm3
	vmovupd	32(%rdx,%r10,1), %ymm11
	vmulpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm7, %ymm7

	# ---- group 2 -------------------------------------------------------
	vmovupd	64(%r8,%r10,1), %ymm12
	vmovupd	64(%rsi,%r10,1), %ymm10
	vmulpd	%ymm12, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm4, %ymm4
	vmovupd	64(%rdx,%r10,1), %ymm11
	vmulpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm8, %ymm8

	# ---- group 3 -------------------------------------------------------
	vmovupd	96(%r8,%r10,1), %ymm12
	vmovupd	96(%rsi,%r10,1), %ymm10
	vmulpd	%ymm12, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm5, %ymm5
	vmovupd	96(%rdx,%r10,1), %ymm11
	vmulpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm9, %ymm9

	addq	$128, %r10
	cmpq	%rdi, %r10
	jb	.Lvec

.Lreduce:
	# ---- horizontal reduction of the A accumulators -> xmm15 -----------
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2		# ymm2 = [l0..l3]
	vextractf128	$1, %ymm2, %xmm15	# xmm15 = [l2,l3]
	vaddpd	%xmm15, %xmm2, %xmm2		# xmm2 = [l0+l2, l1+l3]
	vunpckhpd	%xmm2, %xmm2, %xmm15	# xmm15[0] = l1+l3
	vaddsd	%xmm15, %xmm2, %xmm15		# xmm15 = sum(A row * x) (partial)

	# ---- horizontal reduction of the B accumulators -> xmm14 -----------
	vaddpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm6, %ymm6
	vextractf128	$1, %ymm6, %xmm14
	vaddpd	%xmm14, %xmm6, %xmm6
	vunpckhpd	%xmm6, %xmm6, %xmm14
	vaddsd	%xmm14, %xmm6, %xmm14		# xmm14 = sum(B row * x) (partial)

	# ---- scalar tail: fewer than 16 elements ---------------------------
	.p2align	4
.Ltail:
	cmpq	%rax, %r10
	jae	.Lrowend

	vmovsd	(%rsi,%r10,1), %xmm12
	vmulsd	(%r8,%r10,1), %xmm12, %xmm12
	vaddsd	%xmm12, %xmm15, %xmm15

	vmovsd	(%rdx,%r10,1), %xmm11
	vmulsd	(%r8,%r10,1), %xmm11, %xmm11
	vaddsd	%xmm11, %xmm14, %xmm14

	addq	$8, %r10
	jmp	.Ltail

.Lrowend:
	vmovsd	%xmm15, (%rcx)			# tmp[i] = (A x)[i]
	vmulsd	%xmm0, %xmm15, %xmm15		# alpha * (A x)[i]
	vmulsd	%xmm1, %xmm14, %xmm14		# beta  * (B x)[i]
	vaddsd	%xmm14, %xmm15, %xmm15
	vmovsd	%xmm15, (%r9)			# y[i]

	addq	%rax, %rsi			# next row of A
	addq	%rax, %rdx			# next row of B
	addq	$8, %rcx			# tmp++
	addq	$8, %r9				# y++
	decq	%r11
	jnz	.Lrow

	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
