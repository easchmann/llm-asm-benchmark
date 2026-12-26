	.text
	.globl spark_flattening
	.type spark_flattening, @function
spark_flattening:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rbp

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r14		# r14 = q
	movq	%rdx, %r15		# r15 = flat

	cmpq	$0, %r12
	jle	.Lret

	movq	$0, %rcx		# i = 0

.Lloop:
	# Compute 7*i
	movq	%rcx, %r11
	imulq	$7, %r11		# r11 = 7*i
	leaq	(%r14, %r11, 8), %rbx	# rbx = &q[7*i]

	# We need to compute f_{i-1}, f_i, f_{i+1}
	# Each f_j requires: p_{j-2}, p_{j-1}, p_j, p_{j+1}, p_{j+2}, u_{j-1}, u_{j+1}, gamma_j
	#
	# For j = i-1:
	#   p_{j-2} = p_{i-3}: elem 7*i+4, byte offset 8*(7*i+4) = 56*i+32
	#   p_{j-1} = p_{i-2}: elem 7*(i+1)+4 = 7*i+11, byte offset 56*i+88
	#   p_j     = p_{i-1}: elem 7*(i+2)+4 = 7*i+18, byte offset 56*i+144
	#   p_{j+1} = p_i:     elem 7*(i+3)+4 = 7*i+25, byte offset 56*i+200
	#   p_{j+2} = p_{i+1}: elem 7*(i+4)+4 = 7*i+32, byte offset 56*i+256
	#   u_{j-1} = u_{i-2}: elem 7*(i+1)+1 = 7*i+8, byte offset 56*i+64
	#   u_{j+1} = u_i:     elem 7*(i+3)+1 = 7*i+22, byte offset 56*i+176
	#   gamma_j = gamma_{i-1}: elem 7*(i+2)+5 = 7*i+19, byte offset 56*i+152
	#
	# For j = i:
	#   p_{j-2} = p_{i-2}: elem 7*i+11, byte offset 56*i+88
	#   p_{j-1} = p_{i-1}: elem 7*i+18, byte offset 56*i+144
	#   p_j     = p_i:     elem 7*i+25, byte offset 56*i+200
	#   p_{j+1} = p_{i+1}: elem 7*i+32, byte offset 56*i+256
	#   p_{j+2} = p_{i+2}: elem 7*(i+5)+4 = 7*i+39, byte offset 56*i+312
	#   u_{j-1} = u_{i-1}: elem 7*(i+2)+1 = 7*i+15, byte offset 56*i+120
	#   u_{j+1} = u_{i+1}: elem 7*(i+4)+1 = 7*i+29, byte offset 56*i+232
	#   gamma_j = gamma_i: elem 7*(i+3)+5 = 7*i+26, byte offset 56*i+208
	#
	# For j = i+1:
	#   p_{j-2} = p_{i-1}: elem 7*i+18, byte offset 56*i+144
	#   p_{j-1} = p_i:     elem 7*i+25, byte offset 56*i+200
	#   p_j     = p_{i+1}: elem 7*i+32, byte offset 56*i+256
	#   p_{j+1} = p_{i+2}: elem 7*i+39, byte offset 56*i+312
	#   p_{j+2} = p_{i+3}: elem 7*(i+6)+4 = 7*i+46, byte offset 56*i+368
	#   u_{j-1} = u_i:     elem 7*i+22, byte offset 56*i+176
	#   u_{j+1} = u_{i+2}: elem 7*(i+5)+1 = 7*i+36, byte offset 56*i+288
	#   gamma_j = gamma_{i+1}: elem 7*(i+4)+5 = 7*i+33, byte offset 56*i+264

	# We need offsets up to 56*i+368. Let's load all needed values.
	# Load all 18 doubles we need:
	# p_{i-3}, p_{i-2}, p_{i-1}, p_i, p_{i+1}, p_{i+2}, p_{i+3} (7 pressures)
	# u_{i-2}, u_{i-1}, u_i, u_{i+1}, u_{i+2} (5 velocities)
	# gamma_{i-1}, gamma_i, gamma_{i+1} (3 gammas)
	# Total: 15 doubles

	movsd	32(%rbx), %xmm0		# p_{i-3}
	movsd	88(%rbx), %xmm1		# p_{i-2}
	movsd	144(%rbx), %xmm2		# p_{i-1}
	movsd	200(%rbx), %xmm3		# p_i
	movsd	256(%rbx), %xmm4		# p_{i+1}
	movsd	312(%rbx), %xmm5		# p_{i+2}
	movsd	368(%rbx), %xmm6		# p_{i+3}
	movsd	64(%rbx), %xmm7		# u_{i-2}
	movsd	120(%rbx), %xmm8		# u_{i-1}
	movsd	176(%rbx), %xmm9		# u_i
	movsd	232(%rbx), %xmm10		# u_{i+1}
	movsd	288(%rbx), %xmm11		# u_{i+2}
	movsd	152(%rbx), %xmm12		# gamma_{i-1}
	movsd	208(%rbx), %xmm13		# gamma_i
	movsd	264(%rbx), %xmm14		# gamma_{i+1}

	# Compute f_{i-1} (j = i-1)
	# Delta_p = |p_{j+1} - p_{j-1}| = |p_i - p_{i-2}|
	# denom = max(eta, |p_{j+2} - p_{j-2}|) = max(eta, |p_{i+1} - p_{i-3}|)
	# Z = Delta_p / (gamma_j * p_j) = Delta_p / (gamma_{i-1} * p_{i-1})
	# a = max(0, min(1, (0.85 - b) / 0.10))
	# if u_{j+1} < u_{j-1} i.e. u_i < u_{i-2}: f = max(a, min(1, (0.75 - Z)/0.5))
	# else: f = 1

	movsd	%xmm1, %xmm15		# p_{i-2}
	subsd	%xmm3, %xmm15		# p_{i-2} - p_i
	andpd	.Lmask, %xmm15		# |p_{i-2} - p_i|
	movsd	%xmm15, %xmm16		# Delta_p_{i-1}

	movsd	%xmm0, %xmm17		# p_{i-3}
	subsd	%xmm4, %xmm17		# p_{i-3} - p_{i+1}
	andpd	.Lmask, %xmm17		# |p_{i-3} - p_{i+1}|
	maxsd	.Leta, %xmm17		# denom_{i-1}

	movsd	%xmm16, %xmm18
	divsd	%xmm17, %xmm18		# b_{i-1}

	movsd	%xmm12, %xmm19		# gamma_{i-1}
	mulsd	%xmm2, %xmm19		# gamma_{i-1} * p_{i-1}
	movsd	%xmm16, %xmm20
	divsd	%xmm19, %xmm20		# Z_{i-1}

	movsd	.Lc85, %xmm21
	subsd	%xmm18, %xmm21		# 0.85 - b
	divsd	.Lc10, %xmm21		# (0.85 - b) / 0.10
	maxsd	.Lzero, %xmm21
	minsd	.Lone, %xmm21		# a_{i-1}

	# Check if u_i < u_{i-2}
	ucomisd	%xmm7, %xmm9		# compare u_{i-2} and u_i
	jae	.Lf_im1_f1			# if u_{i-2} >= u_i, f=1
	# u_{i-2} < u_i, so compute f = max(a, min(1, (0.75-Z)/0.5))
	movsd	.Lc75, %xmm22
	subsd	%xmm20, %xmm22		# 0.75 - Z
	divsd	.Lc50, %xmm22		# (0.75 - Z) / 0.5
	minsd	.Lone, %xmm22
	maxsd	%xmm21, %xmm22		# f_{i-1}
	jmp	.Ldone_f_im1
