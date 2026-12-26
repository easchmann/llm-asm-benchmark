	.text
	.globl syrk
	.type syrk, @function
syrk:
	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	# %rdi=n, %rsi=m, %xmm0=alpha, %xmm1=beta, %rdx=C, %rcx=A

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	movq	%rsp, %rbp

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# m
	movq	%rdx, %r14		# C
	movq	%rcx, %r15		# A
	movsd	%xmm0, -48(%rbp)	# alpha
	movsd	%xmm1, -56(%rbp)	# beta

	cmpq	$0, %r12
	jle	.Lret
	cmpq	$0, %r13
	jle	.Lret

	movsd	-48(%rbp), %xmm0	# alpha
	movsd	-56(%rbp), %xmm1	# beta

	movq	$0, %r8		# i = 0

.Louter:
	cmpq	%r12, %r8
	je	.Lret

	movq	$0, %r9		# j = 0

.Lmid:
	cmpq	%r8, %r9
	jg	.Lmid_end

	# dot = 0
	movsd	$0.0, %xmm2

	movq	$0, %r10		# k = 0

.Linner:
	cmpq	%r13, %r10
	je	.Linner_end

	# addr_i = A + (i*m + k) * 8
	movq	%r15, %rax
	movq	%r8, %rcx
	imulq	%r13, %rcx
	addq	%r10, %rcx
	shlq	$3, %rcx
	addq	%rax, %rcx

	# addr_j = A + (j*m + k) * 8
	movq	%r15, %rax
	movq	%r9, %r11
	imulq	%r13, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%rax, %r11

	# Load and multiply
	movsd	(%rcx), %xmm3
	movsd	(%r11), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	addq	$1, %r10
	jmp	.Linner

.Linner_end:
	# C[i*n+j] = alpha*dot + beta*C[i*n+j]
	# index = i*n + j
	movq	%r8, %rax
	imulq	%r12, %rax
	addq	%r9, %rax
	shlq	$3, %rax
	addq	%r14, %rax

	movsd	(%rax), %xmm3
	mulsd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, (%rax)

	addq	$1, %r9
	jmp	.Lmid

.Lmid_end:
	addq	$1, %r8
	jmp	.Louter

.Lret:
	leave
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
