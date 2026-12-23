	.text
	.p2align	4
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	subq	$16, %rsp

	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%r9d, %r9d
.Lcell_loop:
	imulq	$56, %r9, %r11
	leaq	(%rsi,%r11,1), %rbx
	leaq	(%rcx,%r11,1), %r12
	leaq	(%r8,%r11,1), %r13
	movsd	(%rdx,%r9,8), %xmm2
	movsd	.Lone(%rip), %xmm3
	subsd	%xmm2, %xmm3
	xorl	%r10d, %r10d

.Lvar_loop:
	movsd	0(%rbx,%r10,1), %xmm4
	movsd	56(%rbx,%r10,1), %xmm5
	movsd	112(%rbx,%r10,1), %xmm6
	movsd	168(%rbx,%r10,1), %xmm7
	movsd	224(%rbx,%r10,1), %xmm8

	movsd	%xmm5, %xmm12
	addsd	%xmm12, %xmm12
	movsd	%xmm4, %xmm9
	subsd	%xmm12, %xmm9
	addsd	%xmm6, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.Lc13_12(%rip), %xmm9
	movsd	%xmm5, %xmm12
	mulsd	.Lfour(%rip), %xmm12
	movsd	%xmm6, %xmm13
	mulsd	.Lthree(%rip), %xmm13
	movsd	%xmm4, %xmm14
	subsd	%xmm12, %xmm14
	addsd	%xmm13, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	.Lquarter(%rip), %xmm14
	addsd	%xmm14, %xmm9

	movsd	%xmm6, %xmm12
	addsd	%xmm12, %xmm12
	movsd	%xmm5, %xmm10
	subsd	%xmm12, %xmm10
	addsd	%xmm7, %xmm10
	mulsd	%xmm10, %xmm10
	mulsd	.Lc13_12(%rip), %xmm10
	movsd	%xmm5, %xmm14
	subsd	%xmm7, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	.Lquarter(%rip), %xmm14
	addsd	%xmm14, %xmm10

	movsd	%xmm7, %xmm12
	addsd	%xmm12, %xmm12
	movsd	%xmm6, %xmm11
	subsd	%xmm12, %xmm11
	addsd	%xmm8, %xmm11
	mulsd	%xmm11, %xmm11
	mulsd	.Lc13_12(%rip), %xmm11
	movsd	%xmm6, %xmm12
	mulsd	.Lthree(%rip), %xmm12
	movsd	%xmm7, %xmm13
	mulsd	.Lfour(%rip), %xmm13
	subsd	%xmm13, %xmm12
	addsd	%xmm8, %xmm12
	mulsd	%xmm12, %xmm12
	mulsd	.Lquarter(%rip), %xmm12
	addsd	%xmm12, %xmm11

	movsd	%xmm9, %xmm12
	subsd	%xmm11, %xmm12
	andpd	.Labsmask(%rip), %xmm12

	movsd	%xmm12, %xmm14
	movsd	%xmm9, %xmm13
	addsd	.Leps(%rip), %xmm13
	divsd	%xmm13, %xmm14
	addsd	.Lone(%rip), %xmm14
	movsd	%xmm14, %xmm9

	movsd	%xmm12, %xmm14
	movsd	%xmm10, %xmm13
	addsd	.Leps(%rip), %xmm13
	divsd	%xmm13, %xmm14
	addsd	.Lone(%rip), %xmm14
	movsd	%xmm14, %xmm10

	movsd	%xmm12, %xmm14
	movsd	%xmm11, %xmm13
	addsd	.Leps(%rip), %xmm13
	divsd	%xmm13, %xmm14
	addsd	.Lone(%rip), %xmm14
	movsd	%xmm14, %xmm11

	movsd	.Ld01(%rip), %xmm13
	mulsd	%xmm9, %xmm13
	movsd	.Ld06(%rip), %xmm14
	mulsd	%xmm10, %xmm14
	addsd	%xmm14, %xmm13
	movsd	.Ld03(%rip), %xmm14
	mulsd	%xmm11, %xmm14
	addsd	%xmm14, %xmm13
	xorpd	%xmm12, %xmm12

	movsd	%xmm4, %xmm14
	addsd	%xmm14, %xmm14
	movsd	%xmm5, %xmm15
	mulsd	.Lseven(%rip), %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm6, %xmm15
	mulsd	.Leleven(%rip), %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm9, %xmm15
	mulsd	.Ld01(%rip), %xmm15
	divsd	%xmm13, %xmm15
	mulsd	%xmm14, %xmm15
	divsd	.Lsix(%rip), %xmm15
	addsd	%xmm15, %xmm12

	movsd	%xmm5, %xmm14
	xorpd	.Lsignmask(%rip), %xmm14
	movsd	%xmm6, %xmm15
	mulsd	.Lfive(%rip), %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm7, %xmm15
	addsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm10, %xmm15
	mulsd	.Ld06(%rip), %xmm15
	divsd	%xmm13, %xmm15
	mulsd	%xmm14, %xmm15
	divsd	.Lsix(%rip), %xmm15
	addsd	%xmm15, %xmm12

	movsd	%xmm6, %xmm14
	addsd	%xmm14, %xmm14
	movsd	%xmm7, %xmm15
	mulsd	.Lfive(%rip), %xmm15
	addsd	%xmm15, %xmm14
	subsd	%xmm8, %xmm14
	movsd	%xmm11, %xmm15
	mulsd	.Ld03(%rip), %xmm15
	divsd	%xmm13, %xmm15
	mulsd	%xmm14, %xmm15
	divsd	.Lsix(%rip), %xmm15
	addsd	%xmm15, %xmm12

	movsd	%xmm3, %xmm15
	mulsd	%xmm6, %xmm15
	mulsd	%xmm2, %xmm12
	addsd	%xmm15, %xmm12
	movsd	%xmm12, (%rsp)

	movsd	.Ld03(%rip), %xmm13
	mulsd	%xmm9, %xmm13
	movsd	.Ld06(%rip), %xmm14
	mulsd	%xmm10, %xmm14
	addsd	%xmm14, %xmm13
	movsd	.Ld01(%rip), %xmm14
	mulsd	%xmm11, %xmm14
	addsd	%xmm14, %xmm13
	xorpd	%xmm12, %xmm12

	movsd	%xmm4, %xmm14
	xorpd	.Lsignmask(%rip), %xmm14
	movsd	%xmm5, %xmm15
	mulsd	.Lfive(%rip), %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm6, %xmm15
	addsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm9, %xmm15
	mulsd	.Ld03(%rip), %xmm15
	divsd	%xmm13, %xmm15
	mulsd	%xmm14, %xmm15
	divsd	.Lsix(%rip), %xmm15
	addsd	%xmm15, %xmm12

	movsd	%xmm5, %xmm14
	addsd	%xmm14, %xmm14
	movsd	%xmm6, %xmm15
	mulsd	.Lfive(%rip), %xmm15
	addsd	%xmm15, %xmm14
	subsd	%xmm7, %xmm14
	movsd	%xmm10, %xmm15
	mulsd	.Ld06(%rip), %xmm15
	divsd	%xmm13, %xmm15
	mulsd	%xmm14, %xmm15
	divsd	.Lsix(%rip), %xmm15
	addsd	%xmm15, %xmm12

	movsd	%xmm6, %xmm14
	mulsd	.Leleven(%rip), %xmm14
	movsd	%xmm7, %xmm15
	mulsd	.Lseven(%rip), %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm8, %xmm15
	addsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm11, %xmm15
	mulsd	.Ld01(%rip), %xmm15
	divsd	%xmm13, %xmm15
	mulsd	%xmm14, %xmm15
	divsd	.Lsix(%rip), %xmm15
	addsd	%xmm15, %xmm12

	movsd	%xmm3, %xmm15
	mulsd	%xmm6, %xmm15
	mulsd	%xmm2, %xmm12
	addsd	%xmm15, %xmm12

	movsd	(%rsp), %xmm14
	movsd	%xmm14, %xmm13
	subsd	%xmm6, %xmm13
	movsd	%xmm6, %xmm15
	subsd	%xmm12, %xmm15
	mulsd	%xmm15, %xmm13
	xorpd	%xmm15, %xmm15
	ucomisd	%xmm15, %xmm13
	jp	2f
	jbe	1f
