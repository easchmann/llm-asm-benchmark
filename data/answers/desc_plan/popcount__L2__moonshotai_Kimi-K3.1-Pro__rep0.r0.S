	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	xorl	%eax, %eax
	movq	%rdi, %rcx
	andq	$-4, %rcx
	je	.Lscalar_tail

	vmovdqa	.Lnibble_lut(%rip), %ymm0
	vmovdqa	.Lnibble_mask(%rip), %ymm1
	vpxor	%ymm2, %ymm2, %ymm2

.Lvector_loop:
	vmovdqu	(%rsi,%rax,8), %ymm3

	vpand	%ymm3, %ymm1, %ymm4
	vpsrlw	$4, %ymm3, %ymm5
	vpand	%ymm5, %ymm1, %ymm5

	vpshufb	%ymm4, %ymm0, %ymm4
	vpshufb	%ymm5, %ymm0, %ymm5
	vpaddb	%ymm5, %ymm4, %ymm3

	vpsadbw	%ymm2, %ymm3, %ymm3
	vmovdqu	%ymm3, (%rdx,%rax,8)

	addq	$4, %rax
	cmpq	%rcx, %rax
	jne	.Lvector_loop

.Lscalar_tail:
	cmpq	%rdi, %rax
	je	.Ldone

.Lscalar_loop:
	movq	(%rsi,%rax,8), %r8

	movq	%r8, %r9
	shrq	$1, %r9
	movabsq	$0x5555555555555555, %r10
	andq	%r10, %r9
	subq	%r9, %r8

	movq	%r8, %r9
	shrq	$2, %r9
	movabsq	$0x3333333333333333, %r10
	andq	%r10, %r8
	andq	%r10, %r9
	addq	%r9, %r8

	movq	%r8, %r11
	shrq	$4, %r11
	addq	%r11, %r8
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	andq	%r10, %r8

	movabsq	$0x0101010101010101, %r10
	imulq	%r10, %r8
	shrq	$56, %r8

	movq	%r8, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Lnibble_lut:
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
.Lnibble_mask:
	.rept	32
	.byte	0x0f
	.endr

	.section	.note.GNU-stack,"",@progbits
