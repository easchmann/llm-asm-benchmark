# mutant: x1 is overwritten instead of added to
	.file	"overwrites_x1.c"
	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
mvt:
	testq	%rdi, %rdi
	jle	.L16
	movq	%rsi, %rax
	pushq	%rbp
	movq	%rdi, %r10
	movq	%r9, %rbp
	leaq	0(,%rdi,8), %rdi
	pushq	%rbx
	movq	%rdx, %rsi
	movq	%r8, %rbx
	movq	%rcx, %r11
	movq	%rax, %r8
	leaq	(%rax,%rdi), %r9
	movq	%rbp, %rdx
	.p2align 4
	.p2align 3
.L5:
	xorl	%eax, %eax
	vxorpd	%xmm1, %xmm1, %xmm1
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmovsd	(%rdx,%rax,8), %xmm0
	vmulsd	(%r11,%rax,8), %xmm0, %xmm0
	movq	%rax, %rcx
	leaq	1(%rax), %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	cmpq	%rax, %r10
	jne	.L4
	vmovsd	%xmm1, (%r8)
	addq	$8, %r8
	addq	%rdi, %rdx
	cmpq	%r8, %r9
	jne	.L5
	leaq	(%rbx,%rdi), %r9
	xorl	%r8d, %r8d
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rsi), %xmm1
	movq	%rbx, %rax
	movq	%rbp, %rdx
	.p2align 5
	.p2align 4
	.p2align 3
.L7:
	vmovsd	(%rdx), %xmm0
	vmulsd	(%rax), %xmm0, %xmm0
	addq	$8, %rax
	addq	%rdi, %rdx
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	cmpq	%rax, %r9
	jne	.L7
	leaq	1(%r8), %rax
	addq	$8, %rsi
	addq	$8, %rbp
	cmpq	%r8, %rcx
	je	.L11
	movq	%rax, %r8
	jmp	.L6
	.p2align 4,,10
	.p2align 3
.L11:
	popq	%rbx
	popq	%rbp
	ret
.L16:
	ret
	.size	mvt, .-mvt
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
