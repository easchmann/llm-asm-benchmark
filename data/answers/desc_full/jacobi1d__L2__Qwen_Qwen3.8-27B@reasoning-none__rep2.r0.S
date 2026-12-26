	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
	# Return via %rcx (callee-saved), %r11, %r12, %r13, %r14, %r15, %rbx

	# Save callee-saved
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

.Lstep_outer:
	cmpq	$0, %r12
	je	.Lall_done

	# tsteps > 0, do one full step (two passes)

	# Compute n-2 (number of interior elements)
	leaq	-2(%r13), %rbx		# rbx = n-2

	# Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2
	# We iterate i from 1 to n-2
	movq	$1, %r11			# i = 1
	cmpq	%rbx, %r11			# if i > n-2, skip pass 1
	jg	.Lpass1_done

.Lpass1_loop:
	# i is in %r11
	# A[i-1], A[i], A[i+1]
	# A + (i-1)*8, A + i*8, A + (i+1)*8
	leaq	(%r14,%r11,8), %rax	# rax = A + i*8
	# A[i-1] is at rax - 8
	# A[i] is at rax
	# A[i+1] is at rax + 8

	movsd	-8(%rax), %xmm0		# A[i-1]
	movsd	(%rax), %xmm1		# A[i]
	movsd	8(%rax), %xmm2		# A[i+1]

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0

	# divide by 3.0: multiply by 1/3
	# 1.0/3.0 = 0x3FD5555555555555
	movsd	.Lone_third(%rip), %xmm1
	mulsd	%xmm1, %xmm0

	# Store to B[i]
	leaq	(%r15,%r11,8), %rax
	movsd	%xmm0, (%rax)

	incq	%r11
	cmpq	%rbx, %r11
	jle	.Lpass1_loop

.Lpass1_done:

	# Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2
	movq	$1, %r11
	cmpq	%rbx, %r11
	jg	.Lpass2_done

.Lpass2_loop:
	leaq	(%r15,%r11,8), %rax	# B + i*8
	# B[i-1] at rax-8, B[i] at rax, B[i+1] at rax+8
	movsd	-8(%rax), %xmm0
	movsd	(%rax), %xmm1
	movsd	8(%rax), %xmm2

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0

	movsd	.Lone_third(%rip), %xmm1
	mulsd	%xmm1, %xmm0

	leaq	(%r14,%r11,8), %rax
	movsd	%xmm0, (%rax)

	incq	%r11
	cmpq	%rbx, %r11
	jle	.Lpass2_loop

.Lpass2_done:

	decq	%r12
	jmp	.Lstep_outer

.Lall_done:
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align 8
.Lone_third:
	.quad	0x3FD5555555555555	# 1.0/3.0 in double precision
	.size	.Lone_third, 8
