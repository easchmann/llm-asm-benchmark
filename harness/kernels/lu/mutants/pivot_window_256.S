# mutant (held-out class "larger sizes"): the pivot search only looks at the next 256 rows
	.file	"pivot_window_256.c"
	.text
	.p2align 4
	.globl	lu
	.type	lu, @function
lu:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	movq	%rdx, -32(%rsp)
	testq	%rdi, %rdi
	jle	.L20
	movq	%rsi, %rbp
	movq	%rdi, %rdx
	movq	%rdi, %rax
	movq	%rdi, %r14
	leaq	8(,%rdi,8), %rbx
	negq	%rdx
	vxorpd	%xmm3, %xmm3, %xmm3
	movq	$0, -48(%rsp)
	leaq	(%rsi,%rbx), %r13
	leaq	-8(%rbx), %rsi
	movq	$0, -40(%rsp)
	vmovq	.LC0(%rip), %xmm2
	leaq	0(%rbp,%rsi), %r15
	movq	%rbx, -24(%rsp)
	leaq	0(,%rdx,8), %rbx
	movq	%r15, -16(%rsp)
	movq	%rbx, -8(%rsp)
	xorl	%ebx, %ebx
	.p2align 4
	.p2align 3
.L18:
	leaq	256(%rbx), %r11
	leaq	1(%rbx), %r12
	cmpq	%rax, %r11
	cmovg	%rax, %r11
	cmpq	%r12, %r11
	jle	.L3
	movq	%r14, %r9
	movq	%r15, %rcx
	movq	%r12, %rdx
	movq	%rbx, %r10
	.p2align 6
	.p2align 4
	.p2align 3
.L6:
	movq	%rax, %rdi
	vmovsd	(%rcx), %xmm1
	imulq	%r10, %rdi
	vandpd	%xmm2, %xmm1, %xmm1
	leaq	(%rbx,%rdi), %r8
	leaq	0(%rbp,%r8,8), %r8
	vmovsd	(%r8), %xmm0
	vandpd	%xmm2, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm1
	jbe	.L4
	movq	%r9, %rdi
	movq	%rcx, %r8
	movq	%rdx, %r10
.L4:
	addq	$1, %rdx
	addq	%rsi, %rcx
	addq	%rax, %r9
	cmpq	%rdx, %r11
	jne	.L6
	vucomisd	(%r8), %xmm3
	movq	-32(%rsp), %rcx
	movq	%r10, -8(%rcx,%r12,8)
	jp	.L24
	jne	.L24
.L7:
	movq	-40(%rsp), %rbx
	testq	%rbx, %rbx
	cmove	%r12, %rbx
	movq	%rbx, -40(%rsp)
	cmpq	%r12, %rax
	je	.L1
.L32:
	movq	-48(%rsp), %rdi
	movq	-16(%rsp), %rbx
	movq	%r13, %rcx
	movq	%r12, %r9
	subq	%r14, %rdi
	leaq	(%rbx,%r14,8), %r8
	.p2align 4
	.p2align 3
.L16:
	movq	%rcx, %rdx
	.p2align 5
	.p2align 4
	.p2align 3
.L17:
	vmovsd	(%rdx), %xmm4
	vmovsd	-8(%rcx), %xmm0
	vfnmadd132sd	(%rdx,%rdi,8), %xmm4, %xmm0
	addq	$8, %rdx
	vmovsd	%xmm0, -8(%rdx)
	cmpq	%r8, %rdx
	jne	.L17
	addq	$1, %r9
	addq	%rsi, %rcx
	leaq	(%rdx,%rsi), %r8
	subq	%rax, %rdi
	cmpq	%r9, %rax
	jne	.L16
	movq	-24(%rsp), %rbx
	addq	%rax, -48(%rsp)
	addq	%rax, %r14
	addq	%rbx, %r13
	addq	%rbx, %r15
	movq	%r12, %rbx
	jmp	.L18
.L24:
	cmpq	%r10, %rbx
	jne	.L9
.L13:
	cmpq	%r12, %rax
	jle	.L1
	movq	-8(%rsp), %rdi
	movq	%r15, %rdx
	movq	%r12, %rcx
	.p2align 5
	.p2align 4
	.p2align 3
.L10:
	addq	$1, %rcx
	vmovsd	(%rdx), %xmm0
	vdivsd	-8(%r13,%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	%rsi, %rdx
	cmpq	%rcx, %rax
	jne	.L10
	cmpq	%r12, %rax
	jne	.L32
.L1:
	movq	-40(%rsp), %rax
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L3:
	movq	-8(%rsp), %rcx
	vmovsd	-8(%r13,%rcx), %xmm0
	movq	-32(%rsp), %rcx
	vucomisd	%xmm3, %xmm0
	movq	%rbx, -8(%rcx,%r12,8)
	jp	.L13
	je	.L7
	jmp	.L13
.L9:
	movq	-48(%rsp), %rbx
	leaq	0(%rbp,%r14,8), %rcx
	leaq	0(%rbp,%rbx,8), %rdx
	subq	%rbx, %rdi
	.p2align 5
	.p2align 4
	.p2align 3
.L12:
	vmovsd	(%rdx), %xmm0
	vmovsd	(%rdx,%rdi,8), %xmm1
	vmovsd	%xmm1, (%rdx)
	vmovsd	%xmm0, (%rdx,%rdi,8)
	addq	$8, %rdx
	cmpq	%rcx, %rdx
	jne	.L12
	jmp	.L13
.L20:
	movq	$0, -40(%rsp)
	movq	-40(%rsp), %rax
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
