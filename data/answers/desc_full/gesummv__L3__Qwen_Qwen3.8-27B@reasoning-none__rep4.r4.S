	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# SysV calling convention:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = B
	# rcx = tmp
	# r8  = x
	# r9  = y

	# Save callee-saved registers we will use
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save inputs to callee-saved registers
	movq	%rdi, %r12    # r12 = n
	movsd	%xmm0, -8(%rsp)   # save alpha
	movsd	%xmm1, -16(%rsp)  # save beta
	movq	%rsi, %r13    # r13 = A
	movq	%rdx, %r14    # r14 = B
	movq	%rcx, %r15    # r15 = tmp
	movq	%r8, %r11     # r11 = x (r11 is caller-saved but we save it on stack to be safe)
	movq	%r9, %r10     # r10 = y (r10 is caller-saved)

	# Save r11 and r10
	pushq	%r11
	pushq	%r10

	# Check if n <= 0, just return
	cmpq	$0, %r12
	jle	.Ldone

	# Load alpha and beta into xmm2, xmm3
	movsd	-8(%rsp), %xmm2    # xmm2 = alpha
	movsd	-16(%rsp), %xmm3   # xmm3 = beta

	# First pass: tmp[i] = dot(A[i], x) for i in 0..n-1
	movq	$0, %rax          # i = 0
.Louter1:
	cmpq	%r12, %rax
	jge	.Louter1_done

	# Compute row pointer for A[i]: &A[i*n + 0]
	movq	%r12, %r8
	imulq	%rax, %r8        # r8 = i * n
	leaq	(%r13,%r8,8), %r8  # r8 = &A[i][0]

	# Dot product: acc = 0
	pxor	%xmm1, %xmm1     # xmm1 = 0 (accumulator)
	movq	$0, %rbx          # j = 0
.Ldot1:
	cmpq	%r12, %rbx
	jge	.Ldot1_done
	movsd	(%r8,%rbx,8), %xmm0
	mulsd	(%r11,%rbx,8), %xmm0
	addsd	%xmm0, %xmm1
	incq	%rbx
	jmp	.Ldot1
.Ldot1_done:

	# Store to tmp[i]
	leaq	(%r15,%rax,8), %r8
	movsd	%xmm1, (%r8)

	incq	%rax
	jmp	.Louter1
.Louter1_done:

	# Second pass: y[i] = alpha * tmp[i] + beta * dot(B[i], x)
	movq	$0, %rax          # i = 0
.Louter2:
	cmpq	%r12, %rax
	jge	.Louter2_done

	# Compute row pointer for B[i]: &B[i*n + 0]
	movq	%r12, %r8
	imulq	%rax, %r8        # r8 = i * n
	leaq	(%r14,%r8,8), %r8  # r8 = &B[i][0]

	# Dot product: acc = 0
	pxor	%xmm1, %xmm1     # xmm1 = 0 (accumulator)
	movq	$0, %rbx          # j = 0
.Ldot2:
	cmpq	%r12, %rbx
	jge	.Ldot2_done
	movsd	(%r8,%rbx,8), %xmm0
	mulsd	(%r11,%rbx,8), %xmm0
	addsd	%xmm0, %xmm1
	incq	%rbx
	jmp	.Ldot2
.Ldot2_done:

	# y[i] = alpha * tmp[i] + beta * dot(B[i], x)
	leaq	(%r15,%rax,8), %r8
	movsd	(%r8), %xmm4        # xmm4 = tmp[i]
	mulsd	%xmm2, %xmm4        # xmm4 = alpha * tmp[i]
	mulsd	%xmm3, %xmm1        # xmm1 = beta * dot(B[i], x)
	addsd	%xmm4, %xmm1        # xmm1 = result

	# Store to y[i]
	leaq	(%r10,%rax,8), %r8
	movsd	%xmm1, (%r8)

	incq	%rax
	jmp	.Louter2
.Louter2_done:

.Ldone:
	popq	%r10
	popq	%r11
	addq	$16, %rsp       # pop alpha and beta
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
