	.file	"heat3d.s"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.align 16

heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$64, %rsp

	# Store constants on the stack
	# 0.125 in bytes 0-7
	movl	$0x3FC00000, %eax
	movl	$0, %edx
	movl	%eax, (%rsp)
	movl	%edx, 4(%rsp)
	# 0.875 in bytes 8-15
	movl	$0x3FEE0000, %eax
	movl	$0, %edx
	movl	%eax, 8(%rsp)
	movl	%edx, 12(%rsp)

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
	imulq	%r14, %r11	# r11 = n*n

	# stride_i = n*n*8
	movq	%r11, %rbp
	salq	$3, %rbp		# rbp = n*n*8

	# stride_j = n*8
	movq	%r14, %r10
	salq	$3, %r10		# r10 = n*8

	# Save n on stack for loop bounds
	movq	%r14, 48(%rsp)	# save n

.Louter_loop:
	# Phase 1: A -> B
	movq	%r13, %rbx		# rbx = src base (A)
	movq	%r12, %r8		# r8 = dst base (B)
	movq	$1, %r9		# i = 1

.Li_loop1:
	# Compute src_i and dst_i
	movq	%r9, %rax
	imulq	%rbp, %rax	# rax = i * stride_i
	leaq	(%rbx, %rax), %r11	# r11 = src_i
	leaq	(%r8, %rax), %r14	# r14 = dst_i (temp, not clobbering n)

	movq	$1, %rsi		# j = 1

.Lj_loop1:
	# Compute src_j and dst_j
	movq	%rsi, %rax
	imulq	%r10, %rax	# rax = j * stride_j
	leaq	(%r11, %rax), %r11	# r11 = src_j
	leaq	(%r14, %rax), %r14	# r14 = dst_j

	movq	$1, %rax		# k = 1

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
	movsd	(%rcx), %xmm6		# i+1

	# Sum of 6 neighbors
	addsd	%xmm1, %xmm2		# xmm2 = (k-1)+(k+1)
	addsd	%xmm3, %xmm4		# xmm4 = (j-1)+(j+1)
	addsd	%xmm5, %xmm6		# xmm6 = (i-1)+(i+1)
	addsd	%xmm2, %xmm4		# xmm4 = (k-1)+(k+1)+(j-1)+(j+1)
	addsd	%xmm6, %xmm4		# xmm4 = sum of 6 neighbors

	# result = 0.125 * sum + 0.875 * center
	movsd	(%rsp), %xmm7		# 0.125
	mulsd	%xmm7, %xmm4		# xmm4 = 0.125 * sum

	movsd	8(%rsp), %xmm7		# 0.875
	mulsd	%xmm7, %xmm0		# xmm0 = 0.875 * center

	addsd	%xmm0, %xmm4		# xmm4 = result

	# Store to dst(i,j,k)
	leaq	(%r14, %rax, 8), %rcx
	movsd	%xmm4, (%rcx)

	# Increment k
	addq	$1, %rax
	movq	48(%rsp), %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %rax
	jbe	.Lk_loop1

	# Increment j
	addq	$1, %rsi
	movq	48(%rsp), %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %rsi
	jbe	.Lj_loop1

	# Increment i
	addq	$1, %r9
	movq	48(%rsp), %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %r9
	jbe	.Li_loop1

	# Phase 2: B -> A
	movq	%r12, %rbx		# rbx = src base (B)
	movq	%r13, %r8		# r8 = dst base (A)
	movq	$1, %r9		# i = 1

.Li_loop2:
	# Compute src_i and dst_i
	movq	%r9, %rax
	imulq	%rbp, %rax	# rax = i * stride_i
	leaq	(%rbx, %rax), %r11	# r11 = src_i
	leaq	(%r8, %rax), %r14	# r14 = dst_i

	movq	$1, %rsi		# j = 1

.Lj_loop2:
	# Compute src_j and dst_j
	movq	%rsi, %rax
	imulq	%r10, %rax	# rax = j * stride_j
	leaq	(%r11, %rax), %r11	# r11 = src_j
	leaq	(%r14, %rax), %r14	# r14 = dst_j

	movq	$1, %rax		# k = 1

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
	addsd	%xmm1, %xmm2		# xmm2 = (k-1)+(k+1)
	addsd	%xmm3, %xmm4		# xmm4 = (j-1)+(j+1)
	addsd	%xmm5, %xmm6		# xmm6 = (i-1)+(i+1)
	addsd	%xmm2, %xmm4		# xmm4 = (k-1)+(k+1)+(j-1)+(j+1)
	addsd	%xmm6, %xmm4		# xmm4 = sum of 6 neighbors

	# result = 0.125 * sum + 0.875 * center
	movsd	(%rsp), %xmm7		# 0.125
	mulsd	%xmm7, %xmm4		# xmm4 = 0.125 * sum

	movsd	8(%rsp), %xmm7		# 0.875
	mulsd	%xmm7, %xmm0		# xmm0 = 0.875 * center

	addsd	%xmm0, %xmm4		# xmm4 = result

	# Store to dst(i,j,k)
	leaq	(%r14, %rax, 8), %rcx
	movsd	%xmm4, (%rcx)

	# Increment k
	addq	$1, %rax
	movq	48(%rsp), %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %rax
	jbe	.Lk_loop2

	# Increment j
	addq	$1, %rsi
	movq	48(%rsp), %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %rsi
	jbe	.Lj_loop2

	# Increment i
	addq	$1, %r9
	movq	48(%rsp), %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %r9
	jbe	.Li_loop2

	# Decrement tsteps
	decq	%r15
	jne	.Louter_loop

	# Epilogue
	addq	$64, %rsp
	popq	%r8
	popq	%r9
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
