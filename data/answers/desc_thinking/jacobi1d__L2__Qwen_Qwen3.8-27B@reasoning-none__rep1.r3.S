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

jacobi1d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp

	# Save arguments
	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A
	mov	%rcx, %r15		# r15 = B

	# Load 1/3.0 into xmm6
	movsd	.LC0(%rip), %xmm6

	# If tsteps <= 0, return immediately
	test	%r12, %r12
	jle	.L_done

	# Outer loop over tsteps
.L_outer:
	# Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
	# Set up pointers:
	#   rbx = &A[0]  (for A[i-1])
	#   r10 = &A[1]  (for A[i])
	#   r11 = &A[2]  (for A[i+1])
	#   rax = &B[1]  (for B[i])
	# count = n - 2

	lea	0(%r14), %rbx		# rbx = A + 0
	lea	8(%r14), %r10		# r10 = A + 8
	lea	16(%r14), %r11		# r11 = A + 16
	lea	8(%r15), %rax		# rax = B + 8

	mov	%r13, %rcx
	sub	$2, %rcx			# rcx = n - 2

	test	%rcx, %rcx
	jle	.L_step2

.L_step1_loop:
	movsd	(%rbx), %xmm0		# A[i-1]
	movsd	(%r10), %xmm1		# A[i]
	movsd	(%r11), %xmm2		# A[i+1]

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	%xmm6, %xmm0

	movsd	%xmm0, (%rax)

	add	$8, %rbx
	add	$8, %r10
	add	$8, %r11
	add	$8, %rax

	dec	%rcx
	jg	.L_step1_loop

.L_step2:
	# Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
	# Set up pointers:
	#   rbx = &B[0]  (for B[i-1])
	#   r10 = &B[1]  (for B[i])
	#   r11 = &B[2]  (for B[i+1])
	#   rax = &A[1]  (for A[i])

	lea	0(%r15), %rbx		# rbx = B + 0
	lea	8(%r15), %r10		# r10 = B + 8
	lea	16(%r15), %r11		# r11 = B + 16
	lea	8(%r14), %rax		# rax = A + 8

	mov	%r13, %rcx
	sub	$2, %rcx			# rcx = n - 2

	test	%rcx, %rcx
	jle	.L_outer_end

.L_step2_loop:
	movsd	(%rbx), %xmm0		# B[i-1]
	movsd	(%r10), %xmm1		# B[i]
	movsd	(%r11), %xmm2		# B[i+1]

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	%xmm6, %xmm0

	movsd	%xmm0, (%rax)

	add	$8, %rbx
	add	$8, %r10
	add	$8, %r11
	add	$8, %rax

	dec	%rcx
	jg	.L_step2_loop

.L_outer_end:
	dec	%r12
	jg	.L_outer

.L_done:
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
