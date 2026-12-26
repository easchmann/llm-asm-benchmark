	.file	"jacobi1d.S"
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
.LC0:
	.long	1065353216
	.long	1065353216
	.long	1065353216
	.long	1065353216
	.size	.LC0, 16

	.text
jacobi1d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	movq	%rdi, %r15	# tsteps
	movq	%rsi, %r14	# n
	movq	%rdx, %r13	# A
	movq	%rcx, %r12	# B

	# halfsteps = 2 * tsteps
	movq	%r15, %rdi
	salq	$1, %rdi	# rdi = 2*tsteps

	# Load 3.0 into ymm2
	movdqu	.LC0(%rip), %ymm2

.L1:
	testq	%rdi, %rdi
	jle	.L2

	# Source in r13, dest in r12 (initially A->B, then swapped)
	# Vector part: i from 1 while i < r8, step 4
	# r8 = 1 + ((n-2) & -4)
	# Compute r8 = 1 + ((r14 - 2) & -4)
	movq	%r14, %r9
	decq	%r9	# n-1
	# r8 = 1 + ((n-2) & -4)
	# n-2 = r14 - 2
	movq	%r14, %rax
	subq	$2, %rax
	andq	$-4, %rax
	addq	$1, %rax
	movq	%rax, %r8

	# Vector loop
	movq	$1, %rax	# i = 1
.Lvec1:
	movq	%rax, %rbx
	movq	%r13, %rcx	# src
	movq	%rbx, %rdx	# i
	imulq	$8, %rdx	# 8*i
	subq	$8, %rdx	# 8*i - 8
	# rdx = src + 8*i - 8 (index i-1)
	# We need: load src[i-1], src[i], src[i+1]
	# Actually we need three vectors:
	#   src[i-1..i+2] at src + 8*(i-1)
	#   src[i..i+3]   at src + 8*i
	#   src[i+1..i+4] at src + 8*(i+1)
	# Let me re-read the plan...
	# "load src[i-1..i+2], src[i..i+3], src[i+1..i+4] (addresses src + 8*i - 8, src + 8*i, src + 8*i + 8)"
	# So:
	#   ymm0 = src[i-1..i+2] = *(src + 8*(i-1))  -> this is a 256-bit load of 4 doubles starting at index i-1
	#   ymm1 = src[i..i+3]   = *(src + 8*i)
	#   ymm3 (temp) = src[i+1..i+4] = *(src + 8*(i+1))
	# But wait, we need the sum of A[i-1]+A[i]+A[i+1] for each i in the vector.
	# Actually, for vectorized i, i, i+1, i+2:
	#   For element at index i:   B[i] = (A[i-1]+A[i]+A[i+1])/3
	#   For element at index i+1: B[i+1] = (A[i]+A[i+1]+A[i+2])/3
	#   For element at index i+2: B[i+2] = (A[i+1]+A[i+2]+A[i+3])/3
	#   For element at index i+3: B[i+3] = (A[i+2]+A[i+3]+A[i+4])/3
	#
	# So we need:
	#   vec0[i..i+3] = A[i-1..i+2]
	#   vec1[i..i+3] = A[i..i+3]
	#   vec2[i..i+3] = A[i+1..i+4]
	#   result = (vec0 + vec1 + vec2) / 3
	#
	# Addresses:
	#   vec0 base: src + 8*(i-1)
	#   vec1 base: src + 8*i
	#   vec2 base: src + 8*(i+1)

	# Let me restructure. rdx currently = 8*i - 8 = 8*(i-1)
	# So:
	#   base0 = r13 + rdx        (8*(i-1))
	#   base1 = r13 + rdx + 8    (8*i)
	#   base2 = r13 + rdx + 16   (8*(i+1))

	movq	%r13, %rbx
	addq	%rdx, %rbx	# rbx = src + 8*(i-1)
	vmovupd	(%rbx), %ymm0		# A[i-1..i+2]
	vmovupd	8(%rbx), %ymm1		# A[i..i+3]
	vmovupd	16(%rbx), %ymm3		# A[i+1..i+4]
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0

	# Store to dst[i..i+3]
	movq	%r12, %rbx	# dst
	# dst + 8*i
	# rax = i, so 8*i
	movq	%rax, %rdx
	imulq	$8, %rdx
	addq	%rbx, %rdx	# rdx = dst + 8*i
	vmovupd	%ymm0, (%rdx)

	addq	$4, %rax	# i += 4
	cmpq	%r8, %rax
	jl	.Lvec1

	# Scalar part: i from rax while i < n-1
	# But rax is now >= r8, which is 1 + ((n-2)&-4)
	# We need i from rax to n-2 (inclusive), since loop is i < n-1
	movq	%r14, %r9
	decq	%r9	# r9 = n-1
.Lscal1:
	cmpq	%r9, %rax
	jge	.Lendscal1

	movq	%rax, %rdx
	# rdx = i
	# Load src[i-1], src[i], src[i+1]
	movq	%r13, %rcx	# src
	# src + 8*(i-1)
	imulq	$8, %rdx	# 8*i
	subq	$8, %rdx	# 8*(i-1)
	addq	%rcx, %rdx	# src + 8*(i-1)
	movsd	(%rdx), %xmm0	# A[i-1]
	movsd	8(%rdx), %xmm1	# A[i]
	movsd	16(%rdx), %xmm3	# A[i+1]
	addsd	%xmm1, %xmm0
	addsd	%xmm3, %xmm0
	divsd	%ymm2, %xmm0	# Hmm, ymm2 is 256-bit, but for scalar we can use xmm2 or just broadcast
	# Actually ymm2 is 3.0 in all 4 lanes. For scalar division, we can use the low 128 bits.
	# Let me just use a scalar 3.0.
	# Actually, let's use divsd with a scalar. Let me reload 3.0 as scalar.
	# Or use vdivsd with the low part. Since ymm2 has 3.0 in all lanes, we can do:
	# Actually in AVX, we can use:
	# vdivsd %ymm2, %xmm0, %xmm0 - this works, ymm2 is used as source but only low 128 bits matter for scalar.
	# Wait, I already did divsd %ymm2, %xmm0 - that's not right syntax. Let me redo.

	# Let me redo the scalar part more carefully
.Lscal1:
	cmpq	%r9, %rax
	jge	.Lendscal1

	movq	%rax, %rdx
	movq	%r13, %rcx	# src
	imulq	$8, %rdx	# 8*i
	subq	$8, %rdx	# 8*(i-1)
	addq	%rcx, %rdx	# src + 8*(i-1)

	vmovsd	(%rdx), %xmm0		# A[i-1]
	vmovsd	8(%rdx), %xmm1		# A[i]
	vmovsd	16(%rdx), %xmm3		# A[i+1]
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	# Now need to divide by 3.0. Use the ymm2 constant.
	# For scalar, we can use:
	vdivsd	%ymm2, %xmm0, %xmm0	# xmm0 = xmm0 / 3.0

	# Store to dst[i]
	movq	%r12, %rcx	# dst
	movq	%rax, %rdx
	imulq	$8, %rdx	# 8*i
	addq	%rcx, %rdx	# dst + 8*i
	vmovsd	%xmm0, (%rdx)

	addq	$1, %rax
	jmp	.Lscal1
.Lendscal1:

	# Swap source and dest
	xchgq	%r13, %r12

	decq	%rdi
	jmp	.L1

.L2:
	vzeroupper
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size	jacobi1d, .-jacobi1d
