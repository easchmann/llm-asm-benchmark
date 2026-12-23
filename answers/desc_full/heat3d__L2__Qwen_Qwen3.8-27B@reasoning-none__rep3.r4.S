	.text
	.globl heat3d
	.p2align 4

	# void heat3d(long tsteps, long n, double *A, double *B)
	# System V: %rdi=tsteps, %rsi=n, %rdx=A, %rcx=B

	.section .rodata
	.align 8
.LC_0125:
	.quad 0x3fc0000000000000	# 0.125

	.text

heat3d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	# Save arguments to callee-saved registers
	movq	%rdi, %r10		# r10 = tsteps
	movq	%rsi, %r11		# r11 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B

	# Quick exit checks
	cmpq	$0, %r10
	jle	.Lheat_done
	cmpq	$3, %r11
	jl	.Lheat_done

	# Precompute: n2 = n*n, n8 = n*8, n28 = n*n*8
	movq	%r11, %rax
	imulq	%r11, %rax
	movq	%rax, %r8		# r8 = n*n

	movq	%r11, %rax
	shlq	$3, %rax
	movq	%rax, %r9		# r9 = n*8

	movq	%r8, %rax
	shlq	$3, %rax
	movq	%rax, %rbx		# rbx = n*n*8

	# Set up src/dst pointers
	movq	%r12, %r14		# r14 = src (starts as A)
	movq	%r13, %r15		# r15 = dst (starts as B)

	# Save tsteps to stack for use as loop counter
	subq	$16, %rsp
	movq	%r10, 8(%rsp)	# Save tsteps

.Lheat_tstep_loop:
	# i = 1 to n-2 (inclusive)
	movq	$1, %rcx

.Lheat_i_loop:
	# Check i < n-1
	cmpq	%r11, %rcx
	decq	%r11, %rax
	cmpq	%rax, %rcx
	jge	.Lheat_i_done

	# j = 1 to n-2 (inclusive)
	movq	$1, %rdx

.Lheat_j_loop:
	cmpq	%r11, %rax
	cmpq	%rax, %rdx
	jge	.Lheat_j_done

	# k = 1 to n-2 (inclusive)
	movq	$1, %rsi

.Lheat_k_loop:
	cmpq	%rax, %rsi
	jge	.Lheat_k_done

	# Compute byte offset: (i*n + j)*n + k = i*n^2 + j*n + k
	# byte_offset = (i * n + j) * n + k
	#             = i * n^2 + j * n + k
	# In bytes: i * (n^2 * 8) + j * (n * 8) + k * 8

	# Use rax for i * n^2
	movq	%rcx, %rax
	imulq	%rbx, %rax		# rax = i * (n*n*8)

	# Add j * n*8
	movq	%rdx, %r10		# r10 = j
	imulq	%r9, %r10		# r10 = j * (n*8)
	addq	%r10, %rax		# rax = i*n^2*8 + j*n*8

	# Add k * 8
	movq	%rsi, %r10		# r10 = k
	shlq	$3, %r10		# r10 = k * 8
	addq	%r10, %rax		# rax = full byte offset

	# Compute source address
	movq	%r14, %r10		# r10 = src base
	addq	%rax, %r10		# r10 = &src[idx]

	# Load 6 neighbors and center
	# Layout: A[i,j,k] is at offset rax
	# k-1: offset rax - 8
	# k+1: offset rax + 8
	# j-1: offset rax - r9
	# j+1: offset rax + r9
	# i-1: offset rax - rbx
	# i+1: offset rax + rbx

	movsd	-8(%r10), %xmm0		# k-1
	movsd	(%r10), %xmm1		# center
	movsd	8(%r10), %xmm2		# k+1
	movsd	-8*%r9(%r10), %xmm3	# j-1 -- NO, can't use that syntax
	# Actually, let me use a different approach. Since r9 = n*8, 
	# the offset for j-1 is -r9 bytes from center.
	# But we can't use register in offset directly in this form.
	# Let me precompute the j-1 and j+1 offsets.

	# Actually, I can do:
	# For j-1: address = r10 - r9
	# For j+1: address = r10 + r9
	# For i-1: address = r10 - rbx
	# For i+1: address = r10 + rbx

	# Let me just compute these addresses in registers.
	movq	%r10, %r11
	subq	%r9, %r11		# r11 = &src[i, j-1, k]
	movsd	(%r11), %xmm3		# j-1

	movq	%r10, %r11
	addq	%r9, %r11		# r11 = &src[i, j+1, k]
	movsd	(%r11), %xmm4		# j+1

	movq	%r10, %r11
	subq	%rbx, %r11		# r11 = &src[i-1, j, k]
	movsd	(%r11), %xmm5		# i-1

	movq	%r10, %r11
	addq	%rbx, %r11		# r11 = &src[i+1, j, k]
	movsd	(%r11), %xmm6		# i+1

	# Now compute the stencil:
	# D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k] = xmm6 - 2*xmm1 + xmm5
	# D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k] = xmm4 - 2*xmm1 + xmm3
	# D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1] = xmm2 - 2*xmm1 + xmm0
	# Sum = D_i + D_j + D_k = (xmm5+xmm6+xmm3+xmm4+xmm0+xmm2) - 6*xmm1
	# Result = xmm1 + 0.125 * Sum

	# Sum of 6 neighbors
	addsd	%xmm5, %xmm6		# xmm6 = i-1 + i+1
	addsd	%xmm3, %xmm4		# xmm4 = j-1 + j+1
	addsd	%xmm0, %xmm2		# xmm2 = k-1 + k+1
	addsd	%xmm6, %xmm4		# xmm4 = (i-1+i+1) + (j-1+j+1)
	addsd	%xmm4, %xmm2		# xmm2 = sum of all 6 neighbors

	# Compute 6 * center
	movsd	%xmm1, %xmm7
	addsd	%xmm7, %xmm7		# xmm7 = 2c
	addsd	%xmm7, %xmm7		# xmm7 = 4c
	addsd	%xmm1, %xmm7		# xmm7 = 5c
	addsd	%xmm1, %xmm7		# xmm7 = 6c

	# Subtract 6*center from sum
	subsd	%xmm7, %xmm2		# xmm2 = sum - 6c

	# Multiply by 0.125
	movsd	.LC_0125(%rip), %xmm7
	mulsd	%xmm7, %xmm2		# xmm2 = 0.125 * (sum - 6c)

	# Add center
	addsd	%xmm1, %xmm2		# xmm2 = center + 0.125*(...)

	# Store to destination
	movq	%r15, %r11		# r11 = dst base
	addq	%rax, %r11		# r11 = &dst[idx]
	movsd	%xmm2, (%r11)

	# k++
	incl	%rsi
	cmpq	%rax, %rsi
	jl	.Lheat_k_loop

.Lheat_k_done:
	# j++
	incl	%rdx
	cmpq	%rax, %rdx
	jl	.Lheat_j_loop

.Lheat_j_done:
	# i++
	incl	%rcx
	cmpq	%rax, %rcx
	jl	.Lheat_i_loop

.Lheat_i_done:
	# Swap src and dst
	movq	%r14, %rax
	movq	%r15, %r14
	movq	%rax, %r15

	# Decrement tsteps
	movq	8(%rsp), %r10
	decq	%r10
	movq	%r10, 8(%rsp)
	jne	.Lheat_tstep_loop

	# Restore tsteps and cleanup
	movq	8(%rsp), %r10
	addq	$16, %rsp

.Lheat_done:
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.section .note.GNU-stack, "", @progbits
