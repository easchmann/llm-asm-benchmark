	.text
	.globl	cg
	.type	cg, @function
# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
cg:
	movq	8(%rsp), %rax		# work (7th arg)
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp
	movq	%rdi, %r12		# nx
	movq	%rsi, %r13		# ny
	movq	%rdx, %r14		# nz
	movq	%rcx, %r15		# iters
	movq	%r8, %rbx		# b
	movq	%r9, %rbp		# x
	movq	%rax, 8(%rsp)		# r = work
	movq	%rdi, %rcx
	imulq	%rsi, %rcx
	imulq	%rdx, %rcx
	movq	%rcx, 0(%rsp)		# N

	# q = A(x)
	movq	%rbp, %rdi
	movq	8(%rsp), %rax
	movq	0(%rsp), %rcx
	leaq	(%rax,%rcx,8), %rsi
	leaq	(%rsi,%rcx,8), %rsi
	call	.Lstencil

	movq	8(%rsp), %r8
	movq	0(%rsp), %rcx
	leaq	(%r8,%rcx,8), %r9
	leaq	(%r9,%rcx,8), %r10
	xorl	%eax, %eax
	pxor	%xmm3, %xmm3
1:
	movsd	(%rbx,%rax,8), %xmm0
	subsd	(%r10,%rax,8), %xmm0
	movsd	%xmm0, (%r8,%rax,8)
	movsd	%xmm0, (%r9,%rax,8)
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm3
	incq	%rax
	cmpq	%rcx, %rax
	jl	1b
	movsd	%xmm3, 16(%rsp)

.Liter:
	testq	%r15, %r15
	jle	.Ldone
	movq	8(%rsp), %r8
	movq	0(%rsp), %rcx
	leaq	(%r8,%rcx,8), %rdi	# p
	leaq	(%rdi,%rcx,8), %rsi	# q
	call	.Lstencil

	movq	8(%rsp), %r8
	movq	0(%rsp), %rcx
	leaq	(%r8,%rcx,8), %r9	# p
	leaq	(%r9,%rcx,8), %r10	# q
	xorl	%eax, %eax
	pxor	%xmm3, %xmm3
2:
	movsd	(%r9,%rax,8), %xmm0
	mulsd	(%r10,%rax,8), %xmm0
	addsd	%xmm0, %xmm3
	incq	%rax
	cmpq	%rcx, %rax
	jl	2b
	movsd	16(%rsp), %xmm4
	divsd	%xmm3, %xmm4		# alpha
	xorl	%eax, %eax
	pxor	%xmm5, %xmm5
3:
	movsd	(%r9,%rax,8), %xmm0
	mulsd	%xmm4, %xmm0
	addsd	(%rbp,%rax,8), %xmm0
	movsd	%xmm0, (%rbp,%rax,8)
	movsd	(%r10,%rax,8), %xmm1
	mulsd	%xmm4, %xmm1
	movsd	(%r8,%rax,8), %xmm2
	subsd	%xmm1, %xmm2
	movsd	%xmm2, (%r8,%rax,8)
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm5
	incq	%rax
	cmpq	%rcx, %rax
	jl	3b
	movsd	%xmm5, %xmm7
	divsd	16(%rsp), %xmm7		# beta
	xorl	%eax, %eax
4:
	movsd	(%r9,%rax,8), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	(%r8,%rax,8), %xmm0
	movsd	%xmm0, (%r9,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jl	4b
	movsd	%xmm5, 16(%rsp)
	decq	%r15
	jmp	.Liter

.Ldone:
	movsd	16(%rsp), %xmm0
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

# stencil: rdi = in, rsi = out; uses r12=nx r13=ny r14=nz
.Lstencil:
	movq	%r13, %rdx
	imulq	%r14, %rdx		# sx = ny*nz
	xorl	%r8d, %r8d
	xorl	%r11d, %r11d
.Lsi:
	xorl	%r9d, %r9d
.Lsj:
	xorl	%r10d, %r10d
.Lsk:
	movsd	(%rdi,%r11,8), %xmm0
	mulsd	six(%rip), %xmm0
	testq	%r10, %r10
	jz	1f
	subsd	-8(%rdi,%r11,8), %xmm0
1:
	leaq	1(%r10), %rax
	cmpq	%r14, %rax
	jge	2f
	subsd	8(%rdi,%r11,8), %xmm0
2:
	testq	%r9, %r9
	jz	3f
	movq	%r11, %rax
	subq	%r14, %rax
	subsd	(%rdi,%rax,8), %xmm0
3:
	leaq	1(%r9), %rax
	cmpq	%r13, %rax
	jge	4f
	leaq	(%r11,%r14), %rax
	subsd	(%rdi,%rax,8), %xmm0
4:
	testq	%r8, %r8
	jz	5f
	movq	%r11, %rax
	subq	%rdx, %rax
	subsd	(%rdi,%rax,8), %xmm0
5:
	leaq	1(%r8), %rax
	cmpq	%r12, %rax
	jge	6f
	leaq	(%r11,%rdx), %rax
	subsd	(%rdi,%rax,8), %xmm0
6:
	movsd	%xmm0, (%rsi,%r11,8)
	incq	%r11
	incq	%r10
	cmpq	%r14, %r10
	jl	.Lsk
	incq	%r9
	cmpq	%r13, %r9
	jl	.Lsj
	incq	%r8
	cmpq	%r12, %r8
	jl	.Lsi
	ret

	.section .rodata
	.align 8
six:
	.double 6.0
	.section .note.GNU-stack,"",@progbits
