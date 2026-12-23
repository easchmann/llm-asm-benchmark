	.file	"heat3d.s"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.align 16

# Constants: 0.125 and 0.875
	# 0.125 = 0x3FC0000000000000
	# 0.875 = 0x3FEE000000000000

	.text
	.align 8
.Lconst_0125:
	.quad	0x3FC0000000000000
.Lconst_0875:
	.quad	0x3FEE000000000000

heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	subq	$16, %rsp

	# Arguments:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B

	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r13		# A
	movq	%rcx, %r12		# B

	# Compute n*n
	movq	%r14, %r11
	imulq	%r14, %r11		# r11 = n*n

	# stride_i = n*n*8
	movq	%r11, %rbp
	salq	$3, %rbp			# rbp = n*n*8

	# stride_j = n*8
	movq	%r14, %r10
	salq	$3, %r10			# r10 = n*8

	# Load constants
	movsd	.Lconst_0125, %xmm7	# 0.125
	movsd	.Lconst_0875, %xmm6	# 0.875

	# Save constants in XMM registers for use in loops
	# We'll reload each iteration to be safe

.Louter_loop:
	# Phase 1: A -> B
	movq	%r13, %rbx		# rbx = src base (A)
	movq	%r12, %r8		# r8 = dst base (B)
	movq	$1, %r9			# i = 1

.Li_loop1:
	# Compute src_i and dst_i
	movq	%r9, %rax
	imulq	%rbp, %rax		# rax = i * stride_i
	leaq	(%rbx, %rax), %r11	# r11 = src_i
	leaq	(%r8, %rax), %r14	# r14 = dst_i

	movq	$1, %rsi			# j = 1

.Lj_loop1:
	# Compute src_j and dst_j
	movq	%rsi, %rax
	imulq	%r10, %rax		# rax = j * stride_j
	leaq	(%r11, %rax), %r11	# r11 = src_j
	leaq	(%r14, %rax), %r14	# r14 = dst_j

	movq	$1, %rax			# k = 1

.Lk_loop1:
	# Compute offset for k
	leaq	(, %rax, 8), %rcx	# rcx = k*8
	leaq	(%r11, %rcx), %rdx	# rdx = src(i,j,k)

	# Load 7 values
	movsd	(%rdx), %xmm0		# center
	movsd	-8(%rdx), %xmm1	# k-1
	movsd	8(%rdx), %xmm2		# k+1

	# j-1
	movq	%r11, %rcx
	subq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm3		# j-1

	# j+1
	movq	%r11, %rcx
	addq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm4		# j+1

	# i-1
	movq	%r11, %rcx
	subq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm5		# i-1

	# i+1
	movq	%r11, %rcx
	addq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm1		# i+1 (reusing xmm1, since k-1 is no longer needed)

	# Sum of 6 neighbors
	addsd	%xmm2, %xmm1		# xmm1 = (k+1) + (i+1)
	addsd	%xmm3, %xmm4		# xmm4 = (j-1) + (j+1)
	addsd	%xmm5, %xmm1		# xmm1 = (k+1) + (i+1) + (i-1)
	addsd	%xmm4, %xmm1		# xmm1 = sum of 5 neighbors so far
	# Wait, let me redo this more carefully.

	# Let me use a clearer approach:
	# Sum all 6 neighbors
	# xmm0 = center (keep)
	# xmm1 = i+1
	# xmm2 = k+1
	# xmm3 = j-1
	# xmm4 = j+1
	# xmm5 = i-1

	addsd	%xmm2, %xmm3		# xmm3 = (k+1) + (j-1)
	addsd	%xmm4, %xmm5		# xmm5 = (j+1) + (i-1)
	addsd	%xmm1, %xmm3		# xmm3 = (i+1) + (k+1) + (j-1)
	addsd	%xmm5, %xmm3		# xmm3 = sum of 5 neighbors
	# Hmm, that's only 5. Let me count: i+1, k+1, j-1, j+1, i-1 = 5. Missing k-1.

	# I overwrote k-1 in xmm1. Let me fix this.

	# Let me reload k-1 into a temp and redo:
	# Actually, let me just do it step by step with careful register usage.

	# Restart the computation with a cleaner approach:
	movsd	(%rdx), %xmm0		# center
	movsd	-8(%rdx), %xmm1	# k-1
	movsd	8(%rdx), %xmm2		# k+1

	movq	%r11, %rcx
	subq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm3		# j-1

	movq	%r11, %rcx
	addq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm4		# j+1

	movq	%r11, %rcx
	subq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm5		# i-1

	movq	%r11, %rcx
	addq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm6		# i+1

	# Sum of 6 neighbors: k-1, k+1, j-1, j+1, i-1, i+1
	addsd	%xmm2, %xmm1		# xmm1 = (k-1)+(k+1)
	addsd	%xmm4, %xmm3		# xmm3 = (j-1)+(j+1)
	addsd	%xmm6, %xmm5		# xmm5 = (i-1)+(i+1)
	addsd	%xmm3, %xmm1		# xmm1 = sum of k and j neighbors
	addsd	%xmm5, %xmm1		# xmm1 = sum of all 6 neighbors

	# result = 0.125 * sum + 0.875 * center
	movsd	.Lconst_0125, %xmm2	# 0.125
	mulsd	%xmm2, %xmm1		# xmm1 = 0.125 * sum

	movsd	.Lconst_0875, %xmm2	# 0.875
	mulsd	%xmm2, %xmm0		# xmm0 = 0.875 * center

	addsd	%xmm0, %xmm1		# xmm1 = result

	# Store to dst(i,j,k)
	leaq	(%r14, %rax, 8), %rcx
	movsd	%xmm1, (%rcx)

	# Increment k
	addq	$1, %rax
	movq	%r14, %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %rax
	jbe	.Lk_loop1

	# Increment j
	addq	$1, %rsi
	movq	%r14, %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %rsi
	jbe	.Lj_loop1

	# Increment i
	addq	$1, %r9
	movq	%r14, %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %r9
	jbe	.Li_loop1

	# Phase 2: B -> A
	movq	%r12, %rbx		# rbx = src base (B)
	movq	%r13, %r8		# r8 = dst base (A)
	movq	$1, %r9			# i = 1

