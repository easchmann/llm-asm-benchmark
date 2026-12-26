	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = s
	movq	%r8,  %rbx		# rbx = q
	movq	%r9,  %r11		# r11 = p
	movq	16(%rbp), %r10	# r10 = r (7th arg)

	# Zero s[0..m-1]
	movq	%r12, %rax
	testq	%rax, %rax
	je	.Lzero_done
	xorps	%xmm0, %xmm0
.Lzero_loop:
	movsd	%xmm0, (%r15, %rax, 8)
	decq	%rax
	jne	.Lzero_loop
.Lzero_done:

	# Outer loop: for i = 0..n-1
	movq	%r13, %rax
	testq	%rax, %rax
	je	.Ldone
.Louter:
	# Accumulator for q[i]
	xorps	%xmm4, %xmm4

	# Load r[i]
	movsd	(%r10, %rax, 8), %xmm1	# xmm1 = r[i]

	# Compute pointer to A[i*m]
	movq	%rax, %rcx
	imulq	%r12, %rcx		# rcx = i * m
	leaq	(%r14, %rcx, 1), %rdi	# rdi = &A[i*m]

	# Inner loop: for j = 0..m-1
	movq	%r12, %rcx
	testq	%rcx, %rcx
	je	.Lnext_outer
.Linner:
	# Load A[i*m + j]
	movsd	(%rdi, %rcx, 8), %xmm2	# xmm2 = A[i*m+j]

	# s[j] += r[i] * A[i*m+j]
	movsd	%xmm2, %xmm3		# save A[i*m+j]
	mulsd	%xmm1, %xmm3		# xmm3 = r[i] * A[i*m+j]
	addsd	(%r15, %rcx, 8), %xmm3	# xmm3 = s[j] + r[i]*A[i*m+j]
	movsd	%xmm3, (%r15, %rcx, 8)	# s[j] = xmm3

	# q_acc += A[i*m+j] * p[j]
	movsd	(%r11, %rcx, 8), %xmm3	# xmm3 = p[j]
	mulsd	%xmm2, %xmm3		# xmm3 = A[i*m+j] * p[j]
	addsd	%xmm3, %xmm4		# xmm4 += xmm3

	incq	%rcx
	cmpq	%r12, %rcx
	jne	.Linner
.Lnext_outer:
	# Store q[i]
	movsd	%xmm4, (%rbx, %rax, 8)

	incq	%rax
	cmpq	%r13, %rax
	jne	.Louter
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

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
