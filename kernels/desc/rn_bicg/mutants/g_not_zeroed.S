	.file	"mut_rn_bicg_g_not_zeroed.c"
	.text
	.p2align 4
	.globl	fwd_bwd_apply
	.type	fwd_bwd_apply, @function
fwd_bwd_apply:
	pushq	%rbx
	movq	16(%rsp), %r10
	testq	%rcx, %rcx
	jle	.L15
	movq	$0x000000000, (%r8)
	movq	%r8, %r11
	leaq	0(,%r10,8), %rbx
	leaq	(%r8,%rcx,8), %rcx
	testq	%r10, %r10
	jle	.L18
	.p2align 4
	.p2align 3
.L3:
	xorl	%eax, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmovsd	(%rdi), %xmm0
	vfmadd132sd	(%rdx,%rax,8), %xmm1, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)
	vmovsd	(%rdx,%rax,8), %xmm0
	vmovsd	(%r8), %xmm2
	vfmadd132sd	(%r9,%rax,8), %xmm2, %xmm0
	addq	$1, %rax
	vmovsd	%xmm0, (%r8)
	cmpq	%rax, %r10
	jne	.L6
	addq	$8, %r11
	addq	$8, %rdi
	addq	%rbx, %rdx
	cmpq	%rcx, %r11
	je	.L15
	movq	$0x000000000, (%r11)
	movq	%r11, %r8
	jmp	.L3
.L19:
	movq	$0x000000000, 8(%r11)
	addq	$16, %r11
	movq	$0x000000000, 8(%rax)
.L5:
	leaq	8(%r11), %rax
	cmpq	%rcx, %rax
	jne	.L19
.L15:
	popq	%rbx
	ret
.L18:
	movq	%rcx, %rax
	subq	%r8, %rax
	testb	$8, %al
	jne	.L5
	addq	$8, %r11
	movq	$0x000000000, (%r11)
	jmp	.L5
	.size	fwd_bwd_apply, .-fwd_bwd_apply
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
