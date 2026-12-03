# mutant: s accumulates A without the factor r[i]
	.file	"s_without_r.c"
	.text
	.p2align 4
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%r14
	movq	%rsi, %r14
	pushq	%r13
	movq	%r9, %r13
	pushq	%r12
	movq	%rdi, %r12
	pushq	%rbp
	movq	%r8, %rbp
	pushq	%rbx
	movq	%rdx, %rbx
	testq	%rdi, %rdi
	jle	.L2
	leaq	0(,%rdi,8), %rdx
	xorl	%esi, %esi
	movq	%rcx, %rdi
	call	memset
	movq	%rax, %rcx
.L2:
	testq	%r14, %r14
	jle	.L16
	movq	$0x000000000, 0(%rbp)
	movq	%rbp, %rsi
	movq	%rbx, %rdx
	leaq	0(%rbp,%r14,8), %rdi
	leaq	0(,%r12,8), %r8
	testq	%r12, %r12
	jle	.L19
	.p2align 4
	.p2align 3
.L6:
	xorl	%eax, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L5:
	vmovsd	(%rcx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	vmovsd	(%rdx,%rax,8), %xmm0
	vmovsd	0(%rbp), %xmm1
	vfmadd132sd	0(%r13,%rax,8), %xmm1, %xmm0
	addq	$1, %rax
	vmovsd	%xmm0, 0(%rbp)
	cmpq	%rax, %r12
	jne	.L5
	addq	$8, %rsi
	addq	%r8, %rdx
	cmpq	%rdi, %rsi
	je	.L16
	movq	$0x000000000, (%rsi)
	movq	%rsi, %rbp
	jmp	.L6
.L20:
	movq	$0x000000000, 8(%rsi)
	addq	$16, %rsi
	movq	$0x000000000, 8(%rax)
.L4:
	leaq	8(%rsi), %rax
	cmpq	%rdi, %rax
	jne	.L20
.L16:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	ret
.L19:
	movq	%rdi, %rax
	subq	%rbp, %rax
	testb	$8, %al
	jne	.L4
	addq	$8, %rsi
	movq	$0x000000000, (%rsi)
	jmp	.L4
	.size	bicg, .-bicg
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
