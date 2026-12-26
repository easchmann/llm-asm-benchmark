	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments
	movq	%rdi, %r8		# n
	movsd	%xmm0, %xmm8	# alpha
	movsd	%xmm1, %xmm9	# beta
	movq	%rdx, %r9		# A
	movq	%rcx, %r10		# B
	movq	%r8, %r11		# save n
	movq	%r8, %r12		# save n again for loop count
	movq	%r8, %r13		# save n for indexing
	movq	%r8, %r14		# another copy
	movq	%r8, %r15		# another copy

	# Use stack for n and pointers, if needed
	# n is in %r8, alpha in xmm8, beta in xmm9
	
	# One-time broadcast alpha and beta
	vbroadcastsd	%xmm8, %ymm10		# ymm10 = alpha repeated
	vbroadcastsd	%xmm9, %ymm11		# ymm11 = beta repeated

	# Zero out accumulators for future use
	vxorpd	%ymm12, %ymm12, %ymm12	# zero

	# Outer loop over i
	xorq	%rbx, %rbx		# i = 0
.Louter:
	cmpq	%r8, %rbx
	jge	.Ldone

	# zero tmp[i] and y[i] (scalar)
	# tmp address: %rdx + i*8, but careful: need to recompute pointer
	# We'll use %r9 for tmp, %r10 for y, %r11 for A, %r12 for B, %r13 for x
	# Actually, we saved: 
	#   r9 = A, r10 = B, r11 = n (original)
	# We haven't saved tmp, x, y correctly. Let's fix:
	# Original: rdi=n, xmm0=alpha, xmm1=beta, rdx=A, rcx=B, r8=tmp, r9=x, r10=y
	# But we clobbered r8-r15. We need to save original args.
	# Let's redo prologue save arguments into stack memory instead.

	# -- Redo prologue (simpler, robust) --
	# The previous wasn't correct. Let's restart properly.
	# We'll push and allocate stack space for locals.

	# Actually, let's just write a clean version:

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$40, %rsp		# local storage

	# Save arguments to stack
	movq	%rdi, -8(%rbp)		# n
	movsd	%xmm0, -16(%rbp)	# alpha
	movsd	%xmm1, -24(%rbp)	# beta
	movq	%rdx, -32(%rbp)		# A
	movq	%rcx, -40(%rbp)		# B
	movq	%r8, -48(%rbp)		# tmp
	movq	%r9, -56(%rbp)		# x
	movq	%r10, -64(%rbp)		# y

	# Restore n and pointers
	movq	-8(%rbp), %r8		# n
	movq	-32(%rbp), %r9		# A
	movq	-40(%rbp), %r10		# B
	movq	-48(%rbp), %r11		# tmp
	movq	-56(%rbp), %r12		# x
	movq	-64(%rbp), %r13		# y

	# Broadcast alpha and beta
	vmovsd	-16(%rbp), %xmm0
	vmovsd	-24(%rbp), %xmm1
	vbroadcastsd	%xmm0, %ymm10
	vbroadcastsd	%xmm1, %ymm11

	# Main loop i
	xorl	%ebx, %ebx		# i = 0
.Louter:
	cmpl	%r8d, %ebx
	jge	.Ldone

	# i as 64-bit for indexing
	movq	%rbx, %r14

	# zero tmp[i] and y[i]
	movq	%r14, %rax
	imulq	$8, %rax
	addq	%r11, %rax		# &tmp[i]
	movq	$0, (%rax)
	movq	%r14, %rax
	imulq	$8, %rax
	addq	%r13, %rax		# &y[i]
	movq	$0, (%rax)

	# Initialize accumulators (double) in ymm12, ymm13
	vxorpd	%ymm12, %ymm12, %ymm12	# tmp_acc = 0.0
	vxorpd	%ymm13, %ymm13, %ymm13	# y_acc = 0.0

	# inner loop j
	xorl	%r15d, %r15d		# j = 0
.Linner:
	cmpl	%r8d, %r15d
	jge	.Linner_done

	# compute index (i*n + j)
	movq	%r14, %rax
	imulq	%r8, %rax
	addq	%r15, %rax		# index

	# load A[i,j] and B[i,j]
	movq	%r9, %rcx
	movq	%r10, %rdx
	imulq	$8, %rax, %rsi
	addq	%rsi, %rcx		# &A[index]
	addq	%rsi, %rdx		# &B[index]
	vmovsd	(%rcx), %xmm0		# A[i,j]
	vmovsd	(%rdx), %xmm1		# B[i,j]

	# load x[j]
	movq	%r12, %rdi
	movq	%r15, %rax
	imulq	$8, %rax
	addq	%rax, %rdi
	vmovsd	(%rdi), %xmm2		# x[j]

	# tmp_acc += A[i,j]*x[j]
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm12, %xmm12

	# y_acc += B[i,j]*x[j]
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm13, %xmm13

	# increment j
	incq	%r15
	jmp	.Linner

.Linner_done:
	# y[i] = alpha*tmp_acc + beta*y_acc
	vmulsd	%xmm10, %xmm12, %xmm0
	vmulsd	%xmm11, %xmm13, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# store to y[i]
	movq	%r14, %rax
	imulq	$8, %rax
	addq	%r13, %rax
	vmovsd	%xmm0, (%rax)

	# increment i
	incq	%rbx
	jmp	.Louter

.Ldone:
	# Epilogue
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gesummv, .-gesummv
