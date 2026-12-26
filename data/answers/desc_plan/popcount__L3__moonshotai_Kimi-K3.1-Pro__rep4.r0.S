	.text
	.p2align 4
	.globl popcount
	.type popcount, @function
popcount:
	# r8 = n rounded down to a multiple of four
	movq	%rdi, %r8
	andq	$-4, %r8
	xorl	%ecx, %ecx

	testq	%r8, %r8
	je	.Lscalar_test

	# Duplicated 16-entry nibble lookup table and byte mask 0x0f.
	vmovdqa	.Lnibble_counts(%rip), %ymm0
	vmovdqa	.Lbyte_mask_0f(%rip), %ymm1
	vpxor	%ymm2, %ymm2, %ymm2

	.p2align 4
.Lvector_loop:
	vmovdqu	(%rsi,%rcx,8), %ymm3

	# Low and high nibbles of every byte.
	vpand	%ymm1, %ymm3, %ymm4
	vpsrlw	$4, %ymm3, %ymm5
	vpand	%ymm1, %ymm5, %ymm5

	# Look up both nibble population counts and add them bytewise.
	vpshufb	%ymm4, %ymm0, %ymm6
	vpshufb	%ymm5, %ymm0, %ymm7
	vpaddb	%ymm7, %ymm6, %ymm6

	# Sum each group of eight byte counts into one 64-bit result.
	vpsadbw	%ymm2, %ymm6, %ymm8
	vmovdqu	%ymm8, (%rdx,%rcx,8)

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jl	.Lvector_loop

.Lscalar_test:
	cmpq	%rdi, %rcx
	jge	.Ldone

	.p2align 4
.Lscalar_loop:
	movq	(%rsi,%rcx,8), %rax

	# x -= (x >> 1) & 0x5555555555555555
	movq	%rax, %r8
	shrq	$1, %r8
	movabsq	$0x5555555555555555, %r9
	andq	%r9, %r8
	subq	%r8, %rax

	# Combine adjacent two-bit subcounts.
	movq	%rax, %r8
	shrq	$2, %r8
	movabsq	$0x3333333333333333, %r9
	andq	%r9, %rax
	andq	%r9, %r8
	addq	%r8, %rax

	# Form population counts for each byte.
	movq	%rax, %r8
	shrq	$4, %r8
	addq	%r8, %rax
	movabsq	$0x0f0f0f0f0f0f0f0f, %r9
	andq	%r9, %rax

	# Sum the eight byte counts in the high byte of the product.
	movabsq	$0x0101010101010101, %r9
	imulq	%r9, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size popcount, .-popcount

	.section .rodata
	.p2align 5
.Lnibble_counts:
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4

	.p2align 5
.Lbyte_mask_0f:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f

	.section .note.GNU-stack,"",@progbits
