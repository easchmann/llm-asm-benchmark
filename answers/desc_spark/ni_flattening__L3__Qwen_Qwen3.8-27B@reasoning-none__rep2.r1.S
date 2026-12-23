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
	pushfq
	popq	%r11

	# arguments: %rdi=n, %rsi=q, %rdx=flat
	movq	%rdi, %r14	# n
	movq	%rsi, %r15	# q
	movq	%rdx, %rbx	# flat base
	movq	$0, %r12		# loop counter i

.Lloop:
	# r12 = i
	# Compute byte offset: i * 56
	movq	%r12, %rax
	imulq	$56, %rax		# rax = 56*i

	# Load needed values:
	# P[i-2] at offset 4*8 = 32
	# P[i-1] at offset 11*8 = 88
	# P[i]   at offset 18*8 = 144
	# vx[i]  at offset 15*8 = 120
	# gamma[i] at offset 19*8 = 152
	# vx[i+1] at offset 22*8 = 176
	# P[i+1] at offset 25*8 = 200
	# P[i+2] at offset 32*8 = 256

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
	movsd	%xmm1, %xmm9		# P[i-1]
	subsd	%xmm3, %xmm9		# P[i-1] - P[i+1]
	maxsd	%xmm9, %xmm8		# d = |P[i+1] - P[i-1]|

	# denom = |P[i+2] - P[i-2]|
	movsd	%xmm4, %xmm9		# P[i+2]
	subsd	%xmm0, %xmm9		# P[i+2] - P[i-2]
	movsd	%xmm0, %xmm10		# P[i-2]
	subsd	%xmm4, %xmm10		# P[i-2] - P[i+2]
	maxsd	%xmm10, %xmm9		# |P[i+2] - P[i-2]|

	# denom = max(denom, 1e-99)
	movsd	$1e-99, %xmm10
	maxsd	%xmm10, %xmm9		# denom = max(|...|, 1e-99)

	# b = d / denom
	movsd	%xmm8, %xmm10
	divsd	%xmm9, %xmm10		# b = d/denom

	# z = d / (gamma * P[i])
	# gamma in xmm5, P[i] in xmm2
	movsd	%xmm5, %xmm11
	mulsd	%xmm2, %xmm11		# gamma * P[i]
	movsd	%xmm8, %xmm12
	divsd	%xmm11, %xmm12		# z = d / (gamma * P[i])

	# Check: vx[i+1] < vx[i]?
	# vx[i+1] in xmm7, vx[i] in xmm6
	ucomisd	%xmm7, %xmm6		# compare vx[i+1] vs vx[i]
	# If vx[i+1] < vx[i], take the flattening path
	# For ucomisd dst, src:
	#   dst < src: CF=0, ZF=0, PF=0
	#   dst = src: CF=0, ZF=1, PF=0
	#   dst > src: CF=1, ZF=0, PF=0
	#   unordered: CF=1, ZF=1, PF=1

	# We need to check: PF=0 AND ZF=0 AND CF=0
	# Save flags
	pushfq
	popq	%r11
	# PF is bit 2, ZF is bit 6, CF is bit 0
	# Check PF (unordered)
	testb	$4, %r11b		# PF
	jnz	.Lnot_less	# if unordered, not less
	# Check ZF (equal)
	testb	$64, %r11b		# ZF
	jnz	.Lnot_less	# if equal, not less
	# Check CF (greater)
	testb	$1, %r11b		# CF
	jnz	.Lnot_less	# if greater, not less

	# vx[i+1] < vx[i] is true, compute flattening
	# t1 = (0.85 - b) / 0.10
	movsd	$0.85, %xmm13
	subsd	%xmm10, %xmm13		# 0.85 - b
	movsd	$0.10, %xmm14
	divsd	%xmm14, %xmm13		# (0.85-b)/0.10
	# clamp to [0, 1]
	movsd	$0.0, %xmm15
	maxsd	%xmm15, %xmm13		# max(0, ...)
	movsd	$1.0, %xmm14
	minsd	%xmm14, %xmm13		# min(1, ...)

	# t2 = (0.75 - z) / 0.50
	movsd	$0.75, %xmm15
	subsd	%xmm12, %xmm15		# 0.75 - z
	movsd	$0.50, %xmm14
	divsd	%xmm14, %xmm15		# (0.75-z)/0.50
	# cap at 1 (min with 1)
	movsd	$1.0, %xmm13
	minsd	%xmm13, %xmm15		# min(1, ...)

	# t = max(t1, t2)
	maxsd	%xmm15, %xmm13		# t = max(t1, t2)
	# finally cap at 1
	movsd	$1.0, %xmm15
	minsd	%xmm15, %xmm13		# t = min(1, t)

	movsd	%xmm13, (%rbx,%r12,8)	# flat[i] = t
	jmp	.Lnext

.Lnot_less:
	# vx[i+1] >= vx[i], flat[i] = 1.0
	movsd	$1.0, %xmm13
	movsd	%xmm13, (%rbx,%r12,8)	# flat[i] = 1.0

.Lnext:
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
