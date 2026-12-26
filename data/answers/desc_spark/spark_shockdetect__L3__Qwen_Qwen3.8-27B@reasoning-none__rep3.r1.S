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
	movq	%rcx, %r14		# shock
	movsd	%rdx, %xmm14		# tiny

	# Load constants
	# 1.0
	movabs	$qword 0x3ff0000000000000, %xmm0
	movsd	%xmm0, %xmm15		# 1.0
	# 0.5
	movabs	$qword 0x3fe0000000000000, %xmm2
	# 0.1
	movabs	$qword 0x3fb999999999999a, %xmm3
	# -0.1
	movabs	$qword 0xbfb999999999999a, %xmm4
	# mask for absolute value (clear sign bit)
	movabs	$qword 0x7fffffffffffffff, %xmm12

	movq	%r13, %rbx		# base of q
	movq	%r14, %r15		# base of shock

	# Iterate i from 0 to n-1
	movl	$0, %esi			# i = 0
	cmpl	%r12d, %esi
	jge	.Lend

.Lloop:
	# esi = i (zero-extended into rsi? No, esi is 32-bit, but we use it in address calc)
	# Use rsi for address calculation to avoid sign extension issues, but i is non-negative
	movq	%rsi, %rax
	imulq	$56, %rax			# rax = 56 * i
	addq	%rbx, %rax			# rax = &q[7*i]  (cell i-1 base)
	# cell i-1 base: rax
	# cell i   base: rax + 56
	# cell i+1 base: rax + 112

	# Load pressures (field 4, offset 32 within cell)
	movsd	32(%rax), %xmm9		# p[i-1]
	movsd	88(%rax), %xmm10		# p[i]
	movsd	144(%rax), %xmm11		# p[i+1]

	# min pressure
	movsd	%xmm9, %xmm6
	minsd	%xmm10, %xmm6
	minsd	%xmm11, %xmm6		# xmm6 = min_p

	# |p[i+1] - p[i-1]| / 2
	subsd	%xmm9, %xmm11		# p[i+1] - p[i-1]
	andpd	%xmm12, %xmm11		# abs
	mulsd	%xmm2, %xmm11		# / 2

	# 0.5 * min_p
	mulsd	%xmm2, %xmm6		# 0.5 * min_p

	# Check: |p[i+1] - p[i-1]| / 2 >= 0.5 * min_p
	comisd	%xmm6, %xmm11
	jb	.Lset_zero		# if less, set shock[i]=0 and continue

	# First condition holds. Check second.
	# Load x-velocities (field 1, offset 8)
	movsd	8(%rax), %xmm13		# u[i-1]
	movsd	120(%rax), %xmm15		# u[i+1]

	# (u[i+1] - u[i-1]) / 2
	subsd	%xmm13, %xmm15		# u[i+1] - u[i-1]
	mulsd	%xmm2, %xmm15		# / 2

	# Sound speeds
	# cell i-1
	movsd	(%rax), %xmm9		# rho[i-1]
	cmpsd	%xmm14, %xmm9
	jbe	.Luse_tiny_im1
	movsd	%xmm9, %xmm10
	jmp	.Ldone_rho_im1
.Luse_tiny_im1:
	movsd	%xmm14, %xmm10
.Ldone_rho_im1:
	movsd	40(%rax), %xmm13		# gamma[i-1]
	movsd	32(%rax), %xmm9		# p[i-1]
	mulsd	%xmm13, %xmm9		# gamma * p
	divsd	%xmm10, %xmm9		# / rho_eff
	sqrtsd	%xmm9, %xmm9		# c[i-1]

	# cell i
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
	mulsd	%xmm15, %xmm1		# gamma * p
	divsd	%xmm13, %xmm1		# / rho_eff
	sqrtsd	%xmm1, %xmm1		# c[i]

	# cell i+1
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
	mulsd	%xmm10, %xmm15		# gamma * p
	divsd	%xmm9, %xmm15		# / rho_eff
	sqrtsd	%xmm15, %xmm15		# c[i+1]

	# min sound speed among xmm9 (c[i-1]), xmm1 (c[i]), xmm15 (c[i+1])
	movsd	%xmm9, %xmm13
	minsd	%xmm1, %xmm13
	minsd	%xmm15, %xmm13		# xmm13 = min_c

	# -0.1 * min_c
	mulsd	%xmm4, %xmm13		# xmm13 = -0.1 * min_c

	# Check: (u[i+1]-u[i-1])/2 <= -0.1 * min_c
	# xmm15 holds (u[i+1]-u[i-1])/2
	# xmm13 holds -0.1 * min_c
	# comisd xmm13, xmm15: sets flags based on xmm15 - xmm13
	# If xmm15 <= xmm13, then xmm15 - xmm13 <= 0, so CF=0, ZF=1 or PF=0
	# We want: if xmm15 > xmm13, then NOT shock (set 0)
	# comisd xmm13, xmm15; ja .Lset_zero  means if xmm15 > xmm13 (unsigned/float comparison)
	comisd	%xmm13, %xmm15
	ja	.Lset_zero		# if (u[i+1]-u[i-1])/2 > -0.1*min_c, not shock

	# Both conditions hold: shock[i] = 1
	movq	$1, 8(%r15, %rsi)
	jmp	.Lnext

.Lset_zero:
	movq	$0, 8(%r15, %rsi)

.Lnext:
	incl	%esi
	cmpl	%r12d, %esi
	jl	.Lloop

.Lend:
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
