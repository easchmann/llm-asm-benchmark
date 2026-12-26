	.section .rodata
	.p2align 5
.Lpopcount_lut:
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lnibble_mask:
	.rept	32
	.byte	0x0f
	.endr

	.text
	.p2align 4
	.globl	popcount
	.type	popcount, @function
popcount:
	vmovdqu	.Lpopcount_lut(%rip), %ymm0
	vmovdqu	.Lnibble_mask(%rip), %ymm1
	vpxor	%ymm2, %ymm2, %ymm2

	cmpq	$4, %rdi
	jl	.Ltail

	.p2align 4
.Lvector_loop:
	vmovdqu	(%rsi), %ymm3

	/* Split each byte into its low and high nibbles. */
	vpand	%ymm1, %ymm3, %ymm4
	vpsrlw	$4, %ymm3, %ymm5
	vpand	%ymm1, %ymm5, %ymm5

	/* Convert nibbles to popcounts and sum the two halves. */
	vpshufb	%ymm4, %ymm0, %ymm4
	vpshufb	%ymm5, %ymm0, %ymm5
	vpaddb	%ymm5, %ymm4, %ymm4

	/* Sum each group of eight byte counts into one 64-bit lane. */
	vpsadbw	%ymm2, %ymm4, %ymm4
	vmovdqu	%ymm4, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.Lvector_loop

.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone

	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	movabsq	$0x0101010101010101, %r11

	.p2align 4
.Lscalar_loop:
	movq	(%rsi), %rax

	/* x -= (x >> 1) & 0x5555... */
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	/* Combine adjacent 2-bit counts into 4-bit counts. */
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rcx, %rax

	/* Combine 4-bit counts into per-byte counts. */
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	/* Sum the byte counts in the high byte of the product. */
	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
