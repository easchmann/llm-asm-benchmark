	.file	"hand_cholesky.c"
	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	movq	%rsi, -8(%rsp)
	testq	%rdi, %rdi
	jle	.L10
	movq	%rsi, %rbx
	leaq	8(,%rdi,8), %r14
	leaq	-1(%rdi), %r15
	leaq	0(,%rdi,8), %r10
	movq	%rsi, %rax
	movq	%rdi, %r13
	movl	$0, %r11d
	movl	$0, %r12d
	movl	$0, %ecx
	vxorpd	%xmm3, %xmm3, %xmm3
	jmp	.L9
.L18:
	leaq	1(%r9), %rax
	jmp	.L1
.L19:
	movq	-16(%rsp), %rbx
	addq	%r14, %rbx
	addq	%rdi, %r13
	addq	%rdi, %r12
	addq	%r14, %rax
	subq	$8, %r11
	cmpq	%rdx, %rdi
	je	.L17
	movq	%rdx, %rcx
.L9:
	movq	%rcx, %r9
	movq	%rbx, %rsi
	vmovsd	(%rbx), %xmm2
	testq	%rcx, %rcx
	jle	.L3
	movq	-8(%rsp), %rdx
	leaq	(%rdx,%r12,8), %rdx
	.p2align 5
.L4:
	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vsubsd	%xmm0, %xmm2, %xmm2
	addq	$8, %rdx
	cmpq	%rax, %rdx
	jne	.L4
.L3:
	vcomisd	%xmm3, %xmm2
	jbe	.L18
	vmovsd	%xmm2, (%rsi)
	leaq	1(%rcx), %rdx
	movq	%rdx, %r8
	cmpq	%r15, %rcx
	je	.L11
	leaq	(%r10,%rbx), %rcx
	movq	%r12, %rsi
	subq	%r13, %rsi
	movq	%rbx, -16(%rsp)
.L8:
	movq	%rcx, %rbp
	vmovsd	(%rcx), %xmm1
	testq	%r9, %r9
	jle	.L6
	leaq	(%rcx,%r11), %rbx
	.p2align 5
.L7:
	vmovsd	(%rbx), %xmm0
	vmulsd	(%rbx,%rsi,8), %xmm0, %xmm0
	vsubsd	%xmm0, %xmm1, %xmm1
	addq	$8, %rbx
	cmpq	%rcx, %rbx
	jne	.L7
.L6:
	vdivsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, 0(%rbp)
	addq	$1, %r8
	addq	%r10, %rcx
	subq	%rdi, %rsi
	cmpq	%r8, %rdi
	jne	.L8
	jmp	.L19
.L17:
	movl	$0, %eax
	jmp	.L1
.L10:
	movl	$0, %eax
	jmp	.L1
.L11:
	movl	$0, %eax
.L1:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.size	cholesky, .-cholesky
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
