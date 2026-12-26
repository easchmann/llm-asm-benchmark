# mutant: x2 uses A instead of its transpose
	.file	"x2_not_transposed.c"
	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
mvt:
	movq	%rdi, %r10
	testq	%rdi, %rdi
	jle	.L16
	pushq	%rbp
	movq	%rcx, %r11
	movq	%rdx, %rdi
	movq	%r9, %rcx
	pushq	%rbx
	leaq	0(,%r10,8), %rbx
	leaq	(%rsi,%rbx), %rbp
	.p2align 4
	.p2align 3
.L5:
	vmovsd	(%rsi), %xmm1
	xorl	%eax, %eax
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	(%r11,%rax,8), %xmm0, %xmm0
	movq	%rax, %rdx
	leaq	1(%rax), %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	cmpq	%rax, %r10
	jne	.L4
	addq	$8, %rsi
	addq	%rbx, %rcx
	cmpq	%rsi, %rbp
	jne	.L5
	movq	%rdi, %rsi
	leaq	(%rdi,%rbx), %rdi
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rsi), %xmm1
	xorl	%eax, %eax
	.p2align 5
	.p2align 4
	.p2align 3
.L7:
	vmovsd	(%r9,%rax,8), %xmm0
	vmulsd	(%r8,%rax,8), %xmm0, %xmm0
	movq	%rax, %rcx
	addq	$1, %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	cmpq	%rcx, %rdx
	jne	.L7
	addq	$8, %rsi
	addq	%rbx, %r9
	cmpq	%rsi, %rdi
	jne	.L6
	popq	%rbx
	popq	%rbp
	ret
.L16:
	ret
	.size	mvt, .-mvt
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
