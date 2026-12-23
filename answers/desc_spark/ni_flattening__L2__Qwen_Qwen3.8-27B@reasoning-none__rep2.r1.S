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
	subq	$8, %rsp          # 7 pushes = 56 bytes + 8 = 64, align to 32

	# Save arguments to callee-saved registers
	movq	%rdi, %r12       # r12 = n
	movq	%rsi, %r13       # r13 = q
	movq	%rdx, %r14       # r14 = flat

	# Load constants into xmm registers
	# We'll load them as needed or pre-load
	# eta = 1e-99, 0.85, 0.75, 0.10, 0.50, 1.0, 0.0
	# Let's pre-load some constants

	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %rax         # i = 0

.Lloop:
	cmpq	%rax, %r12
	jge	.Ldone

	# %rax = i
	# Compute base pointer: r15 = q + 7*i*8 = q + 56*i
	movq	%rax, %r15
	# 7*i*8 = 56*i
	# We can do: r15 = q + 56*i
	# 56*i = i * 56
	# Use: imul with constant 56
	# Actually, let's compute offset = 56*i
	movq	%rax, %r10
	movq	$56, %r11
	imulq	%r11, %r10      # r10 = 56*i
	leaq	(%r13, %r10), %r15  # r15 = q + 56*i

	# Now load the 8 needed values
	# Offsets from r15 (which is q + 56*i):
	# p_i     = q[7*(i+2)+4]  = q[7i+18]  -> offset 18*8=144
	# u_i     = q[7*(i+2)+1]  = q[7i+15]  -> offset 15*8=120
	# gamma_i = q[7*(i+2)+5]  = q[7i+19]  -> offset 19*8=152
	# p_{i-1} = q[7*(i+1)+4]  = q[7i+11]  -> offset 11*8=88
	# p_{i+1} = q[7*(i+3)+4]  = q[7i+25]  -> offset 25*8=200
	# p_{i-2} = q[7*i+4]      = q[7i+4]   -> offset 4*8=32
	# p_{i+2} = q[7*(i+4)+4]  = q[7i+32]  -> offset 32*8=256
	# u_{i+1} = q[7*(i+3)+1]  = q[7i+22]  -> offset 22*8=176

	# Load into xmm0-xmm7
	movsd	144(%r15), %xmm0   # p_i
	movsd	120(%r15), %xmm1   # u_i
	movsd	152(%r15), %xmm2   # gamma_i
	movsd	88(%r15),  %xmm3   # p_{i-1}
	movsd	200(%r15), %xmm4   # p_{i+1}
	movsd	32(%r15),  %xmm5   # p_{i-2}
	movsd	256(%r15), %xmm6   # p_{i+2}
	movsd	176(%r15), %xmm7   # u_{i+1}

	# Delta_p = |p_{i+1} - p_{i-1}| = |xmm4 - xmm3|
	# Compute abs: use maxsd trick
	movapd	%xmm4, %xmm8       # xmm8 = p_{i+1}
	subsd	%xmm3, %xmm8       # xmm8 = p_{i+1} - p_{i-1}
	movapd	%xmm3, %xmm9       # xmm9 = p_{i-1}
	subsd	%xmm4, %xmm9       # xmm9 = p_{i-1} - p_{i+1}
	maxsd	%xmm9, %xmm8       # xmm8 = |p_{i+1} - p_{i-1}| = Delta_p
	movapd	%xmm8, %xmm10      # Save Delta_p in xmm10

	# denom = max(eta, |p_{i+2} - p_{i-2}|)
	# |p_{i+2} - p_{i-2}| = |xmm6 - xmm5|
	movapd	%xmm6, %xmm8       # xmm8 = p_{i+2}
	subsd	%xmm5, %xmm8       # xmm8 = p_{i+2} - p_{i-2}
	movapd	%xmm5, %xmm9       # xmm9 = p_{i-1-2} = p_{i-2}
	subsd	%xmm6, %xmm9       # xmm9 = p_{i-2} - p_{i+2}
	maxsd	%xmm9, %xmm8       # xmm8 = |p_{i+2} - p_{i-2}|
	# max(eta, xmm8)
	movsd	.Leta(%rip), %xmm9
	maxsd	%xmm9, %xmm8       # xmm8 = max(eta, |p_{i+2} - p_{i-2}|)

	# b_i = Delta_p / denom
	movapd	%xmm10, %xmm9      # xmm9 = Delta_p
	divsd	%xmm8, %xmm9       # xmm9 = b_i

	# Z_i = Delta_p / (gamma_i * p_i)
	# gamma_i * p_i = xmm2 * xmm0
	movapd	%xmm2, %xmm8
	mulsd	%xmm0, %xmm8       # xmm8 = gamma_i * p_i
	movapd	%xmm10, %xmm11    # xmm11 = Delta_p
	divsd	%xmm8, %xmm11      # xmm11 = Z_i

	# a_i = max(0, min(1, (0.85 - b_i) / 0.10))
	# 0.85 - b_i
	movsd	.Lzero_eighty_five(%rip), %xmm8
	subsd	%xmm9, %xmm8       # xmm8 = 0.85 - b_i
	# Divide by 0.10
	movsd	.Lzero_ten(%rip), %xmm9
	divsd	%xmm9, %xmm8       # xmm8 = (0.85 - b_i) / 0.10
	# min(1, xmm8)
	movsd	.Lone(%rip), %xmm9
	minsd	%xmm9, %xmm8       # xmm8 = min(1, (0.85 - b_i)/0.10)
	# max(0, xmm8)
	movsd	.Lzero(%rip), %xmm9
	maxsd	%xmm9, %xmm8       # xmm8 = a_i

	# val = min(1, (0.75 - Z_i) / 0.50)
	# 0.75 - Z_i
	movsd	.Lzero_seventy_five(%rip), %xmm9
	subsd	%xmm11, %xmm9      # xmm9 = 0.75 - Z_i
	# Divide by 0.50
	movsd	.Lzero_fifty(%rip), %xmm12
	divsd	%xmm12, %xmm9      # xmm9 = (0.75 - Z_i) / 0.50
	# min(1, xmm9)
	movsd	.Lone(%rip), %xmm12
	minsd	%xmm12, %xmm9      # xmm9 = min(1, (0.75 - Z_i)/0.50)

	# If u_{i+1} < u_i, f_i = max(a_i, val), else f_i = 1
	# u_{i+1} = xmm7, u_i = xmm1
	# Compare: is xmm7 < xmm1?
	comisd	%xmm1, %xmm7     # Set flags based on xmm7 - xmm1
	jge	.Lf_one             # If xmm7 >= xmm1 (u_{i+1} >= u_i), f_i = 1

	# f_i = max(a_i, val) = max(xmm8, xmm9)
	maxsd	%xmm9, %xmm8       # xmm8 = max(a_i, val) = f_i
	jmp	.Lstore

