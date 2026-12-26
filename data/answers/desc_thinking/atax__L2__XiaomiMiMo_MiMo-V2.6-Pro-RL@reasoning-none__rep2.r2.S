	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r15
	movq	%rcx, %r14
	movq	%r8,  %rbx
	movq	%r9,  %rbp

	xorq	%r8, %r8
.Lrow_loop:
	movq	%r8, %rax
	imulq	%r13, %rax
	lea	(%r15, %rax, 8), %rsi

	pxor	%xmm2, %xmm2
	movq	%r14, %rdi
	movq	%r13, %rcx

	testq	%rcx, %rcx
	je	.Lrow_end

.Lrow_inner:
	movsd	(%rsi), %xmm0
	movsd	(%rdi), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm2
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lrow_inner

.Lrow_end:
	movsd	%xmm2, (%rbp, %r8, 8)
	incq	%r8
	cmpq	%r12, %r8
	jl	.Lrow_loop

	movq	%r13, %r10
	shlq	$3, %r10

	xorq	%r8, %r8
.Lcol_loop:
	pxor	%xmm2, %xmm2
	lea	(%r15, %r8, 8), %rsi
	movq	%rbp, %rdi
	movq	%r12, %rcx

	testq	%rcx, %rcx
	je	.Lcol_end

.Lcol_inner:
	movsd	(%rsi), %xmm0
	movsd	(%rdi), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm2
	addq	%r10, %rsi
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lcol_inner

.Lcol_end:
	movsd	%xmm2, (%rbx, %r8, 8)
	incq	%r8
	cmpq	%r13, %r8
	jl	.Lcol_loop

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	atax, .-atax
