	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	xorl	%ecx, %ecx
	movq	%rdi, %r8
	andq	$-4, %r8
	testq	%r8, %r8
	je	.Lscalar_loop

	vmovdqa	.Lnibble_mask(%rip), %ymm0
	vmovdqa	.Lnibble_counts(%rip), %ymm1
	vpxor	%ymm5, %ymm5, %ymm5

.Lvector_loop:
	vmovdqu	(%rsi,%rcx,8), %ymm2

	vpand	%ymm0, %ymm2, %ymm3
	vpsrlw	$4, %ymm2, %ymm4
	vpand	%ymm0, %ymm4, %ymm4

	vpshufb	%ymm3, %ymm1, %ymm3
	vpshufb	%ymm4, %ymm1, %ymm4
	vpaddb	%ymm4, %ymm3, %ymm2

	vpsadbw	%ymm5, %ymm2, %ymm2
	vmovdqu	%ymm2, (%rdx,%rcx,8)

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jne	.Lvector_loop

	cmpq	%rdi, %rcx
	je	.Ldone

.Lscalar_loop:
	movq	(%rsi,%rcx,8), %rax
	xorl	%r9d, %r9d
	testq	%rax, %rax
	je	.Lscalar_store

.Lbit_loop:
	leaq	-1(%rax), %r10
	incq	%r9
	andq	%r10, %rax
	jne	.Lbit_loop

.Lscalar_store:
	movq	%r9, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Lnibble_mask:
	.rept	32
	.byte	0x0f
	.endr
.Lnibble_counts:
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4

	.section	.note.GNU-stack,"",@progbits
