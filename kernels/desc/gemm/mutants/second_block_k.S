# mutant (held-out class "second block"): k in blocks of 64; from the second block on, A is indexed relative to
# the block start
	.file	"second_block_k.c"
	.text
	.p2align 4
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%r15
	movq	%rsi, %r10
	movq	%rdi, %r15
	pushq	%r14
	movq	%r8, %r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	movq	%rdx, %rbp
	pushq	%rbx
	movq	%r9, %rbx
	testq	%rdi, %rdi
	jle	.L2
	leaq	0(,%rsi,8), %rdi
	xorl	%esi, %esi
	leaq	(%rcx,%rdi), %rdx
.L3:
	testq	%r10, %r10
	jg	.L5
	addq	$1, %rsi
	addq	%rdi, %rdx
	cmpq	%rsi, %r15
	jne	.L3
.L2:
	testq	%rbp, %rbp
	jle	.L27
	movl	$64, %r9d
	movq	%r10, %r8
	leaq	0(,%r10,8), %r13
	salq	$6, %r8
	leaq	(%rcx,%r13), %rax
	cmpq	%r9, %rbp
	movq	%rax, -32(%rsp)
	cmovle	%rbp, %r9
	testq	%r15, %r15
	jle	.L27
	movq	$0, -56(%rsp)
	movl	$64, %eax
	movq	$0, -48(%rsp)
.L16:
	leaq	-64(%rax), %rdi
	movq	%r8, -24(%rsp)
	movq	-32(%rsp), %rsi
	xorl	%edx, %edx
	movq	%rdi, -40(%rsp)
	movq	%rcx, %r11
	xorl	%r12d, %r12d
	movq	%rax, -16(%rsp)
	movq	%rcx, -8(%rsp)
	movq	%r15, %rcx
	.p2align 4
	.p2align 3
.L9:
	cmpq	%r9, -40(%rsp)
	jge	.L12
	movq	-56(%rsp), %r15
	movq	-48(%rsp), %r8
	leaq	(%r14,%r12,8), %rdi
.L15:
	testq	%r10, %r10
	jg	.L30
	addq	$1, %r8
	addq	$8, %rdi
	addq	%r10, %r15
	cmpq	%r9, %r8
	jne	.L15
	.p2align 4
	.p2align 3
.L12:
	addq	$1, %rdx
	addq	%r13, %r11
	addq	%r13, %rsi
	addq	%rbp, %r12
	cmpq	%rdx, %rcx
	jne	.L9
	movq	-16(%rsp), %rax
	movq	-24(%rsp), %r8
	movq	%rcx, %r15
	addq	%r8, -56(%rsp)
	movq	-8(%rsp), %rcx
	cmpq	%rax, %rbp
	jle	.L27
	leaq	64(%rax), %rdx
	movq	%rax, -48(%rsp)
	cmpq	%rdx, %rbp
	movq	%rdx, %r9
	movq	%rdx, %rax
	cmovle	%rbp, %r9
	jmp	.L16
.L31:
	addq	$1, %rsi
	addq	%rdi, %rdx
	cmpq	%rsi, %r15
	je	.L2
.L5:
	movq	%rdx, %rax
	subq	%rdi, %rax
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmulsd	(%rax), %xmm1, %xmm2
	addq	$8, %rax
	vmovsd	%xmm2, -8(%rax)
	cmpq	%rax, %rdx
	jne	.L4
	jmp	.L31
	.p2align 4,,10
	.p2align 3
.L30:
	movq	%rdx, -64(%rsp)
	.p2align 4
	.p2align 3
.L11:
	leaq	(%rbx,%r15,8), %rdx
	movq	%r11, %rax
	.p2align 5
	.p2align 4
	.p2align 3
.L10:
	vmulsd	(%rdi), %xmm0, %xmm1
	vmovsd	(%rax), %xmm3
	addq	$8, %rax
	addq	$8, %rdx
	vfmadd132sd	-8(%rdx), %xmm3, %xmm1
	vmovsd	%xmm1, -8(%rax)
	cmpq	%rsi, %rax
	jne	.L10
	addq	$1, %r8
	addq	$8, %rdi
	addq	%r10, %r15
	cmpq	%r9, %r8
	jne	.L11
	movq	-64(%rsp), %rdx
	jmp	.L12
.L27:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.size	gemm, .-gemm
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
