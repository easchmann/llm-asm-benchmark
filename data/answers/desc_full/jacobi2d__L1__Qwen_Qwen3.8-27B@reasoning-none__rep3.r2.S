	.text
	.globl jacobi2d
	.p2align 4

jacobi2d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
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

	lea	-2(%r13), %rbx		# rbx = n-2 (number of interior columns)

	# rax = tsteps counter
	movq	%r12, %rax

.Ltstep:
	testq	%rax, %rax
	je	.Lfinish

	# Pass 1: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
	# i from 1 to n-2
	movq	$1, %rcx		# i = 1

.Lp1_i:
	cmpq	%rbx, %rcx
	jg	.Lp1_done

	# Compute row pointers
	# A_cur = A + i*n
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(%r14, %rax, 8), %r11		# r11 = &A[i][0]

	# A_prev = A + (i-1)*n
	decq	%rcx
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(%r14, %rax, 8), %r8		# r8 = &A[i-1][0]
	incq	%rcx

	# A_next = A + (i+1)*n
	incq	%rcx
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(%r14, %rax, 8), %r9		# r9 = &A[i+1][0]
	decq	%rcx

	# B_cur = B + i*n
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(%r15, %rax, 8), %r10		# r10 = &B[i][0]

	# j from 1 to n-2
	movq	$1, %rsi		# j = 1

.Lp1_j:
	cmpq	%rbx, %rsi
	jg	.Lp1_next_i

	# offset = j*8
	movq	%rsi, %rax
	shlq	$3, %rax

	# Load 5 values from A
	movsd	(%r11, %rax), %xmm0		# A[i][j]
	movsd	-8(%r11, %rax), %xmm1	# A[i][j-1]
	movsd	8(%r11, %rax), %xmm2		# A[i][j+1]
	movsd	(%r9, %rax), %xmm3		# A[i+1][j]
	movsd	(%r8, %rax), %xmm4		# A[i-1][j]

	# Sum them
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0

	# Multiply by 0.2
	movsd	.Lconst_0_2, %xmm1
	mulsd	%xmm1, %xmm0

	# Store to B[i][j]
	movsd	%xmm0, (%r10, %rax)

	addq	$1, %rsi
	jmp	.Lp1_j

.Lp1_next_i:
	addq	$1, %rcx
	jmp	.Lp1_i

.Lp1_done:

	# Pass 2: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
	movq	$1, %rcx		# i = 1

.Lp2_i:
	cmpq	%rbx, %rcx
	jg	.Lp2_done

	# Compute row pointers
	# B_cur = B + i*n
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(%r15, %rax, 8), %r11		# r11 = &B[i][0]

	# B_prev = B + (i-1)*n
	decq	%rcx
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(%r15, %rax, 8), %r8		# r8 = &B[i-1][0]
	incq	%rcx

	# B_next = B + (i+1)*n
	incq	%rcx
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(%r15, %rax, 8), %r9		# r9 = &B[i+1][0]
	decq	%rcx

	# A_cur = A + i*n
	movq	%rcx, %rax
	imulq	%r13, %rax
	leaq	(%r14, %rax, 8), %r10		# r10 = &A[i][0]

	# j from 1 to n-2
	movq	$1, %rsi		# j = 1

.Lp2_j:
	cmpq	%rbx, %rsi
	jg	.Lp2_next_i

	# offset = j*8
	movq	%rsi, %rax
	shlq	$3, %rax

	# Load 5 values from B
	movsd	(%r11, %rax), %xmm0		# B[i][j]
	movsd	-8(%r11, %rax), %xmm1	# B[i][j-1]
	movsd	8(%r11, %rax), %xmm2		# B[i][j+1]
	movsd	(%r9, %rax), %xmm3		# B[i+1][j]
	movsd	(%r8, %rax), %xmm4		# B[i-1][j]

	# Sum them
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0

	# Multiply by 0.2
	movsd	.Lconst_0_2, %xmm1
	mulsd	%xmm1, %xmm0

	# Store to A[i][j]
	movsd	%xmm0, (%r10, %rax)

	addq	$1, %rsi
	jmp	.Lp2_j

.Lp2_next_i:
	addq	$1, %rcx
	jmp	.Lp2_i

.Lp2_done:

	# Decrement tsteps counter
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
