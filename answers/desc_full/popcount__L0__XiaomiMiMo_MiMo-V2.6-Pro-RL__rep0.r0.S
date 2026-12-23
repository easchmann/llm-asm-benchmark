	.text
	.globl	popcount
	.type	popcount, @function
	.p2align	4
popcount:
	# ABI:  %rdi = n , %rsi = a , %rdx = counts
	movq	%rdi, %rcx
	shrq	$2, %rcx			# number of 4-element vector blocks
	je	.Ltail				# n < 4: scalar only

	vmovdqu	.Ltable(%rip), %ymm3		# nibble popcount table (2 x 16 B)
	vmovdqu	.Lnibmask(%rip), %ymm4		# 0x0F ...
	vpxor	%ymm5, %ymm5, %ymm5		# zero

	.p2align	4
.Lvec:
	vmovdqu	(%rsi), %ymm0			# 4 x u64
	vpand	%ymm4, %ymm0, %ymm1		# low nibbles of each byte
	vpshufb	%ymm3, %ymm1, %ymm1		# table[low nibble]
	vpsrlw	$4, %ymm0, %ymm2		# rough high nibbles
	vpand	%ymm4, %ymm2, %ymm2		# keep exactly high nibbles
	vpshufb	%ymm3, %ymm2, %ymm2		# table[high nibble]
	vpaddb	%ymm1, %ymm2, %ymm0		# per-byte popcount
	vpsadbw	%ymm5, %ymm0, %ymm0		# sum 8 bytes per 64-bit lane
	vmovdqu	%ymm0, (%rdx)			# 4 x long result
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lvec

	vzeroupper

.Ltail:
	movq	%rdi, %rax
	andq	$3, %rax			# remaining elements (0..3)
	je	.Ldone

.Lscalar:					# SWAR 64-bit popcount
	movq	(%rsi), %r8
	movq	%r8, %r9
	shrq	$1, %r9
	movabsq	$0x5555555555555555, %r10
	andq	%r10, %r9
	subq	%r9, %r8			# v - ((v>>1)&0x55..)

	movq	%r8, %r9
	shrq	$2, %r9
	movabsq	$0x3333333333333333, %r10
	andq	%r10, %r9
	andq	%r10, %r8
	addq	%r9, %r8			# 2-bit sums

	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	movabsq	$0x0F0F0F0F0F0F0F0F, %r9
	andq	%r9, %r8			# 4-bit sums (bytes)

	movabsq	$0x0101010101010101, %r9
	imulq	%r9, %r8			# product < 2^64, so
	shrq	$56, %r8			# top byte == byte sum

	movq	%r8, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rax
	jne	.Lscalar

.Ldone:
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Ltable:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibmask:
	.fill	32, 1, 0x0F

	.section	.note.GNU-stack,"",@progbits
