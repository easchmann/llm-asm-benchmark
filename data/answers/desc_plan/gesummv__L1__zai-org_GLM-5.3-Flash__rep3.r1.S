# gesummv: y = alpha*(A*x) + beta*(B*x), with tmp = A*x row sums
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV x86-64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
#
# GNU as, AT&T syntax. Uses AVX (256-bit) plus AVX2 register broadcasts.
# No AVX-512, no FMA, no calls.
#
# NOTE: the scalar tail must NOT use xmm6 (it is the low half of the
# ymm6 A-secondary accumulator, merged later in .Lcombine). It uses
# the pure-scratch registers xmm9/xmm10 instead.

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14

	# --- argument relocation / precomputed limits ---
	mov	%rdi, %r12			# r12 = rows remaining
	mov	%rdi, %r13
	shl	$3, %r13			# r13 = 8*n  (row stride in bytes, scalar tail bound)
	mov	%rdi, %rbx
	and	$-8, %rbx
	shl	$3, %rbx			# rbx = 8*(n & ~7)  (unrolled vector loop bound)
	mov	%rdi, %r14
	and	$-4, %r14
	shl	$3, %r14			# r14 = 8*(n & ~3)  (single vector loop bound)
	mov	%rcx, %r10			# r10 = tmp pointer (rcx is needed as scratch-free, move it early)

	vbroadcastsd %xmm0, %ymm2		# ymm2/xmm2 = alpha (AVX2 reg broadcast)
	vbroadcastsd %xmm1, %ymm3		# ymm3/xmm3 = beta  (AVX2 reg broadcast)

.Lrow:	# --- one row: A-row and B-row dot products with x ---
	vxorpd	%ymm4, %ymm4, %ymm4		# ymm4 = A accumulator  (primary)
	vxorpd	%ymm5, %ymm5, %ymm5		# ymm5 = B accumulator  (primary)
	vxorpd	%ymm6, %ymm6, %ymm6		# ymm6 = A accumulator  (secondary)
	vxorpd	%ymm7, %ymm7, %ymm7		# ymm7 = B accumulator  (secondary)
	xor	%r11d, %r11d			# r11 = byte offset within row

	# (a) unrolled vector loop: 8 columns per iteration (two 4-wide chunks)
.Lunroll:
	cmp	%rbx, %r11
	jae	.Lvec4
	vmovupd	(%rsi,%r11), %ymm8		# A row chunk 1
	vmovupd	(%r8,%r11), %ymm9		# x chunk 1
	vmulpd	%ymm9, %ymm8, %ymm10
	vaddpd	%ymm10, %ymm4, %ymm4		# A acc primary
	vmovupd	(%rdx,%r11), %ymm8		# B row chunk 1
	vmulpd	%ymm9, %ymm8, %ymm10
	vaddpd	%ymm10, %ymm5, %ymm5		# B acc primary
	vmovupd	32(%rsi,%r11), %ymm8		# A row chunk 2
	vmovupd	32(%r8,%r11), %ymm9		# x chunk 2
	vmulpd	%ymm9, %ymm8, %ymm10
	vaddpd	%ymm10, %ymm6, %ymm6		# A acc secondary
	vmovupd	32(%rdx,%r11), %ymm8		# B row chunk 2
	vmulpd	%ymm9, %ymm8, %ymm10
	vaddpd	%ymm10, %ymm7, %ymm7		# B acc secondary
	add	$64, %r11
	jmp	.Lunroll

	# (b) single vector loop: 4 columns per iteration
.Lvec4:
	cmp	%r14, %r11
	jae	.Ltail
	vmovupd	(%rsi,%r11), %ymm8		# A row chunk
	vmovupd	(%r8,%r11), %ymm9		# x chunk
	vmulpd	%ymm9, %ymm8, %ymm10
	vaddpd	%ymm10, %ymm4, %ymm4		# A acc
	vmovupd	(%rdx,%r11), %ymm8		# B row chunk
	vmulpd	%ymm9, %ymm8, %ymm10
	vaddpd	%ymm10, %ymm5, %ymm5		# B acc
	add	$32, %r11
	jmp	.Lvec4

	# (c) scalar tail: 0..3 remaining columns.
	#     Uses only xmm9/xmm10 (low halves of scratch ymm9/ymm10);
	#     writing an xmm register zeroes the upper half of its ymm,
	#     so xmm6/xmm7 (live accumulators) must not be touched here.
.Ltail:
	cmp	%r13, %r11
	jae	.Lcombine
	vmovsd	(%rsi,%r11), %xmm9		# a = A[i][j]
	vmovsd	(%r8,%r11), %xmm10		# xv = x[j]
	vmulsd	%xmm10, %xmm9, %xmm9		# a*xv
	vmovsd	(%rdx,%r11), %xmm10		# b = B[i][j]
	vmulsd	%xmm3, %xmm10, %xmm10		# b*xv   (xmm3 lane0 = beta)
	vaddsd	%xmm9, %xmm4, %xmm4		# A scalar acc (low lane)
	vaddsd	%xmm10, %xmm5, %xmm5		# B scalar acc (low lane)
	add	$8, %r11
	jmp	.Ltail

	# --- per-row epilogue: combine, reduce, store tmp[i] and y[i] ---
.Lcombine:
	vaddpd	%ymm6, %ymm4, %ymm4		# merge A accumulators
	vaddpd	%ymm7, %ymm5, %ymm5		# merge B accumulators
	vextractf128 $1, %ymm4, %xmm9
	vaddpd	%xmm9, %xmm4, %xmm4		# lanes: (s0+s2... see below: s0+s1, s2+s3)
	vhaddpd	%xmm4, %xmm4, %xmm4		# lane0 = s0+s1+s2+s3
	vextractf128 $1, %ymm5, %xmm9
	vaddpd	%xmm9, %xmm5, %xmm5
	vhaddpd	%xmm5, %xmm5, %xmm5		# lane0 = t0+t1+t2+t3

	vmovsd	%xmm4, (%r10)			# tmp[i] = sum_j A[i][j]*x[j]
	add	$8, %r10

	vmulsd	%xmm2, %xmm4, %xmm4		# alpha * tmp[i]  (xmm2 lane0 = alpha)
	vmulsd	%xmm3, %xmm5, %xmm5		# beta  * bsum    (xmm3 lane0 = beta)
	vaddsd	%xmm5, %xmm4, %xmm4		# alpha*tmp[i] + beta*bsum
	vmovsd	%xmm4, (%r9)			# y[i]
	add	$8, %r9

	add	%r13, %rsi			# advance A row base
	add	%r13, %rdx			# advance B row base
	dec	%r12
	jnz	.Lrow

	vzeroupper				# harmless insurance before return
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	gesummv, .-gesummv
