	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	# SysV calling convention:
	# Integer args: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
	# Float args:   xmm0=alpha, xmm1=beta

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save all inputs to callee-saved registers and safe locations
	movq	%rdi, %r12    # r12 = n
	movq	%rsi, %r13    # r13 = A
	movq	%rdx, %r14    # r14 = B
	movq	%rcx, %r15    # r15 = tmp
	movq	%r8,  %r11    # r11 = x  (temporarily, will save to r11)
	movq	%r9,  %r10    # r10 = y

	# Copy alpha and beta to xmm2, xmm3
	movsd	%xmm0, %xmm2   # xmm2 = alpha
	movsd	%xmm1, %xmm3   # xmm3 = beta

	# Check n
	cmpq	$0, %r12
	jle	.Ldone

	# First pass: tmp[i] = dot(A[i], x) for i in 0..n-1
	movq	$0, %r12          # We need n for loop, but we saved it. Let's use a different register.
	# Let me use rcx for loop counter i, and save n elsewhere.
	# Actually, let's restructure.
	
	# I'll use: rax for i, rbx for j
	movq	$0, %rax          # i = 0
.Louter1:
	cmpq	%r12, %rax
	jge	.Louter1_done

	# Compute row pointer for A[i]: &A[i*n + 0]
	movq	%r12, %r8
	imulq	%rax, %r8        # r8 = i * n
	leaq	(%r13,%r8,8), %r8  # r8 = &A[i][0]

	# Dot product
	pxor	%xmm1, %xmm1     # accumulator
	movq	$0, %rbx          # j = 0
.Ldot1:
	cmpq	%r12, %rbx
	jge	.Ldot1_done
	movsd	(%r8,%rbx,8), %xmm0
	mulsd	(%r11,%rbx,8), %xmm0   # r11 = x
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

	# Dot product
	pxor	%xmm1, %xmm1     # accumulator
	movq	$0, %rbx          # j = 0
.Ldot2:
	cmpq	%r12, %rbx
	jge	.Ldot2_done
	movsd	(%r8,%rbx,8), %xmm0
	mulsd	(%r11,%rbx,8), %xmm0   # r11 = x
	addsd	%xmm0, %xmm1
	incq	%rbx
	jmp	.Ldot2
.Ldot2_done:

	# y[i] = alpha * tmp[i] + beta * dot(B[i], x)
	leaq	(%r15,%rax,8), %r8
	movsd	(%r8), %xmm4        # xmm4 = tmp[i]
	mulsd	%xmm2, %xmm4        # xmm4 = alpha * tmp[i]  (xmm2=alpha)
	mulsd	%xmm3, %xmm1        # xmm1 = beta * dot(B[i],x) (xmm3=beta)
	addsd	%xmm4, %xmm1        # xmm1 = result

	# Store to y[i]
	leaq	(%r10,%rax,8), %r8   # r10 = y
	movsd	%xmm1, (%r8)

	incq	%rax
	jmp	.Louter2
.Louter2_done:

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
