	.section .rodata
.LC0:
	.quad	1e-99
.LC1:
	.quad	0.85
.LC2:
	.quad	0.75
.LC3:
	.quad	0.25
.LC4:
	.quad	1.0
.LC5:
	.quad	0.0
.LC6:
	.quad	0.10
.LC7:
	.quad	0.50
.LC8:
	.long	0xffffffff
	.long	0x7fffffff
	.long	0xffffffff
	.long	0x7fffffff

	.text
	.globl spark_flattening
	.type spark_flattening, @function
spark_flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx
	xorl	%r12d, %r12d

.L2:
	cmpq	%rbx, %r12
	jge	.L3
	movsd	.LC4(%rip), %xmm0
	movq	%r12, %r13
	subq	$1, %r13

.L4:
	movq	%r13, %r14
	imulq	$56, %r14
	addq	%rsi, %r14
	movsd	144(%r14), %xmm1
	movsd	256(%r14), %xmm2
	subsd	%xmm1, %xmm2
	movsd	%xmm2, %xmm3
	comisd	.LC5(%rip), %xmm2
	jns	.L5
	movsd	%xmm2, %xmm3
	negsd	%xmm2, %xmm3
.L5:
	movsd	88(%r14), %xmm4
	movsd	312(%r14), %xmm5
	subsd	%xmm4, %xmm5
	movsd	%xmm5, %xmm6
	comisd	.LC5(%rip), %xmm5
	jns	.L6
	movsd	%xmm5, %xmm6
	negsd	%xmm5, %xmm6
.L6:
	movsd	.LC0(%rip), %xmm7
	comisd	%xmm7, %xmm6
	jle	.L7
	movsd	%xmm6, %xmm7
.L7:
	divsd	%xmm7, %xmm3
	movsd	200(%r14), %xmm1
	movsd	208(%r14), %xmm4
	mulsd	%xmm1, %xmm4
	divsd	%xmm4, %xmm5
	movsd	.LC1(%rip), %xmm6
	movsd	%xmm6, %xmm7
	subsd	%xmm3, %xmm7
	movsd	.LC6(%rip), %xmm1
	divsd	%xmm1, %xmm7
	movsd	.LC5(%rip), %xmm6
	maxsd	%xmm6, %xmm7
	movsd	.LC4(%rip), %xmm6
	minsd	%xmm6, %xmm7
	movsd	120(%r14), %xmm1
	movsd	232(%r14), %xmm2
	comisd	%xmm1, %xmm2
	jnl	.L8
	movsd	.LC2(%rip), %xmm6
	movsd	%xmm6, %xmm1
	subsd	%xmm5, %xmm1
	movsd	.LC7(%rip), %xmm2
	divsd	%xmm2, %xmm1
	movsd	.LC5(%rip), %xmm6
	maxsd	%xmm6, %xmm1
	movsd	.LC4(%rip), %xmm6
	minsd	%xmm6, %xmm1
	maxsd	%xmm1, %xmm7
	jmp	.L9
.L8:
	movsd	.LC4(%rip), %xmm7
.L9:
	minsd	%xmm7, %xmm0
	addq	$1, %r13
	cmpl	$2, %r13d
	subl	%r12d, %r13d
	addl	%r12d, %r13d
	cmpq	%r12, %r13
	jge	.L10
	jmp	.L4
.L10:
	movsd	%xmm0, -8(%rdx,%r12,8)
	addq	$1, %r12
	jmp	.L2
.L3:
	leaveq
	leaveq
	ret
