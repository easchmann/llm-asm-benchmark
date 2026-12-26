	.file	"mut_rn_gemm_row_major_U.c"
	.text
	.p2align 4
	.globl	blend_product
	.type	blend_product, @function
blend_product:
	testq	%r8, %r8
	jle	.L22
	pushq	%r15
	movq	%rsi, %r15
	movq	%rdi, %r10
	movq	%r9, %r11
	pushq	%r14
	leaq	0(,%rcx,8), %r14
	pushq	%r13
	leaq	(%rdi,%r14), %rsi
	movq	%r8, %r13
	leaq	0(,%r9,8), %rdi
	pushq	%r12
	movq	%rcx, %r12
	movq	%r15, %rcx
	pushq	%rbp
	movq	%rdx, %rbp
	xorl	%edx, %edx
	pushq	%rbx
	xorl	%ebx, %ebx
	.p2align 4
	.p2align 3
.L3:
	movq	%r10, %rax
	testq	%r12, %r12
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
	movq	%rcx, %r15
	leaq	0(%rbp,%rbx,8), %r8
	xorl	%r9d, %r9d
.L6:
	testq	%r12, %r12
	jg	.L26
	addq	$1, %r9
	addq	$8, %r15
	addq	$8, %r8
	cmpq	%r9, %r11
	jne	.L6
	.p2align 4
	.p2align 3
.L5:
	addq	$1, %rdx
	addq	%r14, %r10
	addq	%r14, %rsi
	addq	%r11, %rbx
	cmpq	%rdx, %r13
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
	movq	%rdx, -8(%rsp)
	.p2align 4
	.p2align 3
.L8:
	movq	%r15, %rdx
	movq	%r10, %rax
	.p2align 5
	.p2align 4
	.p2align 3
.L7:
	vmulsd	(%rdx), %xmm0, %xmm2
	vmovsd	(%rax), %xmm3
	addq	$8, %rax
	addq	%rdi, %rdx
	vfmadd132sd	(%r8), %xmm3, %xmm2
	vmovsd	%xmm2, -8(%rax)
	cmpq	%rsi, %rax
	jne	.L7
	addq	$1, %r9
	addq	$8, %r15
	addq	$8, %r8
	cmpq	%r9, %r11
	jne	.L8
	movq	-8(%rsp), %rdx
	jmp	.L5
.L22:
	ret
	.size	blend_product, .-blend_product
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
