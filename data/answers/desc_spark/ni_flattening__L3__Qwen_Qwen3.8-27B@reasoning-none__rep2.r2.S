	.text
	.globl ni_flattening
	.type ni_flattening, @function

	# Constants in .rodata
	.section .rodata
	.align 8
.LC1e_99:
	.quad	1e-99
.LC0:
	.quad	0.0
.LC1:
	.quad	1.0
.LC085:
	.quad	0.85
.LC010:
	.quad	0.10
.LC075:
	.quad	0.75
.LC050:
	.quad	0.50
	.previous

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
	movq	%rdi, %r14		# n
	movq	%rsi, %r15		# q
	movq	%rdx, %rbx		# flat base
	movq	$0, %r12		# loop counter i

.Lloop:
	# r12 = i
	# Compute byte offset: i * 56
	movq	%r12, %rax
	imulq	$56, %rax		# rax = 56*i

	# Load needed values:
	# q layout: value v of cell i is q[7*(i+2)+v]
	# So for cell i, base offset = 7*(i+2)*8 = 56*i + 112
	# But we computed rax = 56*i, so we need to add 112 to get to cell 0's base
	# Actually: cell c has base at 7*(c+2)*8 = 56*(c+2)
	# For cell i: 56*(i+2) = 56*i + 112
	# So offsets from r15:
	# P[i-2]: cell i-2, base=56*(i+2-2+2)=56*i, P is index 4: 56*i + 32
	# P[i-1]: cell i-1, base=56*(i-1+2)=56*i+56, P is index 4: 56*i+56+32=56*i+88
	# P[i]:   cell i,   base=56*(i+2)=56*i+112, P is index 4: 56*i+112+32=56*i+144
	# P[i+1]: cell i+1, base=56*(i+3)=56*i+168, P is index 4: 56*i+168+32=56*i+200
	# P[i+2]: cell i+2, base=56*(i+4)=56*i+224, P is index 4: 56*i+224+32=56*i+256
	# vx[i]:  cell i,   base=56*i+112, vx is index 1: 56*i+112+8=56*i+120
	# vx[i+1]: cell i+1, base=56*i+168, vx is index 1: 56*i+168+8=56*i+176
	# gamma[i]: cell i, base=56*i+112, gamma is index 5: 56*i+112+40=56*i+152

	movsd	32(%r15,%rax), %xmm0		# P[i-2]
	movsd	88(%r15,%rax), %xmm1		# P[i-1]
	movsd	144(%r15,%rax), %xmm2		# P[i]
	movsd	200(%r15,%rax), %xmm3		# P[i+1]
	movsd	256(%r15,%rax), %xmm4		# P[i+2]
	movsd	152(%r15,%rax), %xmm5		# gamma[i]
	movsd	120(%r15,%rax), %xmm6		# vx[i]
	movsd	176(%r15,%rax), %xmm7		# vx[i+1]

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
	movsd	.LC1e_99, %xmm10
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
	ucomisd	%xmm6, %xmm7		# compare vx[i] vs vx[i+1]
	# We want to know if vx[i+1] < vx[i]
	# ucomisd src1, src2: compares src1 vs src2
	# Let's use: ucomisd %xmm6, %xmm7 compares vx[i] vs vx[i+1]
	# If vx[i] > vx[i+1], then CF=1
	# If vx[i] < vx[i+1], then CF=0, ZF=0
	# If equal, ZF=1
	# unordered: PF=1

	# Save flags
	pushfq
	popq	%r11
	# CF is bit 0, ZF is bit 6, PF is bit 2
	# If unordered (PF=1), not less
	testb	$4, %r11b
	jnz	.Lnot_less
	# If equal (ZF=1), not less
	testb	$64, %r11b
	jnz	.Lnot_less
	# If vx[i] > vx[i+1] (CF=1), then vx[i+1] < vx[i] is true
	testb	$1, %r11b
	jz	.Lnot_less

	# vx[i+1] < vx[i] is true, compute flattening
	# t1 = (0.85 - b) / 0.10
	movsd	.LC085, %xmm13
	subsd	%xmm10, %xmm13		# 0.85 - b
	movsd	.LC010, %xmm14
	divsd	%xmm14, %xmm13		# (0.85-b)/0.10
	# clamp to [0, 1]
	movsd	.LC0, %xmm15
	maxsd	%xmm15, %xmm13		# max(0, ...)
	movsd	.LC1, %xmm14
	minsd	%xmm14, %xmm13		# min(1, ...)

	# t2 = (0.75 - z) / 0.50
	movsd	.LC075, %xmm15
	subsd	%xmm12, %xmm15		# 0.75 - z
	movsd	.LC050, %xmm14
	divsd	%xmm14, %xmm15		# (0.75-z)/0.50
	# cap at 1 (min with 1)
	movsd	.LC1, %xmm13
	minsd	%xmm13, %xmm15		# min(1, ...)

	# t = max(t1, t2)
	maxsd	%xmm15, %xmm13		# t = max(t1, t2)
	# finally cap at 1
	movsd	.LC1, %xmm15
	minsd	%xmm15, %xmm13		# t = min(1, t)

	movsd	%xmm13, (%rbx,%r12,8)	# flat[i] = t
	jmp	.Lnext

.Lnot_less:
	# vx[i+1] >= vx[i], flat[i] = 1.0
	movsd	.LC1, %xmm13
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
