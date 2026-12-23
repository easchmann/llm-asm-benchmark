	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	movq	%rdi, %r8
	shrq	$2, %r8
	movq	%rdi, %r9
	andq	$3, %r9

	testq	%r8, %r8
	je	.Lremainder

	vmovdqa	.Lpopcount_lut(%rip), %ymm0
	vmovdqa	.Lnibble_mask(%rip), %ymm1
	vpxor	%ymm2, %ymm2, %ymm2

.Lvector_loop:
	vmovdqu	(%rsi), %ymm3

	vpand	%ymm1, %ymm3, %ymm4
	vpsrlw	$4, %ymm3, %ymm5
	vpand	%ymm1, %ymm5, %ymm5

	vpshufb	%ymm4, %ymm0, %ymm4
	vpshufb	%ymm5, %ymm0, %ymm5
	vpaddb	%ymm5, %ymm4, %ymm4
	vpsadbw	%ymm2, %ymm4, %ymm4

	vmovdqu	%ymm4, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%r8
	jne	.Lvector_loop

.Lremainder:
	testq	%r9, %r9
	je	.Lreturn

.Lscalar_loop:
	movq	(%rsi), %rax
	xorl	%r11d, %r11d
	testq	%rax, %rax
	je	.Lstore_count

.Lclear_bit:
	leaq	-1(%rax), %r10
	andq	%r10, %rax
	incq	%r11
	testq	%rax, %rax
	jne	.Lclear_bit

.Lstore_count:
	movq	%r11, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r9
	jne	.Lscalar_loop

.Lreturn:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Lpopcount_lut:
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lnibble_mask:
	.fill	32, 1, 0x0f

	.section	.note.GNU-stack,"",@progbits
