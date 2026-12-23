	.text
	.globl	mm3
	.p2align	4, 0x90
	.type	mm3, @function
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$96, %rsp

	movq	%rdi, 0(%rsp)
	movq	%rsi, 8(%rsp)
	movq	%rdx, 16(%rsp)
	movq	%rcx, 24(%rsp)
	movq	%r8, 32(%rsp)
	movq	%r9, 40(%rsp)
	movq	152(%rsp), %rax
	movq	%rax, 48(%rsp)
	movq	160(%rsp), %rax
	movq	%rax, 56(%rsp)
	movq	168(%rsp), %rax
	movq	%rax, 64(%rsp)
	movq	176(%rsp), %rax
	movq	%rax, 72(%rsp)
	movq	184(%rsp), %rax
	movq	%rax, 80(%rsp)
	movq	192(%rsp), %rax
	movq	%rax, 88(%rsp)

	movq	0(%rsp), %r12
	movq	8(%rsp), %r15
	movq	16(%rsp), %r14
	movq	48(%rsp), %rbx
	movq	56(%rsp), %r11
	movq	40(%rsp), %rsi

	xorq	%rdi, %rdi
.L1i:
	cmpq	%r12, %rdi
	jge	.L1done
	movq	%rdi, %rax
	imulq	%r14, %rax
	leaq	(%rbx, %rax, 8), %r13
	movq	%rdi, %rax
	imulq	%r15, %rax
	leaq	(%rsi, %rax, 8), %r10

	xorq	%rcx, %rcx
.L1j:
	cmpq	%r15, %rcx
	jge	.L1jdone
	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%r8, %r8
.L1k:
	cmpq	%r14, %r8
	jge	.L1k_done
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%rcx, %rax
	leaq	(%r11, %rax, 8), %rdx
	vmovsd	(%rdx), %xmm1
	vmulsd	0(%r13, %r8, 8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r8
	jmp	.L1k
.L1k_done:
	vmovsd	%xmm0, (%r10, %rcx, 8)
	incq	%rcx
	jmp	.L1j
.L1jdone:
	incq	%rdi
	jmp	.L1i
.L1done:

	movq	8(%rsp), %r12
	movq	24(%rsp), %r15
	movq	32(%rsp), %r14
	movq	72(%rsp), %rbx
	movq	80(%rsp), %r11
	movq	64(%rsp), %rsi

	xorq	%rdi, %rdi
.L2i:
	cmpq	%r12, %rdi
	jge	.L2done
	movq	%rdi, %rax
	imulq	%r14, %rax
	leaq	(%rbx, %rax, 8), %r13
	movq	%rdi, %rax
	imulq	%r15, %rax
	leaq	(%rsi, %rax, 8), %r10
	xorq	%rcx, %rcx
.L2j:
	cmpq	%r15, %rcx
	jge	.L2jdone
	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%r8, %r8
.L2k:
	cmpq	%r14, %r8
	jge	.L2k_done
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%rcx, %rax
	leaq	(%r11, %rax, 8), %rdx
	vmovsd	(%rdx), %xmm1
	vmulsd	0(%r13, %r8, 8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r8
	jmp	.L2k
.L2k_done:
	vmovsd	%xmm0, (%r10, %rcx, 8)
	incq	%rcx
	jmp	.L2j
.L2jdone:
	incq	%rdi
	jmp	.L2i
.L2done:

	movq	0(%rsp), %r12
	movq	24(%rsp), %r15
	movq	8(%rsp), %r14
	movq	40(%rsp), %rbx
	movq	64(%rsp), %r11
	movq	88(%rsp), %rsi

	xorq	%rdi, %rdi
.L3i:
	cmpq	%r12, %rdi
	jge	.L3done
	movq	%rdi, %rax
	imulq	%r14, %rax
	leaq	(%rbx, %rax, 8), %r13
	movq	%rdi, %rax
	imulq	%r15, %rax
	leaq	(%rsi, %rax, 8), %r10
	xorq	%rcx, %rcx
.L3j:
	cmpq	%r15, %rcx
	jge	.L3jdone
	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%r8, %r8
.L3k:
	cmpq	%r14, %r8
	jge	.L3k_done
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%rcx, %rax
	leaq	(%r11, %rax, 8), %rdx
	vmovsd	(%rdx), %xmm1
	vmulsd	0(%r13, %r8, 8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r8
	jmp	.L3k
.L3k_done:
	vmovsd	%xmm0, (%r10, %rcx, 8)
	incq	%rcx
	jmp	.L3j
.L3jdone:
	incq	%rdi
	jmp	.L3i
.L3done:
	vzeroupper
	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
