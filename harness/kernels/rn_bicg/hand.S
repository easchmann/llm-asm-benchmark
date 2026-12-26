	.file	"hand_rn_bicg.c"
	.text
	.p2align 4
	.globl	fwd_bwd_apply
	.type	fwd_bwd_apply, @function
fwd_bwd_apply:
	pushq	%r15
	movq	%rcx, %r15
	pushq	%r14
	movq	%r9, %r14
	pushq	%r13
	pushq	%r12
	movq	%rdi, %r12
	movq	%rsi, %rdi
	pushq	%rbp
	movq	%r8, %rbp
	pushq	%rbx
	movq	%rdx, %rbx
	subq	$8, %rsp
	movq	64(%rsp), %r13
	testq	%r13, %r13
	jle	.L5
	leaq	0(,%r13,8), %rdx
	xorl	%esi, %esi
	call	memset
	movq	%rax, %rdi
.L5:
	testq	%r15, %r15
	jle	.L17
	movq	%rbp, %rsi
	movq	%r12, %rcx
	leaq	0(%rbp,%r15,8), %r8
	movq	%rbx, %rdx
	movq	$0x000000000, 0(%rbp)
	leaq	0(,%r13,8), %r9
	testq	%r13, %r13
	jle	.L20
	.p2align 4
	.p2align 3
.L6:
	xorl	%eax, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L8:
	vmovsd	(%rdi,%rax,8), %xmm1
	vmovsd	(%rcx), %xmm0
	vfmadd132sd	(%rdx,%rax,8), %xmm1, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	vmovsd	(%rdx,%rax,8), %xmm0
	vmovsd	0(%rbp), %xmm2
	vfmadd132sd	(%r14,%rax,8), %xmm2, %xmm0
	addq	$1, %rax
	vmovsd	%xmm0, 0(%rbp)
	cmpq	%rax, %r13
	jne	.L8
	addq	$8, %rsi
	addq	$8, %rcx
	addq	%r9, %rdx
	cmpq	%r8, %rsi
	je	.L17
	movq	$0x000000000, (%rsi)
	movq	%rsi, %rbp
	jmp	.L6
.L21:
	movq	$0x000000000, 8(%rsi)
	addq	$16, %rsi
	movq	$0x000000000, 8(%rax)
.L7:
	leaq	8(%rsi), %rax
	cmpq	%r8, %rax
	jne	.L21
.L17:
	addq	$8, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L20:
	movq	%r8, %rax
	subq	%rbp, %rax
	testb	$8, %al
	jne	.L7
	addq	$8, %rsi
	movq	$0x000000000, (%rsi)
	jmp	.L7
	.size	fwd_bwd_apply, .-fwd_bwd_apply
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
