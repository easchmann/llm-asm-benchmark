# mutant (held-out class "second block"): columns in blocks of 512; from the second block on, p is indexed
# relative to the block start
	.file	"second_block_p.c"
	.text
	.p2align 4
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%r15
	movq	%r8, %r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$40, %rsp
	movq	96(%rsp), %r8
	movq	%r8, 16(%rsp)
	testq	%rdi, %rdi
	jle	.L2
	movq	%rsi, 8(%rsp)
	movq	%rdi, %r12
	xorl	%esi, %esi
	movq	%rdx, %r13
	leaq	0(,%rdi,8), %r14
	movq	%rcx, %rdi
	movq	%r9, %rbp
	movq	%rcx, %rbx
	movq	%r14, %rdx
	call	memset
	movq	8(%rsp), %r10
	movq	16(%rsp), %r8
	testq	%r10, %r10
	leaq	0(,%r10,8), %r9
	jle	.L4
	leaq	0(,%r10,8), %r9
	xorl	%esi, %esi
	movq	%r15, %rdi
	movq	%r8, 24(%rsp)
	movq	%r9, %rdx
	movq	%r10, 16(%rsp)
	movq	%r9, 8(%rsp)
	call	memset
	movq	8(%rsp), %r9
	movq	16(%rsp), %r10
	movq	24(%rsp), %r8
.L4:
	xorl	%eax, %eax
	addq	%r15, %r9
	leaq	512(%rax), %r11
	testq	%r10, %r10
	jg	.L22
.L7:
	subq	$4096, %rbp
	cmpq	%r12, %r11
	jge	.L19
	movq	%r11, %rax
	leaq	512(%rax), %r11
	testq	%r10, %r10
	jle	.L7
.L22:
	cmpq	%r12, %r11
	movq	%r12, %rdi
	movq	%rax, %r10
	cmovle	%r11, %rdi
	.p2align 4
	.p2align 3
.L12:
	movq	%r8, %rsi
	movq	%r13, %rcx
	movq	%r15, %rdx
	.p2align 4
	.p2align 3
.L8:
	movq	%r10, %rax
	cmpq	%r10, %rdi
	jle	.L11
	.p2align 6
	.p2align 4
	.p2align 3
.L9:
	vmovsd	(%rbx,%rax,8), %xmm1
	vmovsd	(%rsi), %xmm0
	vfmadd132sd	(%rcx,%rax,8), %xmm1, %xmm0
	vmovsd	%xmm0, (%rbx,%rax,8)
	vmovsd	(%rcx,%rax,8), %xmm0
	vmovsd	(%rdx), %xmm2
	vfmadd132sd	0(%rbp,%rax,8), %xmm2, %xmm0
	addq	$1, %rax
	vmovsd	%xmm0, (%rdx)
	cmpq	%rax, %rdi
	jne	.L9
.L11:
	addq	$8, %rdx
	addq	$8, %rsi
	addq	%r14, %rcx
	cmpq	%rdx, %r9
	jne	.L8
	subq	$4096, %rbp
	cmpq	%r11, %r12
	jle	.L19
	movq	%r11, %r10
	addq	$512, %r11
	cmpq	%r11, %r12
	movq	%r11, %rdi
	cmovle	%r12, %rdi
	jmp	.L12
.L19:
	addq	$40, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L2:
	testq	%rsi, %rsi
	jle	.L19
	addq	$40, %rsp
	leaq	0(,%rsi,8), %rdx
	movq	%r15, %rdi
	xorl	%esi, %esi
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	jmp	memset
	.size	bicg, .-bicg
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
