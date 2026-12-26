	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# rcx = number of complete four-element groups.
	# r9  = number of scalar tail elements.
	movq	%rdi, %rcx
	shrq	$2, %rcx
	movq	%rdi, %r9
	andq	$3, %r9

	# Byte-wide nibble mask, lane-duplicated lookup table, and zero.
	vmovdqa	.Lbyte_mask(%rip), %ymm1
	vmovdqa	.Lnibble_popcount(%rip), %ymm2
	vpxor	%ymm3, %ymm3, %ymm3

	testq	%rcx, %rcx
	je	.Lvector_done

	.p2align	4
.Lvector_loop:
	# Process four consecutive 64-bit input elements.
	vmovdqu	(%rsi), %ymm0

	# ymm4 = low nibble of every byte.
	vpand	%ymm1, %ymm0, %ymm4

	# ymm5 = high nibble of every byte.  The word shift can move
	# bits between bytes, but the subsequent byte mask removes them.
	vpsrlw	$4, %ymm0, %ymm5
	vpand	%ymm1, %ymm5, %ymm5

	# Look up the population count of each nibble independently in
	# both 128-bit lanes.
	vpshufb	%ymm4, %ymm2, %ymm4
	vpshufb	%ymm5, %ymm2, %ymm5

	# Per-byte population counts, then sums of each group of eight
	# bytes.  The four qword results correspond to the four inputs.
	vpaddb	%ymm5, %ymm4, %ymm4
	vpsadbw	%ymm3, %ymm4, %ymm4

	vmovdqu	%ymm4, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lvector_loop

.Lvector_done:
	testq	%r9, %r9
	je	.Ldone

	.p2align	4
.Ltail_loop:
	movq	(%rsi), %rax
	xorl	%r10d, %r10d
	testq	%rax, %rax
	je	.Ltail_store

	# Count set bits by repeatedly clearing the least significant one.
.Lclear_bit:
	leaq	-1(%rax), %r11
	andq	%r11, %rax
	incq	%r10
	testq	%rax, %rax
	jne	.Lclear_bit

.Ltail_store:
	movq	%r10, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r9
	jne	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Lbyte_mask:
	.fill	32, 1, 0x0f

.Lnibble_popcount:
	# popcount(n), for n = 0 through 15, duplicated for both lanes.
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

	.section	.note.GNU-stack,"",@progbits
