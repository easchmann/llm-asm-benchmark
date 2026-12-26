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
	movq	%rdx, -16(%rsp)
	testq	%rdi, %rdi
	jle	.L17
	movq	%rdi, %r8
	movq	%rsi, %rbx
	leaq	8(,%rdi,8), %rax
	movq	%rax, -8(%rsp)
	leaq	0(,%rdi,8), %rdi
	leaq	(%rdi,%rsi), %r11
	movq	%r11, %rax
	movq	%r11, %r14
	movq	%r8, %r12
	negq	%r12
	salq	$3, %r12
	movl	$0, %r15d
	movl	$0, %r10d
	vxorpd	%xmm3, %xmm3, %xmm3
	vmovq	.LC0(%rip), %xmm2
	jmp	.L13
.L27:
	leaq	(%rbx,%r15,8), %rcx
	subq	%r15, %rdx
	.p2align 5
.L8:
	vmovsd	(%rcx), %xmm0
	vmovsd	(%rcx,%rdx,8), %xmm1
	vmovsd	%xmm1, (%rcx)
	vmovsd	%xmm0, (%rcx,%rdx,8)
	addq	$8, %rcx
	cmpq	%r14, %rcx
	jne	.L8
	jmp	.L16
.L12:
	movq	-24(%rsp), %r14
	movq	-8(%rsp), %rsi
	addq	%rsi, %r11
	addq	%rsi, %rax
	movq	%r13, %r10
.L13:
	leaq	1(%r10), %r13
	cmpq	%r13, %r8
	jle	.L3
	movq	%rax, %r9
	movq	%r13, %rdx
	movq	%r10, %rsi
	.p2align 6
.L5:
	vmovsd	(%r9), %xmm0
	vandpd	%xmm2, %xmm0, %xmm1
	movq	%r8, %rcx
	imulq	%rsi, %rcx
	addq	%r10, %rcx
	vmovsd	(%rbx,%rcx,8), %xmm0
	vandpd	%xmm2, %xmm0, %xmm0
	vucomisd	%xmm0, %xmm1
	cmova	%rdx, %rsi
	addq	$1, %rdx
	addq	%rdi, %r9
	cmpq	%rdx, %r8
	jne	.L5
	movq	-16(%rsp), %rcx
	movq	%rsi, -8(%rcx,%r13,8)
	imulq	%rsi, %rdx
	leaq	(%rdx,%r10), %rcx
	vucomisd	(%rbx,%rcx,8), %xmm3
	jp	.L20
	je	.L1
.L20:
	cmpq	%r10, %rsi
	jne	.L27
.L16:
	movq	%r11, %rcx
	movq	%r13, %rdx
	.p2align 5
.L9:
	vmovsd	(%rcx), %xmm0
	vdivsd	(%r11,%r12), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx)
	movq	%rdx, %r10
	addq	$1, %rdx
	addq	%rdi, %rcx
	cmpq	%rdx, %r8
	jne	.L9
	leaq	8(%r11), %rcx
	movq	%rdx, %rbp
	addq	%rdx, %r15
	negq	%rdx
	addq	%rdi, %r14
	movq	%r14, %rsi
	movq	%r13, %r9
	movq	%r14, -24(%rsp)
.L10:
	movq	%rcx, %r14
	.p2align 6
.L11:
	vmovsd	-8(%rcx), %xmm1
	vmulsd	(%r14,%rdx,8), %xmm1, %xmm1
	vmovsd	(%r14), %xmm0
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14)
	addq	$8, %r14
	cmpq	%rsi, %r14
	jne	.L11
	leaq	1(%r9), %r14
	addq	%rdi, %rcx
	subq	%rbp, %rdx
	addq	%rdi, %rsi
	cmpq	%r9, %r10
	je	.L12
	movq	%r14, %r9
	jmp	.L10
.L17:
	movl	$0, %r13d
	jmp	.L1
.L3:
	movq	-16(%rsp), %rsi
	movq	%r10, -8(%rsi,%r13,8)
	vucomisd	(%rax,%r12), %xmm3
	jp	.L14
	je	.L1
.L14:
	cmpq	%r13, %r8
	jne	.L16
	movl	$0, %r13d
.L1:
	movq	%r13, %rax
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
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
