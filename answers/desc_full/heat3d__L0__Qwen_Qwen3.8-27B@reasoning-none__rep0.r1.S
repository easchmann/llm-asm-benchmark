	.file	"heat3d.s"
	.text
	.globl	heat3d
	.type	heat3d, @function

	.align 8
	.section .rodata
.L0_125:
	.value 0.125
.Lneg2:
	.value -2.0
	.section .text

heat3d:
	# void heat3d(long tsteps, long n, double *A, double *B)
	# System V calling convention:
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	rbp, rsp

	mov	r12, rdi		# r12 = tsteps
	mov	r13, rsi		# r13 = n
	mov	r14, rdx		# r14 = A
	mov	r15, rcx		# r15 = B

	# Precompute n^2
	mov	rax, r13
	mul	r13			# rax = n*n
	mov	r11, rax		# r11 = n*n

	# Load 0.125 into xmm0 (keep it for the duration)
	movsd	.L0_125, %xmm0

	# Time step loop
	mov	rcx, r10		# r10 = 0 (t counter)

.L_tloop:
	cmp	r10, r12
	jge	.L_done

	# Phase 1: B[i,j,k] from A
	mov	$1, %r8		# i = 1
	mov	r13, %r9
	sub	$2, %r9		# r9 = n-2 (upper bound for i, exclusive in terms of i <= n-2)
	# Actually we want i from 1 to n-2 inclusive. Let's use i < n-1.

	# Let me restructure: loop i from 1 to n-2 (inclusive)
	# So i < n-1

	mov	r13, %rax
	sub	$1, %rax		# rax = n-1

.L_i_loop:
	cmp	r8, rax
	jge	.L_i_loop_done

	# j loop
	mov	$1, %rcx		# j = 1

.L_j_loop:
	cmp	rcx, rax
	jge	.L_j_loop_done

	# k loop
	mov	$1, %rdx		# k = 1

.L_k_loop:
	cmp	rdx, rax
	jge	.L_k_loop_done

	# Compute index for A[i,j,k]: (i*n + j)*n + k
	mov	r13, %rsi		# rsi = n
	mov	r8, %rax
	imul	%rsi, %rax	# rax = i*n
	add	rcx, %rax	# rax = i*n + j
	mov	r13, %rsi
	imul	%rsi, %rax	# rax = (i*n+j)*n
	add	rdx, %rax	# rax = index

	# Load A[i,j,k]
	lea	(%r14, %rax, 8), %rdi
	movsd	(%rdi), %xmm2	# xmm2 = A[i,j,k]

	# Load A[i+1,j,k] = index + n^2
	mov	rax, %rsi
	add	r11, %rsi
	lea	(%r14, %rsi, 8), %rdi
	movsd	(%rdi), %xmm3	# xmm3 = A[i+1,j,k]

	# Load A[i-1,j,k] = index - n^2
	mov	rax, %rsi
	sub	r11, %rsi
	lea	(%r14, %rsi, 8), %rdi
	movsd	(%rdi), %xmm4	# xmm4 = A[i-1,j,k]

	# Load A[i,j+1,k] = index + n
	mov	rax, %rsi
	add	r13, %rsi
	lea	(%r14, %rsi, 8), %rdi
	movsd	(%rdi), %xmm5	# xmm5 = A[i,j+1,k]

	# Load A[i,j-1,k] = index - n
	mov	rax, %rsi
	sub	r13, %rsi
	lea	(%r14, %rsi, 8), %rdi
	movsd	(%rdi), %xmm6	# xmm6 = A[i,j-1,k]

	# Load A[i,j,k+1] = index + 1
	mov	rax, %rsi
	add	$1, %rsi
	lea	(%r14, %rsi, 8), %rdi
	movsd	(%rdi), %xmm7	# xmm7 = A[i,j,k+1]

	# Load A[i,j,k-1] = index - 1
	mov	rax, %rsi
	sub	$1, %rsi
	lea	(%r14, %rsi, 8), %rdi
	movsd	(%rdi), %xmm8	# xmm8 = A[i,j,k-1]

	# Compute i-direction term: 0.125 * (A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k])
	# tmp = A[i+1,j,k] + A[i-1,j,k]
	movsd	%xmm4, %xmm9
	addsd	%xmm3, %xmm9	# xmm9 = A[i+1,j,k] + A[i-1,j,k]

	# 2*A[i,j,k]
	movsd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10	# xmm10 = 2*A[i,j,k]

	# term_i = (A[i+1,j,k] + A[i-1,j,k]) - 2*A[i,j,k]
	subsd	%xmm10, %xmm9	# xmm9 = term_i

	# term_i *= 0.125
	mulsd	%xmm0, %xmm9	# xmm9 = 0.125 * term_i

	# j-direction term: 0.125 * (A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k])
	movsd	%xmm6, %xmm11
	addsd	%xmm5, %xmm11	# xmm11 = A[i,j+1,k] + A[i,j-1,k]
	subsd	%xmm10, %xmm11	# xmm11 = term_j
	mulsd	%xmm0, %xmm11	# xmm11 = 0.125 * term_j

	# k-direction term: 0.125 * (A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
	movsd	%xmm8, %xmm12
	addsd	%xmm7, %xmm12	# xmm12 = A[i,j,k+1] + A[i,j,k-1]
	subsd	%xmm10, %xmm12	# xmm12 = term_k
	mulsd	%xmm0, %xmm12	# xmm12 = 0.125 * term_k

	# B[i,j,k] = A[i,j,k] + term_i + term_j + term_k
	addsd	%xmm9, %xmm2
	addsd	%xmm11, %xmm2
	addsd	%xmm12, %xmm2

	# Store to B[i,j,k]
	lea	(%r15, %rax, 8), %rdi
	movsd	%xmm2, (%rdi)

	# Next k
	add	$1, %rdx
	jmp	.L_k_loop

