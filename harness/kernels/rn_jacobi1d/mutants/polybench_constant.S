	.file	"mut_rn_jacobi1d_polybench_constant.c"
	.text
	.p2align 4
	.globl	avg3_sweeps
	.type	avg3_sweeps, @function
avg3_sweeps:
	movq	%rsi, %r8
	testq	%rsi, %rsi
	jle	.L9
	cmpq	$2, %rcx
	jle	.L9
	vmovsd	.LC0(%rip), %xmm1
	xorl	%esi, %esi
	subq	$1, %rcx
	.p2align 4
	.p2align 3
.L5:
	movl	$1, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L3:
	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	addq	$1, %rax
	cmpq	%rcx, %rax
	jne	.L3
	movl	$1, %eax
	.p2align 6
	.p2align 4
	.p2align 3
.L4:
	vmovsd	-8(%rdi,%rax,8), %xmm0
	vaddsd	(%rdi,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdi,%rax,8), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rcx, %rax
	jne	.L4
	addq	$1, %rsi
	cmpq	%rsi, %r8
	jne	.L5
.L9:
	ret
	.size	avg3_sweeps, .-avg3_sweeps
	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.long	1513202878
	.long	1070945607
	.ident	"GCC: (GNU) 14.3.1 20250617 (Red Hat 14.3.1-2)"
	.section	.note.GNU-stack,"",@progbits
