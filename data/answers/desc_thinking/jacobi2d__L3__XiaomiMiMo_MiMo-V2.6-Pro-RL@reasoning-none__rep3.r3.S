	.text
	.globl	jacobi2d
	.p2align	4, 0x90
jacobi2d:
	testq	%rdi, %rdi
	jle	.Ldone
	cmpq	$3, %rsi
	jl	.Ldone

	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	movq	%rdx, %r13
	movq	%rcx, %r14
	movq	%rsi, %r12
	movq	%rdi, %r15

	movabsq	$4591870180066957722, %rax
	movq	%rax, %xmm0

	movq	%r13, %rsi
	movq	%r14, %rdi

.Lstep:
	movq	%r12, %r11
	xorq	%rcx, %rcx
.Lrow:
	incq	%rcx
	cmpq	%r11, %rcx
	jge	.Lrow_done
	xorq	%rax, %rax
.Lcol:
	incq	%rax
	cmpq	%r11, %rax
	jge	.Lrow

	movq	%rcx, %rdx
	imulq	%r11, %rdx
	addq	%rax, %rdx

	movsd	(%rsi,%rdx,8), %xmm1
	addsd	-8(%rsi,%rdx,8), %xmm1
	addsd	8(%rsi,%rdx,8), %xmm1

	leaq	(%rdx,%r11), %rbx
	addsd	(%rsi,%rbx,8), %xmm1

	movq	%rdx, %rbx
	subq	%r11, %rbx
	addsd	(%rsi,%rbx,8), %xmm1

	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdi,%rdx,8)

	jmp	.Lcol

.Lrow_done:
	movq	%rsi, %rax
	movq	%rdi, %rsi
	movq	%rax, %rdi

	decq	%r15
	jnz	.Lstep

	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
.Ldone:
	ret
