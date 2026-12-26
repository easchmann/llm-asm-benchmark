	.file	"mut_rn_mvt_transposes_swapped.c"
	.text
	.p2align 4
	.globl	cross_accumulate
	.type	cross_accumulate, @function
cross_accumulate:
	testq	%rdx, %rdx
	jle	.L16
	movq	%rcx, %r10
	leaq	0(,%rdx,8), %rcx
	pushq	%r12
	movq	%rdi, %r11
	pushq	%rbp
	leaq	(%rdi,%rcx), %rdi
	movq	%r10, %r12
	xorl	%ebp, %ebp
	pushq	%rbx
	movq	%rdx, %rbx
	.p2align 4
	.p2align 3
.L5:
	vmovsd	(%r8), %xmm1
	movq	%r11, %rax
	movq	%r12, %rdx
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmovsd	(%rdx), %xmm0
	vmulsd	(%rax), %xmm0, %xmm0
	addq	$8, %rax
	addq	%rcx, %rdx
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8)
	cmpq	%rax, %rdi
	jne	.L4
	leaq	1(%rbp), %rax
	addq	$8, %r8
	addq	$8, %r12
	cmpq	%rax, %rbx
	je	.L17
	movq	%rax, %rbp
	jmp	.L5
	.p2align 4,,10
	.p2align 3
.L17:
	leaq	(%r9,%rcx), %rdi
	xorl	%r8d, %r8d
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rsi), %xmm1
	movq	%r9, %rax
	movq	%r10, %rdx
	.p2align 5
	.p2align 4
	.p2align 3
.L7:
	vmovsd	(%rdx), %xmm0
	vmulsd	(%rax), %xmm0, %xmm0
	addq	$8, %rax
	addq	%rcx, %rdx
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	cmpq	%rax, %rdi
	jne	.L7
	leaq	1(%r8), %rax
	addq	$8, %rsi
	addq	$8, %r10
	cmpq	%r8, %rbp
	je	.L11
	movq	%rax, %r8
	jmp	.L6
	.p2align 4,,10
	.p2align 3
.L11:
	popq	%rbx
	popq	%rbp
	popq	%r12
	ret
.L16:
	ret
	.size	cross_accumulate, .-cross_accumulate
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
