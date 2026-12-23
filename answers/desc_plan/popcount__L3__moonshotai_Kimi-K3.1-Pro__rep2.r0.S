	.section .rodata
	.p2align 5
.Lnibble_mask:
	.fill 32, 1, 0x0f
.Lpopcount_table:
	.byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

	.text
	.p2align 4
	.globl popcount
	.type popcount, @function
popcount:
	/* rdi = number of elements remaining, rsi = a, rdx = counts */
	cmpq	$4, %rdi
	jl	.Ltail

	vmovdqa	.Lnibble_mask(%rip), %ymm1
	vmovdqa	.Lpopcount_table(%rip), %ymm2
	vpxor	%ymm3, %ymm3, %ymm3

.Lvector_loop:
	vmovdqu	(%rsi), %ymm0

	/* Split every byte into its low and high nibbles. */
	vpand	%ymm1, %ymm0, %ymm4
	vpsrlw	$4, %ymm0, %ymm5
	vpand	%ymm1, %ymm5, %ymm5

	/* Look up each nibble's population count. */
	vpshufb	%ymm4, %ymm2, %ymm6
	vpshufb	%ymm5, %ymm2, %ymm7
	vpaddb	%ymm7, %ymm6, %ymm6

	/* Sum each group of eight byte counts into one 64-bit result. */
	vpsadbw	%ymm3, %ymm6, %ymm0
	vmovdqu	%ymm0, (%rdx)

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

.Lscalar_loop:
	movq	(%rsi), %rax

	/* x = x - ((x >> 1) & 0x5555...) */
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	/* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
	movq	%rax, %rcx
	andq	%r9, %rax
	shrq	$2, %rcx
	andq	%r9, %rcx
	addq	%rcx, %rax

	/* Form per-byte counts, then sum the bytes in the high byte. */
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax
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
	.size popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
