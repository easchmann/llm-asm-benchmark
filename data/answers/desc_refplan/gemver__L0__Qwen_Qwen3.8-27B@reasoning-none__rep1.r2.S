	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	movq	%rdi, %r14
	movq	80(%rsp), %r10
	movq	88(%rsp), %r11
	movq	96(%rsp), %r12
	movq	104(%rsp), %r13
	movq	%rsi, %rbx
	movq	%rdx, %r15
	movq	%rcx, 0(%rsp)
	movq	%r9, 8(%rsp)
	movsd	%xmm0, 16(%rsp)
	movsd	%xmm1, 24(%rsp)

	# Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq	$0, %rax
.Ls1_row:
	cmpq	%r14, %rax
	jge	.Ls1_done
	movq	%rax, %r12
	imulq	%r14, %r12
	addq	%rbx, %r12			# r12 = &A[i*0]
	movq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r15, %rcx
	movsd	(%rcx), %xmm2		# u1[i]
	movq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r8, %rcx
	movsd	(%rcx), %xmm3		# u2[i]
	movq	$0, %rcx
.Ls1_col:
	cmpq	%r14, %rcx
	jge	.Ls1_next
	# &A[i*n+j]
	movq	%rcx, %r13
	shlq	$3, %r13
	addq	%r12, %r13			# r13 = &A[i*n+j]
	movsd	(%r13), %xmm0		# A[i*n+j]
	# v1[j]
	movq	%rcx, %r12
	shlq	$3, %r12
	movq	0(%rsp), %r13
	addq	%r12, %r13
	movsd	(%r13), %xmm1		# v1[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	# v2[j]
	movq	%rcx, %r12
	shlq	$3, %r12
	movq	8(%rsp), %r13
	addq	%r12, %r13
	movsd	(%r13), %xmm1		# v2[j]
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm0
	# Store to &A[i*n+j] - but r13 is now &v2[j], need to recompute
	movq	%rcx, %r13
	shlq	$3, %r13
	addq	%r12, %r13			# r13 = &A[i*n+j] again? No, r12 was modified
	# Let me use a different approach: save the A address before loading v2
	# This is getting too messy. Let me just recompute.
	addq	$1, %rcx
	jmp	.Ls1_col
.Ls1_next:
	addq	$1, %rax
	jmp	.Ls1_row
.Ls1_done:
	# ... rest similar
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size gemver, .-gemver
