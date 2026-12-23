	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
spark_shockdetect:
	# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	# rdi = n, rsi = q, rdx = tiny, rcx = shock
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r8
	pushq	%r9
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# q
	movsd	%rdx, %xmm14		# tiny
	movq	%rcx, %r14		# shock

	# constants
	movabs	$qword 0x3ff0000000000000, %xmm0  # 1.0
	movsd	%xmm0, %xmm15		# 1.0
	movsd	%xmm0, %xmm1		# 1.0
	# 0.5
	movsd	%xmm15, %xmm2
	# 0.5 = 1.0 / 2
	movl	$1, %esi
	addpd	%xmm2, %xmm2		# this doubles; not what we want
	# let's use constants properly
	movabs	$qword 0x3fe0000000000000, %xmm2  # 0.5
	movabs	$qword 0x3fb999999999999a, %xmm3  # 0.1 (approx)
	# Actually 0.1 = 1/10. Let's be precise: 0.1 = 0x3FB999999999999A
	movabs	$qword 0x3fb999999999999a, %xmm3

	# -0.1
	movsd	%xmm3, %xmm4
	# make negative: flip sign
	pxor	%xmm0, %xmm0
	mulsd	%xmm0, %xmm4		# -0.1 ... wait, 0.1 * 0 = 0. 
	# Let's just use the bit pattern for -0.1
	movabs	$qword 0xbfb999999999999a, %xmm4  # -0.1

	movsd	%xmm15, %xmm5		# 1.0 for sqrt
	# gamma: we'll load per cell

	movq	%r13, %rbx		# base of q
	movq	%r14, %r15		# base of shock

	# We'll iterate i from 0 to n-1
	# For each i, we need cells i-1, i, i+1
	# cell index c maps to q + 7*(c+1)*8 bytes
	# For i: cell i-1 is at 7*i*8, cell i at 7*(i+1)*8, cell i+1 at 7*(i+2)*8

	movl	$0, %esi			# i = 0
	jmp	.Lloop_check

.Lloop:
	# esi = i (long)
	# offsets:
	# cell i-1: offset = 7 * i * 8 = 56 * i
	# cell i:   offset = 7 * (i+1) * 8 = 56 * (i+1)
	# cell i+1: offset = 7 * (i+2) * 8 = 56 * (i+2)
	movq	%rsi, %rax
	imulq	$56, %rax			# rax = 56 * i
	addq	%rbx, %rax			# rax = &q[7*i]  (cell i-1)
	# cell i-1 at rax
	# cell i at rax + 56
	# cell i+1 at rax + 112

	# Load pressures (field 4, offset 32 within cell)
	movsd	16(%rax), %xmm6		# wait: order is density(0), x-vel(1), y-vel(2), z-vel(3), pressure(4)
	# So pressure is at offset 4*8 = 32
	movsd	32(%rax), %xmm6		# p[i-1]
	movsd	88(%rax), %xmm7		# p[i]  (32+56)
	movsd	144(%rax), %xmm8		# p[i+1] (32+112)

	# Find min pressure among xmm6, xmm7, xmm8
	minsd	%xmm7, %xmm6
	minsd	%xmm8, %xmm6		# xmm6 = min_p

	# |p[i+1] - p[i-1]| / 2 >= 0.5 * min_p
	subsd	%xmm6, %xmm8		# temporarily: p[i+1] - p[i-1]... wait we overwrote xmm6
	# Let me reload
	movsd	32(%rax), %xmm9		# p[i-1]
	movsd	88(%rax), %xmm10		# p[i]
	movsd	144(%rax), %xmm11		# p[i+1]

	# min pressure
	movsd	%xmm9, %xmm6
	minsd	%xmm10, %xmm6
	minsd	%xmm11, %xmm6		# xmm6 = min_p

	# |p[i+1] - p[i-1]| / 2
	subsd	%xmm9, %xmm11		# xmm11 = p[i+1] - p[i-1]
	# abs: AND with mask that clears sign bit
	movabs	$qword 0x7fffffffffffffff, %xmm12
	andpd	%xmm12, %xmm11		# |p[i+1] - p[i-1]|
	mulsd	%xmm2, %xmm11		# / 2

	# 0.5 * min_p
	mulsd	%xmm2, %xmm6		# xmm6 = 0.5 * min_p

	# Check: xmm11 >= xmm6
	# ucomisd not for doubles; use comisd
	comisd	%xmm6, %xmm11
	jb	.Lcheck_vel

	# First condition holds. Now check second condition.
	# Need x-velocities: field 1, offset 8
	movsd	8(%rax), %xmm13		# u[i-1]
	movsd	64(%rax), %xmm1		# u[i] (not needed)
	movsd	120(%rax), %xmm15		# u[i+1]

	# (u[i+1] - u[i-1]) / 2
	subsd	%xmm13, %xmm15		# u[i+1] - u[i-1]
	mulsd	%xmm2, %xmm15		# / 2

	# Sound speeds for i-1, i, i+1
	# sound speed = sqrt(gamma * p / density)
	# if density < tiny, use tiny

	# cell i-1: density at rax+0, gamma at rax+40, pressure at rax+32
	movsd	(%rax), %xmm9		# rho[i-1]
	cmpsd	%xmm14, %xmm9
	jbe	.Luse_tiny_im1
	movsd	%xmm9, %xmm10
	jmp	.Ldone_rho_im1
