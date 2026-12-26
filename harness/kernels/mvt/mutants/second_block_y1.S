# mutant (held-out class "second block"): columns in blocks of 512; from the second block on, y_1 is indexed
# relative to the block start
	.file	"second_block_y1.c"
	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
mvt:
	movq	%rdi, %r10
	testq	%rdi, %rdi
	jle	.L16
	pushq	%r15
	movq	%r9, %rax
	movq	%rdx, %r11
	movq	%rcx, %rdi
	pushq	%r14
	leaq	0(,%r10,8), %r9
	movq	%r8, %r15
	pushq	%r13
	movq	%rax, %r13
	pushq	%r12
	xorl	%r12d, %r12d
	pushq	%rbp
	movq	%rsi, %rbp
	pushq	%rbx
	movq	%rax, -8(%rsp)
	.p2align 4
	.p2align 3
.L8:
	movq	%r12, %r14
	addq	$512, %r12
	movq	%r10, %rdx
	movq	%rbp, %rcx
	cmpq	%r10, %r12
	movq	%r13, %rsi
	cmovle	%r12, %rdx
	xorl	%r8d, %r8d
	movq	%rdx, %rbx
	subq	%r14, %rbx
	salq	$3, %rbx
	.p2align 4
	.p2align 3
.L3:
	cmpq	%r14, %rdx
	jle	.L7
	vmovsd	(%rcx), %xmm1
	xorl	%eax, %eax
	.p2align 5
	.p2align 4
	.p2align 3
.L4:
	vmovsd	(%rsi,%rax), %xmm0
	vmulsd	(%rdi,%rax), %xmm0, %xmm0
	addq	$8, %rax
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx)
	cmpq	%rax, %rbx
	jne	.L4
.L7:
	leaq	1(%r8), %rax
	addq	%r9, %rsi
	addq	$8, %rcx
	cmpq	%rax, %r10
	je	.L5
	movq	%rax, %r8
	jmp	.L3
	.p2align 4,,10
	.p2align 3
.L5:
	addq	$4096, %r13
	cmpq	%r10, %r12
	jl	.L8
	movq	-8(%rsp), %rax
	movq	%r15, %rdx
	leaq	(%r15,%r9), %rdi
	xorl	%r10d, %r10d
	.p2align 4
	.p2align 3
.L9:
	vmovsd	(%r11), %xmm1
	movq	%rdx, %rcx
	movq	%rax, %rsi
	.p2align 5
	.p2align 4
	.p2align 3
.L10:
	vmovsd	(%rsi), %xmm0
	vmulsd	(%rcx), %xmm0, %xmm0
	addq	$8, %rcx
	addq	%r9, %rsi
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r11)
	cmpq	%rcx, %rdi
	jne	.L10
	leaq	1(%r10), %rcx
	addq	$8, %r11
	addq	$8, %rax
	cmpq	%r10, %r8
	je	.L14
	movq	%rcx, %r10
	jmp	.L9
.L14:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L16:
	ret
	.size	mvt, .-mvt
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
