	.file	"hand_cholesky.c"
	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	testq	%rdi, %rdi
	jle	.L10
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	movq	%rsi, %r15
	leaq	8(,%rdi,8), %r13
	leaq	-1(%rdi), %r14
	leaq	0(,%rdi,8), %r10
	movq	%rsi, %rax
	movq	%rsi, %rbx
	movl	$0, %r12d
	movl	$0, %r8d
	vxorpd	%xmm3, %xmm3, %xmm3
	leaq	-16(%r13), %rdx
	movq	%rdx, -8(%rsp)
	jmp	.L9
.L21:
	leaq	1(%r9), %rax
	jmp	.L1
.L22:
	movq	-16(%rsp), %rbx
	addq	%r13, %rbx
	addq	%r13, %rax
	cmpq	%rdx, %rdi
	je	.L20
	movq	%rdx, %r8
.L9:
	movq	%r8, %r9
	movq	%rbx, %rcx
	vmovsd	(%rbx), %xmm1
	testq	%r8, %r8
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
	vmovsd	%xmm2, (%rcx)
	leaq	1(%r8), %rdx
	movq	%rdx, %r11
	cmpq	%r14, %r8
	je	.L11
	addq	%rdi, %r12
	movq	%rdi, %rsi
	negq	%rsi
	movq	-8(%rsp), %rcx
	addq	%rax, %rcx
	negq	%r8
	leaq	8(,%r8,8), %rbp
	movq	%rbx, -16(%rsp)
.L8:
	movq	%rcx, %rbx
	vmovsd	8(%rcx), %xmm1
	cmpq	$1, %r9
	jle	.L6
	leaq	0(%rbp,%rcx), %r8
	.p2align 5
.L7:
	vmovsd	(%r8), %xmm0
	vmulsd	(%r8,%rsi,8), %xmm0, %xmm0
	vsubsd	%xmm0, %xmm1, %xmm1
	addq	$8, %r8
	cmpq	%rcx, %r8
	jne	.L7
.L6:
	vdivsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, 8(%rbx)
	addq	$1, %r11
	subq	%rdi, %rsi
	addq	%r10, %rcx
	cmpq	%r11, %rdi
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