.Luse_tiny_im1:
	movsd	%xmm14, %xmm10
.Ldone_rho_im1:
	# gamma[i-1] at rax+40
	movsd	40(%rax), %xmm13
	# p[i-1] already loaded as %xmm9 earlier? No, we reloaded. Let me use %xmm9 for rho.
	# Actually we need p[i-1] again. It's at 32(%rax)
	movsd	32(%rax), %xmm9		# p[i-1]
	mulsd	%xmm13, %xmm9		# gamma * p
	divsd	%xmm10, %xmm9		# gamma * p / rho_eff
	sqrtsd	%xmm9, %xmm9		# c[i-1]

	# cell i: offset +56
	movsd	56(%rax), %xmm10		# rho[i]
	cmpsd	%xmm14, %xmm10
	jbe	.Luse_tiny_i
	movsd	%xmm10, %xmm13
	jmp	.Ldone_rho_i
.Luse_tiny_i:
	movsd	%xmm14, %xmm13
.Ldone_rho_i:
	movsd	96(%rax), %xmm15		# gamma[i]
	movsd	88(%rax), %xmm1		# p[i]
	mulsd	%xmm15, %xmm1
	divsd	%xmm13, %xmm1		# gamma*p/rho
	sqrtsd	%xmm1, %xmm1		# c[i]

	# cell i+1: offset +112
	movsd	112(%rax), %xmm13		# rho[i+1]
	cmpsd	%xmm14, %xmm13
	jbe	.Luse_tiny_ip1
	movsd	%xmm13, %xmm9
	jmp	.Ldone_rho_ip1
.Luse_tiny_ip1:
	movsd	%xmm14, %xmm9
.Ldone_rho_ip1:
	movsd	152(%rax), %xmm10		# gamma[i+1]
	movsd	144(%rax), %xmm15		# p[i+1]
	mulsd	%xmm10, %xmm15
	divsd	%xmm9, %xmm15		# gamma*p/rho
	sqrtsd	%xmm15, %xmm15		# c[i+1]

	# min sound speed among xmm9 (c[i-1]), xmm1 (c[i]), xmm15 (c[i+1])
	movsd	%xmm9, %xmm13
	minsd	%xmm1, %xmm13
	minsd	%xmm15, %xmm13		# xmm13 = min_c

	# -0.1 * min_c
	movsd	%xmm4, %xmm9
	mulsd	%xmm13, %xmm9		# -0.1 * min_c

	# Check: (u[i+1]-u[i-1])/2 <= -0.1 * min_c
	comisd	%xmm9, %xmm15		# xmm15 = (u[i+1]-u[i-1])/2
	ja	.Lnot_shock		# if (u[i+1]-u[i-1])/2 > -0.1*min_c, not shock

	# Both conditions hold
	movq	$1, %rax
	movq	%rax, 8(%r15, %rsi)		# shock[i] = 1
	jmp	.Lnext

.Lnot_shock:
	movq	$0, %rax
	movq	%rax, 8(%r15, %rsi)		# shock[i] = 0
	jmp	.Lnext

.Lcheck_vel:
	movq	$0, %rax
	movq	%rax, 8(%r15, %rsi)		# shock[i] = 0

.Lnext:
	incl	%esi
.Lloop_check:
	cmpl	%esi, %r12d
	jl	.Lloop
	popq	%r9
	popq	%r8
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size spark_shockdetect, .-spark_shockdetect
