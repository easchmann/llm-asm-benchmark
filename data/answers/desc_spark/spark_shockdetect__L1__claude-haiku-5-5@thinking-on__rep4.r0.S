	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Cell k (k = -1..n) is at q + 56*(k+1). In the loop, r8 points to cell i-1,
# so cell i is at r8+56 and cell i+1 is at r8+112.
# Field offsets within a cell: rho 0, u 8, v 16, w 24, p 32, gamma 40, e 48.
#
# Scratch use: rax, rcx, r8, xmm1-xmm14. Constants: xmm10 = sign mask,
# xmm11 = 0.1, xmm12 = |.| mask, xmm13 = 0.5, xmm15 = tiny.

# CVAL off, dst : dst = sqrt(gamma*p / max(rho, tiny)) for the cell at r8+off
	.macro CVAL off, dst
	movsd	\off+40(%r8), \dst	# gamma
	mulsd	\off+32(%r8), \dst	# gamma*p
	movsd	\off+0(%r8), %xmm14	# rho
	maxsd	%xmm15, %xmm14		# max(rho, tiny)
	divsd	%xmm14, \dst
	sqrtsd	\dst, \dst
	.endm

spark_shockdetect:
	# constants
	movabsq	$0x3FE0000000000000, %rax	# 0.5
	movq	%rax, %xmm13
	movabsq	$0x3FB999999999999A, %rax	# 0.1
	movq	%rax, %xmm11
	pcmpeqd	%xmm12, %xmm12
	psrlq	$1, %xmm12			# 0x7fff...ffff (abs mask)
	pcmpeqd	%xmm10, %xmm10
	psllq	$63, %xmm10			# 0x8000...0000 (sign mask)
	movsd	%xmm0, %xmm15			# tiny

	xorq	%rcx, %rcx			# i = 0
	movq	%rsi, %r8			# r8 -> cell i-1 (cell -1 for i = 0)

.Lloop:
	cmpq	%rdi, %rcx
	jge	.Ldone

	# c[i-1], c[i], c[i+1]
	CVAL	0, %xmm1
	CVAL	56, %xmm2
	CVAL	112, %xmm3

	# cmin -> xmm4 = -(0.1 * min(c))  (negation applied below)
	movapd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4
	mulsd	%xmm11, %xmm4
	xorpd	%xmm10, %xmm4			# xmm4 = -(0.1*cmin)

	# pmin -> xmm5 = 0.5 * min(p[i-1], p[i], p[i+1])
	movsd	32(%r8), %xmm5
	minsd	88(%r8), %xmm5
	minsd	144(%r8), %xmm5
	mulsd	%xmm13, %xmm5

	# div -> xmm6 = 0.5 * (u[i+1] - u[i-1])
	movsd	120(%r8), %xmm6
	subsd	8(%r8), %xmm6
	mulsd	%xmm13, %xmm6

	# grad -> xmm8 = |0.5 * (p[i+1] - p[i-1])|
	movsd	144(%r8), %xmm8
	subsd	32(%r8), %xmm8
	mulsd	%xmm13, %xmm8
	andpd	%xmm12, %xmm8

	xorl	%eax, %eax
	# need grad >= 0.5*pmin (false if unordered)
	ucomisd	%xmm5, %xmm8
	jb	.Lstore
	# need -(0.1*cmin) >= div (false if unordered)
	ucomisd	%xmm6, %xmm4
	jb	.Lstore
	movl	$1, %eax

.Lstore:
	movq	%rax, (%rdx,%rcx,8)
	addq	$56, %r8
	incq	%rcx
	jmp	.Lloop

.Ldone:
	ret

	.size	spark_shockdetect, .-spark_shockdetect

	.section .note.GNU-stack,"",@progbits
