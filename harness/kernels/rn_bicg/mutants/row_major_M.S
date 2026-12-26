	.file	"mut_rn_bicg_row_major_M.c"
	.text
	.p2align 4
	.globl	fwd_bwd_apply
	.type	fwd_bwd_apply, @function
fwd_bwd_apply:
	pushq	%r15
	movq	%r9, %r15
	pushq	%r14
	movq	%rdx, %r14
	pushq	%r13
	movq	%rcx, %r13
	pushq	%r12
	pushq	%rbp
	movq	%rdi, %rbp
	movq	%rsi, %rdi
	pushq	%rbx
	movq	%r8, %rbx
	subq	$8, %rsp
	movq	64(%rsp), %r12
	testq	%r12, %r12
	jle	.L5
	leaq	0(,%r12,8), %rdx
	xorl	%esi, %esi
	call	memset
	movq	%rax, %rdi
.L5:
	testq	%r13, %r13
	jle	.L12
	movq	$0x000000000, (%rbx)
	movq	%rbx, %rsi
	leaq	0(,%r13,8), %rcx
	xorl	%r8d, %r8d
	testq	%r12, %r12
	jle	.L15
	.p2align 4
	.p2align 3
.L6:
	movq	%r14, %rdx
	xorl	%eax, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L8:
	vmovsd	(%rdi,%rax,8), %xmm1
	vmovsd	0(%rbp), %xmm0
	vfmadd132sd	(%rdx), %xmm1, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	vmovsd	(%rdx), %xmm0
	vmovsd	(%rbx), %xmm2
	addq	%rcx, %rdx
	vfmadd132sd	(%r15,%rax,8), %xmm2, %xmm0
	addq	$1, %rax
	vmovsd	%xmm0, (%rbx)
	cmpq	%rax, %r12
	jne	.L8
	addq	$1, %r8
	addq	$8, %rsi
	addq	$8, %r14
	addq	$8, %rbp
	cmpq	%r8, %r13
	je	.L12
	movq	$0x000000000, (%rsi)
	movq	%rsi, %rbx
	jmp	.L6
.L15:
	xorl	%eax, %eax
	jmp	.L7
	.p2align 5
	.p2align 4,,10
	.p2align 3
.L16:
	movq	$0x000000000, (%rsi)
.L7:
	addq	$1, %rax
	addq	$8, %rsi
	cmpq	%rax, %r13
	jne	.L16
.L12:
	addq	$8, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.size	fwd_bwd_apply, .-fwd_bwd_apply
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
