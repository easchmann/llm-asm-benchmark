	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B
	#
	# We repeat tsteps times:
	#   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1])/3
	#   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1])/3

	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Check if tsteps == 0
	cmpq	$0, %rdi
	jle	.Ldone

	# Set up registers
	movq	%rdi, %r11		# %r11 = tsteps counter
	movq	%rsi, %r12		# %r12 = n
	movq	%rdx, %r13		# %r13 = A
	movq	%rcx, %r14		# %r14 = B

	# %r15 = n - 2
	movq	%r12, %r15
	subq	$2, %r15

	# Load constant 3.0
	movsd	.Ldiv3(%rip), %xmm0

.Louter:
	cmpq	$0, %r11
	jle	.Ldone

	# Inner loop 1: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
	movq	$1, %rbx		# %rbx = i

.Linner1:
	cmpq	%r15, %rbx
	jg	.Linner1_done

	# Compute address A + i*8
	movq	%rbx, %rax
	shlq	$3, %rax		# %rax = i * 8
	leaq	(%r13, %rax), %rax	# %rax = A + i*8

	# Load A[i-1], A[i], A[i+1]
	movsd	-8(%rax), %xmm1		# A[i-1]
	movsd	(%rax), %xmm2		# A[i]
	movsd	8(%rax), %xmm3		# A[i+1]

	# Compute (A[i-1] + A[i] + A[i+1]) / 3
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	divsd	%xmm0, %xmm1

	# Store to B[i]
	movsd	%xmm1, (%r14, %rax)

	incl	%rbx
	jmp	.Linner1

.Linner1_done:
	# Inner loop 2: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
	movq	$1, %rbx		# %rbx = i

.Linner2:
	cmpq	%r15, %rbx
	jg	.Linner2_done

	# Compute address B + i*8
	movq	%rbx, %rax
	shlq	$3, %rax		# %rax = i * 8
	leaq	(%r14, %rax), %rax	# %rax = B + i*8

	# Load B[i-1], B[i], B[i+1]
	movsd	-8(%rax), %xmm1		# B[i-1]
	movsd	(%rax), %xmm2		# B[i]
	movsd	8(%rax), %xmm3		# B[i+1]

	# Compute (B[i-1] + B[i] + B[i+1]) / 3
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	divsd	%xmm0, %xmm1

	# Store to A[i]
	movsd	%xmm1, (%r13, %rax)

	incl	%rbx
	jmp	.Linner2

.Linner2_done:
	# Decrement tsteps
	decq	%r11
	jmp	.Louter

.Ldone:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section	.rodata
	.align	8
.Ldiv3:
	.quad	0x4008000000000000	# 3.0 in IEEE 754 double

	.size	jacobi1d, .-jacobi1d
