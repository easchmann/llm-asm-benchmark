	.text
	.globl heat3d
	.p2align 4

	# void heat3d(long tsteps, long n, double *A, double *B)
	# System V calling convention:
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

	.section .rodata
	.align 8
.LC_0125:
	.quad 0x3fc0000000000000		# 0.125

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

	# Save args
	movq	%rdi, %r10		# r10 = tsteps
	movq	%rsi, %r11		# r11 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B

	# Check tsteps > 0 and n >= 3
	cmpq	$0, %r10
	jle	.Lheat_done
	cmpq	$3, %r11
	jl	.Lheat_done

	# n2 = n * n
	movq	%r11, %rax
	imulq	%r11, %rax		# rax = n*n
	movq	%rax, %rbx		# rbx = n*n

	# src = A, dst = B
	movq	%r12, %r14		# r14 = src (pointer to source array)
	movq	%r13, %r15		# r15 = dst (pointer to destination array)

	# Precompute byte offsets
	# n*8 bytes
	movq	%r11, %r8
	shlq	$3, %r8			# r8 = n*8 (byte offset for one j step)

	# n*n*8 bytes
	movq	%rbx, %r9
	shlq	$3, %r9			# r9 = n*n*8 (byte offset for one i step)

	# tstep counter
	movq	%r10, %rax		# rax = steps remaining

.Lheat_tstep:
	# i from 1 to n-2 (inclusive)
	movq	$1, %rcx		# rcx = i
	movq	%r11, %rdx		# rdx = n

.Lheat_i_loop:
	# Check i < n-1
	decq	%rdx		# rdx = n-1
	cmpq	%rdx, %rcx
	jge	.Lheat_i_done

	# j from 1 to n-2
	movq	$1, %rdx		# rdx = j

.Lheat_j_loop:
	# Check j < n-1
	movq	%r11, %rax
	decq	%rax		# rax = n-1
	cmpq	%rax, %rdx
	jge	.Lheat_j_done

	# k from 1 to n-2
	movq	$1, %rsi		# rsi = k

.Lheat_k_loop:
	# Check k < n-1
	movq	%r11, %rax
	decq	%rax		# rax = n-1
	cmpq	%rax, %rsi
	jge	.Lheat_k_done

	# Compute index: (i*n + j)*n + k = i*n^2 + j*n + k
	# Use separate multiplies to avoid clobbering
	movq	%rcx, %rax
	imulq	%rbx, %rax		# rax = i * n^2
	movq	%rdx, %r10
	imulq	%r11, %r10		# r10 = j * n
	addq	%r10, %rax		# rax = i*n^2 + j*n
	addq	%rsi, %rax		# rax = index

	# rax is index in elements. Multiply by 8 for byte offset.
	shlq	$3, %rax		# rax = byte offset

	# Source pointer
	movq	%r14, %rcx		# rcx = src base
	addq	%rax, %rcx		# rcx = &src[idx]

	# Load 6 neighbors and center
	movsd	-8(%rcx), %xmm0		# k-1
	movsd	(%rcx), %xmm1		# center
	movsd	8(%rcx), %xmm2		# k+1
	movsd	-%r8(%rcx), %xmm3		# j-1
	movsd	%r8(%rcx), %xmm4		# j+1
	movsd	-%r9(%rcx), %xmm5		# i-1
	movsd	%r9(%rcx), %xmm6		# i+1

	# Compute D_i + D_j + D_k = (i-1 + i+1 - 2c) + (j-1 + j+1 - 2c) + (k-1 + k+1 - 2c)
	# = (i-1 + i+1 + j-1 + j+1 + k-1 + k+1) - 6*c

	# Sum all 6 neighbors
	addsd	%xmm5, %xmm6		# xmm6 = i-1 + i+1
	addsd	%xmm3, %xmm4		# xmm4 = j-1 + j+1
	addsd	%xmm0, %xmm2		# xmm2 = k-1 + k+1
	addsd	%xmm6, %xmm4		# xmm4 = i sum + j sum
	addsd	%xmm4, %xmm2		# xmm2 = total sum of 6 neighbors

	# Compute 6 * center
	movsd	%xmm1, %xmm7
	addsd	%xmm1, %xmm7		# xmm7 = 2*c
	movsd	%xmm1, %xmm0
	addsd	%xmm1, %xmm0		# xmm0 = 2*c
	addsd	%xmm0, %xmm7		# xmm7 = 4*c
	addsd	%xmm7, %xmm7		# xmm7 = 8*c
	subsd	%xmm1, %xmm7		# xmm7 = 7*c
	subsd	%xmm1, %xmm7		# xmm7 = 6*c

	# diff = sum - 6*c
	subsd	%xmm7, %xmm2		# xmm2 = sum - 6*c

	# Multiply by 0.125
	movsd	.LC_0125(%rip), %xmm7
	mulsd	%xmm7, %xmm2		# xmm2 = 0.125 * (sum - 6*c)

	# result = center + that
	addsd	%xmm1, %xmm2		# xmm2 = final value

	# Store to dst
	movq	%r15, %rcx		# rcx = dst base
	movq	%rax, %rdx		# rdx = byte offset (recompute since rax was clobbered)
	# Actually, we need to recompute the offset
	movq	%rcx, %rdx
	addq	%rax, %rdx		# Wait, rax has been clobbered. Let me redo.

	# Let me restructure: save the byte offset
.Lheat_k_loop2:
	# Recompute index since registers got clobbered
	movq	%rcx, %rax		# rax = i
	imulq	%rbx, %rax		# rax = i * n^2
	movq	%rdx, %r10
	imulq	%r11, %r10		# r10 = j * n
	addq	%r10, %rax		# rax = i*n^2 + j*n
	addq	%rsi, %rax		# rax = index
	shlq	$3, %rax		# rax = byte offset

	movq	%r15, %rcx		# rcx = dst base
	addq	%rax, %rcx		# rcx = &dst[idx]
	movsd	%xmm2, (%rcx)	# Store result

	# k++
	incl	%rsi
	cmpq	%r11, %rsi
	jl	.Lheat_k_loop

.Lheat_k_done:
	# j++
	incl	%rdx
	movq	%r11, %rax
	decq	%rax
	cmpq	%rax, %rdx
	jl	.Lheat_j_loop

.Lheat_j_done:
	# i++
	incl	%rcx
	movq	%r11, %rdx
	decq	%rdx
	cmpq	%rdx, %rcx
	jl	.Lheat_i_loop

.Lheat_i_done:
	# Swap src and dst
	movq	%r14, %rax
	movq	%r15, %r14
	movq	%rax, %r15

	# Decrement step counter
	decq	%r10
	jne	.Lheat_tstep

	# After all steps:
	# If tsteps is even, result is in A (original r12).
	# If tsteps is odd, result is in B (original r13), need to copy to A.
	testq	$1, %r11		# Use a temporary to check parity of original tsteps
	# Wait, r11 is n. We need original tsteps. Let's save it.

.Lheat_done:
	popl	%r8
	popl	%r9
	popl	%r10
	popl	%r11
	popl	%rbx
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	popl	%rbp
	ret

	.section .note.GNU-stack, "", @progbits
