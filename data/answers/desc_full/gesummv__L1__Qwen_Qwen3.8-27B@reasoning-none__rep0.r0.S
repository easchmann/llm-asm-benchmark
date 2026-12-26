	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# System V AMD64 ABI arguments:
	# rdi  = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi  = A
	# rdx  = B
	# rcx  = tmp
	# r8   = x
	# r9   = y

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14        # r14 = n
	movq	%rsi, %r12        # r12 = A
	movq	%rdx, %r13        # r13 = B
	movq	%rcx, %rbx        # rbx = tmp
	movq	%r8,  %r15        # r15 = x
	movq	%r9,  %r10        # Wait, r10 is not callee-saved. Let me use r11.
	movq	%r9,  %r11        # r11 = y

	movsd	%xmm0, %xmm10    # xmm10 = alpha
	movsd	%xmm1, %xmm11    # xmm11 = beta

	cmpq	$0, %r14
	jle	.Lfinish

	movq	$0, %rax          # rax = i

.Louter:
	cmpq	%r14, %rax
	je	.Lfinish

	# Compute row offset: i * n * 8
	movq	%rax, %rdx        # rdx = i
	imulq	%r14, %rdx       # rdx = i * n
	salq	$3, %rdx          # rdx = i * n * 8

	# Clear accumulators
	pxor	%xmm0, %xmm0     # xmm0 = 0.0 (accumulator for A*x)
	pxor	%xmm2, %xmm2     # xmm2 = 0.0 (accumulator for B*x)

	movq	$0, %rcx          # rcx = j

.Linner:
	cmpq	%r14, %rcx
	je	.Linner_done

	# j offset
	movq	%rcx, %r8
	salq	$3, %r8           # r8 = j * 8

	# x[j]
	movsd	(%r15, %r8, 1), %xmm4

	# Full offset for A[i][j] and B[i][j]: rdx + r8
	movq	%rdx, %r9
	addq	%r8, %r9          # r9 = i*n*8 + j*8

	# A[i][j] * x[j]
	movsd	(%r12, %r9, 1), %xmm5
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm0

	# B[i][j] * x[j]
	movsd	(%r13, %r9, 1), %xmm5
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm2

	addq	$1, %rcx
	jmp	.Linner

.Linner_done:
	# xmm0 = sum A[i][j]*x[j]
	# xmm2 = sum B[i][j]*x[j]

	# Store tmp[i]
	# tmp[i] at rbx + i*8
	movq	%rax, %r8
	salq	$3, %r8           # r8 = i * 8
	movsd	%xmm0, (%rbx, %r8, 1)

	# y[i] = alpha * xmm0 + beta * xmm2
	movsd	%xmm0, %xmm3
	mulsd	%xmm10, %xmm3     # xmm3 = alpha * tmp[i]

	movsd	%xmm2, %xmm4
	mulsd	%xmm11, %xmm4     # xmm4 = beta * sum_Bx

	addsd	%xmm4, %xmm3      # xmm3 = alpha*tmp + beta*sum_Bx

	movsd	%xmm3, (%r11, %r8, 1)  # y[i] = xmm3

	addq	$1, %rax
	jmp	.Louter

.Lfinish:
	popl	%r11
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	ret

	.size	gesummv, .-gesummv
	.section .note.GNU-stack,"",@progbits
