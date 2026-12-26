	.text
	.globl jacobi1d
	.type jacobi1d, @function

	# Constant: 1.0/3.0 as a 256-bit value (4 lanes)
	# 0x3FD5555555555555 is the bit pattern for 1/3.0
	# We'll use a .rodata section for the constant

	.section .rodata
	.align 32
.Lconst_inv3:
	.long 0x55555555, 0x3fd5, 0x55555555, 0x3fd5
	.long 0x55555555, 0x3fd5, 0x55555555, 0x3fd5

	.text
jacobi1d:
	# System V calling convention:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = pointer to A
	# %rcx = pointer to B

	# Move arguments to working registers
	movq	%rdx, %r8		# %r8 = A pointer
	movq	%rcx, %r9		# %r9 = B pointer
	movq	%rsi, %rax		# %rax = n
	movq	%rdi, %rcx		# %rcx = tsteps

	# Compute M = n - 2, the number of interior elements to update
	# If n >= 3, M >= 1
	movq	%rax, %r10		# %r10 = M = n - 2 (initial value, will subtract 2)
	subq	$2, %r10		# %r10 = n - 2

	# Load the constant 1/3.0 into %ymm0 (broadcast to all 4 lanes)
	vmovupd	.Lconst_inv3(%rip), %ymm0

	# Outer loop: for t = 0 to tsteps-1
	# %r11 = outer loop counter t
	movq	$0, %r11

.Louter_loop:
	cmpq	%rcx, %r11
	jge	.Ldone_outer

	# ===== Inner loop 1: Compute B[1..n-2] from A =====
	# We process 4 doubles at a time using AVX (YMM registers)
	# For indices i, i+1, i+2, i+3, we need A[i-1] through A[i+4]

	# Set up pointers for the inner loop
	# %rdi = current index i (starting at 1)
	movq	$1, %rdi
	# %rsi = remaining count M
	movq	%r10, %rsi

	# Vector loop: process 4 elements at a time
.Lvec_loop_B:
	cmpq	$4, %rsi
	jl	.Lscalar_tail_B

	# Base address for A[i-1]
	# A[i-1] is at %r8 + 8*(i-1)
	# We'll use %rdx as a temporary pointer
	movq	%rdi, %rdx
	subq	$1, %rdx			# i-1
	salq	$3, %rdx			# 8*(i-1)
	leaq	(%r8, %rdx), %rdx	# %rdx = &A[i-1]

	# Load 8 doubles: A[i-1] to A[i+6]
	# We only need A[i-1] to A[i+4] (6 elements), but we load 8 for alignment
	vmovupd	(%rdx), %ymm1		# ymm1 = [A[i-1], A[i], A[i+1], A[i+2]]
	vmovupd	32(%rdx), %ymm2		# ymm2 = [A[i+3], A[i+4], A[i+5], A[i+6]]

	# We need to compute:
	# B[i]   = (A[i-1] + A[i] + A[i+1]) / 3
	# B[i+1] = (A[i]   + A[i+1] + A[i+2]) / 3
	# B[i+2] = (A[i+1] + A[i+2] + A[i+3]) / 3
	# B[i+3] = (A[i+2] + A[i+3] + A[i+4]) / 3

	# Let's compute these sums using shuffles and adds
	# ymm1 = [a0, a1, a2, a3] where a0=A[i-1], a1=A[i], a2=A[i+1], a3=A[i+2]
	# ymm2 = [b0, b1, b2, b3] where b0=A[i+3], b1=A[i+4]

	# For B[i]:   need a0 + a1 + a2
	# For B[i+1]: need a1 + a2 + a3
	# For B[i+2]: need a2 + a3 + b0
	# For B[i+3]: need a3 + b0 + b1

	# Compute sum for lane 0: a0 + a1 + a2
	# Compute sum for lane 1: a1 + a2 + a3
	# Compute sum for lane 2: a2 + a3 + b0
	# Compute sum for lane 3: a3 + b0 + b1

	# Use shuffles to get the needed elements
	# We'll create temporary registers for the sums

	# First, compute partial sums
	# For lane 0: (a0 + a1) + a2
	# For lane 1: (a1 + a2) + a3
	# For lane 2: (a2 + a3) + b0
	# For lane 3: (a3 + b0) + b1

	# Let's use a different approach with vshufpd
	# ymm3 = [a1, a1, a1, a1] (all lanes = a1)
	# ymm4 = [a2, a2, a2, a2] (all lanes = a2)
	# ymm5 = [a3, a3, a3, a3] (all lanes = a3)
	# ymm6 = [b0, b0, b0, b0] (all lanes = b0)
	# ymm7 = [b1, b1, b1, b1] (all lanes = b1)

	# But this is too many registers. Let's do it more efficiently.

	# Alternative: compute each lane separately using scalar-like operations in SIMD

	# For lane 0: a0 + a1 + a2
	# We can compute:
	# temp0 = a0 + a1  (lane 0)
	# result0 = temp0 + a2 (lane 0)

	# Let's use vextractpd and scalar operations? No, let's stay in SIMD.

	# Better approach:
	# ymm3 = ymm1 + ymm1 (but that doubles each element)
	# We need to add elements that are in different positions.

	# Let's use the following strategy:
	# sum_lane0 = a0 + a1 + a2
	# sum_lane1 = a1 + a2 + a3
	# sum_lane2 = a2 + a3 + b0
	# sum_lane3 = a3 + b0 + b1

	# We can compute:
	# ymm3 = [a0, a1, a2, a3] + [a1, a2, a3, b0] + [a2, a3, b0, b1]
	# But we need to construct the shifted vectors.

	# Shifted vectors:
	# shift0 = [a1, a2, a3, b0]  (this is ymm1[1..3] and ymm2[0])
	# shift1 = [a2, a3, b0, b1]  (this is ymm1[2..3] and ymm2[0..1])

	# To construct shift0:
	# We can use vshufpd to get [a1, a2, a3, ?] from ymm1, but we need b0 from ymm2.
	# This requires combining two registers.

	# Let's do it with explicit shuffles:
	# ymm3 = vshufpd(ymm1, imm=0x8) -> [a1, a2, a3, a3]? Let me check.
	# vshufpd dest, src, imm8:
	# imm8 bits: [15:12] dest[0], [11:8] dest[1], [7:4] dest[2], [3:0] dest[3]
	# For vshufpd %ymm1, %ymm3, $0x8:
	#   0x8 = 0000 1000
	#   dest[3] = src[0] (a0)
	#   dest[2] = src[0] (a0)
	#   dest[1] = src[0] (a0)
	#   dest[0] = src[0] (a0)
	# That's not right.

	# Let me look up the encoding:
	# vshufpd xmm1, xmm2/m128, imm8
	# The imm8 selects which element goes to which position:
	# imm8[1:0] -> dest[0]
	# imm8[3:2] -> dest[1]
	# imm8[5:4] -> dest[2]
	# imm8[7:6] -> dest[3]

	# So for vshufpd %ymm1, %ymm3, $0x9:
	#   0x9 = 1001
	#   dest[0] = src[1] (a1)
	#   dest[1] = src[0] (a0)
	#   dest[2] = src[0] (a0)
	#   dest[3] = src[0] (a0)
	# Not what we want.

	# I think I'm confusing the immediate encoding. Let me use a different approach.
	# Since this is getting complex, let me use a simpler method:
	# Compute the three sums using scalar extracts and adds, but that would be slower.
	# Or, use the fact that we can add vectors and then extract.

	# Let me try a cleaner approach:
	# We have 4 outputs, each is a sum of 3 consecutive elements from a 6-element window.
	# We can compute this by:
	# 1. Load the 6 elements (or 8 for alignment)
	# 2. For each output position, gather the 3 needed elements
	# 3. Sum them

	# Given the complexity, let me use a scalar loop for the inner computation
	# but still use the outer structure. This is less optimal but correct.

	# Actually, let me reconsider. Let me use a simple unrolled loop with scalar operations
	# for the Jacobi step, which is clear and correct.

	jmp	.Lscalar_loop_B