.Lf_im1_f1:
	movsd	.Lone, %xmm22		# f_{i-1} = 1
.Ldone_f_im1:

	# Compute f_i (j = i)
	# Delta_p = |p_{j+1} - p_{j-1}| = |p_{i+1} - p_{i-1}|
	# denom = max(eta, |p_{j+2} - p_{j-2}|) = max(eta, |p_{i+2} - p_{i-2}|)
	# Z = Delta_p / (gamma_i * p_i)
	# a = max(0, min(1, (0.85 - b) / 0.10))
	# if u_{j+1} < u_{j-1} i.e. u_{i+1} < u_{i-1}: f = max(a, min(1, (0.75 - Z)/0.5))
	# else: f = 1

	movsd	%xmm2, %xmm23		# p_{i-1}
	subsd	%xmm4, %xmm23		# p_{i-1} - p_{i+1}
	andpd	.Lmask, %xmm23		# |p_{i-1} - p_{i+1}|
	movsd	%xmm23, %xmm24		# Delta_p_i

	movsd	%xmm1, %xmm25		# p_{i-2}
	subsd	%xmm5, %xmm25		# p_{i-2} - p_{i+2}
	andpd	.Lmask, %xmm25		# |p_{i-2} - p_{i+2}|
	maxsd	.Leta, %xmm25		# denom_i

	movsd	%xmm24, %xmm26
	divsd	%xmm25, %xmm26		# b_i

	movsd	%xmm13, %xmm27		# gamma_i
	mulsd	%xmm3, %xmm27		# gamma_i * p_i
	movsd	%xmm24, %xmm28
	divsd	%xmm27, %xmm28		# Z_i

	movsd	.Lc85, %xmm29
	subsd	%xmm26, %xmm29		# 0.85 - b
	divsd	.Lc10, %xmm29		# (0.85 - b) / 0.10
	maxsd	.Lzero, %xmm29
	minsd	.Lone, %xmm29		# a_i

	# Check if u_{i+1} < u_{i-1}
	ucomisd	%xmm8, %xmm10		# compare u_{i-1} and u_{i+1}
	jae	.Lf_i_f1			# if u_{i-1} >= u_{i+1}, f=1
	# u_{i-1} < u_{i+1}, so compute f
	movsd	.Lc75, %xmm30
	subsd	%xmm28, %xmm30		# 0.75 - Z
	divsd	.Lc50, %xmm30		# (0.75 - Z) / 0.5
	minsd	.Lone, %xmm30
	maxsd	%xmm29, %xmm30		# f_i
	jmp	.Ldone_f_i
