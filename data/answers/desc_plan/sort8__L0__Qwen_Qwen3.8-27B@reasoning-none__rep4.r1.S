	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rdi, %r12
	movq	%rsi, %r13
	shrq	$3, %r12
	jz	.Ldone

.Louter:
	# Load 8 longs into registers:
	# r14 = v[0], r13-> base (we'll use %rbx for base)
	# Let's use:
	# %rax = v[0]
	# %rcx = v[1]
	# %rdx = v[2]
	# %r8  = v[3]
	# %r9  = v[4]
	# %r10 = v[5]
	# %r11 = v[6]
	# %r14 = v[7]
	# And %rbx as base pointer for current block
	movq	%r13, %rbx
	movq	(%rbx), %rax       # v[0]
	movq	8(%rbx), %rcx      # v[1]
	movq	16(%rbx), %rdx     # v[2]
	movq	24(%rbx), %r8      # v[3]
	movq	32(%rbx), %r9      # v[4]
	movq	40(%rbx), %r10     # v[5]
	movq	48(%rbx), %r11     # v[6]
	movq	56(%rbx), %r14     # v[7]

	# Now perform the 19 comparison-exchanges.
	# NET:
	#  0: (0,1)
	#  1: (2,3)
	#  2: (4,5)
	#  3: (6,7)
	#  4: (0,2)
	#  5: (1,3)
	#  6: (4,6)
	#  7: (5,7)
	#  8: (1,2)
	#  9: (5,6)
	# 10: (0,4)
	# 11: (3,7)
	# 12: (1,5)
	# 13: (2,6)
	# 14: (1,4)
	# 15: (3,6)
	# 16: (2,4)
	# 17: (3,5)
	# 18: (3,4)

	# (0,1): compare v[0] (%rax) and v[1] (%rcx)
	cmpq	%rcx, %rax
	cmovgq	%rcx, %rax
	cmovlq	%rax, %rcx

	# (2,3): compare v[2] (%rdx) and v[3] (%r8)
	cmpq	%r8, %rdx
	cmovgq	%r8, %rdx
	cmovlq	%rdx, %r8

	# (4,5): compare v[4] (%r9) and v[5] (%r10)
	cmpq	%r10, %r9
	cmovgq	%r10, %r9
	cmovlq	%r9, %r10

	# (6,7): compare v[6] (%r11) and v[7] (%r14)
	cmpq	%r14, %r11
	cmovgq	%r14, %r11
	cmovlq	%r11, %r14

	# (0,2): compare v[0] (%rax) and v[2] (%rdx)
	cmpq	%rdx, %rax
	cmovgq	%rdx, %rax
	cmovlq	%rax, %rdx

	# (1,3): compare v[1] (%rcx) and v[3] (%r8)
	cmpq	%r8, %rcx
	cmovgq	%r8, %rcx
	cmovlq	%rcx, %r8

	# (4,6): compare v[4] (%r9) and v[6] (%r11)
	cmpq	%r11, %r9
	cmovgq	%r11, %r9
	cmovlq	%r9, %r11

	# (5,7): compare v[5] (%r10) and v[7] (%r14)
	cmpq	%r14, %r10
	cmovgq	%r14, %r10
	cmovlq	%r10, %r14

	# (1,2): compare v[1] (%rcx) and v[2] (%rdx)
	cmpq	%rdx, %rcx
	cmovgq	%rdx, %rcx
	cmovlq	%rcx, %rdx

	# (5,6): compare v[5] (%r10) and v[6] (%r11)
	cmpq	%r11, %r10
	cmovgq	%r11, %r10
	cmovlq	%r10, %r11

	# (0,4): compare v[0] (%rax) and v[4] (%r9)
	cmpq	%r9, %rax
	cmovgq	%r9, %rax
	cmovlq	%rax, %r9

	# (3,7): compare v[3] (%r8) and v[7] (%r14)
	cmpq	%r14, %r8
	cmovgq	%r14, %r8
	cmovlq	%r8, %r14

	# (1,5): compare v[1] (%rcx) and v[5] (%r10)
	cmpq	%r10, %rcx
	cmovgq	%r10, %rcx
	cmovlq	%rcx, %r10

	# (2,6): compare v[2] (%rdx) and v[6] (%r11)
	cmpq	%r11, %rdx
	cmovgq	%r11, %rdx
	cmovlq	%rdx, %r11

	# (1,4): compare v[1] (%rcx) and v[4] (%r9)
	cmpq	%r9, %rcx
	cmovgq	%r9, %rcx
	cmovlq	%rcx, %r9

	# (3,6): compare v[3] (%r8) and v[6] (%r11)
	cmpq	%r11, %r8
	cmovgq	%r11, %r8
	cmovlq	%r8, %r11

	# (2,4): compare v[2] (%rdx) and v[4] (%r9)
	cmpq	%r9, %rdx
	cmovgq	%r9, %rdx
	cmovlq	%rdx, %r9

	# (3,5): compare v[3] (%r8) and v[5] (%r10)
	cmpq	%r10, %r8
	cmovgq	%r10, %r8
	cmovlq	%r8, %r10

	# (3,4): compare v[3] (%r8) and v[4] (%r9)
	cmpq	%r9, %r8
	cmovgq	%r9, %r8
	cmovlq	%r8, %r9

	# Store back
	movq	%rax, (%rbx)
	movq	%rcx, 8(%rbx)
	movq	%rdx, 16(%rbx)
	movq	%r8, 24(%rbx)
	movq	%r9, 32(%rbx)
	movq	%r10, 40(%rbx)
	movq	%r11, 48(%rbx)
	movq	%r14, 56(%rbx)

	addq	$64, %r13
	decq	%r12
	jnz	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size sort8, .-sort8