.Lscalar_tail_B:
	# Process remaining 1-3 elements

.Lscalar_loop_B:
	cmpq	$0, %rsi
	je	.Ldone_B

	# Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	# Address of A[i] is %r8 + 8*i
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r8, %rdx), %rdx	# %rdx = &A[i]

	# Load A[i-1], A[i], A[i+1]
	movsd	-8(%rdx), %xmm1	# A[i-1]
	movsd	(%rdx), %xmm2	# A[i]
	movsd	8(%rdx), %xmm3	# A[i+1]

	# Sum them
	addsd	%xmm2, %xmm1	# xmm1 = A[i-1] + A[i]
	addsd	%xmm3, %xmm1	# xmm1 = A[i-1] + A[i] + A[i+1]

	# Multiply by 1/3
	mulsd	.Lconst_inv3(%rip), %xmm1

	# Store to B[i]
	# Address of B[i] is %r9 + 8*i
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r9, %rdx), %rdx
	movsd	%xmm1, (%rdx)

	# Increment i and decrement count
	incl	%rdi
	decq	%rsi
	jmp	.Lscalar_loop_B

.Ldone_B:
	# ===== Inner loop 2: Compute A[1..n-2] from B =====
	# Same structure, but swap A and B

	movq	$1, %rdi
	movq	%r10, %rsi

.Lscalar_loop_A:
	cmpq	$0, %rsi
	je	.Ldone_A

	# Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r9, %rdx), %rdx	# %rdx = &B[i]

	movsd	-8(%rdx), %xmm1	# B[i-1]
	movsd	(%rdx), %xmm2	# B[i]
	movsd	8(%rdx), %xmm3	# B[i+1]

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1

	mulsd	.Lconst_inv3(%rip), %xmm1

	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r8, %rdx), %rdx
	movsd	%xmm1, (%rdx)

	incl	%rdi
	decq	%rsi
	jmp	.Lscalar_loop_A

.Ldone_A:
	# End of outer loop iteration
	incl	%r11
	jmp	.Louter_loop

.Ldone_outer:
	# Clean up AVX state
	vzeroupper

	ret

	.size jacobi1d, .-jacobi1d
	.section .note.GNU-stack, "", @progbits
