	.file	"jacobi1d.S"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A (pointer)
#   %rcx = B (pointer)
#
# Memory layout:
#   A and B each have n doubles.
#   Elements 0 and n-1 are fixed boundary values (never written).
#   Interior points: indices 1 through n-2 (inclusive).
#
# Each tstep:
#   Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i in [1, n-2]
#   Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i in [1, n-2]

jacobi1d:
	# Save callee-saved registers we'll use
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp

	# Move arguments into local registers
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B
	mov	%rdi, %r12		# tsteps
	mov	%rsi, %r13		# n
	mov	%rdx, %r14		# A
	mov	%rcx, %r15		# B

	# Load the constant 1/3.0 into xmm6 and keep it around
	# We'll use it in the division.
	movsd	.LC0(%rip), %xmm6   # xmm6 = 1/3.0

	# Outer loop: tsteps iterations
	jmp	.L2_outer_check

.L2_outer_loop:
	# ============================================================
	# Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2]
	# ============================================================
	# We iterate i from 1 to n-2.
	# A[i-1] is at A + (i-1)*8, A[i] at A + i*8, A[i+1] at A + (i+1)*8
	# B[i] is at B + i*8

	mov	%r13, %rbx		# rbx = n (for inner loop limit)
	# We need i from 1 to n-2. So number of iterations = n-2.
	# Let's use a counter.
	lea	-2(%r13), %r11	# r11 = n - 2 = number of interior points

	mov	$1, %r10
	jmp	.L3_step1_check

.L3_step1_loop:
	# i is tracked by %r10 (starts at 1)
	# A[i-1] is at r14 + (r10-1)*8
	# A[i] is at r14 + r10*8
	# A[i+1] is at r14 + (r10+1)*8
	# B[i] is at r15 + r10*8

	# Compute A[i-1]
	mov	%r10, %rax
	dec	%rax			# rax = i-1
	leaq	(,%rax,8), %rax	# rax = (i-1)*8
	add	%r14, %rax		# rax = A + (i-1)*8
	movsd	(%rax), %xmm0	# xmm0 = A[i-1]

	# A[i]
	leaq	(,%r10,8), %rax	# rax = i*8
	add	%r14, %rax		# rax = A + i*8
	movsd	(%rax), %xmm1	# xmm1 = A[i]

	# A[i+1]
	mov	%r10, %rax
	inc	%rax			# rax = i+1
	leaq	(,%rax,8), %rax	# rax = (i+1)*8
	add	%r14, %rax		# rax = A + (i+1)*8
	movsd	(%rax), %xmm2	# xmm2 = A[i+1]

	# sum = A[i-1] + A[i]
	addsd	%xmm1, %xmm0	# xmm0 = A[i-1] + A[i]
	# sum += A[i+1]
	addsd	%xmm2, %xmm0	# xmm0 = A[i-1] + A[i] + A[i+1]
	# sum /= 3
	divsd	%xmm6, %xmm0	# xmm0 = (A[i-1] + A[i] + A[i+1]) / 3

	# Store to B[i]
	leaq	(,%r10,8), %rax	# rax = i*8
	add	%r15, %rax		# rax = B + i*8
	movsd	%xmm0, (%rax)	# B[i] = ...

	inc	%r10
.L3_step1_check:
	cmp	%r11, %r10		# compare i with n-2
	jle	.L3_step1_loop

	# ============================================================
	# Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
	# ============================================================
	# Similar but reading from B and writing to A.
	mov	$1, %r10
	jmp	.L4_step2_check

.L4_step2_loop:
	# B[i-1]
	mov	%r10, %rax
	dec	%rax			# rax = i-1
	leaq	(,%rax,8), %rax	# rax = (i-1)*8
	add	%r15, %rax		# rax = B + (i-1)*8
	movsd	(%rax), %xmm0	# xmm0 = B[i-1]

	# B[i]
	leaq	(,%r10,8), %rax	# rax = i*8
	add	%r15, %rax		# rax = B + i*8
	movsd	(%rax), %xmm1	# xmm1 = B[i]

	# B[i+1]
	mov	%r10, %rax
	inc	%rax			# rax = i+1
	leaq	(,%rax,8), %rax	# rax = (i+1)*8
	add	%r15, %rax		# rax = B + (i+1)*8
	movsd	(%rax), %xmm2	# xmm2 = B[i+1]

	# sum = B[i-1] + B[i]
	addsd	%xmm1, %xmm0
	# sum += B[i+1]
	addsd	%xmm2, %xmm0
	# sum /= 3
	divsd	%xmm6, %xmm0

	# Store to A[i]
	leaq	(,%r10,8), %rax	# rax = i*8
	add	%r14, %rax		# rax = A + i*8
	movsd	%xmm0, (%rax)	# A[i] = ...

	inc	%r10
.L4_step2_check:
	cmp	%r11, %r10
	jle	.L4_step2_loop

	# Decrement tsteps counter
	dec	%r12

.L2_outer_check:
	test	%r12, %r12
	jne	.L2_outer_loop

	# Restore callee-saved registers
	mov	%rbp, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.section	.rodata
.LC0:
	.quad	0x3FE5555555555555	# 1/3.0 as double precision
	.size	.LC0, 8
	.text

	.size	jacobi1d, .-jacobi1d
	.ident	"GCC: (x86_64) 10.0.0"
	.section	.note.GNU-stack,"",@progbits
