	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# Prologue: save callee-saved registers
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments in registers we can keep (non-volatile)
	# rdi = n, xmm0 = alpha, xmm1 = beta, rdx = A, rcx = B, r8 = tmp, r9 = x, r10 = y
	movq	%rdi, %r11		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# B
	movq	%r8,  %r14		# tmp
	movq	%r9,  %r15		# x
	movq	%r10, %rbx		# y

	# Broadcast alpha and beta into ymm10, ymm11
	vbroadcastsd	%xmm0, %ymm10
	vbroadcastsd	%xmm1, %ymm11

	# i = 0
	xorq	%rbp, %rbp		# i (use rbp as loop counter)

.Louter:
	cmpq	%r11, %rbp
	jge	.Ldone

	# zero tmp[i] and y[i]
	imulq	$8, %rbp, %rax
	addq	%r14, %rax		# &tmp[i]
	movq	$0, (%rax)
	movq	%rbp, %rax
	imulq	$8, %rax
	addq	%rbx, %rax		# &y[i]
	movq	$0, (%rax)

	# zero accumulators
	vxorpd	%ymm12, %ymm12, %ymm12	# tmp_acc
	vxorpd	%ymm13, %ymm13, %ymm13	# y_acc

	# j = 0
	xorq	%rcx, %rcx		# j

.Linner:
	cmpq	%r11, %rcx
	jge	.Linner_done

	# index = i*n + j
	movq	%rbp, %rax
	imulq	%r11, %rax
	addq	%rcx, %rax

	# load A[index] and B[index]
	movq	%r12, %rdx
	movq	%r13, %rsi
	imulq	$8, %rax, %rdi
	addq	%rdi, %rdx		# &A[index]
	addq	%rdi, %rsi		# &B[index]
	vmovsd	(%rdx), %xmm0		# A[i,j]
	vmovsd	(%rsi), %xmm1		# B[i,j]

	# load x[j]
	movq	%r15, %rdx
	movq	%rcx, %rax
	imulq	$8, %rax
	addq	%rax, %rdx
	vmovsd	(%rdx), %xmm2		# x[j]

	# tmp_acc += A[i,j]*x[j]
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm12, %xmm12

	# y_acc += B[i,j]*x[j]
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm13, %xmm13

	incq	%rcx
	jmp	.Linner

.Linner_done:
	# y[i] = alpha*tmp_acc + beta*y_acc
	vmulsd	%xmm10, %xmm12, %xmm0
	vmulsd	%xmm11, %xmm13, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# store to y[i]
	movq	%rbp, %rax
	imulq	$8, %rax
	addq	%rbx, %rax
	vmovsd	%xmm0, (%rax)

	incq	%rbp
	jmp	.Louter

.Ldone:
	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gesummv, .-gesummv
