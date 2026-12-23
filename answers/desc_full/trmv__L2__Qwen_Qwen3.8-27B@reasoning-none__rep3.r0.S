	.text
	.globl trmv
	.type trmv, @function

trmv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	pushq	%rbx

	# args:
	# %rdi = n
	# %rsi = L
	# %rdx = x
	# %rcx = y

	movq	%rdi, %r11		# r11 = n
	movq	%rsi, %r10		# r10 = L
	movq	%rdx, %r9		# r9 = x
	movq	%rcx, %r8		# r8 = y

	# If n == 0, just return. (spec says n >= 1, but be safe)
	cmpq	$0, %r11
	je	.Ldone

	# r11 = n
	# r10 = L
	# r9  = x
	# r8  = y

	# i = 0
	movq	$0, %rax
.Li:
	cmpq	%r11, %rax
	jge	.Ldone

	# i = %rax
	# j = 0
	movq	$0, %rbx

	# Sum for y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
	# We'll accumulate in xmm0
	pxor	%xmm0, %xmm0

.Lj_inner:
	# rbx = j
	cmpq	%rax, %rbx
	jg	.Lj_done

	# addr of L[i*n + j]: L + (i*n + j) * 8
	# i*n = %rax * %r11
	movq	%rax, %rcx
	imulq	%r11, %rcx		# rcx = i * n
	addq	%rbx, %rcx		# rcx = i*n + j
	salq	%rcx, 3		# rcx = 8 * (i*n + j)
	leaq	(%r10,%rcx), %rdi	# rdi = &L[i*n+j]

	# load L[i*n+j]
	movsd	(%rdi), %xmm1

	# load x[j]
	leaq	(%r9,%rbx,8), %rsi
	movsd	(%rsi), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incl	%rbx
	jmp	.Lj_inner

.Lj_done:
	# store y[i]
	leaq	(%r8,%rax,8), %rdi
	movsd	%xmm0, (%rdi)

	incl	%rax
	jmp	.Li

.Ldone:
	popq	%rbx
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	movq	%rbp, %rsp
	popq	%rbp
	ret

	.size trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
