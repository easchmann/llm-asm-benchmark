	.text
	.globl	ni_flattening
	.type	ni_flattening, @function

# void ni_flattening(long n, const double *q, double *flat)
# %rdi = n, %rsi = q, %rdx = flat

ni_flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%rbx

	# Save arguments
	movq	%rdi, %r12       # n
	movq	%rsi, %r13       # q
	movq	%rdx, %r14       # flat

	# Check if n <= 0
	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %rax         # i = 0

.Lloop:
	cmpq	%rax, %r12
	jge	.Ldone

	# %rax = i
	# Compute base pointer: r15 = q + 7*i*8 = q + 56*i
	movq	%rax, %r10
	movq	$56, %r11
	imulq	%r11, %r10      # r10 = 56*i
	leaq	(%r13, %r10), %r15  # r15 = q + 56*i

	# Load the needed values
	# Offsets from r15 (which is q + 56*i):
	# p_i     = q[7*(i+2)+4]  = q[7i+18]  -> offset 18*8=144
	# u_i     = q[7*(i+2)+1]  = q[7i+15]  -> offset 15*8=120
	# gamma_i = q[7*(i+2)+5]  = q[7i+19]  -> offset 19*8=152
	# p_{i-1} = q[7*(i+1)+4]  = q[7i+11]  -> offset 11*8=88
	# p_{i+1} = q[7*(i+3)+4]  = q[7i+25]  -> offset 25*8=200
	# p_{i-2} = q[7*i+4]      = q[7i+4]   -> offset 4*8=32
	# p_{i+2} = q[7*(i+4)+4]  = q[7i+32]  -> offset 32*8=256
	# u_{i+1} = q[7*(i+3)+1]  = q[7i+22]  -> offset 22*8=176

	movsd	144(%r15), %xmm0   # p_i
	movsd	120(%r15), %xmm1   # u_i
	movsd	152(%r15), %xmm2   # gamma_i
	movsd	88(%r15),  %xmm3   # p_{i-1}
	movsd	200(%r15), %xmm4   # p_{i+1}
	movsd	32(%r15),  %xmm5   # p_{i-2}
	movsd	256(%r15), %xmm6   # p_{i+2}
	movsd	176(%r15), %xmm7   # u_{i+1}

	# Delta_p = |p_{i+1} - p_{i-1}| = |xmm4 - xmm3|
	# Use ANDNOT with sign bit to get absolute value
	# For absolute value: AND with mask that clears sign bit
	movapd	%xmm4, %xmm8       # xmm8 = p_{i+1}
	subsd	%xmm3, %xmm8       # xmm8 = p_{i+1} - p_{i-1}
	# Clear sign bit of xmm8
	# Use ANDPD with 0x7FFFFFFFFFFFFFFF
	movsd	.Labs_mask(%rip), %xmm9
	andpd	%xmm9, %xmm8       # xmm8 = |p_{i+1} - p_{i-1}| = Delta_p
	movapd	%xmm8, %xmm10      # Save Delta_p in xmm10

	# denom = max(eta, |p_{i+2} - p_{i-2}|)
	# |p_{i+2} - p_{i-2}| = |xmm6 - xmm5|
	movapd	%xmm6, %xmm8       # xmm8 = p_{i+2}
	subsd	%xmm5, %xmm8       # xmm8 = p_{i+2} - p_{i-2}
	movsd	.Labs_mask(%rip), %xmm9
	andpd	%xmm9, %xmm8       # xmm8 = |p_{i+2} - p_{i-2}|
	# max(eta, xmm8)
	movsd	.Leta(%rip), %xmm9
	maxsd	%xmm9, %xmm8       # xmm8 = max(eta, |p_{i+2} - p_{i-2}|)

	# b_i = Delta_p / denom
	movapd	%xmm10, %xmm9      # xmm9 = Delta_p
	divsd	%xmm8, %xmm9       # xmm9 = b_i

	# Z_i = Delta_p / (gamma_i * p_i)
	movapd	%xmm2, %xmm8
	mulsd	%xmm0, %xmm8       # xmm8 = gamma_i * p_i
	movapd	%xmm10, %xmm11    # xmm11 = Delta_p
	divsd	%xmm8, %xmm11      # xmm11 = Z_i

	# a_i = max(0, min(1, (0.85 - b_i) / 0.10))
	movsd	.Lzero_eighty_five(%rip), %xmm8
	subsd	%xmm9, %xmm8       # xmm8 = 0.85 - b_i
	movsd	.Lzero_ten(%rip), %xmm9
	divsd	%xmm9, %xmm8       # xmm8 = (0.85 - b_i) / 0.10
	movsd	.Lone(%rip), %xmm9
	minsd	%xmm9, %xmm8       # xmm8 = min(1, (0.85 - b_i)/0.10)
	movsd	.Lzero(%rip), %xmm9
	maxsd	%xmm9, %xmm8       # xmm8 = a_i

	# val = min(1, (0.75 - Z_i) / 0.50)
	movsd	.Lzero_seventy_five(%rip), %xmm9
	subsd	%xmm11, %xmm9      # xmm9 = 0.75 - Z_i
	movsd	.Lzero_fifty(%rip), %xmm12
	divsd	%xmm12, %xmm9      # xmm9 = (0.75 - Z_i) / 0.50
	movsd	.Lone(%rip), %xmm12
	minsd	%xmm12, %xmm9      # xmm9 = min(1, (0.75 - Z_i)/0.50)

	# If u_{i+1} < u_i, f_i = max(a_i, val), else f_i = 1
	comisd	%xmm1, %xmm7     # Set flags based on xmm7 (u_{i+1}) vs xmm1 (u_i)
	jge	.Lf_one             # If u_{i+1} >= u_i, f_i = 1

	# f_i = max(a_i, val)
	maxsd	%xmm9, %xmm8       # xmm8 = max(a_i, val) = f_i
	jmp	.Lstore

.Lf_one:
	movsd	.Lone(%rip), %xmm8  # f_i = 1

.Lstore:
	movq	%rax, %rbx
	shlq	$3, %rbx            # rbx = 8*i
	movsd	%xmm8, (%r14, %rbx)

	addq	$1, %rax
	jmp	.Lloop

.Ldone:
	popq	%rbx
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	movq	%rbp, %rsp
	popq	%rbp
	ret

	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.align	8
.Labs_mask:
	.long	0xffffffff
	.long	0x7fffffff		# Mask to clear sign bit: 0x7FFFFFFFFFFFFFFF

.Leta:
	.long	0
	.long	0x2b641c00		# 1e-99

.Lzero_eighty_five:
	.long	0
	.long	0x4059999a		# 0.85

.Lzero_seventy_five:
	.long	0
	.long	0x403e0000		# 0.75

.Lzero_ten:
	.long	0
	.long	0x3fb9999a		# 0.10

.Lzero_fifty:
	.long	0
	.long	0x3fe00000		# 0.50

.Lone:
	.long	0
	.long	0x3ff00000		# 1.0

.Lzero:
	.long	0
	.long	0			# 0.0

	.section	.note.GNU-stack, "", @progbits
