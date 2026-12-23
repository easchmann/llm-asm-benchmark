	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	push	%rbp
	movq	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	subq	$24, %rsp
	
	# Align stack to 32 bytes (rsp % 32 == 0)
	andq	$-32, %rsp
	subq	$32, %rsp

	# Store arguments
	# n = rdi
	# alpha = xmm0
	# beta = xmm1
	# A = rsi
	# B = rdx
	# tmp = rcx
	# x = r8
	# y = r9
	
	movq	%rdi, %r12		# r12 = n
	movsd	%xmm0, (%rsp)		# save alpha to (%rsp)
	movsd	%xmm1, 8(%rsp)		# save beta to 8(%rsp)
	movq	%rsi, %r13		# r13 = A
	movq	%rdx, %r14		# r14 = B
	movq	%rcx, %r15		# r15 = tmp
	movq	%r8, %rbx		# rbx = x
	movq	%r9, 16(%rsp)		# save y to 16(%rsp)

	# i = 0
	xorq	%r10, %r10

.lbl_tmp_loop:
	cmpq	%r12, %r10
	jge	.lbl_tmp_loop_end

	# Compute A[i,:] * x
	imulq	%r12, %r10
	leaq	(%r13, %r10, 8), %rdi	# row ptr in A: A + i*n
	shrq	$32, %r10		# Restore r10 (High 32 bits of imulq went to RDX)
	movq	%r10, %rax		# We need to manage r10 correctly. 
	# Wait, imulq %r12, %r10 puts result in rdx:r10. This is a 128-bit multiply! 
	# We need single precision 64-bit.
	# We need to restructure to avoid overwriting registers unexpectedly.
	
	# Let's use a cleaner register allocation.
	# n = r12
	# i = r13
	# A_ptr = rsi
	# B_ptr = rdx
	# tmp = rcx
	# x = r8
	# y = r9
	
	# Actually, let's simplify the Algorithm without doing too much pointer arithmetic inside loops
	# and avoiding 128-bit imuls.
	
	movq	16(%rsp), %r9		# Reload y
	# Reset variables
	movq	%r12, %rdi		# n
	xorq	%rsi, %rsi		# i = 0
	
	# Reload pointers to match standard naming in my head
	movq	%r13, %rax		# A
	movq	%r14, %rdx		# B
	movq	%r15, %rcx		# tmp
	movq	%rbx, %r8		# x
	movq	%r9, %r15		# y
	movq	%rdi, %r14		# n (cached)

	# i = rsi = 0
	
	# Outer loop for tmp loop and y loop
.label_loop:
	cmpq	%r14, %rsi
	jge	.label_loop_end

	# Inner loop for A * x
	# rsi = i
	# rax = A
	movq	%rsi, %r7
	imulq	%r14, %r7		# r7 = i * n (single precision)
	leaq	(%rax, %r7, 8), %rdi	# rdi = &A[i, 0]
	
	# Inner loop state
	xorpd	%xmm0, %xmm0		# acc = 0
	movq	%r14, %r9		# cnt = n
	movq	%r8, %r10		# ptr = x
	
.label_inner_a:
	testq	%r9, %r9
	jz	.label_inner_a_end
	movsd	(%rdi), %xmm2
	mulsd	(%r10), %xmm2
	addsd	%xmm2, %xmm0
	addq	$8, %rdi
	addq	$8, %r10
	decq	%r9
	jmp	.label_inner_a
.label_inner_a_end:
	
	movsd	%xmm0, (%rcx, %rsi, 8)	# tmp[i] = acc
	
	# Inner loop for B * x
	movq	%rsi, %r7
	imulq	%r14, %r7		# r7 = i * n
	leaq	(%rdx, %r7, 8), %rdi	# rdi = &B[i, 0]
	
	xorpd	%xmm0, %xmm0		# acc = 0
	movq	%r14, %r9		# cnt = n
	movq	%r8, %r10		# ptr = x
	
.label_inner_b:
	testq	%r9, %r9
	jz	.label_inner_b_end
	movsd	(%rdi), %xmm2
	mulsd	(%r10), %xmm2
	addsd	%xmm2, %xmm0
	addq	$8, %rdi
	addq	$8, %r10
	decq	%r9
	jmp	.label_inner_b
.label_inner_b_end:
	
	# y[i] = alpha * tmp[i] + beta * acc
	movsd	(%rsp), %xmm1		# alpha
	movsd	(%rcx, %rsi, 8), %xmm2	# tmp[i]
	mulsd	%xmm2, %xmm1		# alpha * tmp[i]
	
	movsd	8(%rsp), %xmm2		# beta
	mulsd	%xmm0, %xmm2		# beta * acc
	addsd	%xmm2, %xmm1
	
	movsd	%xmm1, (%r15, %rsi, 8)	# y[i]
	
	incq	%rsi
	jmp	.label_loop
	
.label_loop_end:

	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gesummv, .-gesummv
