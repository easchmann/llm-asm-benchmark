	.file	"spark_shockdetect.S"
	.text
	.p2align	4
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
	vmovapd	%xmm0, %xmm15			# keep tiny
	vmovsd	.LC_half(%rip), %xmm14		# 0.5
	vmovsd	.LC_tenth(%rip), %xmm13		# 0.1
	xorl	%ecx, %ecx			# i = 0
	movq	%rsi, %r8			# r8 = &q[7*i] == start of cell (i-1)

	.p2align	4
.Lloop:
	vmovsd	.LC_max(%rip), %xmm10		# minp = DBL_MAX
	vmovapd	%xmm10, %xmm11			# minc = DBL_MAX

	# ---- neighbor ii = i-1 (offsets 0,32,40 from r8) ----
	vmovsd	(%r8), %xmm0			# rho
	vmovsd	32(%r8), %xmm1			# p
	vmovsd	40(%r8), %xmm2			# gamma
	vmaxsd	%xmm15, %xmm0, %xmm0		# rho > tiny ? rho : tiny
	vmulsd	%xmm1, %xmm2, %xmm3		# gamma * p
	vdivsd	%xmm0, %xmm3, %xmm3		# gamma * p / rho_eff
	vsqrtsd	%xmm3, %xmm3, %xmm3		# c0
	vminsd	%xmm1, %xmm10, %xmm10		# minp = minp < p ? minp : p
	vminsd	%xmm3, %xmm11, %xmm11		# minc = minc < c ? minc : c
	vmovapd	%xmm1, %xmm8			# save p_{i-1}

	# ---- neighbor ii = i (cell base at r8+56) ----
	vmovsd	56(%r8), %xmm0
	vmovsd	88(%r8), %xmm1			# p
	vmovsd	96(%r8), %xmm2			# gamma
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm2, %xmm3
	vdivsd	%xmm0, %xmm3, %xmm3
	vsqrtsd	%xmm3, %xmm3, %xmm3
	vminsd	%xmm1, %xmm10, %xmm10
	vminsd	%xmm3, %xmm11, %xmm11

	# ---- neighbor ii = i+1 (cell base at r8+112) ----
	vmovsd	112(%r8), %xmm0
	vmovsd	144(%r8), %xmm1			# p
	vmovsd	152(%r8), %xmm2			# gamma
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm2, %xmm3
	vdivsd	%xmm0, %xmm3, %xmm3
	vsqrtsd	%xmm3, %xmm3, %xmm3
	vminsd	%xmm1, %xmm10, %xmm10
	vminsd	%xmm3, %xmm11, %xmm11

	# divv = 0.5 * (vx_{i+1} - vx_{i-1})
	vmovsd	120(%r8), %xmm4
	vsubsd	8(%r8), %xmm4, %xmm4
	vmulsd	%xmm14, %xmm4, %xmm4		# divv

	# gradp = |0.5 * (p_{i+1} - p_{i-1})|
	vsubsd	%xmm8, %xmm1, %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1
	vandpd	.LC_abs(%rip), %xmm1, %xmm1	# gradp (fabs)

	# mask1 = (gradp >= 0.5 * minp)
	vmulsd	%xmm14, %xmm10, %xmm5
	vcmpsd	$13, %xmm5, %xmm1, %xmm6	# 13 = GE_OS (ordered >=)

	# mask2 = (-(0.1 * minc) >= divv)
	vmulsd	%xmm13, %xmm11, %xmm7		# 0.1 * minc
	vxorpd	.LC_sign(%rip), %xmm7, %xmm7	# negate
	vcmpsd	$13, %xmm4, %xmm7, %xmm7

	vandpd	%xmm7, %xmm6, %xmm6		# mask1 & mask2
	vmovq	%xmm6, %rax			# 0 or 0xFFFFFFFFFFFFFFFF
	negq	%rax				# 0 or 1
	movq	%rax, (%rdx,%rcx,8)		# shock[i]

	addq	$56, %r8			# next cell
	incq	%rcx
	cmpq	%rcx, %rdi
	jne	.Lloop
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	3
.LC_half:
	.double	0.5
.LC_tenth:
	.double	0.1
.LC_max:
	.quad	0x7fefffffffffffff		# DBL_MAX
	.p2align	4
.LC_abs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_sign:
	.quad	0x8000000000000000
	.quad	0x8000000000000000

	.section	.note.GNU-stack,"",@progbits
