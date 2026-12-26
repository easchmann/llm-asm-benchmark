# mutant: the row stride of A is n instead of m (A taken as m x n)
	.file	"row_stride_n.c"
	.text
	.p2align 4
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%r14
	movq	%rdx, %r14
	pushq	%r13
	movq	%r9, %r13
	pushq	%r12
	movq	%rsi, %r12
	pushq	%rbp
	movq	%rdi, %rbp
	pushq	%rbx
	movq	%r8, %rbx
	testq	%rdi, %rdi
	jle	.L5
	leaq	0(,%rdi,8), %rdx
	xorl	%esi, %esi
	movq	%rcx, %rdi
	call	memset
	movq	%rax, %rcx
.L5:
	testq	%r12, %r12
	jle	.L12
	movq	$0x000000000, (%rbx)
	movq	48(%rsp), %rsi
	movq	%rbx, %r8
	leaq	0(,%r12,8), %rdi
	xorl	%r9d, %r9d
	testq	%rbp, %rbp
	jle	.L15
	.p2align 4
	.p2align 3
.L6:
	movq	%r14, %rdx
	xorl	%eax, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L8:
	vmovsd	(%rcx,%rax,8), %xmm1
	vmovsd	(%rsi), %xmm0
	vfmadd132sd	(%rdx), %xmm1, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	vmovsd	(%rdx), %xmm0
	vmovsd	(%rbx), %xmm2
	addq	%rdi, %rdx
	vfmadd132sd	0(%r13,%rax,8), %xmm2, %xmm0
	addq	$1, %rax
	vmovsd	%xmm0, (%rbx)
	cmpq	%rax, %rbp
	jne	.L8
	addq	$1, %r9
	addq	$8, %r8
	addq	$8, %r14
	addq	$8, %rsi
	cmpq	%r9, %r12
	je	.L12
	movq	$0x000000000, (%r8)
	movq	%r8, %rbx
	jmp	.L6
.L15:
	xorl	%eax, %eax
	jmp	.L7
	.p2align 5
	.p2align 4,,10
	.p2align 3
.L16:
	movq	$0x000000000, (%r8)
.L7:
	addq	$1, %rax
	addq	$8, %r8
	cmpq	%rax, %r12
	jne	.L16
.L12:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	ret
	.size	bicg, .-bicg
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
