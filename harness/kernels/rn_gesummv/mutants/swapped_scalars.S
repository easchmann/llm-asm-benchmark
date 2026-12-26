	.file	"mut_rn_gesummv_swapped_scalars.c"
	.text
	.p2align 4
	.globl	combo_matvec
	.type	combo_matvec, @function
combo_matvec:
	testq	%rdx, %rdx
	jle	.L18
	pushq	%r15
	leaq	0(,%rdx,8), %r15
	pushq	%r14
	leaq	(%rdi,%r15), %rax
	movq	%rsi, %r14
	pushq	%r13
	movq	%rdx, %r13
	pushq	%r12
	movq	%r8, %r12
	pushq	%rbp
	movq	%rcx, %rbp
	pushq	%rbx
	movq	%rdi, %rbx
	subq	$40, %rsp
	cmpq	%rax, %rcx
	jnb	.L12
	leaq	(%rcx,%r15), %rax
	cmpq	%rax, %rdi
	jb	.L10
.L12:
	movq	%r15, %rdx
	xorl	%esi, %esi
	movq	%rbp, %rdi
	movq	%r9, 24(%rsp)
	vmovsd	%xmm1, 16(%rsp)
	vmovsd	%xmm0, 8(%rsp)
	call	memset
	movq	%r15, %rdx
	xorl	%esi, %esi
	movq	%rbx, %rdi
	call	memset
	vmovsd	8(%rsp), %xmm0
	vmovsd	16(%rsp), %xmm1
	movq	24(%rsp), %r9
.L5:
	movq	%r14, %rdx
	leaq	(%r9,%r15), %rcx
	.p2align 4
	.p2align 3
.L6:
	xorl	%eax, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L7:
	vmovsd	(%r12,%rax,8), %xmm2
	vmovsd	0(%rbp,%rax,8), %xmm3
	movq	%rax, %rsi
	vfmadd132sd	(%r9), %xmm3, %xmm2
	vmovsd	%xmm2, 0(%rbp,%rax,8)
	vmovsd	(%rdx,%rax,8), %xmm2
	vmovsd	(%rbx,%rax,8), %xmm4
	vfmadd132sd	(%r9), %xmm4, %xmm2
	vmovsd	%xmm2, (%rbx,%rax,8)
	leaq	1(%rax), %rax
	cmpq	%rax, %r13
	jne	.L7
	addq	$8, %r9
	addq	%r15, %r12
	addq	%r15, %rdx
	cmpq	%rcx, %r9
	jne	.L6
	xorl	%eax, %eax
	.p2align 5
	.p2align 4
	.p2align 3
.L8:
	vmulsd	(%rbx,%rax,8), %xmm1, %xmm2
	movq	%rax, %rdx
	vfmadd231sd	0(%rbp,%rax,8), %xmm0, %xmm2
	vmovsd	%xmm2, (%rbx,%rax,8)
	addq	$1, %rax
	cmpq	%rdx, %rsi
	jne	.L8
	addq	$40, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L10:
	xorl	%eax, %eax
	.p2align 5
	.p2align 4
	.p2align 3
.L3:
	movq	$0x000000000, 0(%rbp,%rax,8)
	movq	$0x000000000, (%rbx,%rax,8)
	addq	$1, %rax
	cmpq	%rax, %r13
	jne	.L3
	jmp	.L5
.L18:
	ret
	.size	combo_matvec, .-combo_matvec
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
