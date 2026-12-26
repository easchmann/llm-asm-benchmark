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
	# Use unpckhpd with zero to get high part, or use shufpd
	# Simpler: extract low and high separately
	movd	%xmm0, %xmm1    # low 64 bits to xmm1
	punpckhqdq	%xmm0, %xmm0  # [high, high, low, low] -> actually this unpacks
	# Actually, let's use a cleaner approach:
	# movlhps to get high part? No, that's for 32-bit.
	# Use: movhpd and movlpd are for memory<->XMM
	# For XMM->XMM, we can use shufpd
	# Or just:
	# xmm1 = xmm0 (low+high)
	# xmm2 = shufpd(xmm0, xmm0, 0x55) -> [high, high, low, low]? No
	# Let me think: shufpd with imm=0x55 means [src3, src3, src1, src1] for two source registers
	# Actually shufpd: result = [s1[s2*2+imm3], s1[s2*2+imm2], s1[s2*2+imm1], s1[s2*2+imm0]]
	# This is getting complex. Let me use a simpler scalar approach:
	# Extract low double to xmm1
	movd	%xmm0, %xmm1    # xmm1 gets low 64 bits of xmm0
	# Extract high double: use shufpd to swap, then movd
	movdqa	%xmm0, %xmm2
	shufpd	$0x1, %xmm2, %xmm2  # [high, low, high, low]
	movd	%xmm2, %xmm2    # low 64 bits of xmm2 is now high of original
	addpd	%xmm2, %xmm1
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
	# Add the low and high parts of the 128-bit accumulator
	movd	%xmm0, %xmm1
	movdqa	%xmm0, %xmm2
	shufpd	$0x1, %xmm2, %xmm2
	movd	%xmm2, %xmm2
	addpd	%xmm2, %xmm1
	movapd	%xmm1, %xmm0

	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
