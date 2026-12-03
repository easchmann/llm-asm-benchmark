	.file	"mut_rn_trmm_missing_factor.c"
	.text
	.p2align 4
	.globl	tri_left_apply
	.type	tri_left_apply, @function
tri_left_apply:
	movq	%rsi, %r11
	testq	%rsi, %rsi
	jle	.L14
	movq	%rcx, %rsi
	leaq	0(,%rcx,8), %r9
	testq	%rcx, %rcx
	jle	.L14
	cmpq	$1, %rcx
	je	.L14
	pushq	%rbx
	xorl	%r10d, %r10d
	movq	%rdx, %rbx
	.p2align 4
	.p2align 3
.L5:
	movq	%rbx, %rcx
	movq	%rdi, %rdx
	movl	$1, %r8d
	.p2align 4
	.p2align 3
.L4:
	vmovsd	(%rdx), %xmm1
	movq	%r8, %rax
	.p2align 5
	.p2align 4
	.p2align 3
.L3:
	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	(%rdi,%rax,8), %xmm0, %xmm0
	addq	$1, %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	cmpq	%rax, %rsi
	jg	.L3
	addq	$1, %r8
	addq	$8, %rdx
	addq	%r9, %rcx
	cmpq	%r8, %rsi
	jne	.L4
	addq	$1, %r10
	addq	%r9, %rdi
	cmpq	%r10, %r11
	jne	.L5
	popq	%rbx
	ret
.L14:
	ret
	.size	tri_left_apply, .-tri_left_apply
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
