	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function

dot:
	# System V ABI:
	# rdi = n (long)
	# rsi = x (const double *)
	# rdx = y (const double *)
	# Return value in xmm0

	movq	%rdi, %r8		# save n
	movq	%rsi, %rcx		# save x
	# y is already in rdx

	# Initialize accumulator
	pxor	%xmm0, %xmm0

	cmpq	$4, %r8
	jb	.Ldone_vec4

.Lvec4_loop:
	# Load 4 doubles from x (two 128-bit loads)
	movupd	(%rcx), %xmm1
	addq	$16, %rcx
	movupd	-16(%rcx), %xmm2

	# Load 4 doubles from y
	movupd	(%rdx), %xmm3
	addq	$16, %rdx
	movupd	-16(%rdx), %xmm4

	# Multiply and accumulate
	mulpd	%xmm3, %xmm1
	mulpd	%xmm4, %xmm2
	addpd	%xmm1, %xmm0
	addpd	%xmm2, %xmm0

	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lvec4_loop

	# Now handle remaining 0-3 elements
	cmpq	$0, %r8
	je	.Lend

	# If n_remaining >= 2, do one SSE step
	cmpq	$2, %r8
	jb	.Lhandle_1

	movupd	(%rcx), %xmm1
	movupd	(%rdx), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	subq	$2, %r8
	addq	$16, %rcx
	addq	$16, %rdx

.Lhandle_1:
	cmpq	$0, %r8
	je	.Lend
	movsd	(%rcx), %xmm1
	addq	$8, %rcx
	movsd	(%rdx), %xmm2
	addq	$8, %rdx
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

.Lend:
	# Add the low and high parts of the 128-bit accumulator
	# xmm0 has [low, high]
	# We want low + high
	# Use shufpd to get high part, then add
	movdqa	%xmm0, %xmm1
	shufpd	$0x1, %xmm1, %xmm1  # [high, low, high, low]
	unpckhpd	%xmm1, %xmm1       # [high, high, low, low] -> actually [high, high]
	# Wait, unpckhpd on xmm1 with itself: takes elements 2,3 of xmm0 and 2,3 of xmm1
	# xmm1 after shufpd: [high, low, high, low]
	# unpckhpd xmm1, xmm1: elements 2,3 of first = [high, low], elements 2,3 of second = [high, low]
	# result: [low, high, low, high]? No.
	# unpckhpd: interleaves the high 64-bit parts.
	# Let me use a simpler approach.
	# Actually, let's just extract the high double properly.
	# After shufpd $0x1, %xmm1, %xmm1: xmm1 = [high, low, high, low]
	# The low 64 bits of xmm1 is 'low', high 64 bits is 'high'
	# Wait, shufpd $0x1: imm8=0x01 means [0,1,0,1] -> result[i] = source[2*src2 + imm[i]]
	# Actually, let me just use:
	# movhpd is for memory. For register-to-register, I'll use:
	# xorpd %xmm2, %xmm2
	# unpckhpd %xmm0, %xmm2 -> gives [high, high]
	# Then extract low 64 bits of xmm2 which is 'high'
	# But I need to be careful.

	# Let me restart the horizontal add properly:
	# xmm0 = [a, b] where a is low (elements 0), b is high (element 1)
	# I want a + b.
	
	# Method:
	# xmm1 = [b, a] via shufpd $0x1
	# But I already have xmm1 from before. Let me redo this section cleanly.

.Lend2:
	# Horizontal add: sum the two doubles in xmm0
	# xmm0 = [low, high]
	# xmm1 = shufpd(xmm0, xmm0, 0x1) -> [high, low]
	movdqa	%xmm0, %xmm1
	shufpd	$0x1, %xmm1, %xmm1
	# Now xmm1 = [high, low]
	# Extract low 64 bits of xmm0 (which is 'low') into xmm2
	movd	%xmm0, %xmm2
	# Extract low 64 bits of xmm1 (which is 'high') into xmm3
	movd	%xmm1, %xmm3
	# Add them
	addpd	%xmm3, %xmm2
	# Result is in xmm2, move to xmm0
	movdqa	%xmm2, %xmm0

	ret

.Ldone_vec4:
	# n < 4, handle scalar
	cmpq	$0, %r8
	je	.Lend3
	# n is 1, 2, or 3
	cmpq	$2, %r8
	jb	.Lhandle_1b
	movupd	(%rcx), %xmm1
	movupd	(%rdx), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	subq	$2, %r8
	addq	$16, %rcx
	addq	$16, %rdx

.Lhandle_1b:
	cmpq	$0, %r8
	je	.Lend3
	movsd	(%rcx), %xmm1
	addq	$8, %rcx
	movsd	(%rdx), %xmm2
	addq	$8, %rdx
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

.Lend3:
	# Horizontal add: sum the two doubles in xmm0
	movdqa	%xmm0, %xmm1
	shufpd	$0x1, %xmm1, %xmm1
	movd	%xmm0, %xmm2
	movd	%xmm1, %xmm3
	addpd	%xmm3, %xmm2
	movdqa	%xmm2, %xmm0

	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
