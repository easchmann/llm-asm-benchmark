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
	vxorpd	%xmm3, %xmm3, %xmm3
	vmovq	.LC0(%rip), %xmm2
	jmp	.L16
.L25:
	cmpq	%r15, %rcx
	jne	.L31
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
	movq	%r11, %rsi
	movq	%r10, %rax
	movq	%r15, %rcx
	.p2align 6
.L5:
	vmovsd	(%rsi), %xmm0
	vandpd	%xmm2, %xmm0, %xmm1
	movq	%rdi, %rdx
	imulq	%rcx, %rdx
	addq	%r15, %rdx
	vmovsd	(%r9,%rdx,8), %xmm0
	vandpd	%xmm2, %xmm0, %xmm0
	vucomisd	%xmm0, %xmm1
	cmova	%rax, %rcx
	addq	$1, %rax
	addq	%r8, %rsi
	cmpq	%rax, %rdi
	jne	.L5
	leaq	1(%rcx), %rdx
	movq	-8(%rsp), %rsi
	movq	%rdx, -8(%rsi,%r10,8)
	imulq	%rcx, %rax
	leaq	(%rax,%r15), %rdx
	vucomisd	(%r9,%rdx,8), %xmm3
	jp	.L25
	jne	.L25
	cmpq	$0, -16(%rsp)
	jne	.L11
	movq	%r10, -16(%rsp)
	jmp	.L19
.L31:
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
	movq	%r10, -8(%rax,%r10,8)
	vucomisd	(%r11,%r12), %xmm3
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
	.section	.rodata.cst16,"aM",@progbits,16
	.align 16
.LC0:
	.long	-1
	.long	2147483647
	.long	0
	.long	0
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
