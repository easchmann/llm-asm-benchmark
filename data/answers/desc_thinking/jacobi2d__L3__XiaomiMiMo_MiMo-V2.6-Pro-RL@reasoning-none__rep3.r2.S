	.text
	.globl	jacobi2d
	.p2align	4, 0x90
jacobi2d:
	testq	%rdi, %rdi
	jle	.Ldone
	cmpq	$3, %rsi
	jl	.Ldone

	orpd	%xmm15, %xmm15
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	subq	$8, %rsp

	movq	%rdx, %r13
	movq	%rcx, %r14
	movq	%rsi, %r12
	movq	%rdi, %r15

	movabsq	$4591870180066957722, %rax
	movq	%rax, %xmm0

	movq	%r13, %r8
	movq	%r14, %r9

.Lstep:
	movq	%r12, %r11
	xorq	%rsi, %rsi
.Lrow:
	incq	%rsi
	cmpq	%r11, %rsi
	jge	.Lrow_done
	xorq	%rdi, %rdi
.Lcol:
	incq	%rdi
	cmpq	%r11, %rdi
	jge	.Lrow

	movq	%rsi, %rax
	imulq	%r11, %rax
	addq	%rdi, %rax

	movsd	(%r8,%rax,8), %xmm1
	addsd	-8(%r8,%rax,8), %xmm1
	addsd	8(%r8,%rax,8), %xmm1

	leaq	(%rax,%r11), %rcx
	addsd	(%r8,%rcx,8), %xmm1

	movq	%rax, %rdx
	subq	%r11, %rdx
	addsd	(%r8,%rdx,8), %xmm1

	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r9,%rax,8)

	jmp	.Lcol

.Lrow_done:
	movq	%r8, %rax
	movq	%r9, %r8
	movq	%rax, %r9

	decq	%r15
	jnz	.Lstep

	addq	$8, %rsp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
.Ldone:
	ret
