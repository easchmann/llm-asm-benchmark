	.file	"ni_flattening.S"

	.text
	.p2align 4
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	# System V AMD64: rdi = n, rsi = q, rdx = flat
	testq	%rdi, %rdi
	jle	.Ldone

	# constants (kept in caller-saved XMM registers)
	movsd	.Labs(%rip), %xmm8	# 0x7fff...ff  (clears the sign bit)
	movsd	.Lone(%rip), %xmm9	# 1.0
	xorpd	%xmm10, %xmm10		# 0.0
	movsd	.Leps(%rip), %xmm11	# 1e-99
	movsd	.L085(%rip), %xmm12	# 0.85
	movsd	.L010(%rip), %xmm13	# 0.10
	movsd	.L075(%rip), %xmm14	# 0.75
	movsd	.Ltwo(%rip), %xmm15	# 2.0   (= 1/0.5, exact)

	movq	%rsi, %r9		# r9 = q + 56*i
	movq	%rdx, %r8		# r8 = flat + i

	.p2align 4
.Lloop:
	# dp = |Q(i+1,PRES) - Q(i-1,PRES)|
	movsd	200(%r9), %xmm0		# Q(i+1, PRES)
	movsd	 88(%r9), %xmm1		# Q(i-1, PRES)
	subsd	%xmm1, %xmm0		# dp
	andpd	%xmm8, %xmm0		# |dp|

	# dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| ; denominator = (dp2 > 1e-99) ? dp2 : 1e-99
	movsd	256(%r9), %xmm1		# Q(i+2, PRES)
	subsd	 32(%r9), %xmm1		# - Q(i-2, PRES), stored in memory operand
	andpd	%xmm8, %xmm1		# |dp2|
	maxsd	%xmm11, %xmm1		# max(|dp2|, 1e-99)

	# b = |dp| / denominator
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		# b

	# a = clamp( (0.85 - b) / 0.10 , 0 . 1 )
	movapd	%xmm12, %xmm3		# 0.85
	subsd	%xmm2, %xmm3		# 0.85 - b
	divsd	%xmm13, %xmm3		# / 0.10
	minsd	%xmm9, %xmm3		# a = a < 1 ? a : 1
	maxsd	%xmm10, %xmm3		# a = a > 0 ? a : 0

	# z = |dp| / (Q(i,GAMC) * Q(i,PRES))
	movsd	152(%r9), %xmm4		# Q(i, GAMC)
	movsd	144(%r9), %xmm5		# Q(i, PRES)
	mulsd	%xmm5, %xmm4		# gamc * pres
	movapd	%xmm0, %xmm5		# |dp|
	divsd	%xmm4, %xmm5		# z

	# fz = clamp( (0.75 - z) / 0.50 , 0 . 1 )
	movapd	%xmm14, %xmm4		# 0.75
	subsd	%xmm5, %xmm4		# 0.75 - z
	mulsd	%xmm15, %xmm4		# / 0.5  ==  * 2 (exact, same as the C)
	minsd	%xmm9, %xmm4		# fz = fz < 1 ? fz : 1
	maxsd	%xmm10, %xmm4		# fz = fz > 0 ? fz : 0

	# t = a > fz ? a : fz
	maxsd	%xmm4, %xmm3		# xmm3 = t

	# mask = (Q(i+1,VELX) < Q(i,VELX)) ? all-ones : 0   (false when unordered)
	movsd	176(%r9), %xmm6		# Q(i+1, VELX)
	movsd	120(%r9), %xmm7		# Q(i,   VELX)
	cmpltsd	%xmm7, %xmm6		# mask = (vel_{i+1} < vel_i)

	# f = mask ? t : 1.0
	movapd	%xmm3, %xmm5		# t
	andpd	%xmm6, %xmm5		# t & mask
	movapd	%xmm9, %xmm4		# 1.0
	andnpd	%xmm6, %xmm4		# 1.0 & ~mask
	orpd	%xmm4, %xmm5		# f

	minsd	%xmm9, %xmm5		# flat[i] = f < 1 ? f : 1

	movsd	%xmm5, (%r8)

	addq	$56, %r9
	addq	$8, %r8
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.p2align 3
.Labs:	.quad	0x7fffffffffffffff
.Lone:	.double	1.0
.Leps:	.double	1e-99
.L085:	.double	0.85
.L010:	.double	0.10
.L075:	.double	0.75
.Ltwo:	.double	2.0

	.section	.note.GNU-stack,"",@progbits
