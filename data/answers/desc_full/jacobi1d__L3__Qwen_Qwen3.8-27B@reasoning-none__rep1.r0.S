	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	# Save callee-saved registers we'll use
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# If tsteps <= 0, just return (but tsteps >= 1 per spec)
	cmpq	$0, %r12
	le	.Ldone

	# Set up loop over tsteps
	# For each step:
	#   For i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
	#   For i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

	# We'll do scalar loops for simplicity and correctness
	# The interior elements are from index 1 to n-2 inclusive
	# That's n-2 elements

	# Outer loop over tsteps
.Louter:
	# Step 1: Compute B[i] from A for i = 1 to n-2
	movq	$r14, %rax		# rax = A
	movq	$r15, %rbx		# rbx = B

	# We need to access A[i-1], A[i], A[i+1] for each i from 1 to n-2
	# A[i-1] is at A + 8*(i-1) = A + 8*i - 8
	# A[i] is at A + 8*i
	# A[i+1] is at A + 8*i + 8

	# Let's use index-based approach
	# Start with i=1, so A[i-1]=A[0], A[i]=A[1], A[i+1]=A[2]
	# A[0] is at offset 0, A[1] at offset 8, A[2] at offset 16

	# Number of interior elements = n - 2
	movq	%r13, %rcx
	subq	$2, %rcx		# rcx = n - 2 = number of interior elements
	jz	.Lskip_b_step		# if 0 interior elements, skip (but n>=3 so n-2>=1)

	movq	$1, %rcx		# rcx = i (current index, starting at 1)
	# But let's use a counter instead: count from 0 to n-3 (number of iterations = n-2)
	movq	%r13, %rcx
	subq	$2, %rcx		# rcx = number of iterations (n-2)
	jz	.Lskip_b_step

	movq	$1, %rsi		# rsi = i, starting index
.Lb_loop:
	# Load A[i-1], A[i], A[i+1]
	# A[i-1] = r14 + 8*(rsi-1) = r14 + 8*rsi - 8
	# A[i]   = r14 + 8*rsi
	# A[i+1] = r14 + 8*rsi + 8

	movq	%rsi, %r8
	leaq	(%r14, %r8, 8), %r9   # r9 = &A[i] (A + 8*i)
	
	movsd	-8(%r9), %xmm0		# xmm0 = A[i-1]
	movsd	(%r9), %xmm1		# xmm1 = A[i]
	addsd	%xmm0, %xmm1		# xmm1 = A[i-1] + A[i]
	movsd	8(%r9), %xmm2		# xmm2 = A[i+1]
	addsd	%xmm1, %xmm2		# xmm2 = A[i-1] + A[i] + A[i+1]

	# Divide by 3.0
	movsd	.Lconst_3, %xmm0		# xmm0 = 3.0
	divsd	%xmm0, %xmm2		# xmm2 = (A[i-1] + A[i] + A[i+1]) / 3.0

	# Store to B[i] = r15 + 8*rsi
	movsd	%xmm2, (%r15, %r8, 8)

	# Increment i and decrement counter
	incq	%rsi
	decq	%rcx
	jnz	.Lb_loop

.Lskip_b_step:
	# Step 2: Compute A[i] from B for i = 1 to n-2
	movq	%r13, %rcx
	subq	$2, %rcx		# rcx = n - 2
	jz	.Lskip_a_step

	movq	$1, %rsi		# rsi = i, starting index
.La_loop:
	# Load B[i-1], B[i], B[i+1]
	movq	%rsi, %r8
	leaq	(%r15, %r8, 8), %r9   # r9 = &B[i] (B + 8*i)

	movsd	-8(%r9), %xmm0		# xmm0 = B[i-1]
	movsd	(%r9), %xmm1		# xmm1 = B[i]
	addsd	%xmm0, %xmm1		# xmm1 = B[i-1] + B[i]
	movsd	8(%r9), %xmm2		# xmm2 = B[i+1]
	addsd	%xmm1, %xmm2		# xmm2 = B[i-1] + B[i] + B[i+1]

	# Divide by 3.0
	movsd	.Lconst_3, %xmm0		# xmm0 = 3.0
	divsd	%xmm0, %xmm2		# xmm2 = (B[i-1] + B[i] + B[i+1]) / 3.0

	# Store to A[i] = r14 + 8*rsi
	movsd	%xmm2, (%r14, %r8, 8)

	# Increment i and decrement counter
	incq	%rsi
	decq	%rcx
	jnz	.La_loop

.Lskip_a_step:
	# Decrement tsteps and loop back
	decq	%r12
	jnz	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.section .rodata
.Lconst_3:
	.long	0
	.long	0x4008000000000000	# 3.0 in double precision

	.section .note.GNU-stack,"",@progbits
