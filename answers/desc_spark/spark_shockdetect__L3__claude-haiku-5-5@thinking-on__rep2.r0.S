	.file	"spark_shockdetect.S"
	.text

# CSQ ptr, dst, t
# dst = sqrt(gamma*p / max(rho, tiny)) for the cell at \ptr.
# Uses xmm15 = tiny. Clobbers \dst and \t only.
	.macro CSQ ptr, dst, t
	movsd	0(\ptr), \dst		# rho
	maxsd	%xmm15, \dst		# rho' = max(rho, tiny)
	movsd	40(\ptr), \t		# gamma
	mulsd	32(\ptr), \t		# gamma * p
	divsd	\dst, \t			# gamma * p / rho'
	sqrtsd	\t, \dst			# sound speed
	.endm

	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
	testq	%rdi, %rdi
	jle	.Ldone

	movapd	%xmm0, %xmm15		# tiny
	xorl	%r8d, %r8d			# i = 0
	movq	%rsi, %r9			# r9 = &cell(i-1) = q + 56*i

.Lloop:
	leaq	56(%r9), %r10		# r10 = &cell(i)
	leaq	112(%r9), %r11		# r11 = &cell(i+1)

	# Condition 1: 0.5*|p(i+1) - p(i-1)| >= 0.5*min(p(i-1), p(i), p(i+1))
	movsd	32(%r11), %xmm4		# p(i+1)
	subsd	32(%r9), %xmm4		# p(i+1) - p(i-1)
	movsd	32(%r9), %xmm5		# p(i-1)
	subsd	32(%r11), %xmm5		# p(i-1) - p(i+1)
	maxsd	%xmm5, %xmm4		# |dp|
	movsd	32(%r9), %xmm6		# min pressure
	minsd	32(%r10), %xmm6
	minsd	32(%r11), %xmm6
	mulsd	.Lhalf(%rip), %xmm4	# A = 0.5*|dp|
	mulsd	.Lhalf(%rip), %xmm6	# B = 0.5*min p
	comisd	%xmm6, %xmm4		# A >= B (CF=0 and ordered)
	setae	%al

	# Condition 2: 0.5*(u(i+1) - u(i-1)) <= -0.1*min(c(i-1), c(i), c(i+1))
	movsd	8(%r11), %xmm7		# u(i+1)
	subsd	8(%r9), %xmm7		# u(i+1) - u(i-1)
	mulsd	.Lhalf(%rip), %xmm7	# t = 0.5*du

	CSQ	%r9, %xmm8, %xmm11	# c(i-1)
	CSQ	%r10, %xmm9, %xmm11	# c(i)
	CSQ	%r11, %xmm10, %xmm11	# c(i+1)
	minsd	%xmm9, %xmm8
	minsd	%xmm10, %xmm8		# min sound speed
	mulsd	.Lmneg1(%rip), %xmm8	# s = -0.1*min c

	comisd	%xmm7, %xmm8		# s >= t  <=>  t <= s
	setae	%cl
	andb	%cl, %al
	movzbl	%al, %eax
	movq	%rax, (%rdx,%r8,8)

	addq	$56, %r9
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Lloop

.Ldone:
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	3
.Lhalf:
	.double	0.5
.Lmneg1:
	.double	-0.1

	.section	.note.GNU-stack,"",@progbits
