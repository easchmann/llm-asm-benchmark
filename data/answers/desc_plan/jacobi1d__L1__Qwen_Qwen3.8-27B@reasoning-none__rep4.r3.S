	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.section .note.GNU-stack, "", @progbits
	.align 32

	# 1/3.0 as a 256-bit constant
	.align 32
.Lone_third_ymm:
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555

	# 1/3.0 as a 64-bit constant
	.align 8
.Lone_third_scalar:
	.quad	0x3FD5555555555555

jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	#
	# Strategy:
	# Outer loop: tsteps times
	#   Pass 1: A -> B (vectorized)
	#   Pass 2: B -> A (vectorized)

	# Save callee-saved registers we use: rbx, r12-r15
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	cmpq	$0, %r12
	je	.Lend

	cmpq	$3, %r13
	jl	.Lend

	# count = n - 2
	leaq	-2(%r13), %rax

	# Load 1/3.0 into ymm4
	vmovapd	.Lone_third_ymm, %ymm4

.Louter:
	# ===== Pass 1: A -> B =====
	# Compute vec_count and rem
	movq	%rax, %rbx
	shrq	$3, %rbx		# rbx = (n-2) / 8
	movq	%rax, %r11
	andq	$7, %r11		# r11 = (n-2) % 8

	# Vector loop if rbx > 0
	cmpq	$0, %rbx
	jle	.Lp1_scalar

	# Initialize pointers
	# Source A: A[0], A[1], A[2] start
	# Dest B: B[1] start
	movq	%r14, %rcx		# rcx = A + 0
	movq	%r14, %rdx
	addq	$8, %rdx		# rdx = A + 8
	movq	%r14, %r8
	addq	$16, %r8		# r8 = A + 16
	movq	%r15, %r9
	addq	$8, %r9		# r9 = B + 8

.Lp1_vec:
	vmovupd	(%rcx), %ymm0
	vmovupd	(%rdx), %ymm1
	vmovupd	(%r8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)

	addq	$64, %rcx
	addq	$64, %rdx
	addq	$64, %r8
	addq	$64, %r9

	decq	%rbx
	jnz	.Lp1_vec

.Lp1_scalar:
	testq	%r11, %r11
	je	.Lp2

	# Scalar remainder for pass 1
	# Starting index: 1 + 8 * vec_count
	# We need to compute this. Let's use r10 as scratch.
	# Actually, we saved rbx before vector loop, but it's now 0.
	# Let's recompute or use the fact that we advanced pointers.
	# Easier: recompute start index.
	movq	%r13, %r10
	leaq	-2(%r10), %r10
	shrq	$3, %r10
	salq	$3, %r10
	addq	$1, %r10		# r10 = 1 + 8 * ((n-2)/8)

	movq	%r11, %rbx		# rbx = rem (count for scalar loop)

.Lp1_scalar_loop:
	movq	%r10, %r11
	imulq	$8, %r11
	addq	%r14, %r11		# r11 = A + r10*8
	# Load A[i-1], A[i], A[i+1]
	movsd	-8(%r11), %xmm0
	movsd	(%r11), %xmm1
	movsd	8(%r11), %xmm2

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	.Lone_third_scalar, %xmm0

	# Store to B[i]
	movq	%r10, %r11
	imulq	$8, %r11
	addq	%r15, %r11
	movsd	%xmm0, (%r11)

	incq	%r10
	decq	%rbx
	jnz	.Lp1_scalar_loop

.Lp2:
	# ===== Pass 2: B -> A =====
	# Compute vec_count and rem again (same values)
	movq	%rax, %rbx
	shrq	$3, %rbx		# rbx = (n-2) / 8
	movq	%rax, %r11
	andq	$7, %r11		# r11 = (n-2) % 8

	cmpq	$0, %rbx
	jle	.Lp2_scalar

	# Initialize pointers
	# Source B: B[0], B[1], B[2] start
	# Dest A: A[1] start
	movq	%r15, %rcx		# rcx = B + 0
	movq	%r15, %rdx
	addq	$8, %rdx		# rdx = B + 8
	movq	%r15, %r8
	addq	$16, %r8		# r8 = B + 16
	movq	%r14, %r9
	addq	$8, %r9		# r9 = A + 8

.Lp2_vec:
	vmovupd	(%rcx), %ymm0
	vmovupd	(%rdx), %ymm1
	vmovupd	(%r8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)

	addq	$64, %rcx
	addq	$64, %rdx
	addq	$64, %r8
	addq	$64, %r9

	decq	%rbx
	jnz	.Lp2_vec

.Lp2_scalar:
	testq	%r11, %r11
	je	.Lend_outer

	# Scalar remainder for pass 2
	movq	%r13, %r10
	leaq	-2(%r10), %r10
	shrq	$3, %r10
	salq	$3, %r10
	addq	$1, %r10		# r10 = 1 + 8 * ((n-2)/8)

	movq	%r11, %rbx		# rbx = rem

.Lp2_scalar_loop:
	movq	%r10, %r11
	imulq	$8, %r11
	addq	%r15, %r11		# r11 = B + r10*8
	movsd	-8(%r11), %xmm0
	movsd	(%r11), %xmm1
	movsd	8(%r11), %xmm2

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	.Lone_third_scalar, %xmm0

	# Store to A[i]
	movq	%r10, %r11
	imulq	$8, %r11
	addq	%r14, %r11
	movsd	%xmm0, (%r11)

	incq	%r10
	decq	%rbx
	jnz	.Lp2_scalar_loop

.Lend_outer:
	decq	%r12
	jnz	.Louter

.Lend:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi1d, .-jacobi1d
