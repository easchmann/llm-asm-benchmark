	.text
	.globl ni_flattening
	.type ni_flattening, @function
ni_flattening:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# arguments: %rdi=n, %rsi=q, %rdx=flat
	movq	%rdi, %r14	# n
	movq	%rsi, %r15	# q
	movq	%rdx, %rbx	# flat base
	movq	%rdi, %r12	# loop counter i
	# constants
	# 1.0
	movsd	$1.0, %xmm0
	movsd	$0.85, %xmm1
	movsd	$0.75, %xmm2
	movsd	$0.10, %xmm3
	movsd	$0.50, %xmm4
	# 1e-99
	movsd	$1e-99, %xmm5
	# index offset: q[7*(i+2)+v]
	# For cell i, base index = 7*(i+2)
	# density=0, vx=1, vy=2, vz=3, pressure=4, gamma=5, e=6
	# We need:
	# cell i-2: index 7*(i-2+2) = 7*i
	# cell i-1: index 7*(i-1+2) = 7*(i+1)
	# cell i:   index 7*(i+2)
	# cell i+1: index 7*(i+3)
	# cell i+2: index 7*(i+4)
.Lloop:
	# i is in %r12
	# compute base offsets
	movq	%r12, %rax
	imulq	$7, %rax		# rax = 7*i
	# base for cell i-2: rax
	# base for cell i-1: rax + 7
	# base for cell i:   rax + 14
	# base for cell i+1: rax + 21
	# base for cell i+2: rax + 28

	# load needed values
	# cell i-2: pressure at offset 4
	leaq	(%r15,%rax,8), %rax	# &q[7*i]
	movsd	4(%rax), %xmm0		# pressure of cell i-2 (offset 4)

	# cell i-1: pressure at offset 4, vx at offset 1
	leaq	7(%rax), %rax		# &q[7*i+7]
	movsd	4(%rax), %xmm1		# pressure of cell i-1
	movsd	1(%rax), %xmm2		# vx of cell i-1

	# cell i: pressure at offset 4, gamma at offset 5, vx at offset 1
	leaq	7(%rax), %rax		# &q[7*i+14]
	movsd	4(%rax), %xmm3		# pressure of cell i
	movsd	5(%rax), %xmm4		# gamma of cell i
	movsd	1(%rax), %xmm5		# vx of cell i

	# cell i+1: pressure at offset 4, vx at offset 1
	leaq	7(%rax), %rax		# &q[7*i+21]
	movsd	4(%rax), %xmm6		# pressure of cell i+1
	movsd	1(%rax), %xmm7		# vx of cell i+1

	# cell i+2: pressure at offset 4
	leaq	7(%rax), %rax		# &q[7*i+28]
	movsd	4(%rax), %xmm0		# pressure of cell i+2

	# Now compute:
	# d = |P[i+1] - P[i-1]|
	movsd	%xmm6, %xmm1		# P[i+1]
	subsd	%xmm1, %xmm1		# 0? No, we need P[i+1] - P[i-1]
	# Reload: P[i+1] is in original xmm6, P[i-1] in original xmm1
	# Let me redo with temp registers

	# Recompute with clearer temps
	# P[i-2] in %xmm0 (from cell i-2, offset 4)
	# P[i-1] in %xmm1 (from cell i-1, offset 4)
	# P[i]   in %xmm3 (from cell i, offset 4)
	# P[i+1] in %xmm6 (from cell i+1, offset 4)
	# P[i+2] in %xmm0 (from cell i+2, offset 4) -- overwritten!
	# gamma   in %xmm4
	# vx[i]   in %xmm5
	# vx[i+1] in %xmm7

	# I overwrote P[i-2]. Let me reload.
	# This is getting messy. Let me restructure with more careful loading.

	# Let me start over for each iteration more carefully.

	# Actually, let me use scalar approach with careful register management.
	# I'll reload as needed.

	# For cell i:
	# P[i-2] = q[7*i + 4]
	# P[i-1] = q[7*i + 7 + 4] = q[7*i + 11]
	# P[i]   = q[7*i + 14 + 4] = q[7*i + 18]
	# P[i+1] = q[7*i + 21 + 4] = q[7*i + 25]
	# P[i+2] = q[7*i + 28 + 4] = q[7*i + 32]
	# vx[i]   = q[7*i + 14 + 1] = q[7*i + 15]
	# vx[i+1] = q[7*i + 21 + 1] = q[7*i + 22]
	# gamma[i]= q[7*i + 14 + 5] = q[7*i + 19]

	# So with rax = 7*i*8 (byte offset):
	# P[i-2] at r15 + rax + 32
	# P[i-1] at r15 + rax + 88
	# P[i]   at r15 + rax + 144
	# vx[i]  at r15 + rax + 120
	# gamma  at r15 + rax + 152
	# vx[i+1] at r15 + rax + 176
	# P[i+1] at r15 + rax + 200
	# P[i+2] at r15 + rax + 256

	# Let me redo with byte offsets properly.
	# 7 doubles = 56 bytes per cell
	# r12 = i
	# rax = i * 7 * 8 = i * 56
	movq	%r12, %rax
	imulq	$56, %rax		# rax = 56*i

	# Load all needed values
	movsd	32(%r15,%rax), %xmm0	# P[i-2]
	movsd	88(%r15,%rax), %xmm1	# P[i-1]
	movsd	144(%r15,%rax), %xmm2	# P[i]
	movsd	200(%r15,%rax), %xmm3	# P[i+1]
	movsd	256(%r15,%rax), %xmm4	# P[i+2]
	movsd	152(%r15,%rax), %xmm5	# gamma[i]
	movsd	120(%r15,%rax), %xmm6	# vx[i]
	movsd	176(%r15,%rax), %xmm7	# vx[i+1]

	# d = |P[i+1] - P[i-1]|
	movsd	%xmm3, %xmm8		# P[i+1]
	subsd	%xmm1, %xmm8		# P[i+1] - P[i-1]
	# absolute value
	movsd	%xmm8, %xmm9
	andpd	$0x7FFFFFFFFFFFFFFF, %xmm9  # clear sign bit
	# Use max for abs? No, for doubles: abs = max(x, -x) or clear sign bit
	# Let's use: d = |val| = max(val, -val) or just clear sign bit
	# Clearing sign bit works for non-negative result
	dmovaps	%xmm8, %xmm8	# noop, just for clarity
	# Actually andpd with mask to clear sign bit
	movapd	%xmm8, %xmm10
	andpd	$0x7FFFFFFFFFFFFFFF, %xmm10  # hmm, need proper mask
	# Better: use cvtsd2si or just compute abs via max
	# Simplest: d = max(P[i+1]-P[i-1], P[i-1]-P[i+1])
	movsd	%xmm1, %xmm9		# P[i-1]
	subsd	%xmm3, %xmm9		# P[i-1] - P[i+1]
	maxsd	%xmm9, %xmm8		# d = |P[i+1]-P[i-1]|

	# denom = |P[i+2] - P[i-2]|
	movsd	%xmm4, %xmm9		# P[i+2]
	subsd	%xmm0, %xmm9		# P[i+2] - P[i-2]
	movsd	%xmm0, %xmm10		# P[i-2]
	subsd	%xmm4, %xmm10		# P[i-2] - P[i+2]
	maxsd	%xmm10, %xmm9		# |P[i+2]-P[i-2]|

	# denom = max(denom, 1e-99)
	movsd	$1e-99, %xmm10
	maxsd	%xmm10, %xmm9		# denom = max(|...|, 1e-99)

	# b = d / denom
	# d is in xmm8, denom in xmm9
	movsd	%xmm8, %xmm10
	divsd	%xmm9, %xmm10		# b = d/denom

	# z = d / (gamma * P[i])
	# gamma in xmm5, P[i] in xmm2
	mulsd	%xmm5, %xmm2		# gamma * P[i]  (xmm2 now = gamma*P[i], destroys P[i])
	# Wait, I need P[i] later? No, I already have d.
	# Actually I need P[i] for nothing else after this.
	# d is in xmm8
	movsd	%xmm8, %xmm11
	divsd	%xmm2, %xmm11		# z = d / (gamma * P[i])

	# Now check: vx[i+1] < vx[i]?
	# vx[i+1] in xmm7, vx[i] in xmm6
	ucomisd	%xmm7, %xmm6		# compare vx[i+1] vs vx[i]
	# if vx[i+1] < vx[i], take the flattening path
	# ucomisd: compares ST(0)=xmm7, ST(1)=xmm6? 
	# ucomisd xmm7, xmm6: compares xmm7 and xmm6
	# If xmm7 < xmm6, CF=0, ZF=0, PF=0? Let me check.
	# ucomisd dst, src: compares dst and src
	# For dst < src: CF=0, ZF=0, PF=0
	# For dst = src: CF=0, ZF=1, PF=0
	# For dst > src: CF=1, ZF=0, PF=0
	# Unordered: CF=1, ZF=1, PF=1
	# So vx[i+1] < vx[i] means xmm7 < xmm6, CF=0, ZF=0, PF=0
	# We want to compute flat[i] in the flattening case, else 1.0

	# Compute the flattening value first (we'll select later)
	# t1 = (0.85 - b) / 0.10
	movsd	$0.85, %xmm12
	subsd	%xmm10, %xmm12		# 0.85 - b
	movsd	$0.10, %xmm13
	divsd	%xmm13, %xmm12		# (0.85-b)/0.10
	# clamp to [0, 1]
	movsd	$0.0, %xmm14
	maxsd	%xmm14, %xmm12		# max(0, ...)
	movsd	$1.0, %xmm15
	minsd	%xmm15, %xmm12		# min(1, ...)

	# t2 = (0.75 - z) / 0.50
	movsd	$0.75, %xmm13
	subsd	%xmm11, %xmm13		# 0.75 - z
	movsd	$0.50, %xmm14
	divsd	%xmm14, %xmm13		# (0.75-z)/0.50
	# cap at 1 (min with 1)
	movsd	$1.0, %xmm15
	minsd	%xmm15, %xmm13		# min(1, ...)

	# t = max(t1, t2)
	maxsd	%xmm13, %xmm12		# t = max(t1, t2)
	# finally cap at 1
	movsd	$1.0, %xmm15
	minsd	%xmm15, %xmm12		# t = min(1, t)

	# Now select: if vx[i+1] < vx[i], result = t12 (in xmm12), else 1.0
	# ucomisd xmm7, xmm6 already done above, flags set
	# vx[i+1] < vx[i] => CF=0, ZF=0, PF=0
	# We want: if (vx[i+1] < vx[i]) use xmm12 else use 1.0
	# Use cmov or blend
	# movsd $1.0, %xmm13
	movsd	$1.0, %xmm13
	# If vx[i+1] < vx[i], then CF=0, ZF=0, PF=0
	# We can use: if (vx[i+1] < vx[i]) then result = xmm12 else xmm13
	# cmove / cmov below
	# The condition for "vx[i+1] < vx[i]" is CF=0, ZF=0, PF=0
	# There's no direct "less than" cmov that checks all three, but:
	# For ordered less than: CF=0, ZF=0, PF=0
	# cmovb checks CF=1, cmovnb checks CF=0
	# But we also need ZF=0 and PF=0 for strict less (not equal, not unordered)
	# Actually for doubles, if they're not equal and ordered, less is CF=0,ZF=0,PF=0
	# If equal: CF=0,ZF=1,PF=0
	# If greater: CF=1,ZF=0,PF=0
	# If unordered: CF=1,ZF=1,PF=1
	# So "less than" = CF=0 AND ZF=0 AND PF=0
	# "less or equal" = CF=0 AND PF=0
	# We want strictly less.
	# Let's just use: if (vx[i+1] < vx[i]) -> use t, else use 1.0
	# We can do: setcc based on CF=0, then check ZF and PF
	# Or simpler: compute both and use a conditional move on the flag
	# Since this is rare in practice, let me just use a branch

	cmpb	$0, $0	# noop to ensure flags aren't clobbered? No.
	# The ucomisd flags are still set
	# Check: if PF=1 (unordered), treat as not less, so use 1.0
	testb	$1, %al	# no, need to check PF
	# Let me save flags with pushf/popf or just branch

	# Actually, let's just do a branch. It's clearer.
	# Save the flags
	pushfq
	popq	%r11
	# r11 has flags
	# PF is bit 2, ZF is bit 6, CF is bit 0
	# unordered: PF=1
	testb	$4, %r11b	# PF
	jnz	.Lnot_less	# if unordered, not less
	# ordered: check ZF
	testb	$64, %r11b	# ZF
	jnz	.Lnot_less	# if equal, not less
	# CF=0 means dst < src for ucomisd
	testb	$1, %r11b	# CF
	jnz	.Lnot_less	# if CF=1, not less
	# Less: use xmm12
	jmp	.Lhave_result
.Lnot_less:
	movsd	$1.0, %xmm12
.Lhave_result:
	# Store flat[i] = xmm12
	movsd	%xmm12, (%rbx,%r12,8)

	# Next iteration
	incl	%r12
	cmpq	%r14, %r12
	jl	.Lloop

	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	popl	%rbp
	ret

	.size ni_flattening, .-ni_flattening