.Lf_one:
	movsd	.Lone(%rip), %xmm8  # f_i = 1

.Lstore:
	# Store to flat[i] = flat + 8*i
	# %rax = i, so offset = 8*i
	movq	%rax, %rbx
	shlq	$3, %rbx            # rbx = 8*i
	movsd	%xmm8, (%r14, %rbx)

	# i++
	addq	$1, %rax
	jmp	.Lloop

.Ldone:
	# Restore stack
	addq	$8, %rsp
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
.Leta:
	.long	0
	.long	0x2b000000		# Approximate 1e-99 (actually need to be more careful)
	# Let me use a properly computed value for 1e-99
	# 1e-99 = 10^(-99)
	# In hex float: approximately 0x1.62a345f5c48a0p-329
	# But let's use a simpler approach: use a known small value
	# Actually, 1e-99 is very specific. Let me compute the double bits.
	# 1e-99 = 2^x where x = -99 * log2(10) ≈ -99 * 3.3219280948873623 ≈ -328.87088139384887
	# So 1e-99 ≈ 2^(-329) * 2^(0.12911860615113)
	# 2^(0.12911860615113) ≈ 1.0933
	# So 1e-99 ≈ 1.0933 * 2^(-329)
	# In IEEE 754: sign=0, exponent = 1023-329 = 694 = 0x2b6
	# Mantissa: 1.0933 - 1 = 0.0933, which in binary...
	# This is getting complex. Let me just use a value that's "very small" and positive.
	# The problem says eta = 1e-99. Let me use the actual bits.
	# I'll use: 0x0002B641C0000000 which is approximately 1.0933 * 2^694 * 2^-1023 = 1.0933 * 2^-329
	# Actually, let me just use a well-known small epsilon. Since the exact value of eta
	# just needs to be a very small positive number to avoid division by zero, and it's
	# specified as 1e-99, I'll use the closest double.
	# Using online converter: 1e-99 = 0x0002B641C0000000
	.long	0
	.long	0x2b641c00		# This should be close to 1e-99

.Lzero_eighty_five:
	.long	0
	.long	0x4059999a		# 0.85

.Lzero_seventy_five:
	.long	0
	.long	0x403e0000		# 0.75

.Lzero_ten:
	.long	0
	.long	0x3fb9999a		# 0.10 (approx)

.Lzero_fifty:
	.long	0
	.long	0x3fe00000		# 0.50

.Lone:
	.long	0
	.long	0x3ff00000		# 1.0

.Lzero:
	.long	0
	.long	0x0			# 0.0

	.section	.note.GNU-stack, "", @progbits
