	.section .rodata
	.p2align 5
.LCpopcount_lut:
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.LC0f:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f

	.text
	.p2align 4
	.globl	popcount
	.type	popcount, @function
popcount:
	cmpq	$4, %rdi
	jb	.Lscalar_tail

	/* Each iteration handles four 64-bit elements with AVX2. */
	vmovdqa	.LCpopcount_lut(%rip), %ymm6
	vmovdqa	.LC0f(%rip), %ymm5
	vpxor	%ymm7, %ymm7, %ymm7

	movq	%rdi, %r8
	andq	$-4, %r8
	leaq	(%rsi,%r8,8), %r8	/* end of the full four-element blocks */

	.p2align 4
.Lvector_loop:
	vmovdqu	(%rsi), %ymm0

	/* Extract the low and high nibbles of every byte. */
	vpand	%ymm5, %ymm0, %ymm1
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm5, %ymm2, %ymm2

	/* Convert nibbles to their population counts. */
	vpshufb	%ymm1, %ymm6, %ymm3
	vpshufb	%ymm2, %ymm6, %ymm4
	vpaddb	%ymm4, %ymm3, %ymm3

	/* Sum each group of eight byte counts into one 64-bit count. */
	vpsadbw	%ymm7, %ymm3, %ymm3
	vmovdqu	%ymm3, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	cmpq	%r8, %rsi
	jne	.Lvector_loop

	andq	$3, %rdi
	jz	.Ldone

	/* At most three elements remain. */
.Lscalar_tail:
	movq	(%rsi), %rax
	xorl	%ecx, %ecx

.Lbit_loop:
	testq	%rax, %rax
	jz	.Lstore_count
	leaq	-1(%rax), %r9
	andq	%r9, %rax
	incq	%rcx
	jmp	.Lbit_loop

.Lstore_count:
	movq	%rcx, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscalar_tail

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
