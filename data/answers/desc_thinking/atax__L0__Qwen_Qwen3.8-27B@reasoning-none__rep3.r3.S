	.text
	.globl	atax
	.type	atax, @function

atax:
	# System V ABI x86-64:
	# %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp

	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	pushq	%r11

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = x
	movq	%r8, %rbx		# rbx = y
	movq	%r9, %r11		# r11 = tmp

	# Zero y[0..n-1]
	xorpd	%xmm0, %xmm0		# xmm0 = 0.0
	movq	%r13, %rax		# rax = n
	cmpq	$0, %rax
	jle	.Lzero_y_done

.Lzero_y_loop:
	movsd	%xmm0, -8(%rbx, %rax)	# y[rax-1] = 0.0
	decq	%rax
	jnz	.Lzero_y_loop

.Lzero_y_done:
	# Outer loop: i = 0 to m-1
	movq	$0, %r10		# r10 = i

.Li_loop:
	cmpq	%r12, %r10
	jge	.Li_done

	# Compute row pointer: &A[i*n]
	movq	%r10, %rax
	imulq	%r13, %rax		# rax = i * n
	salq	$3, %rax		# rax = i * n * 8
	leaq	(%r14, %rax), %rax	# rax = &A[i*n]

	# Inner loop 1: compute dot product tmp[i] = sum_j A[i*n+j] * x[j]
	xorpd	%xmm0, %xmm0		# accumulator = 0.0
	movq	$0, %rcx		# rcx = j = 0

.Lj_loop1:
	cmpq	%r13, %rcx
	jge	.Lj_loop1_done

	movsd	(%rax, %rcx, 8), %xmm1	# xmm1 = A[i*n+j]
	movsd	(%r15, %rcx, 8), %xmm2	# xmm2 = x[j]
	mulsd	%xmm2, %xmm1		# xmm1 = A[i*n+j] * x[j]
	addsd	%xmm1, %xmm0		# xmm0 += A[i*n+j] * x[j]

	incq	%rcx
	jmp	.Lj_loop1

.Lj_loop1_done:
	# Store tmp[i]
	movsd	%xmm0, (%r11, %r10, 8)

	# Inner loop 2: y[j] += A[i*n+j] * tmp[i]
	movsd	(%r11, %r10, 8), %xmm1	# xmm1 = tmp[i]
	movq	$0, %rcx		# rcx = j = 0

.Lj_loop2:
	cmpq	%r13, %rcx
	jge	.Lj_loop2_done

	movsd	(%rax, %rcx, 8), %xmm2	# xmm2 = A[i*n+j]
	mulsd	%xmm1, %xmm2		# xmm2 = A[i*n+j] * tmp[i]
	movsd	(%rbx, %rcx, 8), %xmm3	# xmm3 = y[j]
	addsd	%xmm2, %xmm3		# xmm3 += A[i*n+j] * tmp[i]
	movsd	%xmm3, (%rbx, %rcx, 8)	# y[j] = xmm3

	incq	%rcx
	jmp	.Lj_loop2

.Lj_loop2_done:
	incq	%r10
	jmp	.Li_loop

.Li_done:
	popq	%r11
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	atax, .-atax
