	.section .rodata
	.p2align 5
.Lnibble_mask:
	.fill 32, 1, 0x0f
.Lpopcount_lut:
	.byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

	.text
	.p2align 4
	.globl popcount
	.type popcount, @function
popcount:
	movq	%rdi, %rcx
	cmpq	$4, %rcx
	jb	.Ltail

	vmovdqa	.Lnibble_mask(%rip), %ymm2
	vmovdqa	.Lpopcount_lut(%rip), %ymm3
	vpxor	%xmm4, %xmm4, %xmm4

	.p2align 4
.Lvector_loop:
	vmovdqu	(%rsi), %ymm0

	/* Extract the low and high nibbles of every byte. */
	vpsrlw	$4, %ymm0, %ymm1
	vpand	%ymm2, %ymm0, %ymm0
	vpand	%ymm2, %ymm1, %ymm1

	/* Convert both sets of nibbles to population counts. */
	vpshufb	%ymm3, %ymm0, %ymm0
	vpshufb	%ymm3, %ymm1, %ymm1
	vpaddb	%ymm1, %ymm0, %ymm0

	/* Each byte is now at most 8.  Sum each group of eight bytes,
	   producing four 64-bit results in their original order. */
	vpsadbw	%ymm4, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lvector_loop

.Ltail:
	testq	%rcx, %rcx
	je	.Ldone

	/* Constants for the scalar SWAR population count. */
	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0f0f0f0f0f0f0f0f, %r11
	movabsq	$0x0101010101010101, %rdi

.Lscalar_loop:
	movq	(%rsi), %rax

	movq	%rax, %r8
	shrq	$1, %r8
	andq	%r9, %r8
	subq	%r8, %rax

	movq	%rax, %r8
	shrq	$2, %r8
	andq	%r10, %rax
	andq	%r10, %r8
	addq	%r8, %rax

	movq	%rax, %r8
	shrq	$4, %r8
	addq	%r8, %rax
	andq	%r11, %rax

	imulq	%rdi, %rax
	shrq	$56, %rax
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
