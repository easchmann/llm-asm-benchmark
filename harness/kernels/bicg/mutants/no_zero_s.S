# mutant: s is not set to zero first (its initial contents are undefined)
	.file	"no_zero_s.c"
	.text
	.p2align 4
	.globl	bicg
	.type	bicg, @function
bicg:
	testq	%rsi, %rsi
	jle	.L17
	movq	%rsi, %rax
	pushq	%rbx
	movq	%r8, %r10
	movq	16(%rsp), %rsi
	movq	$0x000000000, (%r8)
	leaq	0(,%rdi,8), %rbx
	leaq	(%r8,%rax,8), %r11
	testq	%rdi, %rdi
	jle	.L21
	.p2align 4
	.p2align 3
.L3:
	xorl	%eax, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rcx,%rax,8), %xmm1
	vmovsd	(%rsi), %xmm0
	vfmadd132sd	(%rdx,%rax,8), %xmm1, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	vmovsd	(%rdx,%rax,8), %xmm0
	vmovsd	(%r8), %xmm2
	vfmadd132sd	(%r9,%rax,8), %xmm2, %xmm0
	addq	$1, %rax
	vmovsd	%xmm0, (%r8)
	cmpq	%rax, %rdi
	jne	.L6
	addq	$8, %r10
	addq	$8, %rsi
	addq	%rbx, %rdx
	cmpq	%r11, %r10
	je	.L15
	movq	$0x000000000, (%r10)
	movq	%r10, %r8
	jmp	.L3
.L22:
	movq	$0x000000000, 8(%r10)
	addq	$16, %r10
	movq	$0x000000000, 8(%rax)
.L5:
	leaq	8(%r10), %rax
	cmpq	%r11, %rax
	jne	.L22
.L15:
	popq	%rbx
	ret
.L21:
	movq	%r11, %rax
	subq	%r8, %rax
	testb	$8, %al
	jne	.L5
	addq	$8, %r10
	movq	$0x000000000, (%r10)
	jmp	.L5
.L17:
	ret
	.size	bicg, .-bicg
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
