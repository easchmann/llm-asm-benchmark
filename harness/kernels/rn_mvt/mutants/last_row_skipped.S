	.file	"mut_rn_mvt_last_row_skipped.c"
	.text
	.p2align 4
	.globl	cross_accumulate
	.type	cross_accumulate, @function
cross_accumulate:
	movq	%rdi, %r11
	leaq	-1(%rdx), %rdi
	pushq	%r13
	movq	%rdx, %r10
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	testq	%rdi, %rdi
	jle	.L2
	leaq	0(,%rdx,8), %rbx
	movq	%rcx, %r13
	xorl	%r12d, %r12d
	leaq	(%r11,%rbx), %rbp
	.p2align 4
	.p2align 3
.L3:
	vmovsd	(%r8), %xmm1
	movq	%r11, %rax
	movq	%r13, %rdx
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmovsd	(%rdx), %xmm0
	vmulsd	(%rax), %xmm0, %xmm0
	addq	$8, %rax
	addq	%rbx, %rdx
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8)
	cmpq	%rax, %rbp
	jne	.L4
	addq	$1, %r12
	addq	$8, %r8
	addq	$8, %r13
	cmpq	%rdi, %r12
	jne	.L3
.L5:
	testq	%rdi, %rdi
	jne	.L19
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	ret
.L19:
	movq	%rsi, %rdx
	leaq	0(,%r10,8), %r8
	xorl	%esi, %esi
	.p2align 4
	.p2align 3
.L8:
	vmovsd	(%rdx), %xmm1
	xorl	%eax, %eax
	.p2align 5
	.p2align 4
	.p2align 3
.L7:
	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	(%r9,%rax,8), %xmm0, %xmm0
	addq	$1, %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	cmpq	%rdi, %rax
	jne	.L7
	addq	$1, %rsi
	addq	%r8, %rcx
	addq	$8, %rdx
	cmpq	%r10, %rsi
	jne	.L8
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	ret
.L2:
	cmpq	$1, %rdx
	je	.L5
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	ret
	.size	cross_accumulate, .-cross_accumulate
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
