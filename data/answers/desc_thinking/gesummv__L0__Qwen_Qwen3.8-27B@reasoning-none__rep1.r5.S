	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Save alpha and beta
	movapd	%xmm0, %xmm6
	movapd	%xmm1, %xmm7

	movq	%rdi, %r12		# r12 = n
	movq	%rcx, %r13		# r13 = A
	movq	%r8,  %r14		# r14 = B
	movq	%r9,  %r15		# r15 = tmp

	# At function entry (before any push):
	#   [rsp+0] = x
	#   [rsp+8] = y
	#
	# After push %rbp: rsp -= 8
	# After 7 more pushes: rsp -= 56
	# Total offset from original rsp: 64
	#
	# So x is at [rbp + 8 + 64] = [rbp + 72]
	# And y is at [rbp + 16 + 64] = [rbp + 80]

	movq	72(%rbp), %r10		# r10 = x
	movq	80(%rbp), %r11		# r11 = y

	movq	$0, %rcx
.Louter:
	cmpq	%r12, %rcx
	jge	.Ldone

	# rax = i * n
	movq	%rcx, %rax
	imulq	%r12, %rax

	# Zero tmp[i] and y[i]
	xorpd	%xmm2, %xmm2
	movsd	%xmm2, 0(%r15, %rcx, 8)
	movsd	%xmm2, 0(%r11, %rcx, 8)

	# Accumulators
	# xmm0 = 0.0 (tmp[i] accumulator)
	# xmm1 = 0.0 (y[i] accumulator)
	# We already zeroed them, so:
	movsd	0(%r15, %rcx, 8), %xmm0	# xmm0 = 0.0
	movsd	0(%r11, %rcx, 8), %xmm1	# xmm1 = 0.0

	movq	$0, %rdx
.Linner:
	cmpq	%r12, %rdx
	jge	.Linner_done

	# idx = i*n + j
	movq	%rax, %r8
	addq	%rdx, %r8

	# Load A[i*n+j], B[i*n+j], x[j]
	movsd	(%r13, %r8, 8), %xmm2		# A[i*n+j]
	movsd	(%r14, %r8, 8), %xmm3		# B[i*n+j]
	movsd	(%r10, %rdx, 8), %xmm4		# x[j]

	# tmp[i] += A[i*n+j] * x[j]
	mulsd	%xmm4, %xmm2
	addsd	%xmm2, %xmm0

	# y[i] += B[i*n+j] * x[j]
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm1

	incq	%rdx
	jmp	.Linner

.Linner_done:
	# y[i] = alpha * tmp[i] + beta * y[i]
	# xmm0 = tmp[i], xmm1 = y[i] (intermediate)
	movapd	%xmm0, %xmm2			# save tmp[i]
	mulsd	%xmm6, %xmm0			# xmm0 = alpha * tmp[i]
	mulsd	%xmm7, %xmm1			# xmm1 = beta * y[i]
	addsd	%xmm1, %xmm0			# xmm0 = alpha*tmp + beta*y

	movsd	%xmm2, 0(%r15, %rcx, 8)	# store tmp[i]
	movsd	%xmm0, 0(%r11, %rcx, 8)	# store y[i]

	incq	%rcx
	jmp	.Louter

.Ldone:
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gesummv, .-gesummv
	.section .note.GNU-stack,"",@progbits
