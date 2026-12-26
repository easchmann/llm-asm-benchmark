	.file	"mut_rn_gemm_skip_t_scaling.c"
	.text
	.p2align 4
	.globl	blend_product
	.type	blend_product, @function
blend_product:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	movq	%r8, -8(%rsp)
	testq	%r8, %r8
	jle	.L17
	movq	%rsi, %rbp
	movq	%rdx, %r15
	leaq	0(,%rcx,8), %r14
	xorl	%edx, %edx
	movq	%rcx, %r10
	movq	%rdi, %rbx
	leaq	(%rdi,%r14), %rsi
	xorl	%r13d, %r13d
	xorl	%r12d, %r12d
	movq	%r14, %rcx
	testq	%r9, %r9
	jle	.L17
	.p2align 4
	.p2align 3
.L3:
	leaq	(%r15,%r13,8), %rdi
	leaq	(%rbx,%r12,8), %r14
	xorl	%r11d, %r11d
	xorl	%r8d, %r8d
.L8:
	testq	%r10, %r10
	jg	.L20
	addq	$1, %r8
	addq	%r10, %r11
	addq	$8, %rdi
	cmpq	%r8, %r9
	jne	.L8
	.p2align 4
	.p2align 3
.L6:
	addq	$1, %rdx
	addq	%r10, %r12
	addq	%rcx, %rsi
	addq	%r9, %r13
	cmpq	%rdx, -8(%rsp)
	jne	.L3
.L17:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.p2align 4,,10
	.p2align 3
.L20:
	movq	%r13, -16(%rsp)
	.p2align 4
	.p2align 3
.L5:
	leaq	0(%rbp,%r11,8), %r13
	movq	%r14, %rax
	.p2align 6
	.p2align 4
	.p2align 3
.L4:
	vmulsd	0(%r13), %xmm0, %xmm1
	vmovsd	(%rax), %xmm2
	addq	$8, %rax
	addq	$8, %r13
	vfmadd132sd	(%rdi), %xmm2, %xmm1
	vmovsd	%xmm1, -8(%rax)
	cmpq	%rax, %rsi
	jne	.L4
	addq	$1, %r8
	addq	%r10, %r11
	addq	$8, %rdi
	cmpq	%r8, %r9
	jne	.L5
	movq	-16(%rsp), %r13
	jmp	.L6
	.size	blend_product, .-blend_product
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