.Lf_i_f1:
	movsd	.Lone, %xmm30		# f_i = 1
.Ldone_f_i:

	# Compute f_{i+1} (j = i+1)
	# Delta_p = |p_{j+1} - p_{j-1}| = |p_{i+2} - p_i|
	# denom = max(eta, |p_{j+2} - p_{j-2}|) = max(eta, |p_{i+3} - p_{i-1}|)
	# Z = Delta_p / (gamma_{i+1} * p_{i+1})
	# a = max(0, min(1, (0.85 - b) / 0.10))
	# if u_{j+1} < u_{j-1} i.e. u_{i+2} < u_i: f = max(a, min(1, (0.75 - Z)/0.5))
	# else: f = 1

	movsd	%xmm3, %xmm31		# p_i
	subsd	%xmm5, %xmm31		# p_i - p_{i+2}
	andpd	.Lmask, %xmm31		# |p_i - p_{i+2}|
	movsd	%xmm31, %xmm0		# Delta_p_{i+1}

	movsd	%xmm2, %xmm1		# p_{i-1}
	subsd	%xmm6, %xmm1		# p_{i-1} - p_{i+3}
	andpd	.Lmask, %xmm1		# |p_{i-1} - p_{i+3}|
	maxsd	.Leta, %xmm1		# denom_{i+1}

	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		# b_{i+1}

	movsd	%xmm14, %xmm3		# gamma_{i+1}
	mulsd	%xmm4, %xmm3		# gamma_{i+1} * p_{i+1}
	movsd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4		# Z_{i+1}

	movsd	.Lc85, %xmm5
	subsd	%xmm2, %xmm5		# 0.85 - b
	divsd	.Lc10, %xmm5		# (0.85 - b) / 0.10
	maxsd	.Lzero, %xmm5
	minsd	.Lone, %xmm5		# a_{i+1}

	# Check if u_{i+2} < u_i
	ucomisd	%xmm9, %xmm11		# compare u_i and u_{i+2}
	jae	.Lf_ip1_f1		# if u_i >= u_{i+2}, f=1
	# u_i < u_{i+2}, so compute f
	movsd	.Lc75, %xmm6
	subsd	%xmm4, %xmm6		# 0.75 - Z
	divsd	.Lc50, %xmm6		# (0.75 - Z) / 0.5
	minsd	.Lone, %xmm6
	maxsd	%xmm5, %xmm6		# f_{i+1}
	jmp	.Ldone_f_ip1
.Lf_ip1_f1:
	movsd	.Lone, %xmm6		# f_{i+1} = 1
.Ldone_f_ip1:

	# flat_i = min(f_{i-1}, f_i, f_{i+1}) = min(xmm22, xmm30, xmm6)
	movsd	%xmm22, %xmm7
	minsd	%xmm30, %xmm7		# min(f_{i-1}, f_i)
	minsd	%xmm6, %xmm7		# min(f_{i-1}, f_i, f_{i+1})

	# Store flat[i]
	movq	%rcx, %r11
	movq	$8, %r13
	mulq	%r13, %r11		# r11 = 8*i
	movsd	%xmm7, 0(%r15, %r11)

	# Next iteration
	incl	%rcx
	cmpq	%r12, %rcx
	jne	.Lloop

.Lret:
	addq	$40, %rsp
	popq	%rbp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.section .rodata
	.align 8
.Leta:		.double	1e-99
.Lc85:		.double	0.85
.Lc75:		.double	0.75
.Lone:		.double	1.0
.Lzero:		.double	0.0
.Lc10:		.double	0.10
.Lc50:		.double	0.50
.Lmask:		.quad		0x7FFFFFFFFFFFFFFF
		.quad		0x7FFFFFFFFFFFFFFF

	.section .note.GNU-stack, "", @progbits
