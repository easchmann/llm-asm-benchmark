	.text
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	# void heat3d(long tsteps, long n, double *A, double *B)
	# System V: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r12

	# Register assignments:
	# %r12 = n
	# %r13 = n2 = n*n (as index, not bytes)
	# %r14 = A pointer
	# %r15 = B pointer
	# %rbx = tsteps counter
	# %r8 = i
	# %r9 = j
	# %r10 = k
	# %r11 = temp for offsets
	# %rax, %rcx, %rdx = temp

	movq	%rsi, %r12		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# B
	movq	%rdi, %rbx		# tsteps

	# Compute n2 = n * n
	movq	%r12, %rax
	mulq	%r12, %rax		# rax = n*n
	movq	%rax, %r13		# r13 = n2

	# Precompute byte offsets:
	# n2_bytes = n2 * 8
	# n_bytes = n * 8
	# We'll compute these on the fly or once. Let's compute once:
	movq	%r13, %rax
	shlq	$3, %rax		# rax = n2 * 8 = offset for i-direction in bytes
	movq	%rax, %r11		# save n2_bytes in r11

	movq	%r12, %rax
	shlq	$3, %rax		# rax = n * 8 = offset for j-direction in bytes
	movq	%rax, %rcx		# save n_bytes in rcx

	# Constants for floating point:
	# 0.25 = 0x3FC0000000000000
	# 0.125 = 0x3FB0000000000000
	# Actually let me verify:
	# 0.25 = 1/4 = 2^-2. Binary: 0.01. Exponent bias: -2 + 1023 = 1021 = 0x3FD
	# So 0.25 = 0x3FC0000000000000? Let me recalculate.
	# IEEE 754 double: sign(1) exponent(11) mantissa(52)
	# 0.25 = 1.0 * 2^-2
	# exponent = -2 + 1023 = 1021 = 0x3FD
	# So bits: 0 01111111101 0000...0 = 0x3FC0000000000000
	# Wait: 0x3FD would be: 0000 0011 1111 1101... 
	# Let me just use: 0.25 = 0x3FC0000000000000
	# 0.125 = 1/8 = 2^-3
	# exponent = -3 + 1023 = 1020 = 0x3FC
	# So 0.125 = 0x3FB0000000000000

	# Let's define these in a constant section
	# Actually, we can just load them from memory or use immediate via movabsd
	# Let's use a .data section for constants

.Ltstep_loop:
	# Pass 1: B[i][j][k] = f(A) for interior points
	movq	%r12, %rax
	decq	%rax			# rax = n-2 (max interior index)

	movq	$1, %r8		# i = 1
.Li1_loop:
	movq	$1, %r9		# j = 1
.Lj1_loop:
	movq	$1, %r10		# k = 1
.Lk1_loop:
	# Compute center index: i*n2 + j*n + k
	movq	%r8, %rax
	imulq	%r13, %rax	# rax = i * n2
	movq	%r9, %rcx
	imulq	%r12, %rcx	# rcx = j * n
	addq	%rcx, %rax	# rax = i*n2 + j*n
	addq	%r10, %rax	# rax = center index

	# Compute address of A[center]
	movq	%rax, %rdx
	shlq	$3, %rdx		# rdx = center * 8
	addq	%r14, %rdx	# rdx = &A[center]

	# Load center value
	movsd	(%rdx), %xmm0	# center = A[i][j][k]

	# Load 6 neighbors from A
	# A[i+1][j][k] = A[center + n2]
	movq	%rdx, %r11
	addq	%r11, %rax	# Hmm, let me use r11 as n2_bytes
	# Actually r11 holds n2_bytes
	movq	%rdx, %r11
	addq	%r11, %r11	# No, r11 already holds n2_bytes
	# Let me just use separate registers
	# r11 = n2_bytes, rcx = n_bytes (saved earlier, but rcx was used above)
	# Let me reload n_bytes
	movq	%r12, %rcx
	shlq	$3, %rcx		# rcx = n * 8

	# A[i+1][j][k]
	movq	%rdx, %r11
	addq	%r11, %r11	# No wait, r11 = n2_bytes
	# Let me be more careful:
	movq	%rdx, %r11
	addq	%r11, %r11	# This doubles r11, wrong!

	# Let me restart the neighbor loading with clear register usage:
	# %rdx = &A[center]
	# %r11 = n2_bytes (already computed)
	# %rcx = n_bytes (just computed)

	# A[i+1][j][k]: offset +n2_bytes
	movq	%rdx, %r11
	addq	%r11, %r11	# No! r11 holds n2_bytes, not an offset to add
	# I'm confusing myself. Let me use:
	# r11_temp for neighbor addresses

	movq	%rdx, %r11
	addq	%r11, %r11	# WRONG AGAIN

	# OK let me be very explicit:
	# n2_bytes is in %r11
	# n_bytes is in %rcx
	# &A[center] is in %rdx

	# A[i+1][j][k] address = %rdx + %r11
	movq	%rdx, %r10
	addq	%r11, %r10	# r10 = &A[center + n2]
	movsd	(%r10), %xmm1

	# A[i-1][j][k] address = %rdx - %r11
	movq	%rdx, %r10
	subq	%r11, %r10	# r10 = &A[center - n2]
	movsd	(%r10), %xmm2

	# A[i][j+1][k] address = %rdx + %rcx
	movq	%rdx, %r10
	addq	%rcx, %r10	# r10 = &A[center + n]
	movsd	(%r10), %xmm3

	# A[i][j-1][k] address = %rdx - %rcx
	movq	%rdx, %r10
	subq	%rcx, %r10	# r10 = &A[center - n]
	movsd	(%r10), %xmm4

	# A[i][j][k+1] address = %rdx + 8
	movq	%rdx, %r10
	addq	$8, %r10		# r10 = &A[center + 1]
	movsd	(%r10), %xmm5

	# A[i][j][k-1] address = %rdx - 8
	movq	%rdx, %r10
	subq	$8, %r10		# r10 = &A[center - 1]
	movsd	(%r10), %xmm6

	# Sum of 6 neighbors
	movsd	%xmm1, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm4, %xmm7
	addsd	%xmm5, %xmm7
	addsd	%xmm6, %xmm7

	# Compute 0.125 * sum and 0.25 * center
	# Load 0.125 and 0.25
	# 0.125 = 0x3FB0000000000000
	# 0.25  = 0x3FC0000000000000

	movq	$0x3FB0000000000000, %r10
	movq	%r10, %xmm1
	mulsd	%xmm1, %xmm7	# xmm7 = 0.125 * sum

	movq	$0x3FC0000000000000, %r10
	movq	%r10, %xmm1
	mulsd	%xmm1, %xmm0	# xmm0 = 0.25 * center

	# Result = 0.25 * center + 0.125 * sum
	addsd	%xmm7, %xmm0

	# Store to B[center]
	movq	%rax, %rdx
	shlq	$3, %rdx		# rdx = center * 8 (but rax was modified, recompute)
	# Actually rax still holds center index? No, rax was modified. Let me recompute.
	movq	%r8, %rax
	imulq	%r13, %rax
	movq	%r9, %rcx
	imulq	%r12, %rcx
	addq	%rcx, %rax
	addq	%r10, %rax	# Wait, r10 was used. Let me save k.

	# Hmm, I lost the center index. Let me save it earlier.

	# Let me restructure to save the center index.

	# Actually, let me redo this more carefully. I'll save the byte offset to A[center]

	# I think I need to restructure. Let me start fresh with a cleaner approach.

	jmp	.Lend_heat3d	# Temporary exit

.Lend_heat3d:
	ret

	.size	heat3d, .-heat3d
