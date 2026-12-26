	.text
	.globl	popcount
	.type	popcount, @function
	.p2align	4
popcount:
	# ABI: %rdi = n, %rsi = a, %rdx = counts

	movq	%rdi, %rcx
	shrq	$3, %rcx			# 8-element blocks
	je	.Ltail

	vmovdqu	.Lmask55(%rip), %ymm7		# 0x5555...
	vmovdqu	.Lmask33(%rip), %ymm6		# 0x3333...
	vmovdqu	.Lmask0f(%rip), %ymm5		# 0x0f0f...
	vpxor	%ymm4, %ymm4, %ymm4		# zero

	.p2align	4
.Lvec:
	vmovdqu	(%rsi), %ymm0			# 4 x u64
	vmovdqu	32(%rsi), %ymm1			# 4 x u64

	# ---- ymm0: four words ----
	vpsrlq	$1, %ymm0, %ymm2
	vpand	%ymm7, %ymm2, %ymm2
	vpsubb	%ymm2, %ymm0, %ymm0		# y = x - ((x>>1)&0x55..)

	vpsrlq	$2, %ymm0, %ymm2
	vpand	%ymm6, %ymm2, %ymm2
	vpand	%ymm6, %ymm0, %ymm0
	vpaddb	%ymm2, %ymm0, %ymm0		# y = (y&0x33..) + ((y>>2)&0x33..)

	vpsrlq	$4, %ymm0, %ymm2
	vpaddb	%ymm2, %ymm0, %ymm0
	vpand	%ymm5, %ymm0, %ymm0		# y = (y + (y>>4)) & 0x0f..
							# low nibble of each byte = popcount of that byte
	vpsadbw	%ymm4, %ymm0, %ymm0		# sum 8 bytes -> 4 x u64 count

	# ---- ymm1: four words ----
	vpsrlq	$1, %ymm1, %ymm3
	vpand	%ymm7, %ymm3, %ymm3
	vpsubb	%ymm3, %ymm1, %ymm1

	vpsrlq	$2, %ymm1, %ymm3
	vpand	%ymm6, %ymm3, %ymm3
	vpand	%ymm6, %ymm1, %ymm1
	vpaddb	%ymm3, %ymm1, %ymm1

	vpsrlq	$4, %ymm1, %ymm3
	vpaddb	%ymm3, %ymm1, %ymm1
	vpand	%ymm5, %ymm1, %ymm1

	vpsadbw	%ymm4, %ymm1, %ymm1

	vmovdqu	%ymm0, (%rdx)			# 4 x long
	vmovdqu	%ymm1, 32(%rdx)			# 4 x long

	addq	$64, %rsi
	addq	$64, %rdx
	decq	%rcx
	jne	.Lvec

.Ltail:
	movq	%rdi, %rax
	andq	$7, %rax			# remaining elements (0..7)
	je	.Ldone

	.p2align	4
.Lscalar:					# SWAR 64-bit popcount
	movq	(%rsi), %r8
	movq	%r8, %r9
	shrq	$1, %r9
	movabsq	$0x5555555555555555, %r10
	andq	%r10, %r9
	subq	%r9, %r8			# v - ((v>>1) & 0x55..)

	movq	%r8, %r9
	shrq	$2, %r9
	movabsq	$0x3333333333333333, %r10
	andq	%r10, %r9
	andq	%r10, %r8
	addq	%r9, %r8			# 4-bit sums

	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	movabsq	$0x0f0f0f0f0f0f0f0f, %r9
	andq	%r9, %r8			# 8-bit sums

	movabsq	$0x0101010101010101, %r9
	imulq	%r9, %r8
	shrq	$56, %r8			# top byte = byte sum

	movq	%r8, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rax
	jne	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Lmask55:
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
.Lmask33:
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
.Lmask0f:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f

	.section	.note.GNU-stack,"",@progbits
