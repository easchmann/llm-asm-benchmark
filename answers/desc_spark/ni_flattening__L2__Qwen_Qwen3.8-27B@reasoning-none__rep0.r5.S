	.file	"ni_flattening.s"
	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	# rdi = n, rsi = q, rdx = flat
	movq	%rdi, %r12      # n
	movq	%rsi, %r13      # q
	movq	%rdx, %rbx      # flat

	movq	$0, %r15        # i = 0

.Lloop:
	movq	%r15, %rcx
	cmpq	%r12, %rcx
	jge	.Ldone

	# Compute base pointer: q + 8 * 7 * (i + 2)
	leaq	(%r15,2), %rcx      # rcx = i + 2
	movq	$56, %rdx
	imulq	%rcx, %rdx         # rdx = 56 * (i+2) = 8*7*(i+2)
	leaq	(%r13,%rdx), %rax   # rax = base = &q[7*(i+2)]

	# Load values for cell i
	# offset from base:
	#   x-vel (3): +24
	#   pressure (4): +32
	#   gamma (5): +40
	# cell i-1: base - 56
	#   p_{i-1}: base - 56 + 32 = base - 24
	# cell i+1: base + 56
	#   p_{i+1}: base + 56 + 32 = base + 88
	#   u_{i+1}: base + 56 + 24 = base + 80
	# cell i-2: base - 112
	#   p_{i-2}: base - 112 + 32 = base - 80
	# cell i+2: base + 112
	#   p_{i+2}: base + 112 + 32 = base + 144

	movsd	24(%rax), %xmm0    # u_i
	movsd	32(%rax), %xmm1    # p_i
	movsd	40(%rax), %xmm2    # gamma_i
	movsd	-24(%rax), %xmm3   # p_{i-1}
	movsd	88(%rax), %xmm4    # p_{i+1}
	movsd	80(%rax), %xmm5    # u_{i+1}
	movsd	-80(%rax), %xmm6   # p_{i-2}
	movsd	144(%rax), %xmm7   # p_{i+2}

	# Delta_p = |p_{i+1} - p_{i-1}|
	movsd	%xmm3, %xmm8
	subsd	%xmm4, %xmm8       # p_{i-1} - p_{i+1}
	andpd	.LLC_mask, %xmm8   # Delta_p

	# Save Delta_p
	movsd	%xmm8, %xmm9       # xmm9 = Delta_p

	# denom_b = max(eta, |p_{i+2} - p_{i-2}|)
	movsd	%xmm6, %xmm10
	subsd	%xmm7, %xmm10      # p_{i-2} - p_{i+2}
	andpd	.LLC_mask, %xmm10

	movsd	.LLC_1e99, %xmm11
	maxsd	%xmm11, %xmm10    # xmm10 = max(eta, |...|)

	# b_i = Delta_p / denom_b
	divsd	%xmm10, %xmm9     # xmm9 = b_i

	# Z_i = Delta_p / (gamma_i * p_i)
	movsd	%xmm1, %xmm13
	mulsd	%xmm2, %xmm13     # gamma_i * p_i
	movsd	%xmm8, %xmm14     # Delta_p (re-load from xmm8)
	divsd	%xmm13, %xmm14    # Z_i

	# Compute a_i = max(0, min(1, (0.85 - b_i) / (0.85 - 0.75)))
	# Numerator: 0.85 - b_i
	movsd	.LLC_0_85, %xmm15
	subsd	%xmm9, %xmm15     # 0.85 - b_i
	
	# Denominator: 0.85 - 0.75 (computed directly to ensure precision match)
	movsd	.LLC_0_85, %xmm16
	movsd	.LLC_0_75, %xmm17
	subsd	%xmm17, %xmm16    # 0.85 - 0.75
	
	divsd	%xmm16, %xmm15    # (0.85 - b_i) / (0.85 - 0.75)

	# Clamp to [0, 1]: a_i = max(0, min(1, xmm15))
	movsd	.LLC_1_0, %xmm12
	minsd	%xmm12, %xmm15    # min(1, xmm15)
	movsd	.LLC_0_0, %xmm13
	maxsd	%xmm13, %xmm15    # max(0, ...) => a_i in xmm15

	# Compute g_i = (0.75 - Z_i) / (0.75 - 0.25)
	# Numerator: 0.75 - Z_i
	movsd	.LLC_0_75, %xmm9
	subsd	%xmm14, %xmm9     # 0.75 - Z_i
	
	# Denominator: 0.75 - 0.25 (computed directly)
	movsd	.LLC_0_75, %xmm16
	movsd	.LLC_0_25, %xmm17
	subsd	%xmm17, %xmm16    # 0.75 - 0.25
	
	divsd	%xmm16, %xmm9     # (0.75 - Z_i) / (0.75 - 0.25)

	# Clamp g_i to [0, 1]
	movsd	.LLC_1_0, %xmm12
	minsd	%xmm12, %xmm9     # min(1, ...)
	movsd	.LLC_0_0, %xmm13
	maxsd	%xmm13, %xmm9     # max(0, ...) => g_i in xmm9

	# f_i = max(a_i, g_i) if u_{i+1} < u_i, else 1
	# Compare u_{i+1} (xmm5) < u_i (xmm0)
	ucomisd	%xmm0, %xmm5    # compare u_{i+1} with u_i
	jae	.Lf_is_one         # if u_{i+1} >= u_i, f_i = 1

	# u_{i+1} < u_i: f_i = max(a_i, g_i)
	# a_i in xmm15, g_i in xmm9
	maxsd	%xmm15, %xmm9     # xmm9 = max(a_i, g_i) = f_i
	jmp	.Lstore

.Lf_is_one:
	movsd	.LLC_1_0, %xmm9   # f_i = 1

.Lstore:
	# Store f_i to flat[i]
	movsd	%xmm9, 0(%rbx,%r15,8)

	# Increment i
	leaq	1(%r15), %r15
	jmp	.Lloop

.Ldone:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.section .rodata
	.align 8
.LLC_1e99:
	.long	0x3165d8b1
	.long	0x02b6787e
.LLC_0_85:
	.long	0x51eb851f
	.long	0x3fe51eb8
.LLC_0_75:
	.long	0x9999999a
	.long	0x3fe99999
.LLC_0_25:
	.long	0x00000000
	.long	0x3fc00000
.LLC_1_0:
	.long	0x00000000
	.long	0x3ff00000
.LLC_0_0:
	.long	0x00000000
	.long	0x00000000
.LLC_mask:
	.long	0xffffffff
	.long	0x7fffffff
	.long	0xffffffff
	.long	0x7fffffff
	.previous

	.size	ni_flattening, .-ni_flattening
	.section	.note.GNU-stack,"",@progbits
