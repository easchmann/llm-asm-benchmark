	.text
	.globl jacobi2d
	.p2align 4

jacobi2d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$32, %rsp

	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	cmpq	$3, %r13
	jl	.Lfinish

	lea	-2(%r13), %rbx		# rbx = n-2

	movq	%r12, %rax		# rax = tsteps counter

.Ltstep:
	testq	%rax, %rax
	je	.Lfinish

	# Pass 1: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
	movq	$1, %rcx		# i = 1

.Lp1_i:
	cmpq	%rbx, %rcx
	jg	.Lp1_done

	# rdx = &A[i][0]
	movq	%r13, %rax
	imulq	%rcx, %rax
	leaq	(%r14, %rax, 8), %rdx	# rdx = A + i*n

	# r8 = &A[i-1][0]
	movq	%r13, %rax
	decq	%rcx
	imulq	%rcx, %rax
	leaq	(%r14, %rax, 8), %r8	# r8 = A + (i-1)*n
	incq	%rcx

	# r9 = &A[i+1][0]
	movq	%r13, %rax
	incq	%rcx
	imulq	%rcx, %rax
	leaq	(%r14, %rax, 8), %r9	# r9 = A + (i+1)*n
	decq	%rcx

	# r10 = &B[i][0]
	movq	%r13, %rax
	imulq	%rcx, %rax
	leaq	(%r15, %rax, 8), %r10	# r10 = B + i*n

	# j loop: j from 1 to n-2
	movq	$1, %rdx		# Wait, rdx is already used. Let me use %rsi for j? No, rsi is caller-saved so I can use it.
	movq	$1, %rsi		# j = 1

.Lp1_j:
	cmpq	%rbx, %rsi
	jg	.Lp1_next_i

	# Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
	# rdx = &A[i][0], so A[i][j] is at rdx + j*8
	movq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%rdx, %rax), %rax	# &A[i][j]

	movsd	0*(%rax), %xmm0		# A[i][j]
	movsd	-8(%rax), %xmm1		# A[i][j-1]
	movsd	8(%rax), %xmm2		# A[i][j+1]

	# A[i+1][j] at r9 + j*8
	movq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%r9, %rax), %rax
	movsd	0*(%rax), %xmm3		# A[i+1][j]

	# A[i-1][j] at r8 + j*8
	movq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%r8, %rax), %rax
	movsd	0*(%rax), %xmm4		# A[i-1][j]

	# Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0

	# Multiply by 0.2
	movsd	.Lconst_0_2, %xmm1
	mulsd	%xmm1, %xmm0

	# Store to B[i][j] at r10 + j*8
	movq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%r10, %rax), %rax
	movsd	%xmm0, 0*(%rax)

	inclq	%rsi
	jmp	.Lp1_j

.Lp1_next_i:
	inclq	%rcx
	jmp	.Lp1_i

.Lp1_done:

	# Pass 2: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
	movq	$1, %rcx		# i = 1

.Lp2_i:
	cmpq	%rbx, %rcx
	jg	.Lp2_done

	# rdx = &B[i][0]
	movq	%r13, %rax
	imulq	%rcx, %rax
	leaq	(%r15, %rax, 8), %rdx	# rdx = B + i*n

	# r8 = &B[i-1][0]
	movq	%r13, %rax
	decq	%rcx
	imulq	%rcx, %rax
	leaq	(%r15, %rax, 8), %r8	# r8 = B + (i-1)*n
	incq	%rcx

	# r9 = &B[i+1][0]
	movq	%r13, %rax
	incq	%rcx
	imulq	%rcx, %rax
	leaq	(%r15, %rax, 8), %r9	# r9 = B + (i+1)*n
	decq	%rcx

	# r10 = &A[i][0]
	movq	%r13, %rax
	imulq	%rcx, %rax
	leaq	(%r14, %rax, 8), %r10	# r10 = A + i*n

	# j loop
	movq	$1, %rsi

.Lp2_j:
	cmpq	%rbx, %rsi
	jg	.Lp2_next_i

	movq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%rdx, %rax), %rax	# &B[i][j]

	movsd	0*(%rax), %xmm0
	movsd	-8(%rax), %xmm1
	movsd	8(%rax), %xmm2

	movq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%r9, %rax), %rax
	movsd	0*(%rax), %xmm3

	movq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%r8, %rax), %rax
	movsd	0*(%rax), %xmm4

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0

	movsd	.Lconst_0_2, %xmm1
	mulsd	%xmm1, %xmm0

	movq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%r10, %rax), %rax
	movsd	%xmm0, 0*(%rax)

	inclq	%rsi
	jmp	.Lp2_j

.Lp2_next_i:
	inclq	%rcx
	jmp	.Lp2_i

.Lp2_done:

	# Decrement tsteps
	decq	%rax
	jmp	.Ltstep

.Lfinish:
	addq	$32, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
	.p2align 3
	.Lconst_0_2:
		.quad	0x3FC999999999999A

	.text
