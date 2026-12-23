	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	movq	%rdi, %r8		/* elements remaining */

	cmpq	$4, %r8
	jl	.Ltail

	/* Nibble lookup table, duplicated for both 128-bit lanes. */
	vmovdqa	.Lnibble_counts(%rip), %ymm0
	vmovdqa	.Lnibble_mask(%rip), %ymm1
	vpxor	%ymm2, %ymm2, %ymm2

	.p2align 4
.Lvector_loop:
	vmovdqu	(%rsi), %ymm3

	/* Low and high nibbles of every input byte. */
	vpand	%ymm1, %ymm3, %ymm4
	vpsrlw	$4, %ymm3, %ymm3
	vpand	%ymm1, %ymm3, %ymm3

	/* Look up both nibble population counts and add them bytewise. */
	vpshufb	%ymm4, %ymm0, %ymm4
	vpshufb	%ymm3, %ymm0, %ymm3
	vpaddb	%ymm3, %ymm4, %ymm4

	/* Sum each group of eight byte counts into one 64-bit result. */
	vpsadbw	%ymm2, %ymm4, %ymm4
	vmovdqu	%ymm4, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %r8
	cmpq	$4, %r8
	jge	.Lvector_loop

.Ltail:
	testq	%r8, %r8
	je	.Ldone

.Lscalar_loop:
	movq	(%rsi), %rax
	xorl	%ecx, %ecx

.Lcount_bits:
	testq	%rax, %rax
	je	.Lstore_count
	leaq	-1(%rax), %r9
	andq	%r9, %rax
	incq	%rcx
	jmp	.Lcount_bits

.Lstore_count:
	movq	%rcx, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jnz	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
	.p2align 5
.Lnibble_counts:
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
.Lnibble_mask:
	.fill	32, 1, 0x0f

	.section .note.GNU-stack,"",@progbits
