	.file	"mut_rn_jacobi1d_writes_boundary.c"
	.text
	.p2align 4
	.globl	avg3_sweeps
	.type	avg3_sweeps, @function
avg3_sweeps:
	movq	%rsi, %r9
	testq	%rsi, %rsi
	jle	.L14
	vmovsd	.LC0(%rip), %xmm1
	xorl	%r10d, %r10d
	cmpq	$1, %rcx
	jle	.L15
	.p2align 4
	.p2align 3
.L6:
	movl	$1, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L4:
	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	movq	%rax, %rsi
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	leaq	1(%rax), %rax
	cmpq	%rax, %rcx
	jne	.L4
	movl	$1, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L5:
	vmovsd	-8(%rdi,%rax,8), %xmm0
	vaddsd	(%rdi,%rax,8), %xmm0, %xmm0
	movq	%rax, %r8
	vaddsd	8(%rdi,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%r8, %rsi
	jne	.L5
	addq	$1, %r10
	cmpq	%r10, %r9
	jne	.L6
	ret
.L15:
	ret
.L14:
	ret
	.size	avg3_sweeps, .-avg3_sweeps
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.long	0
	.long	1074266112
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
