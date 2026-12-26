	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r11		# tsteps -> r11
	movq	%rsi, %r12		# n -> r12
	movq	%rdx, %rbx		# A -> rbx
	movq	%rcx, %r13		# B -> r13

	# Compute n-2 (number of interior points per dimension)
	movq	%r12, %r14
	subq	$2, %r14		# r14 = n - 2
	cmpq	$0, %r14
	jle	.Ldone

	# Preload constant 0.2
	movsd	.Lconst_0_2, %xmm7

.Ltstep_loop:
	# ---- Forward sweep: B = f(A) ----
	# i from 1 to n-2
	movq	$1, %r8		# i = 1

.Lfwd_i_loop:
	# i is in r8
	# Compute &A[i-1], &A[i], &A[i+1], &B[i]

	# &A[i-1]: (i-1) * n * 8
	movq	%r8, %rax
	decq	%rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %r10	# r10 = &A[i-1]

	# &A[i]
	movq	%r8, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rdi	# rdi = &A[i]
	leaq	(%r13, %rax), %rcx	# rcx = &B[i]

	# &A[i+1]
	movq	%r8, %rax
	incq	%rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rdx	# rdx = &A[i+1]

	# Now: r10 = &A[i-1], rdi = &A[i], rdx = &A[i+1], rcx = &B[i]
	# Loop over j = 1 to n-2

	movq	$1, %rsi		# j = 1

.Lfwd_j_loop:
	# j is in rsi
	# Compute offset j*8
	movq	%rsi, %rax
	shlq	$3, %rax		# rax = j*8

	# Load A[i][j-1], A[i][j], A[i][j+1], A[i+1][j], A[i-1][j]
	# A[i][j-1] = [rdi + rax - 8]
	# A[i][j] = [rdi + rax]
	# A[i][j+1] = [rdi + rax + 8]
	# A[i+1][j] = [rdx + rax]
	# A[i-1][j] = [r10 + rax]

	movsd	-8(%rdi, %rax), %xmm0		# A[i][j-1]
	movsd	(%rdi, %rax), %xmm1		# A[i][j]
	movsd	8(%rdi, %rax), %xmm2		# A[i][j+1]
	movsd	(%rdx, %rax), %xmm3		# A[i+1][j]
	movsd	(%r10, %rax), %xmm4		# A[i-1][j]

	# sum = A[i][j-1] + A[i][j] + A[i][j+1] + A[i+1][j] + A[i-1][j]
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0

	# result = 0.2 * sum
	mulsd	%xmm7, %xmm0

	# Store to B[i][j] = [rcx + rax]
	movsd	%xmm0, (%rcx, %rax)

	# Increment j
	addq	$1, %rsi
	cmpq	%r14, %rsi		# compare j with n-2; we want j <= n-2
	jle	.Lfwd_j_loop

	# Next i
	addq	$1, %r8
	cmpq	%r14, %r8		# compare i with n-2
	jle	.Lfwd_i_loop

	# ---- Backward sweep: A = f(B) ----
	movq	$1, %r8		# i = 1

.Lbwd_i_loop:
	# i is in r8
	# Compute &B[i-1], &B[i], &B[i+1], &A[i]

	# &B[i-1]: (i-1) * n * 8
	movq	%r8, %rax
	decq	%rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r13, %rax), %r10	# r10 = &B[i-1]

	# &B[i]
	movq	%r8, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r13, %rax), %rdi	# rdi = &B[i]
	leaq	(%rbx, %rax), %rcx	# rcx = &A[i]  (we write A here)

	# &B[i+1]
	movq	%r8, %rax
	incq	%rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r13, %rax), %rdx	# rdx = &B[i+1]

	# Now: r10 = &B[i-1], rdi = &B[i], rdx = &B[i+1], rcx = &A[i]
	# Loop over j = 1 to n-2

	movq	$1, %rsi		# j = 1

.Lbwd_j_loop:
	# j is in rsi
	movq	%rsi, %rax
	shlq	$3, %rax

	# Load B[i][j-1], B[i][j], B[i][j+1], B[i+1][j], B[i-1][j]
	movsd	-8(%rdi, %rax), %xmm0		# B[i][j-1]
	movsd	(%rdi, %rax), %xmm1		# B[i][j]
	movsd	8(%rdi, %rax), %xmm2		# B[i][j+1]
	movsd	(%rdx, %rax), %xmm3		# B[i+1][j]
	movsd	(%r10, %rax), %xmm4		# B[i-1][j]

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0

	mulsd	%xmm7, %xmm0

	movsd	%xmm0, (%rcx, %rax)

	addq	$1, %rsi
	cmpq	%r14, %rsi
	jle	.Lbwd_j_loop

	addq	$1, %r8
	cmpq	%r14, %r8
	jle	.Lbwd_i_loop

	# Decrement tsteps
	decq	%r11
	cmpq	$0, %r11
	jg	.Ltstep_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .rodata
	.align 8
.Lconst_0_2:
	.long	0x3F4CCCCD		# low 32 bits of 0.2 (double)
	.long	0x3FF4CCCC		# high 32 bits of 0.2 (double)
	.text
