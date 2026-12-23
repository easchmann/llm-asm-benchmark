	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	/* rdi = n, rsi = a, rdx = counts */

	cmpq	$4, %rdi
	jl	.Lscalar_start

	/* AVX2: process four 64-bit elements per iteration. */
	vmovdqa	.Lbyte_mask(%rip), %ymm3
	vmovdqa	.Lnibble_lut(%rip), %ymm4
	vpxor	%ymm2, %ymm2, %ymm2

	.p2align 4
.Lvector_loop:
	vmovdqu	(%rsi), %ymm0

	/* Extract the low and high nibble of every byte. */
	vpsrlw	$4, %ymm0, %ymm1
	vpand	%ymm3, %ymm0, %ymm0
	vpand	%ymm3, %ymm1, %ymm1

	/* Convert nibbles to their population counts. */
	vpshufb	%ymm0, %ymm4, %ymm0
	vpshufb	%ymm1, %ymm4, %ymm1
	vpaddb	%ymm1, %ymm0, %ymm0

	/* Sum each group of eight byte counts into one 64-bit lane. */
	vpsadbw	%ymm2, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.Lvector_loop

	testq	%rdi, %rdi
	jz	.Lvector_return
	vzeroupper

.Lscalar_start:
	/* SWAR population count for the remaining zero to three elements. */
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	movabsq	$0x0101010101010101, %r11

.Lscalar_loop:
	movq	(%rsi), %rax

	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rcx, %rax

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
	ret

.Lvector_return:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align 5
.Lbyte_mask:
	.rept	32
	.byte	0x0f
	.endr

	.p2align 5
.Lnibble_lut:
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4

	.section	.note.GNU-stack,"",@progbits
