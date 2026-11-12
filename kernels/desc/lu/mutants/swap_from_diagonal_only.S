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
	testq	%rdi, %rdi
	jle	.L21
	movq	%rsi, %r9
	movq	%rdx, %r13
	leaq	8(,%rdi,8), %r12
	leaq	(%rsi,%r12), %rbx
	leaq	-8(%r12), %r8
	leaq	(%r8,%rsi), %rbp
	movq	%rdi, %r14
	movl	$0, %r11d
	movl	$0, %r15d
	movq	$0, -8(%rsp)
	vxorpd	%xmm3, %xmm3, %xmm3
	vmovq	.LC0(%rip), %xmm2
	jmp	.L16
.L25:
	cmpq	%r15, %rcx
	jne	.L31
.L8:
	leaq	(%r11,%rbp), %rax
	movq	%r10, %rdx
	.p2align 5
.L10:
	vmovsd	(%rax), %xmm0
	vdivsd	(%r9,%r11), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$1, %rdx
	addq	%r8, %rax
	cmpq	%rdx, %rdi
	jne	.L10
.L11:
	cmpq	%r10, %rdi
	je	.L1
.L19:
	movq	%r14, %r15
	subq	%rdi, %r15
	movq	%rdi, %rsi
	negq	%rsi
	leaq	0(%rbp,%r14,8), %rcx
	movq	%rbx, %rdx
	movq	%r10, %r14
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
	addq	$1, %r14
	addq	%r8, %rdx
	subq	%rdi, %rsi
	addq	%r8, %rcx
	cmpq	%r14, %rdi
	jne	.L13
	addq	%r12, %rbx
	leaq	(%r15,%r14,2), %r14
	addq	%r12, %r11
	movq	%r10, %r15
.L16:
	leaq	1(%r15), %r10
	cmpq	%r10, %rdi
	jle	.L3
	leaq	(%r11,%rbp), %rsi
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
	movq	%rcx, -8(%r13,%r10,8)
	movq	%rcx, %rdx
	imulq	%rax, %rdx
	addq	%r15, %rdx
	leaq	(%r9,%rdx,8), %rdx
	vucomisd	(%rdx), %xmm3
	jp	.L25
	jne	.L25
	cmpq	$0, -8(%rsp)
	jne	.L11
	movq	%r10, -8(%rsp)
	jmp	.L19
.L31:
	cmpq	%r15, %rax
	jle	.L8
	leaq	(%r9,%r11), %rcx
	movq	%rdx, %rax
	leaq	(%r9,%r14,8), %rdx
	.p2align 5
.L9:
	vmovsd	(%rcx), %xmm0
	vmovsd	(%rax), %xmm1
	vmovsd	%xmm1, (%rcx)
	vmovsd	%xmm0, (%rax)
	addq	$8, %rcx
	addq	$8, %rax
	cmpq	%rdx, %rcx
	jne	.L9
	jmp	.L8
.L21:
	movq	$0, -8(%rsp)
.L1:
	movq	-8(%rsp), %rax
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.L3:
	movq	%r15, -8(%r13,%r10,8)
	vucomisd	(%r9,%r11), %xmm3
	jp	.L1
	vxorpd	%xmm0, %xmm0, %xmm0
	vucomisd	(%r9,%r11), %xmm0
	jne	.L1
	movq	-8(%rsp), %rax
	testq	%rax, %rax
	cmove	%r10, %rax
	movq	%rax, -8(%rsp)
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
