	.file	"mut_rn_trmm_uses_diagonal.c"
	.text
	.p2align 4
	.globl	tri_left_apply
	.type	tri_left_apply, @function
tri_left_apply:
	movq	%rsi, %r10
	testq	%rsi, %rsi
	jle	.L14
	pushq	%rbx
	movq	%rdx, %r11
	movq	%rcx, %rsi
	leaq	0(,%rcx,8), %r9
	xorl	%ebx, %ebx
	testq	%rcx, %rcx
	jle	.L12
	.p2align 4
	.p2align 3
.L3:
	movq	%r11, %rcx
	movq	%rdi, %rdx
	xorl	%r8d, %r8d
	.p2align 4
	.p2align 3
.L8:
	cmpq	%r8, %rsi
	jle	.L7
	vmovsd	(%rdx), %xmm2
	movq	%r8, %rax
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmovsd	(%rcx,%rax,8), %xmm1
	vmulsd	(%rdi,%rax,8), %xmm1, %xmm1
	addq	$1, %rax
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	cmpq	%rax, %rsi
	jne	.L4
.L7:
	vmulsd	(%rdx), %xmm0, %xmm1
	addq	$1, %r8
	addq	%r9, %rcx
	addq	$8, %rdx
	vmovsd	%xmm1, -8(%rdx)
	cmpq	%r8, %rsi
	jne	.L8
	addq	$1, %rbx
	addq	%r9, %rdi
	cmpq	%rbx, %r10
	jne	.L3
.L12:
	popq	%rbx
	ret
.L14:
	ret
	.size	tri_left_apply, .-tri_left_apply
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
