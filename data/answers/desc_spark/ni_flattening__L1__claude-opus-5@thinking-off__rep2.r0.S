	.text
	.globl	ni_flattening
	.type	ni_flattening, @function

# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat

ni_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	# base = q + 112  (pointer to cell 0's data)
	leaq	112(%rsi), %rax

	vmovsd	.LC_tiny(%rip), %xmm8	# 1e-99
	vmovsd	.LC_one(%rip), %xmm9	# 1.0
	vxorpd	%xmm10, %xmm10, %xmm10	# 0.0
	vmovsd	.LC_p85(%rip), %xmm11	# 0.85
	vmovsd	.LC_i10(%rip), %xmm12	# 1/0.10 = 10.0
	vmovsd	.LC_p75(%rip), %xmm13	# 0.75
	vmovsd	.LC_i50(%rip), %xmm14	# 1/0.50 = 2.0
	vmovsd	.LC_absm(%rip), %xmm15	# abs mask

	xorl	%ecx, %ecx

.Lloop:
	# d1 = |p[i+1] - p[i-1]|
	vmovsd	88(%rax), %xmm0		# p[i+1]  (56+32)
	vsubsd	-24(%rax), %xmm0, %xmm0	# - p[i-1] (-56+32)
	vandpd	%xmm15, %xmm0, %xmm0	# d1

	# d2 = |p[i+2] - p[i-2]|
	vmovsd	144(%rax), %xmm1	# p[i+2]  (112+32)
	vsubsd	-80(%rax), %xmm1, %xmm1	# - p[i-2] (-112+32)
	vandpd	%xmm15, %xmm1, %xmm1	# d2

	# b = d1 / max(d2, 1e-99)
	vmaxsd	%xmm8, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2	# b

	# z = d1 / (gamma[i] * p[i])
	vmovsd	40(%rax), %xmm3		# gamma[i]
	vmulsd	32(%rax), %xmm3, %xmm3	# gamma[i]*p[i]
	vdivsd	%xmm3, %xmm0, %xmm3	# z

	# a = max(0, min(1, (0.85 - b)/0.10))
	vsubsd	%xmm2, %xmm11, %xmm4
	vmulsd	%xmm12, %xmm4, %xmm4
	vminsd	%xmm9, %xmm4, %xmm4
	vmaxsd	%xmm10, %xmm4, %xmm4	# a

	# g = max(a, min(1, (0.75 - z)/0.50))
	vsubsd	%xmm3, %xmm13, %xmm5
	vmulsd	%xmm14, %xmm5, %xmm5
	vminsd	%xmm9, %xmm5, %xmm5
	vmaxsd	%xmm4, %xmm5, %xmm5	# candidate f

	# select: f = (u[i+1] < u[i]) ? g : 1.0
	vmovsd	64(%rax), %xmm6		# u[i+1]  (56+8)
	vmovsd	8(%rax), %xmm7		# u[i]
	vcmpltsd %xmm7, %xmm6, %xmm6	# mask = u[i+1] < u[i]
	vblendvpd %xmm6, %xmm5, %xmm9, %xmm0

	# flat[i] = min(1, f)
	vminsd	%xmm9, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rcx,8)

	addq	$56, %rax
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lloop

.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.align	8
.LC_one:
	.double	1.0
.LC_tiny:
	.double	1e-99
.LC_p85:
	.double	0.85
.LC_i10:
	.double	10.0
.LC_p75:
	.double	0.75
.LC_i50:
	.double	2.0
	.align	16
.LC_absm:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