2:
	movsd	%xmm12, (%r12,%r10,1)
	movsd	%xmm14, (%r13,%r10,1)
	jmp	3f
1:
	movsd	%xmm6, (%r12,%r10,1)
	movsd	%xmm6, (%r13,%r10,1)
3:
	addq	$8, %r10
	cmpq	$56, %r10
	jb	.Lvar_loop

	movsd	(%r12), %xmm14
	maxsd	%xmm0, %xmm14
	movsd	%xmm14, (%r12)
	movsd	(%r13), %xmm14
	maxsd	%xmm0, %xmm14
	movsd	%xmm14, (%r13)
	movsd	32(%r12), %xmm14
	maxsd	%xmm1, %xmm14
	movsd	%xmm14, 32(%r12)
	movsd	32(%r13), %xmm14
	maxsd	%xmm1, %xmm14
	movsd	%xmm14, 32(%r13)

	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lcell_loop

.Ldone:
	addq	$16, %rsp
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	spark_weno, .-spark_weno

	.section	.rodata
	.p2align	3
.Lone:		.double	1.0
.Lthree:	.double	3.0
.Lfour:		.double	4.0
.Lfive:		.double	5.0
.Lseven:	.double	7.0
.Leleven:	.double	11.0
.Lsix:		.double	6.0
.Lc13_12:	.double	1.083333333333333333333333333333
.Lquarter:	.double	0.25
.Leps:		.double	1.0e-36
.Ld01:		.double	0.1
.Ld03:		.double	0.3
.Ld06:		.double	0.6
	.p2align	4
.Labsmask:	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:	.quad	0x8000000000000000, 0x8000000000000000

	.section	.note.GNU-stack,"",@progbits
