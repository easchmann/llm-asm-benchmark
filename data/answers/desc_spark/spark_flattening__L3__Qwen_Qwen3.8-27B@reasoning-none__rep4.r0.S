	.section .text
	.globl spark_flattening
	.type spark_flattening, @function
	.align 16
spark_flattening:
	# void spark_flattening(long n, const double *q, double *flat)
	# rdi = n
	# rsi = q
	# rdx = flat
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	# Save rsi (q) and rdx (flat) in callee-saved regs
	movq	%rsi, %r12   # r12 = q
	movq	%rdx, %r13   # r13 = flat
	movq	%rdi, %r14   # r14 = n

	# Check n
	cmpq	$0, %r14
	je	.Ldone

	# Prepare constants
	# gamma is at offset 5 within a cell (0-indexed: density=0, xvel=1, yvel=2, zvel=3, pressure=4, gamma=5, u=6)
	# Cell i base in q: 7*(i+3) doubles from start
	# value v of cell i: q + 8*7*(i+3) + 8*v

	# We'll loop over i from 0 to n-1
	# For each i, compute flat[i] = min of values for j = i-1, i, i+1

	# Load some constants
	movsd	.Lconst_0.85, %xmm1
	movsd	.Lconst_0.75, %xmm2
	movsd	.Lconst_1e_99, %xmm3

	movq	$0, %r15   # loop counter i

.Lloop:
	# r15 = i
	# Compute flat[i]

	# We need values for j = i-1, i, i+1
	# For each j, we need:
	#   p[j+1] = pressure of cell j+1
	#   p[j-1] = pressure of cell j-1
	#   p[j+2] = pressure of cell j+2
	#   p[j-2] = pressure of cell j-2
	#   p[j] = pressure of cell j
	#   gamma[j] = gamma of cell j
	#   v[j+1] = x-velocity of cell j+1
	#   v[j-1] = x-velocity of cell j-1

	# Let's define a helper: for a given j (in %r15), compute the flattening value
	# and store in %xmm0.

	# We'll compute three values in xmm0, xmm4, xmm5, then take min.

	# For j = i-1:
	movq	%r15, %rbx
	subq	$1, %rbx    # rbx = j = i-1
	call	.Lcompute_j_value  # computes value for j in rbx, returns in xmm0
	movapd	%xmm0, %xmm4

	# For j = i:
	movq	%r15, %rbx
	call	.Lcompute_j_value  # computes value for j in rbx, returns in xmm0
	movapd	%xmm0, %xmm5

	# For j = i+1:
	movq	%r15, %rbx
	addq	$1, %rbx    # rbx = j = i+1
	call	.Lcompute_j_value  # computes value for j in rbx, returns in xmm0
	movapd	%xmm0, %xmm6

	# flat[i] = min(min(xmm4, xmm5), xmm6)
	minsd	%xmm5, %xmm4
	minsd	%xmm6, %xmm4

	# Store flat[i]
	movq	%r15, %rbx
	movq	%r13, %rcx   # rcx = flat
	movq	%rbx, %rsi
	shlq	$3, %rsi
	addq	%rcx, %rsi
	movsd	%xmm4, (%rsi)

	# Next iteration
	addq	$1, %r15
	cmpq	%r14, %r15
	jl	.Lloop

.Ldone:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

