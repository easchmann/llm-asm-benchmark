	.file	"heat3d.s"
	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	# void heat3d(long tsteps, long n, double *A, double *B)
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

	mov	r12, rdi		# tsteps
	mov	r13, rsi		# n
	mov	r14, rdx		# A
	mov	r15, rcx		# B

	# Precompute some constants
	movq	$-1, %r11		# for comparisons
	movsd	$.L0_125, %xmm0	# 0.125
	movsd	$.Lneg2, %xmm1	# -2.0

	# n2 = n * n (in 64-bit)
	mov	rax, r13
	mul	r13		# rax = n*n

	mov	rax, %rbx		# save n2

.L_tloop:
	mov	rcx, r12		# tsteps remaining (we'll use a counter differently)
	# Actually let's use a proper loop counter
	jmp	.L_tloop_check

.L_tloop_check:
	cmp	r12, rcx
	jge	.L_done

	# For this timestep:
	# Phase 1: compute B[i,j,k] from A
	# Phase 2: compute A[i,j,k] from B

	# n_inner = n - 2 (number of interior points per dimension)
	# We'll loop i from 1 to n-2 inclusive, j from 1 to n-2, k from 1 to n-2

	# Let's set up the outer i loop
	mov	r13, %r11		# r11 = n
	sub	$1, %r11		# r11 = n-1 (upper bound exclusive: i < n-1)
	mov	$1, %r10		# i = 1

.L_i_loop:
	cmp	%r10, %r11
	jge	.L_j_loop_done

	# For current i, set up j loop
	mov	$1, %r9		# j = 1

.L_j_loop:
	cmp	%r9, %r11
	jge	.L_k_loop_done

	# For current j, set up k loop
	mov	$1, %r8		# k = 1

.L_k_loop:
	cmp	%r8, %r11
	jge	.L_k_done

	# Compute index for A[i,j,k]
	# idx = (i * n + j) * n + k
	mov	r13, %rax		# rax = n
	mov	%r10, %rcx		# rcx = i
	mul	%rcx		# rax = i*n
	mov	%r9, %rcx		# rcx = j
	add	%rcx, %rax		# rax = i*n + j
	mov	r13, %rcx		# rcx = n
	mul	%rcx		# rax = (i*n+j)*n
	mov	%r8, %rcx		# rcx = k
	add	%rcx, %rax		# rax = index

	# Now compute B[i,j,k] from A
	# We need A[i+1,j,k], A[i,j,k], A[i-1,j,k], A[i,j+1,k], A[i,j-1,k], A[i,j,k+1], A[i,j,k-1]

	# n = r13, n2 = rbx
	# A = r14

	# A[i,j,k]
	lea	(%r14, %rax, 8), %rdi		# ptr to A[i,j,k]
	movsd	(%rdi), %xmm2		# xmm2 = A[i,j,k]

	# A[i+1,j,k]
	mov	%rax, %rcx
	add	r13, %rcx		# +n for i+1
	add	$1, %rcx		# +1 for i increment... wait
	# Actually: A[i+1,j,k] index = ((i+1)*n + j)*n + k = (i*n+j)*n + k + n*n
	# So it's idx + n2
	mov	%rax, %rcx
	add	%rbx, %rcx		# idx + n2
	lea	(%r14, %rcx, 8), %rdi
	movsd	(%rdi), %xmm3		# xmm3 = A[i+1,j,k]

	# A[i-1,j,k] index = idx - n2
	mov	%rax, %rcx
	sub	%rbx, %rcx		# idx - n2
	lea	(%r14, %rcx, 8), %rdi
	movsd	(%rdi), %xmm4		# xmm4 = A[i-1,j,k]

	# A[i,j+1,k] index = idx + n
	mov	%rax, %rcx
	add	r13, %rcx		# idx + n
	lea	(%r14, %rcx, 8), %rdi
	movsd	(%rdi), %xmm5		# xmm5 = A[i,j+1,k]

	# A[i,j-1,k] index = idx - n
	mov	%rax, %rcx
	sub	r13, %rcx		# idx - n
	lea	(%r14, %rcx, 8), %rdi
	movsd	(%rdi), %xmm6		# xmm6 = A[i,j-1,k]

	# A[i,j,k+1] index = idx + 1
	mov	%rax, %rcx
	add	$1, %rcx		# idx + 1
	lea	(%r14, %rcx, 8), %rdi
	movsd	(%rdi), %xmm7		# xmm7 = A[i,j,k+1]

	# A[i,j,k-1] index = idx - 1
	mov	%rax, %rcx
	sub	$1, %rcx		# idx - 1
	lea	(%r14, %rcx, 8), %rdi
	movsd	(%rdi), %xmm8		# xmm8 = A[i,j,k-1]

	# Compute: 0.125 * (A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k])
	# = 0.125 * (xmm3 - 2*xmm2 + xmm4)

	# temp1 = A[i+1,j,k] + A[i-1,j,k]
	movsd	%xmm4, %xmm9
	addsd	%xmm3, %xmm9		# xmm9 = A[i+1,j,k] + A[i-1,j,k]

	# temp2 = 2 * A[i,j,k]
	movsd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10		# xmm10 = 2*A[i,j,k]

	# term_i = xmm9 - xmm10
	subsd	%xmm10, %xmm9		# xmm9 = A[i+1,j,k] + A[i-1,j,k] - 2*A[i,j,k]

	# term_i *= 0.125
	mulsd	%xmm0, %xmm9		# xmm9 = 0.125 * term_i

	# Compute j term: 0.125 * (A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k])
	movsd	%xmm6, %xmm11		# A[i,j-1,k]
	addsd	%xmm5, %xmm11		# xmm11 = A[i,j+1,k] + A[i,j-1,k]
	subsd	%xmm10, %xmm11		# xmm11 = A[i,j+1,k] + A[i,j-1,k] - 2*A[i,j,k]
	mulsd	%xmm0, %xmm11		# xmm11 = 0.125 * term_j

	# Compute k term: 0.125 * (A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
	movsd	%xmm8, %xmm12		# A[i,j,k-1]
	addsd	%xmm7, %xmm12		# xmm12 = A[i,j,k+1] + A[i,j,k-1]
	subsd	%xmm10, %xmm12		# xmm12 = A[i,j,k+1] + A[i,j,k-1] - 2*A[i,j,k]
	mulsd	%xmm0, %xmm12		# xmm12 = 0.125 * term_k

	# Sum: A[i,j,k] + term_i + term_j + term_k
	addsd	%xmm9, %xmm2		# xmm2 = A[i,j,k] + term_i
	addsd	%xmm11, %xmm2		# xmm2 += term_j
	addsd	%xmm12, %xmm2		# xmm2 += term_k

	# Store to B[i,j,k]
	lea	(%r15, %rax, 8), %rdi
	movsd	%xmm2, (%rdi)

	# End k loop
	add	$1, %r8
	jmp	.L_k_loop

