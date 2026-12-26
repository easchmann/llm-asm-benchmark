	.text
	.p2align 4
	.globl ni_flattening
	.type ni_flattening, @function
ni_flattening:
	# Low double-precision lane mask for absolute values.
	movabsq	$0x7fffffffffffffff, %rax
	movq	%rax, %xmm7

	# Zero and the two constant denominators.
	pxor	%xmm5, %xmm5
	movsd	.Lc085(%rip), %xmm6
	subsd	.Lc075(%rip), %xmm6		# 0.85 - 0.75
	movsd	.Lc075(%rip), %xmm8
	subsd	.Lc025(%rip), %xmm8		# 0.75 - 0.25

	# Let rsi point to p_{i-2}.  Relative to this pointer:
	#   p_{i-2}:   0,  p_{i-1}:  56,  p_i:     112
	#   p_{i+1}: 168,  p_{i+2}: 224,  gamma_i: 120
	#   u_i:      88,  u_{i+1}: 144
	addq	$32, %rsi

.Lloop:
	# The result is one unless u_{i+1} < u_i.  Comparing in the
	# opposite order also makes an unordered comparison select one.
	movsd	88(%rsi), %xmm0
	ucomisd	144(%rsi), %xmm0
	jbe	.Lstore_one

	# xmm2 = Delta p_i = |p_{i+1} - p_{i-1}|.
	movsd	168(%rsi), %xmm0
	subsd	56(%rsi), %xmm0
	andpd	%xmm7, %xmm0
	movapd	%xmm0, %xmm2

	# b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|).
	movsd	224(%rsi), %xmm1
	subsd	(%rsi), %xmm1
	andpd	%xmm7, %xmm1
	maxsd	.Leta(%rip), %xmm1
	divsd	%xmm1, %xmm0		# xmm0 = b_i

	# a_i = max(0, min(1, (0.85 - b_i)/(0.85 - 0.75))).
	movsd	.Lc085(%rip), %xmm3
	subsd	%xmm0, %xmm3
	divsd	%xmm6, %xmm3
	minsd	.Lone(%rip), %xmm3
	maxsd	%xmm5, %xmm3		# xmm3 = a_i

	# Z_i = Delta p_i / (gamma_i * p_i).
	movsd	112(%rsi), %xmm4
	mulsd	120(%rsi), %xmm4
	movapd	%xmm2, %xmm0
	divsd	%xmm4, %xmm0		# xmm0 = Z_i

	# f_i = max(a_i, min(1, (0.75 - Z_i)/(0.75 - 0.25))).
	movsd	.Lc075(%rip), %xmm1
	subsd	%xmm0, %xmm1
	divsd	%xmm8, %xmm1
	minsd	.Lone(%rip), %xmm1
	maxsd	%xmm1, %xmm3
	movsd	%xmm3, (%rdx)
	jmp	.Lnext

.Lstore_one:
	movsd	.Lone(%rip), %xmm0
	movsd	%xmm0, (%rdx)

.Lnext:
	addq	$56, %rsi		# Advance by one seven-double cell.
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop
	ret
	.size	ni_flattening, .-ni_flattening

	.section .rodata
	.p2align 3
.Leta:
	.double	1e-99
.Lc085:
	.double	0.85
.Lc075:
	.double	0.75
.Lc025:
	.double	0.25
.Lone:
	.double	1.0

	.section .note.GNU-stack,"",@progbits
