# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64 ABI:
#   rdi = n          (n >= 1)
#   rsi = a          (n read-only 64-bit elements)
#   rdx = counts     (n write-only 64-bit elements)
#
# Strategy:
#   Main loop: 4 elements (32 bytes) per iteration with the AVX2
#   nibble-LUT method: vpshufb against a 16-entry table of nibble
#   popcounts, sum low- and high-nibble counts per byte, then
#   vpsadbw against zero to produce one 64-bit popcount per element.
#   The four counts are stored straight to counts[] with a single
#   256-bit store; element order is preserved memory-to-memory.
#   Tail: remaining 0-3 elements with scalar POPCNT.
#
# Register use (leaf function, no callee-saved registers touched):
#   rcx  = i (element index)
#   r8   = n & -4  (vectorized element count)
#   rax  = tail scratch
#   ymm0 = raw input bytes
#   ymm1 = low-nibble selectors -> low-nibble popcounts
#   ymm2 = high-nibble selectors -> high-nibble popcounts
#   ymm3 = per-byte popcounts -> per-element results
#   ymm4 = 0x0F in every byte (loop-invariant)
#   ymm5 = nibble popcount LUT, duplicated in both lanes (loop-invariant)
#   ymm6 = all zero (loop-invariant, SAD operand)

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	movq	%rdi, %r8
	andq	$-4, %r8			# r8 = number of elements handled vectorized
	xorl	%ecx, %ecx			# i = 0
	vmovdqa	.Lnibble_mask(%rip), %ymm4	# 0x0F per byte
	vmovdqa	.Lpopcount_lut(%rip), %ymm5	# LUT, both 128-bit lanes
	vpxor	%ymm6, %ymm6, %ymm6		# zero for SAD

	.p2align 4
.Lvector_loop:
	cmpq	%r8, %rcx
	jge	.Ltail_check			# while (i < r8)
	vmovdqu	(%rsi,%rcx,8), %ymm0		# load a[i..i+3]
	vpand	%ymm4, %ymm0, %ymm1		# low nibble of each byte
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm4, %ymm2, %ymm2		# high nibble of each byte
	vpshufb	%ymm1, %ymm5, %ymm1		# popcount of low nibbles
	vpshufb	%ymm2, %ymm5, %ymm2		# popcount of high nibbles
	vpaddb	%ymm2, %ymm1, %ymm3		# per-byte popcounts (0..8)
	vpsadbw	%ymm6, %ymm3, %ymm3		# four 64-bit element popcounts
	vmovdqu	%ymm3, (%rdx,%rcx,8)		# store counts[i..i+3]
	addq	$4, %rcx
	jmp	.Lvector_loop

	.p2align 4
.Ltail_check:
	cmpq	%rdi, %rcx
	jge	.Ldone				# while (i < n)
	movq	(%rsi,%rcx,8), %rax
	popcntq	%rax, %rax
	movq	%rax, (%rdx,%rcx,8)
	addq	$1, %rcx
	jmp	.Ltail_check

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.align	32
.Lnibble_mask:
	.fill	32, 1, 0x0f
	.align	32
.Lpopcount_lut:
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

	.section	.note.GNU-stack,"",@progbits
