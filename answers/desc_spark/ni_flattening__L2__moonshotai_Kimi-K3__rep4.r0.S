	.text
	.p2align 4
	.globl	ni_flattening
	.type	ni_flattening, @function
# void ni_flattening(long n /*rdi*/, const double *q /*rsi*/, double *flat /*rdx*/)
ni_flattening:
	leaq	32(%rsi), %r8		# r8 -> p of cell i-2 (byte offset 56*i+32)

	vmovsd	.LCeta(%rip), %xmm7	# eta = 1e-99
	vmovsd	.LC085(%rip), %xmm8	# 0.85
	vmovsd	.LC075(%rip), %xmm9	# 0.75
	vmovsd	.LChalf(%rip), %xmm11	# 0.75 - 0.25 = 0.5 (exact)
	vmovsd	.LCone(%rip), %xmm12	# 1.0
	vxorpd	%xmm13, %xmm13, %xmm13	# 0.0
	vmovapd	.LCabs(%rip), %xmm14	# fabs mask
	vsubsd	%xmm9, %xmm8, %xmm10	# 0.85 - 0.75 (same as compile-time folding)

	.p2align 4
.Lloop:
	# offsets from r8 (r8 = q + 32 + 56*i):
	#   p[i-2]=0, p[i-1]=56, p[i]=112, p[i+1]=168, p[i+2]=224
	#   u[i]=88, u[i+1]=144, gamma[i]=120
	vmovsd	168(%r8), %xmm2		# p[i+1]
	vsubsd	56(%r8), %xmm2, %xmm2	# p[i+1] - p[i-1]
	vandpd	%xmm14, %xmm2, %xmm2	# xmm2 = Dp = |p[i+1]-p[i-1]|

	vmovsd	224(%r8), %xmm1		# p[i+2]
	vsubsd	(%r8), %xmm1, %xmm1	# p[i+2] - p[i-2]
	vandpd	%xmm14, %xmm1, %xmm1	# |p[i+2]-p[i-2]|
	vmaxsd	%xmm7, %xmm1, %xmm1	# max(eta, |p[i+2]-p[i-2]|)

	vdivsd	%xmm1, %xmm2, %xmm0	# b = Dp / max(eta, ...)

	vsubsd	%xmm0, %xmm8, %xmm3	# 0.85 - b
	vdivsd	%xmm10, %xmm3, %xmm3	# (0.85-b)/(0.85-0.75)
	vminsd	%xmm12, %xmm3, %xmm3	# min(1, ...)
	vmaxsd	%xmm13, %xmm3, %xmm3	# a = max(0, ...)

	vmovsd	120(%r8), %xmm4		# gamma[i]
	vmulsd	112(%r8), %xmm4, %xmm4	# gamma[i]*p[i]
	vdivsd	%xmm4, %xmm2, %xmm5	# Z = Dp/(gamma*p)
	vsubsd	%xmm5, %xmm9, %xmm6	# 0.75 - Z
	vdivsd	%xmm11, %xmm6, %xmm6	# (0.75-Z)/(0.75-0.25)
	vminsd	%xmm12, %xmm6, %xmm6	# min(1, ...)
	vmaxsd	%xmm6, %xmm3, %xmm3	# f = max(a, ...)

	vmovsd	144(%r8), %xmm0		# u[i+1]
	vcmpltsd 88(%r8), %xmm0, %xmm0	# mask = (u[i+1] < u[i])
	vblendvpd %xmm0, %xmm3, %xmm12, %xmm1	# mask ? f : 1.0

	vmovsd	%xmm1, (%rdx)		# flat[i]

	addq	$56, %r8
	addq	$8, %rdx
	subq	$1, %rdi
	jne	.Lloop
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.p2align 4
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 3
.LCeta:
	.double	1.0e-99
.LC085:
	.double	0.85
.LC075:
	.double	0.75
.LChalf:
	.double	0.5
.LCone:
	.double	1.0

	.section	.note.GNU-stack,"",@progbits
