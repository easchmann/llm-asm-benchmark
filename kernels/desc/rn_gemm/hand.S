	.file	"hand_rn_gemm.c"
	.text
	.p2align 4
	.globl	blend_product
	.type	blend_product, @function
blend_product:
	testq	%r8, %r8
	jle	.L22
	pushq	%r15
	movq	%rcx, %r10
	movq	%r9, %r11
	movq	%rdi, %r9
	pushq	%r14
	leaq	0(,%rcx,8), %r14
	xorl	%ecx, %ecx
	pushq	%r13
	movq	%r8, %r13
	pushq	%r12
	xorl	%r12d, %r12d
	pushq	%rbp
	movq	%rdx, %rbp
	pushq	%rbx
	movq	%rsi, %rbx
	leaq	(%rdi,%r14), %rsi
	.p2align 4
	.p2align 3
.L3:
	movq	%r9, %rax
	testq	%r10, %r10
	jle	.L10
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmulsd	(%rax), %xmm1, %xmm2
	addq	$8, %rax
	vmovsd	%xmm2, -8(%rax)
	cmpq	%rsi, %rax
	jne	.L4
.L10:
	testq	%r11, %r11
	jle	.L5
	leaq	0(%rbp,%r12,8), %rdi
	xorl	%edx, %edx
	xorl	%r8d, %r8d
.L6:
	testq	%r10, %r10
	jg	.L8
	addq	$1, %r8
	addq	%r10, %rdx
	addq	$8, %rdi
	cmpq	%r8, %r11
	jne	.L6
	.p2align 4
	.p2align 3
.L5:
	addq	$1, %rcx
	addq	%r14, %r9
	addq	%r14, %rsi
	addq	%r11, %r12
	cmpq	%rcx, %r13
	jne	.L3
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.p2align 4,,10
	.p2align 3
.L26:
	addq	$1, %r8
	addq	%r10, %rdx
	addq	$8, %rdi
	cmpq	%r8, %r11
	je	.L5
.L8:
	leaq	(%rbx,%rdx,8), %r15
	movq	%r9, %rax
	.p2align 5
	.p2align 4
	.p2align 3
.L7:
	vmulsd	(%r15), %xmm0, %xmm2
	vmovsd	(%rax), %xmm3
	addq	$8, %rax
	addq	$8, %r15
	vfmadd132sd	(%rdi), %xmm3, %xmm2
	vmovsd	%xmm2, -8(%rax)
	cmpq	%rsi, %rax
	jne	.L7
	jmp	.L26
.L22:
	ret
	.size	blend_product, .-blend_product
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
