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
	leaq	(%r15,2), %rcx
	movq	$7, %rdx
	mulq	%rcx, %rdx
	leaq	(%r13,%rdx,8), %rax   # rax = base = &q[7*(i+2)]

	# Load values for cell i
	# offset from base:
	#   x-vel (3): +24
	#   pressure (4): +32
	#   gamma (5): +40
	# cell i-1: base - 56
	#   p_{i-1}: base - 56 + 32 = base - 24
	# cell i+1: base + 56
	#   p_{i+1}: base + 56 + 32 = base + 88  -- wait, let me recheck

	# Cell i-1 has index i-1, so its offset in q is 7*((i-1)+2) = 7*(i+1)
	# Cell i has offset 7*(i+2)
	# Difference: 7*(i+1) - 7*(i+2) = -7, so -7*8 = -56 bytes
	# p_{i-1} is at 7*(i+1) + 4 = 7i+11, base is 7i+14, diff = -3, so -3*8 = -24. Correct.

	# Cell i+1: offset 7*(i+3), diff = +7*8 = +56
	# p_{i+1} at 7*(i+3)+4, base at 7*(i+2), diff = 7+4 = 11, so 11*8 = 88

	# Cell i-2: offset 7*i, diff = 7i - 7(i+2) = -14, -14*8 = -112
	# p_{i-2} at 7i+4, base at 7i+14, diff = -10, -10*8 = -80

	# Cell i+2: offset 7*(i+4), diff = 14*8 = 112
	# p_{i+2} at 7*(i+4)+4 = 7i+32, base at 7i+14, diff = 18, 18*8 = 144

	# u_{i+1} at 7*(i+3)+3 = 7i+24, base at 7i+14, diff = 10, 10*8 = 80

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
	movsd	%xmm9, %xmm12     # save b_i? No, let me restructure
	# Actually let me recompute Delta_p / (gamma * p)
	movsd	%xmm1, %xmm13
	mulsd	%xmm2, %xmm13     # gamma_i * p_i
	movsd	%xmm9, %xmm14     # Delta_p
	divsd	%xmm13, %xmm14    # Z_i

	# Now compute a_i = max(0, min(1, (0.85 - b_i) / 0.10))
	# b_i is in xmm9
	movsd	.LLC_0_85, %xmm15
	subsd	%xmm9, %xmm15     # 0.85 - b_i
	movsd	.LLC_0_10, %xmm9
	divsd	%xmm9, %xmm15     # (0.85 - b_i) / 0.10

	# Clamp to [0, 1]: a_i = max(0, min(1, xmm15))
	movsd	.LLC_1_0, %xmm12
	minsd	%xmm12, %xmm15    # min(1, xmm15)
	movsd	.LLC_0_0, %xmm13
	maxsd	%xmm13, %xmm15    # max(0, ...) => a_i in xmm15

	# Compute (0.75 - Z_i) / 0.50
	movsd	.LLC_0_75, %xmm9
	subsd	%xmm14, %xmm9     # 0.75 - Z_i
	movsd	.LLC_0_50, %xmm14
	divsd	%xmm14, %xmm9     # (0.75 - Z_i) / 0.50

	# Clamp to [0, 1]
	movsd	.LLC_1_0, %xmm12
	minsd	%xmm12, %xmm9     # min(1, ...)
	movsd	.LLC_0_0, %xmm13
	maxsd	%xmm13, %xmm9     # max(0, ...) => let's call this g_i in xmm9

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
	popl	%rbx
	popl	%rbp
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	ret

	.section .rodata
	.align 8
.LLC_1e99:
	.long	0x00000000
	.long	0x00103060
.LLC_0_85:
	.long	0x51eb851f
	.long	0x3fe51eb8
.LLC_0_75:
	.long	0x9999999a
	.long	0x3fe99999
.LLC_0_25:
	.long	0x00000000
	.long	0x3fc00000
.LLC_0_10:
	.long	0x9999999a
	.long	0x3fb99999
.LLC_0_50:
	.long	0x00000000
	.long	0x3fe00000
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
