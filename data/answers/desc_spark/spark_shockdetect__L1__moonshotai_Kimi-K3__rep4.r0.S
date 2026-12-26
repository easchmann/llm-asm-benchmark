	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# System V arguments:
#   rdi  = n
#   rsi  = q
#   xmm0 = tiny
#   rdx  = shock
#
# Cell fields at offsets from a cell base:
#   density:  0
#   u:        8
#   pressure: 32
#   gamma:    40
#
# At loop iteration i, r8 = 56*i is the base of cell i-1.
# Cells i and i+1 are therefore 56 and 112 bytes further along.

spark_shockdetect:
	movsd	%xmm0, %xmm15		# preserve tiny

	xorl	%ecx, %ecx		# i = 0
	xorl	%r8d, %r8d		# q byte offset for cell i-1

.Lcell_loop:
	# p[i-1], p[i], p[i+1]
	movsd	32(%rsi,%r8), %xmm1
	movsd	88(%rsi,%r8), %xmm2
	movsd	144(%rsi,%r8), %xmm3

	# pmin = min(p[i-1], p[i], p[i+1])
	movsd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4

	# grad = fabs(0.5 * (p[i+1] - p[i-1]))
	movsd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5
	mulsd	.LChalf(%rip), %xmm5
	andpd	.LCabsmask(%rip), %xmm5

	# c[i-1] = sqrt(gamma*p / max(rho, tiny))
	movsd	%xmm1, %xmm6
	mulsd	40(%rsi,%r8), %xmm6
	movsd	0(%rsi,%r8), %xmm7
	maxsd	%xmm15, %xmm7
	divsd	%xmm7, %xmm6
	sqrtsd	%xmm6, %xmm6

	# c[i]
	movsd	%xmm2, %xmm7
	mulsd	96(%rsi,%r8), %xmm7
	movsd	56(%rsi,%r8), %xmm8
	maxsd	%xmm15, %xmm8
	divsd	%xmm8, %xmm7
	sqrtsd	%xmm7, %xmm7

	# c[i+1]
	movsd	%xmm3, %xmm8
	mulsd	152(%rsi,%r8), %xmm8
	movsd	112(%rsi,%r8), %xmm9
	maxsd	%xmm15, %xmm9
	divsd	%xmm9, %xmm8
	sqrtsd	%xmm8, %xmm8

	# cmin = min(c[i-1], c[i], c[i+1])
	minsd	%xmm7, %xmm6
	minsd	%xmm8, %xmm6

	# div = 0.5 * (u[i+1] - u[i-1])
	movsd	120(%rsi,%r8), %xmm7
	subsd	8(%rsi,%r8), %xmm7
	mulsd	.LChalf(%rip), %xmm7

	# negative limit = -(0.1 * cmin)
	movsd	.LCtenth(%rip), %xmm8
	mulsd	%xmm6, %xmm8
	xorpd	.LCsignmask(%rip), %xmm8

	# First condition: grad >= 0.5*pmin.
	# Implemented as an ordered scalar comparison,
	# 0.5*pmin <= grad, producing an all-ones/zero mask.
	movsd	%xmm4, %xmm9
	mulsd	.LChalf(%rip), %xmm9
	cmplesd	%xmm5, %xmm9
	movq	%xmm9, %rax
	shrq	$63, %rax		# mask -> 1 or 0

	# Second condition: -(0.1*cmin) >= div,
	# equivalently div <= -(0.1*cmin).
	movsd	%xmm7, %xmm9
	cmplesd	%xmm8, %xmm9
	movq	%xmm9, %r10
	shrq	$63, %r10

	andq	%r10, %rax
	movq	%rax, (%rdx)		# shock[i]

	addq	$8, %rdx
	addq	$56, %r8
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lcell_loop

	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata.cst16,"aM",@progbits,16
	.p2align	4
.LCabsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LCsignmask:
	.long	0x00000000
	.long	0x80000000
	.long	0x00000000
	.long	0x80000000

	.section	.rodata.cst8,"aM",@progbits,8
	.p2align	3
.LChalf:
	.quad	0x3fe0000000000000	# 0.5
.LCtenth:
	.quad	0x3fb999999999999a	# 0.1

	.section	.note.GNU-stack,"",@progbits
