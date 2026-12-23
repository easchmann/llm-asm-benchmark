	.text
	.globl trmm
	.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
trmm:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	subq	$8, %rsp
	movsd	%xmm0, (%rsp)	# save alpha

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# if m < 2, no k exists so B is unchanged (alpha * B[i][j] when sum=0? No!
	# Wait: B[i][j] <- alpha * (B[i][j] + sum). If sum=0, it's alpha * B[i][j].
	# But the problem says "sum over k from i+1 to m-1". If m=1, for i=0, sum is empty (0).
	# So B[0][j] <- alpha * (B[0][j] + 0) = alpha * B[0][j].
	# Let me re-read: "B[i][j] <- alpha * (B[i][j] + sum over k from i+1 to m-1 of A[k][i] * B[k][j])"
	# Yes, even for m=1, the formula applies. The sum is 0, so result is alpha * B[i][j].
	# My previous code had an early exit for m<2 which would skip the alpha multiplication entirely.
	# That's the bug! Even when there are no k values, we still need to multiply by alpha.

	cmpq	$0, %r12
	jle	.Ldone			# if m <= 0, do nothing (though problem says m >= 1)

	movq	%r12, %r11
	decq	%r11			# r11 = i = m-1

.Louter:
	cmpq	$-1, %r11
	jl	.Ldone			# i >= 0

	# r11 = i
	movq	%r13, %rax
	imulq	%r11, %rax
	addq	%r15, %rax		# rax = &B[i][0]
	movq	%rax, %r10

	movq	$0, %r9		# r9 = j

.Lj_loop:
	cmpq	%r13, %r9
	jge	.Lj_end

	movsd	(%rsp), %xmm0	# alpha

	movsd	(%r10,%r9,8), %xmm1	# sum = B[i][j]

	# k from i+1 to m-1
	cmpq	%r12, %r11		# if i >= m-1, no k exists
	je	.Lk_end			# if i == m-1, k starts at m which is >= m, so loop doesn't run
	ja	.Lk_end			# if i > m-1 (shouldn't happen), also no k

	movq	%r11, %r8
	incq	%r8			# k = i+1

.Lk_loop:
	cmpq	%r12, %r8
	jge	.Lk_end

	# A[k*m + i]
	movq	%r8, %rbx
	imulq	%r12, %rbx		# rbx = k*m
	addq	%r11, %rbx		# rbx = k*m + i
	movsd	(%r14,%rbx,8), %xmm3	# A[k][i]

	# B[k*n + j]
	movq	%r8, %rbx
	imulq	%r13, %rbx		# rbx = k*n
	addq	%r9, %rbx		# rbx = k*n + j
	movsd	(%r15,%rbx,8), %xmm4	# B[k][j]

	mulsd	%xmm3, %xmm4
	addsd	%xmm4, %xmm1

	incq	%r8
	jmp	.Lk_loop

.Lk_end:
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r10,%r9,8)

	addq	$1, %r9
	jmp	.Lj_loop

.Lj_end:
	decq	%r11
	jmp	.Louter

.Ldone:
	addq	$8, %rsp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size trmm, .-trmm
	.section .note.GNU-stack,"",@progbits
