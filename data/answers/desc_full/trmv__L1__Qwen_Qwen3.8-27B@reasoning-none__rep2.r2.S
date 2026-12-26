	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n, rsi = L, rdx = x, rcx = y

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		# r12 = L
	movq	%rdx, %r13		# r13 = x
	movq	%rcx, %r14		# r14 = y
	movq	%rdi, %r15		# r15 = n

	movq	$0, %rbx		# rbx = i
	cmpq	$0, %r15
	je	.Ldone

	.p2align 4
.Lrow_loop:
	# compute y[i] = sum_{j=0}^{i} L[i][j] * x[j]

	movq	%rbx, %rcx		# rcx = j = 0
	vxorpd	%xmm0, %xmm0, %xmm0	# accumulator

	# base address of row i: L + i*n*8
	# Compute i * n
	movq	%rbx, %rax
	imulq	%r15, %rax		# rax = i * n
	leaq	(%r12, %rax, 8), %r9	# r9 = &L[i][0]

	jmp	.Lcheck_inner
.Linner_body:
	# rcx = j
	vmovsd	(%r9, %rcx, 8), %xmm1	# xmm1 = L[i][j]
	vmovsd	(%r13, %rcx, 8), %xmm2	# xmm2 = x[j]
	vmulpd	%xmm1, %xmm2, %xmm1	# xmm1 = L[i][j] * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 += L[i][j] * x[j]

	incq	%rcx
.Lcheck_inner:
	cmpq	%rbx, %rcx		# compare j with i
	jbe	.Linner_body		# if j <= i, continue

	# store result to y[i]
	vmovsd	%xmm0, (%r14, %rbx, 8)

	incq	%rbx
	cmpq	%r15, %rbx		# compare i with n
	jb	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmv, .-trmv
