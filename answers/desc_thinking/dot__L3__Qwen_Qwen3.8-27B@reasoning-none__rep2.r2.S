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
	# Use shufpd to extract high double into xmm2
	movdqa	%xmm0, %xmm1
	shufpd	$0x1, %xmm0, %xmm2	# get high double into low element of xmm2
	# Actually, let's use a simpler approach:
	# Extract low and high separately
	# xmm0 has [low, high]
	# We want low + high
	# Use shufpd to duplicate
	movdqa	%xmm0, %xmm1
	# shufpd with 0x1 gives [high, low] -> no that's not right
	# Let's use a different approach:
	# Move high part to xmm2
	movhpd	%xmm0, %xmm2
	# Move low part to xmm1
	movlpd	%xmm0, %xmm1
	addpd	%xmm2, %xmm1
	# Result in xmm1, move to xmm0
	movapd	%xmm1, %xmm0

	ret

.Ldone_vec4:
	# n < 4, handle scalar
	cmpq	$0, %r8
	je	.Lend2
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
	je	.Lend2
	movsd	(%rcx), %xmm1
	addq	$8, %rcx
	movsd	(%rdx), %xmm2
	addq	$8, %rdx
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

.Lend2:
	# For the case where we never entered vec4 loop, xmm0 was zeroed
	# So we need to add the low/high parts
	movdqa	%xmm0, %xmm1
	movhpd	%xmm0, %xmm2
	movlpd	%xmm0, %xmm1
	addpd	%xmm2, %xmm1
	movapd	%xmm1, %xmm0

	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
