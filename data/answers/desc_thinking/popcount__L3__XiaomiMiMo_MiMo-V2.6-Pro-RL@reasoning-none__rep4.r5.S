	.text
	.globl popcount
	.type popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts
	xorq	%rax, %rax
	movq	%rdi, %rcx
	andq	$-4, %rcx
	testq	%rcx, %rcx
	jz	.scalar_loop

	vmovdqa	.LC_zero(%rip), %ymm8
	vmovdqa	.LC_mask(%rip), %ymm9
	vmovdqa	.LC_lut(%rip), %ymm10

.main_loop:
	vmovdqu	(%rsi, %rax, 8), %ymm0

	vpand	%ymm9, %ymm0, %ymm1		# low nibbles
	vpsrlq	$4, %ymm0, %ymm2
	vpand	%ymm9, %ymm2, %ymm2		# high nibbles

	vpshufb	%ymm10, %ymm1, %ymm1		# look up per-nibble popcount
	vpshufb	%ymm10, %ymm2, %ymm2
	vpaddb	%ymm1, %ymm2, %ymm3		# per-byte popcount 0..8

	vpsadbw	%ymm8, %ymm3, %ymm4		# sum bytes per 64-bit lane

	vmovdqu	%ymm4, (%rdx, %rax, 8)

	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.main_loop

.scalar_loop:
	cmpq	%rdi, %rax
	jge	.done

	movq	(%rsi, %rax, 8), %r8

	# SWAR 64-bit popcount
	movq	%r8, %r9
	shrq	$1, %r9
	movabsq	$0x5555555555555555, %r10
	andq	%r10, %r9
	subq	%r9, %r8

	movq	%r8, %r9
	shrq	$2, %r9
	movabsq	$0x3333333333333333, %r10
	addq	%r9, %r8
	andq	%r10, %r8

	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	andq	%r10, %r8

	# Horizontal sum of 8 bytes in r8
	movabsq	$0x0101010101010101, %r10
	imulq	%r10, %r8
	shrq	$56, %r8

	movq	%r8, (%rdx, %rax, 8)

	incq	%rax
	jmp	.scalar_loop

.done:
	vzeroupper
	ret

	.section .rodata
	.align 32
.LC_zero:
	.fill 32, 1, 0
.LC_mask:
	.fill 32, 1, 0x0F
.LC_lut:
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