.L_k_done:
	add	$1, %r9
	jmp	.L_j_loop

.L_j_loop_done:
	add	$1, %r10
	jmp	.L_i_loop

	# Phase 2: compute A[i,j,k] from B
	mov	r13, %r11		# r11 = n-1
	mov	$1, %r10		# i = 1

.L_i_loop2:
	cmp	%r10, %r11
	jge	.L_tloop_check

	mov	$1, %r9		# j = 1

.L_j_loop2:
	cmp	%r9, %r11
	jge	.L_k_loop_done2

	mov	$1, %r8		# k = 1

.L_k_loop2:
	cmp	%r8, %r11
	jge	.L_k_done2

	# Compute index
	mov	r13, %rax
	mov	%r10, %rcx
	mul	%rcx
	mov	%r9, %rcx
	add	%rcx, %rax
	mov	r13, %rcx
	mul	%rcx
	mov	%r8, %rcx
	add	%rcx, %rax

	# Load from B
	lea	(%r15, %rax, 8), %rdi
	movsd	(%rdi), %xmm2		# B[i,j,k]

	# B[i+1,j,k]
	mov	%rax, %rcx
	add	%rbx, %rcx
	lea	(%r15, %rcx, 8), %rdi
	movsd	(%rdi), %xmm3

	# B[i-1,j,k]
	mov	%rax, %rcx
	sub	%rbx, %rcx
	lea	(%r15, %rcx, 8), %rdi
	movsd	(%rdi), %xmm4

	# B[i,j+1,k]
	mov	%rax, %rcx
	add	r13, %rcx
	lea	(%r15, %rcx, 8), %rdi
	movsd	(%rdi), %xmm5

	# B[i,j-1,k]
	mov	%rax, %rcx
	sub	r13, %rcx
	lea	(%r15, %rcx, 8), %rdi
	movsd	(%rdi), %xmm6

	# B[i,j,k+1]
	mov	%rax, %rcx
	add	$1, %rcx
	lea	(%r15, %rcx, 8), %rdi
	movsd	(%rdi), %xmm7

	# B[i,j,k-1]
	mov	%rax, %rcx
	sub	$1, %rcx
	lea	(%r15, %rcx, 8), %rdi
	movsd	(%rdi), %xmm8

	# Compute
	movsd	%xmm4, %xmm9
	addsd	%xmm3, %xmm9
	movsd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10
	subsd	%xmm10, %xmm9
	mulsd	%xmm0, %xmm9

	movsd	%xmm6, %xmm11
	addsd	%xmm5, %xmm11
	subsd	%xmm10, %xmm11
	mulsd	%xmm0, %xmm11

	movsd	%xmm8, %xmm12
	addsd	%xmm7, %xmm12
	subsd	%xmm10, %xmm12
	mulsd	%xmm0, %xmm12

	addsd	%xmm9, %xmm2
	addsd	%xmm11, %xmm2
	addsd	%xmm12, %xmm2

	# Store to A
	lea	(%r14, %rax, 8), %rdi
	movsd	%xmm2, (%rdi)

	add	$1, %r8
	jmp	.L_k_loop2

.L_k_done2:
	add	$1, %r9
	jmp	.L_j_loop2

.L_j_loop_done2:
	add	$1, %r10
	jmp	.L_i_loop2

.L_done:
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.section .rodata
.L0_125:
	.value 0.00000000000000011102230246251565e+0, 0  # 0.125 as double
.Lneg2:
	.value 0x0000000000000000, 0xc000000000000000		# -2.0 as double

	.size	heat3d, .-heat3d
	.section	.note.GNU-stack,"",@progbits
