	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11

	# Check if tsteps == 0
	cmpq	$0, %rdi
	jle	.Ldone

	# Set up registers
	movq	%rdi, %r11		# %r11 = tsteps counter
	movq	%rsi, %r12		# %r12 = n
	movq	%rdx, %r13		# %r13 = A
	movq	%rcx, %r14		# %r14 = B

	# %r15 = n - 2 (last index to update)
	movq	%r12, %r15
	subq	$2, %r15

.Louter:
	# Inner loop 1: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
	movq	$1, %rbx		# %rbx = i

.Linner1:
	cmpq	%r15, %rbx
	jg	.Linner1_done

	# Compute offset i*8
	movq	%rbx, %rax
	shlq	$3, %rax		# %rax = i * 8

	# Load A[i-1], A[i], A[i+1]
	movsd	-8(%r13, %rax), %xmm0	# A[i-1]
	movsd	(%r13, %rax), %xmm1	# A[i]
	movsd	8(%r13, %rax), %xmm2	# A[i+1]

	# Compute (A[i-1] + A[i] + A[i+1]) / 3
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	.Ldiv3(%rip), %xmm0		# multiply by 1/3

	# Store to B[i]
	movsd	%xmm0, (%r14, %rax)

	incq	%rbx
	jmp	.Linner1

.Linner1_done:
	# Inner loop 2: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
	movq	$1, %rbx		# %rbx = i

.Linner2:
	cmpq	%r15, %rbx
	jg	.Linner2_done

	# Compute offset i*8
	movq	%rbx, %rax
	shlq	$3, %rax		# %rax = i * 8

	# Load B[i-1], B[i], B[i+1]
	movsd	-8(%r14, %rax), %xmm0	# B[i-1]
	movsd	(%r14, %rax), %xmm1	# B[i]
	movsd	8(%r14, %rax), %xmm2	# B[i+1]

	# Compute (B[i-1] + B[i] + B[i+1]) / 3
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	.Ldiv3(%rip), %xmm0		# multiply by 1/3

	# Store to A[i]
	movsd	%xmm0, (%r13, %rax)

	incq	%rbx
	jmp	.Linner2

.Linner2_done:
	# Decrement tsteps
	decq	%r11
	jg	.Louter

.Ldone:
	# Restore callee-saved registers
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align	8
.Ldiv3:
	.quad	0x3FEB333333333333	# 1/3 in IEEE 754 double

	.ident	"GCC: (Ubuntu) 11.0.0"
