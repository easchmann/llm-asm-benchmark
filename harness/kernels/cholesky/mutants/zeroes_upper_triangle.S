	.file	"hand_cholesky.c"
	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	movq	%rdi, %r9
	testq	%rdi, %rdi
	jle	.L10
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	leaq	8(,%rdi,8), %r15
	leaq	8(%rsi), %rbp
	leaq	-1(%rdi), %rax
	movq	%rax, -16(%rsp)
	leaq	0(,%rdi,8), %rbx
	movq	%rsi, %rax
	movq	%rdi, %r13
	movl	$0, %r12d
	movl	$0, %r8d
	vxorpd	%xmm3, %xmm3, %xmm3
	leaq	-16(%r15), %rdx
	movq	%rdx, -8(%rsp)
	movq	%r8, %r11
	movq	%r15, %r8
	movq	%rsi, %r15
	jmp	.L9
.L21:
	leaq	1(%r10), %rax
	jmp	.L1
.L22:
	movq	-32(%rsp), %r12
	movq	-24(%rsp), %rbp
	addq	%r9, %r12
	addq	%r8, %rbp
	addq	%r9, %r13
	addq	%r8, %rax
	cmpq	%rdx, %r9
	je	.L20
	movq	%rdx, %r11
.L9:
	movq	%r11, %r10
	movq	%rbp, %rcx
	vmovsd	-8(%rbp), %xmm1
	testq	%r11, %r11
	jle	.L3
	leaq	(%r15,%r12,8), %rdx
	.p2align 5
.L4:
	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vsubsd	%xmm0, %xmm1, %xmm1
	addq	$8, %rdx
	cmpq	%rax, %rdx
	jne	.L4
.L3:
	vcomisd	%xmm3, %xmm1
	jbe	.L21
	vsqrtsd	%xmm1, %xmm1, %xmm2
	vmovsd	%xmm2, -8(%rcx)
	leaq	1(%r11), %rdx
	movq	-16(%rsp), %rdi
	cmpq	%rdi, %r11
	je	.L11
	movq	-8(%rsp), %rdi
	leaq	(%rdi,%rbp), %rcx
	movq	%r12, %rsi
	subq	%r13, %rsi
	negq	%r11
	salq	$3, %r11
	leaq	(%r15,%r13,8), %r14
	movq	%rbp, %rdi
	movq	%r12, -32(%rsp)
	movq	%rbp, -24(%rsp)
.L8:
	movq	%rcx, %r12
	vmovsd	(%rcx), %xmm1
	testq	%r10, %r10
	jle	.L6
	leaq	(%rcx,%r11), %rbp
	.p2align 5
.L7:
	vmovsd	0(%rbp), %xmm0
	vmulsd	0(%rbp,%rsi,8), %xmm0, %xmm0
	vsubsd	%xmm0, %xmm1, %xmm1
	addq	$8, %rbp
	cmpq	%rcx, %rbp
	jne	.L7
.L6:
	vdivsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12)
	movq	$0x000000000, (%rdi)
	addq	%rbx, %rcx
	addq	$8, %rdi
	subq	%r9, %rsi
	cmpq	%r14, %rdi
	jne	.L8
	jmp	.L22
.L20:
	movl	$0, %eax
	jmp	.L1
.L10:
	movl	$0, %eax
	ret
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