.L_k_loop_done:
	# Next j
	add	$1, %rcx
	jmp	.L_j_loop

.L_j_loop_done:
	# Next i
	add	$1, %r8
	jmp	.L_i_loop

.L_i_loop_done:
	# Phase 2: A[i,j,k] from B
	mov	$1, %r8		# i = 1

.L_i_loop2:
	cmp	r8, rax
	jge	.L_i_loop2_done

	# j loop
	mov	$1, %rcx		# j = 1

.L_j_loop2:
	cmp	rcx, rax
	jge	.L_j_loop2_done

	# k loop
	mov	$1, %rdx		# k = 1

.L_k_loop2:
	cmp	rdx, rax
	jge	.L_k_loop2_done

	# Compute index: (i*n + j)*n + k
	mov	r13, %rsi
	mov	r8, %rax
	imul	%rsi, %rax
	add	rcx, %rax
	mov	r13, %rsi
	imul	%rsi, %rax
	add	rdx, %rax

	# Load B[i,j,k]
	lea	(%r15, %rax, 8), %rdi
	movsd	(%rdi), %xmm2	# xmm2 = B[i,j,k]

	# Load B[i+1,j,k]
	mov	rax, %rsi
	add	r11, %rsi
	lea	(%r15, %rsi, 8), %rdi
	movsd	(%rdi), %xmm3

	# Load B[i-1,j,k]
	mov	rax, %rsi
	sub	r11, %rsi
	lea	(%r15, %rsi, 8), %rdi
	movsd	(%rdi), %xmm4

	# Load B[i,j+1,k]
	mov	rax, %rsi
	add	r13, %rsi
	lea	(%r15, %rsi, 8), %rdi
	movsd	(%rdi), %xmm5

	# Load B[i,j-1,k]
	mov	rax, %rsi
	sub	r13, %rsi
	lea	(%r15, %rsi, 8), %rdi
	movsd	(%rdi), %xmm6

	# Load B[i,j,k+1]
	mov	rax, %rsi
	add	$1, %rsi
	lea	(%r15, %rsi, 8), %rdi
	movsd	(%rdi), %xmm7

	# Load B[i,j,k-1]
	mov	rax, %rsi
	sub	$1, %rsi
	lea	(%r15, %rsi, 8), %rdi
	movsd	(%rdi), %xmm8

	# i-direction term
	movsd	%xmm4, %xmm9
	addsd	%xmm3, %xmm9
	movsd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10
	subsd	%xmm10, %xmm9
	mulsd	%xmm0, %xmm9

	# j-direction term
	movsd	%xmm6, %xmm11
	addsd	%xmm5, %xmm11
	subsd	%xmm10, %xmm11
	mulsd	%xmm0, %xmm11

	# k-direction term
	movsd	%xmm8, %xmm12
	addsd	%xmm7, %xmm12
	subsd	%xmm10, %xmm12
	mulsd	%xmm0, %xmm12

	# A[i,j,k] = B[i,j,k] + term_i + term_j + term_k
	addsd	%xmm9, %xmm2
	addsd	%xmm11, %xmm2
	addsd	%xmm12, %xmm2

	# Store to A[i,j,k]
	lea	(%r14, %rax, 8), %rdi
	movsd	%xmm2, (%rdi)

	# Next k
	add	$1, %rdx
	jmp	.L_k_loop2

.L_k_loop2_done:
	# Next j
	add	$1, %rcx
	jmp	.L_j_loop2

.L_j_loop2_done:
	# Next i
	add	$1, %r8
	jmp	.L_i_loop2

.L_i_loop2_done:
	# End of this timestep
	add	$1, %r10
	jmp	.L_tloop

.L_done:
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size	heat3d, .-heat3d
	.section	.note.GNU-stack,"",@progbits
