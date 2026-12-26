	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# R8  = n rounded down to a multiple of four
	# RDI = number of scalar tail elements
	# R9  = end of the vectorized input region
	movq	%rdi, %r8
	andq	$-4, %r8
	andq	$3, %rdi
	leaq	(%rsi,%r8,8), %r9

	testq	%r8, %r8
	jz	.Ltail

	vmovdqa	.Lnibble_mask(%rip), %ymm0
	vmovdqa	.Lpopcount_lut(%rip), %ymm1
	vpxor	%ymm6, %ymm6, %ymm6

	.p2align 4
.Lvector_loop:
	vmovdqu	(%rsi), %ymm2

	# Low nibbles, followed by their population counts.
	vpand	%ymm0, %ymm2, %ymm3
	vpshufb	%ymm3, %ymm1, %ymm3

	# High nibbles, followed by their population counts.
	vpsrlw	$4, %ymm2, %ymm4
	vpand	%ymm0, %ymm4, %ymm4
	vpshufb	%ymm4, %ymm1, %ymm4

	# Sum byte counts, then reduce each eight-byte group to one qword.
	vpaddb	%ymm4, %ymm3, %ymm5
	vpsadbw	%ymm6, %ymm5, %ymm5

	vmovdqu	%ymm5, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	cmpq	%r9, %rsi
	jne	.Lvector_loop

	vzeroupper

.Ltail:
	testq	%rdi, %rdi
	jz	.Lreturn

	.p2align 4
.Lscalar_loop:
	movq	(%rsi), %rax
	xorl	%ecx, %ecx
	testq	%rax, %rax
	jz	.Lscalar_store

	# Each iteration clears the lowest set bit.
.Lbit_loop:
	leaq	-1(%rax), %r10
	andq	%r10, %rax
	incq	%rcx
	testq	%rax, %rax
	jnz	.Lbit_loop

.Lscalar_store:
	movq	%rcx, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscalar_loop

.Lreturn:
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align 5
.Lnibble_mask:
	.fill	32, 1, 0x0f
.Lpopcount_lut:
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4

	.section	.note.GNU-stack,"",@progbits
