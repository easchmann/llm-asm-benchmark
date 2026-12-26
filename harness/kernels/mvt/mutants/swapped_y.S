# mutant: x1 is multiplied by y_2 and x2 by y_1
	.file	"swapped_y.c"
	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
mvt:
	testq	%rdi, %rdi
	jle	.L16
	leaq	0(,%rdi,8), %r10
	pushq	%rbp
	movq	%rdi, %r11
	movq	%r9, %rdi
	pushq	%rbx
	leaq	(%rsi,%r10), %rbp
	movq	%rcx, %rbx
	.p2align 4
	.p2align 3
.L5:
	vmovsd	(%rsi), %xmm1
	xorl	%eax, %eax
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmovsd	(%rdi,%rax,8), %xmm0
	vmulsd	(%r8,%rax,8), %xmm0, %xmm0
	movq	%rax, %rcx
	leaq	1(%rax), %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	cmpq	%rax, %r11
	jne	.L4
	addq	$8, %rsi
	addq	%r10, %rdi
	cmpq	%rsi, %rbp
	jne	.L5
	movq	%rdx, %rsi
	leaq	(%rbx,%r10), %rdi
	xorl	%r8d, %r8d
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rsi), %xmm1
	movq	%rbx, %rax
	movq	%r9, %rdx
	.p2align 5
	.p2align 4
	.p2align 3
.L7:
	vmovsd	(%rdx), %xmm0
	vmulsd	(%rax), %xmm0, %xmm0
	addq	$8, %rax
	addq	%r10, %rdx
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	cmpq	%rax, %rdi
	jne	.L7
	leaq	1(%r8), %rax
	addq	$8, %rsi
	addq	$8, %r9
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
