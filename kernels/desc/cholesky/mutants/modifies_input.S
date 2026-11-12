	.file	"hand_cholesky.c"
	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	movq	$0, (%rsi)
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
	leaq	0(,%rdi,8), %r11
	movq	%rsi, %rax
	movq	%rsi, %rbx
	movl	$0, %r12d
	movl	$0, %r9d
	vxorpd	%xmm3, %xmm3, %xmm3
	movq	%r9, %rbp
	jmp	.L9
.L21:
	leaq	1(%r10), %rax
	jmp	.L1
.L22:
	movq	-8(%rsp), %rbx
	addq	%r13, %rbx
	addq	%r13, %rax
	cmpq	%rdx, %rdi
	je	.L20
	movq	%rdx, %rbp
.L9:
	movq	%rbp, %r10
	movq	%rbx, %rcx
	vmovsd	(%rbx), %xmm1
	testq	%rbp, %rbp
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
	leaq	1(%rbp), %rdx
	movq	%rdx, %r8
	cmpq	%r14, %rbp
	je	.L11
	leaq	(%r11,%rbx), %rcx
	addq	%rdi, %r12
	movq	%rdi, %rsi
	negq	%rsi
	negq	%rbp
	salq	$3, %rbp
	movq	%rbx, -8(%rsp)
.L8:
	movq	%rcx, %rbx
	vmovsd	(%rcx), %xmm1
	testq	%r10, %r10
	jle	.L6
	leaq	(%rcx,%rbp), %r9
	.p2align 5
.L7:
	vmovsd	(%r9), %xmm0
	vmulsd	(%r9,%rsi,8), %xmm0, %xmm0
	vsubsd	%xmm0, %xmm1, %xmm1
	addq	$8, %r9
	cmpq	%rcx, %r9
	jne	.L7
.L6:
	vdivsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx)
	addq	$1, %r8
	addq	%r11, %rcx
	subq	%rdi, %rsi
	cmpq	%r8, %rdi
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
