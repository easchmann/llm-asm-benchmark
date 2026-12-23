	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V ABI:
# rdi: tsteps
# rsi: n
# rdx: A
# rcx: B

jacobi1d:
	# Save callee-saved registers
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	movq	%rsp, %rbp

	# Move arguments to callee-saved registers for convenience
	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# If n <= 2, there are no interior elements to update.
	cmpq	$3, %r13
	jl	.Ldone

	# Load the constant 3.0 into xmm0
	# 3.0 in IEEE 754 double is 0x4008000000000000
	movq	$0x4008000000000000, %xmm0

	# Outer loop: tsteps times
.Louter_loop:
	# ---------------------------------------------------------
	# Step 1: Update interior of B from A
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
	# ---------------------------------------------------------
	movq	$1, %r10		# r10 = i, start at 1
	movq	%r13, %rcx		# rcx = n
	subq	$2, %rcx		# rcx = n - 2 (last interior index is n-2)
	
.Lb_loop:
	# Calculate address for A[i]: r14 + 8 * r10
	# We use leaq to get the address efficiently
	leaq	(%r14, %r10, 8), %r11	# r11 = &A[i]
	
	# Load A[i-1]
	movsd	-8(%r11), %xmm1		# xmm1 = A[i-1]
	
	# Load A[i]
	movsd	(%r11), %xmm2		# xmm2 = A[i]
	
	# Add A[i-1] + A[i]
	addsd	%xmm1, %xmm2		# xmm2 = A[i-1] + A[i]
	
	# Load A[i+1]
	movsd	8(%r11), %xmm1		# xmm1 = A[i+1]
	
	# Add (A[i-1] + A[i]) + A[i+1]
	addsd	%xmm2, %xmm1		# xmm1 = A[i-1] + A[i] + A[i+1]
	
	# Divide by 3.0
	divsd	%xmm0, %xmm1		# xmm1 = (sum) / 3.0
	
	# Store to B[i]
	# B is at r15. B[i] is at r15 + 8 * r10
	movsd	%xmm1, (%r15, %r10, 8)
	
	# Increment i
	incq	%r10
	# Check if we've passed the last interior index (n-2)
	cmpq	%rcx, %r10
	jbe	.Lb_loop

	# ---------------------------------------------------------
	# Step 2: Update interior of A from B
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
	# ---------------------------------------------------------
	movq	$1, %r10		# r10 = i, start at 1
	movq	%r13, %rcx		# rcx = n
	subq	$2, %rcx		# rcx = n - 2

.La_loop:
	# Calculate address for B[i]: r15 + 8 * r10
	leaq	(%r15, %r10, 8), %r11	# r11 = &B[i]
	
	# Load B[i-1]
	movsd	-8(%r11), %xmm1		# xmm1 = B[i-1]
	
	# Load B[i]
	movsd	(%r11), %xmm2		# xmm2 = B[i]
	
	# Add B[i-1] + B[i]
	addsd	%xmm1, %xmm2		# xmm2 = B[i-1] + B[i]
	
	# Load B[i+1]
	movsd	8(%r11), %xmm1		# xmm1 = B[i+1]
	
	# Add (B[i-1] + B[i]) + B[i+1]
	addsd	%xmm2, %xmm1		# xmm1 = B[i-1] + B[i] + B[i+1]
	
	# Divide by 3.0
	divsd	%xmm0, %xmm1		# xmm1 = (sum) / 3.0
	
	# Store to A[i]
	# A is at r14. A[i] is at r14 + 8 * r10
	movsd	%xmm1, (%r14, %r10, 8)
	
	# Increment i
	incq	%r10
	# Check if we've passed the last interior index (n-2)
	cmpq	%rcx, %r10
	jbe	.La_loop

	# Decrement tsteps
	decq	%r12
	testq	%r12, %r12
	jnz	.Louter_loop

.Ldone:
	# Restore callee-saved registers
	# Note: The stack layout is:
	# [rbp] [r12] [r13] [r14] [r15] [r10] [r11]
	# We must pop them in reverse order.
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.section .note.GNU-stack,"",@progbits