.Li_loop2:
	# Compute src_i and dst_i
	movq	%r9, %rax
	imulq	%rbp, %rax		# rax = i * stride_i
	leaq	(%rbx, %rax), %r11	# r11 = src_i
	leaq	(%r8, %rax), %r14	# r14 = dst_i

	movq	$1, %rsi			# j = 1

.Lj_loop2:
	# Compute src_j and dst_j
	movq	%rsi, %rax
	imulq	%r10, %rax		# rax = j * stride_j
	leaq	(%r11, %rax), %r11	# r11 = src_j
	leaq	(%r14, %rax), %r14	# r14 = dst_j

	movq	$1, %rax			# k = 1

.Lk_loop2:
	# Compute offset for k
	leaq	(, %rax, 8), %rcx	# rcx = k*8
	leaq	(%r11, %rcx), %rdx	# rdx = src(i,j,k)

	# Load 7 values
	movsd	(%rdx), %xmm0		# center
	movsd	-8(%rdx), %xmm1	# k-1
	movsd	8(%rdx), %xmm2		# k+1

	# j-1
	movq	%r11, %rcx
	subq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm3		# j-1

	# j+1
	movq	%r11, %rcx
	addq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm4		# j+1

	# i-1
	movq	%r11, %rcx
	subq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm5		# i-1

	# i+1
	movq	%r11, %rcx
	addq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm6		# i+1

	# Sum of 6 neighbors
	addsd	%xmm2, %xmm1		# xmm1 = (k-1)+(k+1)
	addsd	%xmm4, %xmm3		# xmm3 = (j-1)+(j+1)
	addsd	%xmm6, %xmm5		# xmm5 = (i-1)+(i+1)
	addsd	%xmm3, %xmm1		# xmm1 = sum of k and j neighbors
	addsd	%xmm5, %xmm1		# xmm1 = sum of all 6 neighbors

	# result = 0.125 * sum + 0.875 * center
	movsd	.Lconst_0125, %xmm2	# 0.125
	mulsd	%xmm2, %xmm1		# xmm1 = 0.125 * sum

	movsd	.Lconst_0875, %xmm2	# 0.875
	mulsd	%xmm2, %xmm0		# xmm0 = 0.875 * center

	addsd	%xmm0, %xmm1		# xmm1 = result

	# Store to dst(i,j,k)
	leaq	(%r14, %rax, 8), %rcx
	movsd	%xmm1, (%rcx)

	# Increment k
	addq	$1, %rax
	movq	%r14, %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %rax
	jbe	.Lk_loop2

	# Increment j
	addq	$1, %rsi
	movq	%r14, %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %rsi
	jbe	.Lj_loop2

	# Increment i
	addq	$1, %r9
	movq	%r14, %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %r9
	jbe	.Li_loop2

	# Decrement tsteps
	decq	%r15
	jne	.Louter_loop

	# Epilogue
	addq	$16, %rsp
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.size	heat3d, .-heat3d

	.section	.note.GNU-stack,"",@progbits
