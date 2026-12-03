	.file	"hand_rn_mvt.c"
	.text
	.p2align 4
	.globl	cross_accumulate
	.type	cross_accumulate, @function
cross_accumulate:
	testq	%rdx, %rdx
	jle	.L16
	pushq	%r12
	leaq	0(,%rdx,8), %r11
	xorl	%r10d, %r10d
	pushq	%rbp
	movq	%rdx, %rbp
	pushq	%rbx
	movq	%rdi, %rbx
	movq	%rcx, %rdi
	movq	%rdi, %r12
	leaq	(%rbx,%r11), %rcx
	.p2align 4
	.p2align 3
.L5:
	vmovsd	(%r8), %xmm1
	movq	%rbx, %rax
	movq	%r12, %rdx
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmovsd	(%rdx), %xmm0
	vmulsd	(%rax), %xmm0, %xmm0
	addq	$8, %rax
	addq	%r11, %rdx
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8)
	cmpq	%rax, %rcx
	jne	.L4
	leaq	1(%r10), %rax
	addq	$8, %r8
	addq	$8, %r12
	cmpq	%rax, %rbp
	je	.L17
	movq	%rax, %r10
	jmp	.L5
	.p2align 4,,10
	.p2align 3
.L17:
	movq	%rsi, %rcx
	leaq	(%rsi,%r11), %rsi
	.p2align 4
	.p2align 3
.L6:
	vmovsd	(%rcx), %xmm1
	xorl	%eax, %eax
	.p2align 5
	.p2align 4
	.p2align 3
.L7:
	vmovsd	(%rdi,%rax,8), %xmm0
	vmulsd	(%r9,%rax,8), %xmm0, %xmm0
	movq	%rax, %rdx
	addq	$1, %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx)
	cmpq	%rdx, %r10
	jne	.L7
	addq	$8, %rcx
	addq	%r11, %rdi
	cmpq	%rcx, %rsi
	jne	.L6
	popq	%rbx
	popq	%rbp
	popq	%r12
	ret
.L16:
	ret
	.size	cross_accumulate, .-cross_accumulate
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
