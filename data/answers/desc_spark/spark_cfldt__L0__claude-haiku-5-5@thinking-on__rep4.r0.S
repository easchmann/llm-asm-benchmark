# double spark_cfldt(long n, const double *q, double dx, double cfl)
# System V AMD64: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
# Returns in xmm0.

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function

spark_cfldt:
	# xmm2 = inv = 1.0 / dx
	movabsq	$0x3FF0000000000000, %rax	# 1.0
	movq	%rax, %xmm2
	divsd	%xmm0, %xmm2

	# xmm3 = maxrate = 0.0
	# xmm4 = maxrate * cfl (cached; equals 0.0 initially)
	xorpd	%xmm3, %xmm3
	xorpd	%xmm4, %xmm4

	xorl	%ecx, %ecx		# i = 0
	movq	%rsi, %r8		# c = q

.Lloop:
	cmpq	%rdi, %rcx
	jge	.Ldone

	# u = |VELX|  (offset 1*8)
	movsd	8(%r8), %xmm5
	movq	%xmm5, %rax
	btrq	$63, %rax		# clear sign bit
	movq	%rax, %xmm5		# xmm5 = u

	# s = sqrt(GAMC * PRES / DENS)
	movsd	32(%r8), %xmm6		# PRES (offset 4*8)
	mulsd	40(%r8), %xmm6		# * GAMC (offset 5*8)
	divsd	(%r8), %xmm6		# / DENS (offset 0)
	sqrtsd	%xmm6, %xmm6

	# rate = (u + s) * inv
	addsd	%xmm6, %xmm5
	mulsd	%xmm2, %xmm5		# xmm5 = rate

	# t = rate * cfl ; if (t > maxrate*cfl) update
	movapd	%xmm5, %xmm6
	mulsd	%xmm1, %xmm6		# xmm6 = rate * cfl
	ucomisd	%xmm4, %xmm6		# compare t with cached maxrate*cfl
	jbe	.Lskip			# not greater (or unordered): skip

	movapd	%xmm5, %xmm3		# maxrate = rate
	movapd	%xmm6, %xmm4		# cache maxrate * cfl

.Lskip:
	addq	$56, %r8		# next cell: 7 doubles
	incq	%rcx
	jmp	.Lloop

.Ldone:
	# return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
	xorpd	%xmm5, %xmm5
	ucomisd	%xmm5, %xmm3
	je	.Lzero

	movapd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0
	ret

.Lzero:
	movabsq	$0x7FEFFFFFFFFFFFFF, %rax	# DBL_MAX
	movq	%rax, %xmm0
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.note.GNU-stack,"",@progbits
