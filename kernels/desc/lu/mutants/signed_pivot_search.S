	.file	"hand_lu.c"
	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	movq	%rdx, -8(%rsp)
	testq	%rdi, %rdi
	jle	.L21
	movq	%rsi, %r9
	leaq	8(,%rdi,8), %r14
	leaq	(%rsi,%r14), %rbp
	leaq	-8(%r14), %r8
	leaq	(%rsi,%r8), %r11
	movq	%r11, %rbx
	movq	%rdi, %r12
	negq	%r12
	salq	$3, %r12
	movl	$0, %r13d
	movl	$0, %r15d
	movq	$0, -16(%rsp)
	vxorpd	%xmm2, %xmm2, %xmm2
	jmp	.L16
	.p2align 6
.L4:
	addq	$1, %rax
	addq	%r8, %rcx
	cmpq	%rax, %rdi
	je	.L31
.L5:
	movq	%rdi, %rdx
	imulq	%rsi, %rdx
	addq	%r15, %rdx
	vmovsd	(%rcx), %xmm0
	vcomisd	(%r9,%rdx,8), %xmm0
	jbe	.L4
	movq	%rax, %rsi
	jmp	.L4
.L31:
	movq	-8(%rsp), %rcx
	movq	%rsi, -8(%rcx,%r10,8)
	imulq	%rsi, %rax
	leaq	(%rax,%r15), %rdx
	vucomisd	(%r9,%rdx,8), %xmm2
	jp	.L25
	jne	.L25
	cmpq	$0, -16(%rsp)
	je	.L32
.L11:
	cmpq	%r10, %rdi
	je	.L1
.L19:
	addq	%rdi, %r13
	movq	%rdi, %rsi
	negq	%rsi
	addq	%r8, %rbx
	movq	%rbx, %rcx
	movq	%rbp, %rdx
	movq	%r10, %r15
.L13:
	movq	%rdx, %rax
	.p2align 5
.L14:
	vmovsd	-8(%rdx), %xmm1
	vmulsd	(%rax,%rsi,8), %xmm1, %xmm1
	vmovsd	(%rax), %xmm0
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	cmpq	%rcx, %rax
	jne	.L14
	addq	$1, %r15
	addq	%r8, %rdx
	subq	%rdi, %rsi
	addq	%r8, %rcx
	cmpq	%r15, %rdi
	jne	.L13
	addq	%r14, %rbp
	addq	%r14, %r11
	movq	%r10, %r15
.L16:
	leaq	1(%r15), %r10
	cmpq	%r10, %rdi
	jle	.L3
	movq	%r11, %rcx
	movq	%r10, %rax
	movq	%r15, %rsi
	jmp	.L5
.L25:
	cmpq	%r15, %rsi
	jne	.L33
.L8:
	movq	%r11, %rax
	movq	%r10, %rdx
	.p2align 5
.L10:
	vmovsd	(%rax), %xmm0
	vdivsd	(%r11,%r12), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$1, %rdx
	addq	%r8, %rax
	cmpq	%rdx, %rdi
	jne	.L10
	jmp	.L11
.L33:
	leaq	(%r9,%r13,8), %rdx
	subq	%r13, %rax
	.p2align 5
.L9:
	vmovsd	(%rdx), %xmm0
	vmovsd	(%rdx,%rax,8), %xmm1
	vmovsd	%xmm1, (%rdx)
	vmovsd	%xmm0, (%rdx,%rax,8)
	addq	$8, %rdx
	cmpq	%rbx, %rdx
	jne	.L9
	jmp	.L8
.L32:
	movq	%r10, -16(%rsp)
	jmp	.L19
.L21:
	movq	$0, -16(%rsp)
.L1:
	movq	-16(%rsp), %rax
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L3:
	movq	-8(%rsp), %rax
	movq	%r15, -8(%rax,%r10,8)
	vucomisd	(%r11,%r12), %xmm2
	jp	.L1
	vxorpd	%xmm0, %xmm0, %xmm0
	vucomisd	(%r11,%r12), %xmm0
	jne	.L1
	movq	-16(%rsp), %rax
	testq	%rax, %rax
	cmove	%r10, %rax
	movq	%rax, -16(%rsp)
	jmp	.L11
	.size	lu, .-lu
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