# Helper: compute flattening value for cell j (in rbx)
# Inputs:
#   rbx = j (cell index, can be -1 to n)
#   r12 = q
# Uses: xmm0 for result, other xmm regs as needed
# Clobbers: xmm0-xmm15, rax, rcx, rdx, r8, r9, r10, r11
.Lcompute_j_value:
	# j is in rbx
	# Compute addresses for cells j-2, j-1, j, j+1, j+2
	# base(j) = q + 8*7*(j+3) = q + 56*(j+3)
	# pressure offset within cell: 4*8 = 32
	# x-velocity offset: 1*8 = 8
	# gamma offset: 5*8 = 40

	# Let's compute base for each needed cell
	# We need: p[j-2], p[j-1], p[j], p[j+1], p[j+2], gamma[j], vx[j-1], vx[j+1]

	# base(j+k) = r12 + 56*(j+k+3) = r12 + 56*j + 56*k + 168

	# Compute 56*j
	movq	%rbx, %rax
	imulq	$56, %rax
	addq	$168, %rax
	addq	%r12, %rax
	# rax = base(j)

	# p[j-2] at base(j) - 112
	# p[j-1] at base(j) - 56
	# p[j]   at base(j) + 0, offset 32
	# p[j+1] at base(j) + 56, offset 32
	# p[j+2] at base(j) + 112, offset 32
	# gamma[j] at base(j) + 40
	# vx[j-1] at base(j) - 56, offset 8
	# vx[j+1] at base(j) + 56, offset 8

	# Load pressures
	# p[j-2]
	movsd	-112(%rax), %xmm0
	# p[j-1]
	movsd	-56(%rax), %xmm1
	# p[j]
	movsd	32(%rax), %xmm2
	# p[j+1]
	movsd	88(%rax), %xmm3    # base(j)+56+32 = base(j)+88
	# p[j+2]
	movsd	144(%rax), %xmm4   # base(j)+112+32 = base(j)+144

	# Load gamma[j]
	movsd	40(%rax), %xmm5

	# Load x-velocities
	# vx[j-1]
	movsd	-48(%rax), %xmm6   # base(j)-56+8 = base(j)-48
	# vx[j+1]
	movsd	64(%rax), %xmm7    # base(j)+56+8 = base(j)+64

	# d = |p[j+1] - p[j-1]|
	movapd	%xmm3, %xmm8
	subsd	%xmm1, %xmm8
	# abs
	andpd	.Lsign_mask, %xmm8

	# |p[j+2] - p[j-2]|
	movapd	%xmm4, %xmm9
	subsd	%xmm0, %xmm9
	andpd	.Lsign_mask, %xmm9

	# denominator = max(|p[j+2] - p[j-2]|, 1e-99)
	movapd	.Lconst_1e_99, %xmm10
	maxsd	%xmm10, %xmm9

	# beta = d / denominator
	divsd	%xmm9, %xmm8

	# z = d / (gamma * p[j])
	# gamma * p[j]
	mulsd	%xmm2, %xmm5
	# z = d / (gamma * p[j])
	movapd	.Lconst_0.0, %xmm11
	divsd	%xmm5, %xmm11
	# Wait, I need to use d (xmm8 was overwritten? No, xmm8 still has d? Let me recheck.
	# xmm8 = d = |p[j+1] - p[j-1]|
	# I did divsd xmm9, xmm8 -> xmm8 = beta
	# So I lost d. Let me save d first.

	# Let me redo this more carefully.

	# Actually let me restructure. Let me reload or save d.
	# This is getting complex. Let me use a cleaner approach.

	# Let me restart the computation with careful register usage.
	# I'll use a local scratch area or just be more careful.

	# Let me reload d.
	movsd	88(%rax), %xmm8
	movsd	-56(%rax), %xmm9
	movapd	%xmm8, %xmm10
	subsd	%xmm9, %xmm10
	andpd	.Lsign_mask, %xmm10   # d = |p[j+1] - p[j-1]| in xmm10

	# |p[j+2] - p[j-2]|
	movsd	144(%rax), %xmm8
	movsd	-112(%rax), %xmm9
	movapd	%xmm8, %xmm8
	subsd	%xmm9, %xmm8
	andpd	.Lsign_mask, %xmm8    # |p[j+2]-p[j-2]| in xmm8

	# denominator = max(xmm8, 1e-99)
	movapd	.Lconst_1e_99, %xmm9
	maxsd	%xmm9, %xmm8          # denominator in xmm8

	# beta = d / denom = xmm10 / xmm8
	movapd	%xmm10, %xmm11
	divsd	%xmm8, %xmm11         # beta in xmm11

	# z = d / (gamma * p[j])
	# gamma * p[j]: xmm5 * xmm2
	movapd	%xmm5, %xmm12
	mulsd	%xmm2, %xmm12         # gamma * p[j] in xmm12
	# z = d / (gamma*p[j]) = xmm10 / xmm12
	movapd	%xmm10, %xmm13
	divsd	%xmm12, %xmm13        # z in xmm13

	# Check if vx[j+1] < vx[j-1]
	# vx[j+1] in xmm7, vx[j-1] in xmm6
	comisd	%xmm6, %xmm7
	jnl	.Lno_flatten           # if vx[j+1] >= vx[j-1], result = 1

	# Otherwise compute the flattening value
	# val1 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
	# 0.85 - 0.75 = 0.10
	# val1 = clamp((0.85 - beta) / 0.10, 0, 1)
	# val2 = min((0.75 - z) / (0.75 - 0.25), 1)
	# 0.75 - 0.25 = 0.50
	# val2 = min((0.75 - z) / 0.50, 1)
	# result = max(val1, val2)

	# 0.85 - beta
	movsd	.Lconst_0.85, %xmm0
	subsd	%xmm11, %xmm0         # 0.85 - beta in xmm0
	# divide by 0.10
	movsd	.Lconst_0.10, %xmm1
	divsd	%xmm1, %xmm0          # (0.85-beta)/0.10 in xmm0
	# clamp to [0, 1]
	# max(0, xmm0)
	movapd	.Lconst_0.0, %xmm1
	maxsd	%xmm1, %xmm0          # max(0, ...) in xmm0
	# min(1, xmm0)
	movapd	.Lconst_1.0, %xmm1
	minsd	%xmm1, %xmm0          # val1 in xmm0

	# val2 = min((0.75 - z) / 0.50, 1)
	movsd	.Lconst_0.75, %xmm1
	subsd	%xmm13, %xmm1         # 0.75 - z in xmm1
	movsd	.Lconst_0.50, %xmm2
	divsd	%xmm2, %xmm1          # (0.75-z)/0.50 in xmm1
	# min(1, xmm1)
	movapd	.Lconst_1.0, %xmm2
	minsd	%xmm2, %xmm1          # val2 in xmm1

	# result = max(val1, val2) = max(xmm0, xmm1)
	maxsd	%xmm1, %xmm0
	jmp	.Lret_value

.Lno_flatten:
	movsd	.Lconst_1.0, %xmm0

.Lret_value:
	ret

	.section .rodata
	.align 8
.Lconst_0.85:
	.double	0.85
.Lconst_0.75:
	.double	0.75
.Lconst_0.25:
	.double	0.25
.Lconst_1.0:
	.double	1.0
.Lconst_0.0:
	.double	0.0
.Lconst_0.10:
	.double	0.10
.Lconst_0.50:
	.double	0.50
.Lconst_1e_99:
	.double	1e-99
.Lsign_mask:
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF

	.section .note.GNU-stack, "", @progbits
