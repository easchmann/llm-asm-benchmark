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

	# Prologue: stack is 8-aligned after 6 pushes (8 ret + 48 pushes = 56)
	# Alloca 32 bytes to keep 32-byte alignment for AVX use
	subq	$8, %rsp
	andq	$-32, %rsp

	# Spill scalars/doubles into aligned space
	movq	%rdi, (%rsp)		# n
	movsd	%xmm0, 16(%rsp)		# alpha
	movsd	%xmm1, 24(%rsp)		# beta

	# Assign callee-saved regs:
	# r12 = n
	# r13 = A
	# r14 = B
	# r15 = tmp
	# rbx = x
	movq	%rdi, %r12
	movq	%rcx, %r13		# A
	movq	%r8,  %r14		# B
	movq	%r9,  %r15		# tmp
	movq	8(%rbp), %rbx		# x  (first stack arg)

	# y is the second stack arg; store it right after x in our local space
	movq	16(%rbp), %rax		# y
	movq	%rax, 8(%rsp)		# save y

	# Loop over i = 0..n-1
	xorq	%r10, %r10

.outer_loop:
	cmpq	%r12, %r10
	jge	.outer_loop_end

	# Compute row pointers for A and B
	movq	%r10, %rax
	imulq	%r12, %rax		# rax = i*n
	leaq	(%r13, %rax, 8), %rsi	# rsi = &A[i,0]
	leaq	(%r14, %rax, 8), %rdx	# rdx = &B[i,0]

	# -------- pass 1: dot(A[i,:], x) --------
	xorpd	%xmm0, %xmm0
	movq	%rsi, %rdi
	movq	%rbx, %r8
	movq	%r12, %rax

.inner_a:
	movsd	(%rdi), %xmm2
	mulsd	(%r8), %xmm2
	addsd	%xmm2, %xmm0
	addq	$8, %rdi
	addq	$8, %r8
	decq	%rax
	jnz	.inner_a

	movsd	%xmm0, (%r15, %r10, 8)	# tmp[i] = dot(A[i,:], x)

	# -------- pass 2: dot(B[i,:], x) --------
	xorpd	%xmm1, %xmm1
	movq	%rdx, %rdi
	movq	%rbx, %r8
	movq	%r12, %rax

.inner_b:
	movsd	(%rdi), %xmm3
	mulsd	(%r8), %xmm3
	addsd	%xmm3, %xmm1
	addq	$8, %rdi
	addq	$8, %r8
	decq	%rax
	jnz	.inner_b

	# y[i] = alpha * tmp[i] + beta * accB
	movsd	16(%rsp), %xmm2		# alpha
	mulsd	(%r15, %r10, 8), %xmm2	# alpha * tmp[i]
	movsd	24(%rsp), %xmm5		# beta
	mulsd	%xmm1, %xmm5		# beta * accB
	addsd	%xmm5, %xmm2		# sum

	movq	8(%rsp), %rax		# y
	movsd	%xmm2, (%rax, %r10, 8)	# y[i] = sum

	incq	%r10
	jmp	.outer_loop

.outer_loop_end:

	# Restore stack to pre-alignment state using rbp frame
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gesummv, .-gesummv
