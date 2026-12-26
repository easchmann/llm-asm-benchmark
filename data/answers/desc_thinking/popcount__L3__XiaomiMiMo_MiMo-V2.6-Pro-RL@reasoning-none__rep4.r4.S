	.text
	.globl popcount
	.type popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts
	xorq	%rax, %rax		# index = 0

	# rcx = (n / 4) * 4 : upper bound of the vector loop
	movq	%rdi, %rcx
	andq	$-4, %rcx
	testq	%rcx, %rcx
	jz	.scalar_loop		# n < 4 -> go straight to scalar

	vmovdqa	.LC_zero(%rip), %ymm8
	vmovdqa	.LC_mask(%rip), %ymm9
	vmovdqa	.LC_lut(%rip), %ymm10

.main_loop:
	vmovdqu	(%rsi, %rax, 8), %ymm0	# 4 x u64 in

	# low nibbles
	vpand	%ymm9, %ymm0, %ymm1
	# high nibbles
	vpsrlq	$4, %ymm0, %ymm2
	vpand	%ymm9, %ymm2, %ymm2

	# byte-wise popcounts via table lookup (AVX2, per 128-bit lane)
	vpshufb	%ymm10, %ymm1, %ymm1
	vpshufb	%ymm10, %ymm2, %ymm2
	vpaddb	%ymm1, %ymm2, %ymm3	# bytes: 0..30 each, no overflow

	# sum each 8-byte group into a 64-bit lane (sum fits in low 8 bits)
	vpsadbw	%ymm8, %ymm3, %ymm4

	vmovdqu	%ymm4, (%rdx, %rax, 8)

	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.main_loop

.scalar_loop:
	cmpq	%rdi, %rax
	jge	.done

	movq	(%rsi, %rax, 8), %r8

	# SWAR 64-bit popcount (Hacker's Delight)
	movq	%r8, %r9
	shrq	$1, %r9
	movabsq	$0x5555555555555555, %r10
	andq	%r10, %r9
	subq	%r9, %r8		# x - ((x>>1) & 0x55)

	movq	%r8, %r9
	movabsq	$0x3333333333333333, %r10
	andq	%r10, %r8		# x & 0x33
	shrq	$2, %r9
	andq	%r10, %r9		# (x>>2) & 0x33
	addq	%r9, %r8

	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	andq	%r10, %r8

	movq	%r8, %r9
	shrq	$8, %r9
	addq	%r9, %r8

	movq	%r8, %r9
	shrq	$16, %r9
	addq	%r9, %r8

	movq	%r8, %r9
	shrq	$32, %r9
	addq	%r9, %r8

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
