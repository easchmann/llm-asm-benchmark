# void fwd_bwd_apply(const double *w, double *g, const double *M,
#                    long cols, double *h, const double *z, long rows)
#
#   g = M * w        (g has length rows)
#   h = M^T * z      (h has length cols)
#
# M is column-major (rows x cols): M(i,j) = M[j*rows + i].
#
# System V ABI:
#   rdi = w, rsi = g, rdx = M, rcx = cols, r8 = h, r9 = z, [rsp+8] = rows

	.text
	.globl	fwd_bwd_apply
	.type	fwd_bwd_apply, @function
fwd_bwd_apply:
	movq	8(%rsp), %r10		# r10 = rows

	# ---------------------------------------------------------
	# Zero g[0..rows): g accumulates over all columns below.
	# ---------------------------------------------------------
	xorq	%rax, %rax		# i = 0
	movq	%r10, %r11
	shrq	$3, %r11		# number of 8-wide blocks
	je	.Lz_tail
	vxorpd	%ymm15, %ymm15, %ymm15
.Lz_8:
	vmovupd	%ymm15, (%rsi,%rax,8)
	vmovupd	%ymm15, 32(%rsi,%rax,8)
	addq	$8, %rax
	decq	%r11
	jne	.Lz_8
.Lz_tail:
	movq	%r10, %r11
	andq	$7, %r11
	je	.Lz_done
.Lz_1:
	movq	$0, (%rsi,%rax,8)
	addq	$1, %rax
	decq	%r11
	jne	.Lz_1
.Lz_done:

	# ---------------------------------------------------------
	# Loop over columns j = 0..cols-1.
	#   rdx = &M[0,j]   rdi = &w[j]   r8 = &h[j]   rcx = remaining cols
	# ---------------------------------------------------------
.Lcol:
	vbroadcastsd (%rdi), %ymm7	# ymm7 = w[j] in all 4 lanes
	vxorpd	%ymm4, %ymm4, %ymm4	# dot-product accumulator A
	vxorpd	%ymm5, %ymm5, %ymm5	# dot-product accumulator B
	vxorpd	%ymm6, %ymm6, %ymm6	# scalar-tail accumulator (lane 0)

	xorq	%rax, %rax		# i = 0
	movq	%r10, %r11
	shrq	$3, %r11		# number of 8-wide blocks
	je	.Ltail

	# ---- main loop: 8 doubles per iteration ----
.Lrow8:
	vmovupd	(%rdx,%rax,8), %ymm0	# M[i  ..i+3, j]
	vmovupd	32(%rdx,%rax,8), %ymm1	# M[i+4..i+7, j]
	vmovupd	(%r9,%rax,8), %ymm2	# z[i  ..i+3]
	vmovupd	32(%r9,%rax,8), %ymm3	# z[i+4..i+7]

	vmulpd	%ymm2, %ymm0, %ymm8	# h: acc += col * z
	vmulpd	%ymm3, %ymm1, %ymm9
	vaddpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm9, %ymm5, %ymm5

	vmulpd	%ymm7, %ymm0, %ymm10	# g: g += col * w[j]
	vmulpd	%ymm7, %ymm1, %ymm11
	vaddpd	(%rsi,%rax,8), %ymm10, %ymm10
	vaddpd	32(%rsi,%rax,8), %ymm11, %ymm11
	vmovupd	%ymm10, (%rsi,%rax,8)
	vmovupd	%ymm11, 32(%rsi,%rax,8)

	addq	$8, %rax
	decq	%r11
	jne	.Lrow8

	# ---- tail: rows % 8 remaining ----
.Ltail:
	movq	%r10, %r11
	andq	$7, %r11
	cmpq	$4, %r11
	jb	.Ltail_scalar_check
	vmovupd	(%rdx,%rax,8), %ymm0	# 4-wide tail block
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	vmulpd	%ymm7, %ymm0, %ymm10
	vaddpd	(%rsi,%rax,8), %ymm10, %ymm10
	vmovupd	%ymm10, (%rsi,%rax,8)
	addq	$4, %rax
	andq	$3, %r11
.Ltail_scalar_check:
	testq	%r11, %r11
	je	.Lhsum
.Ltail_scalar:
	vmovsd	(%rdx,%rax,8), %xmm0
	vmovsd	(%r9,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6	# keep in xmm6: scalar ops zero ymm[255:128]
	vmulsd	%xmm7, %xmm0, %xmm10
	vaddsd	(%rsi,%rax,8), %xmm10, %xmm10
	vmovsd	%xmm10, (%rsi,%rax,8)
	addq	$1, %rax
	decq	%r11
	jne	.Ltail_scalar

	# ---- h[j] = horizontal sum of accumulators ----
.Lhsum:
	vaddpd	%ymm5, %ymm4, %ymm4	# fold the two 4-lane accumulators
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4	# lane0 = sum of 2 remaining lanes
	vaddsd	%xmm6, %xmm4, %xmm4	# add scalar-tail contribution
	vmovsd	%xmm4, (%r8)		# store h[j]

	addq	$8, %rdi		# w++
	addq	$8, %r8			# h++
	leaq	(%rdx,%r10,8), %rdx	# advance to next column of M
	decq	%rcx
	jne	.Lcol

	vzeroupper
	ret
	.size	fwd_bwd_apply, .-fwd_bwd_apply
	.section	.note.GNU-stack,"",@progbits
