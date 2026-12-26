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
	# stack is currently 8-aligned; 6 pushes (48) + retaddr (8) = 56 offset from align
	# make it 32-byte aligned for AVX use
	subq	$8, %rsp
	andq	$-32, %rsp

	# spilled args after alignment: need 5*8 -> use 32 bytes ok
	# 0(%rsp)=n, 8(%rsp)=alpha, 16(%rsp)=beta, 24(%rsp)=y
	movq	%rdi, (%rsp)		# n
	movsd	%xmm0, 8(%rsp)		# alpha
	movsd	%xmm1, 16(%rsp)		# beta
	movq	%r9, 24(%rsp)		# y

	# register assignment:
	# r12 = n
	# r13 = A
	# r14 = B
	# r15 = tmp
	# rbx = x
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8,  %rbx

	# i = r10 = 0
	xorq	%r10, %r10

.outer_loop:
	cmpq	%r12, %r10
	jge	.outer_loop_end

	# compute ptrA = A + i*n
	movq	%r10, %rax
	imulq	%r12, %rax		# rax = i*n
	leaq	(%r13, %rax, 8), %rsi	# rsi = &A[i,0]

	# compute ptrB = B + i*n
	leaq	(%r14, %rax, 8), %rdx	# rdx = &B[i,0]

	# -------- pass 1: dot with A[i,:] into xmm0 --------
	xorpd	%xmm0, %xmm0
	movq	%rsi, %rdi		# rcursor = ptrA
	movq	%rbx, %r8		# xcursor = x
	movq	%r12, %rax		# cnt = n

.inner_a:
	movsd	(%rdi), %xmm2
	mulsd	(%r8), %xmm2
	addsd	%xmm2, %xmm0
	addq	$8, %rdi
	addq	$8, %r8
	decq	%rax
	jnz	.inner_a

	movsd	%xmm0, (%r15, %r10, 8)	# tmp[i] = dot(A[i,:], x)

	# -------- pass 2: dot with B[i,:] into xmm1 --------
	xorpd	%xmm1, %xmm1
	movq	%rdx, %rdi		# rcursor = ptrB
	movq	%rbx, %r8		# xcursor = x
	movq	%r12, %rax		# cnt = n

.inner_b:
	movsd	(%rdi), %xmm3
	mulsd	(%r8), %xmm3
	addsd	%xmm3, %xmm1
	addq	$8, %rdi
	addq	$8, %r8
	decq	%rax
	jnz	.inner_b

	# y[i] = alpha * tmp[i] + beta * accB
	movsd	8(%rsp), %xmm2		# alpha
	movsd	(%r15, %r10, 8), %xmm4	# tmp[i]
	mulsd	%xmm4, %xmm2		# alpha * tmp[i]
	movsd	16(%rsp), %xmm5		# beta
	mulsd	%xmm1, %xmm5		# beta * accB
	addsd	%xmm5, %xmm2		# sum

	movq	24(%rsp), %rax		# y
	movsd	%xmm2, (%rax, %r10, 8)	# y[i] = sum

	incq	%r10
	jmp	.outer_loop

.outer_loop_end:

	# restore stack to pre-alignment state using rbp frame
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gesummv, .-gesummv
