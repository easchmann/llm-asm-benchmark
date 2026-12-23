/*
 * popcount.S
 *
 *   void popcount(long n, const unsigned long *a, long *counts);
 *
 *   counts[i] = number of set bits in a[i],  0 <= i < n,  (n >= 1)
 *
 *   System V AMD64 ABI:
 *       %rdi = n,  %rsi = a,  %rdx = counts
 *
 *   Bulk of the work is done with AVX2: 8 elements (2 x 256 bit) per
 *   iteration, computing popcounts of bytes through a nibble LUT
 *   (VPSHUFB) and summing the 8 bytes of each element with VPSADBW,
 *   which conveniently writes the 8-byte sum into the low word of the
 *   64-bit lane and zeroes the rest of that lane.
 *
 *   The remaining 0 .. 7 elements are handled by a scalar SWAR loop.
 *   No calls, no stack usage, no AVX-512.
 */

	.file	"popcount.S"

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align	4
popcount:
	# %rdi = n, %rsi = &a[0], %rdx = &counts[0]

	movq	%rdi, %r10
	shrq	$3, %r10		# r10 = n / 8 (blocks of 8 elements)
	je	.Ltail			# n < 8: only the scalar part is needed

	vmovdqu	.Llut(%rip), %ymm1	# popcount(0..15) per byte, both 128-bit lanes
	vmovdqu	.Lnibmask(%rip), %ymm0	# 0x0F0F...0F
	vpxor	%ymm2, %ymm2, %ymm2	# zero for VPSADBW

	.p2align	4
.Lvloop:
	# ---- elements i .. i+3 ----
	vmovdqu	(%rsi), %ymm3
	vpand	%ymm3, %ymm0, %ymm4	# low nibbles
	vpsrlq	$4, %ymm3, %ymm3
	vpand	%ymm3, %ymm0, %ymm3	# high nibbles
	vpshufb	%ymm3, %ymm1, %ymm3	# popcount of high nibbles
	vpaddb	%ymm3, %ymm4, %ymm4	# popcount of every byte (0..8)
	vpsadbw	%ymm2, %ymm4, %ymm4	# popcount of every 64-bit element

	# ---- elements i+4 .. i+7 ----
	vmovdqu	32(%rsi), %ymm5
	vpand	%ymm5, %ymm0, %ymm6
	vpsrlq	$4, %ymm5, %ymm5
	vpand	%ymm5, %ymm0, %ymm5
	vpshufb	%ymm5, %ymm1, %ymm5
	vpaddb	%ymm5, %ymm6, %ymm6
	vpsadbw	%ymm2, %ymm6, %ymm6

	vmovdqu	%ymm4, (%rdx)
	vmovdqu	%ymm6, 32(%rdx)

	addq	$64, %rsi
	addq	$64, %rdx
	subq	$1, %r10
	jne	.Lvloop

.Ltail:
	movq	%rdi, %rcx
	andq	$7, %rcx		# rcx = n & 7 elements left over
	vzeroupper			# no more vector code from here on

	# scalar tail loop; rcx = remaining elements, rsi/rdx walk forward
.Lscalar:
	testq	%rcx, %rcx
	je	.Ldone

	movq	(%rsi), %rax		# x
	movq	%rax, %r8
	shrq	$1, %r8
	movabsq	$0x5555555555555555, %r9
	andq	%r9, %r8
	subq	%r8, %rax		# partial sums in 2-bit groups
	movq	%rax, %r8
	shrq	$2, %r8
	movabsq	$0x3333333333333333, %r9
	andq	%r9, %r8
	andq	%r9, %rax
	addq	%r8, %rax		# partial sums in 4-bit groups
	movq	%rax, %r8
	shrq	$4, %r8
	addq	%r8, %rax
	movabsq	$0x0F0F0F0F0F0F0F0F, %r9
	andq	%r9, %rax		# partial sums per byte (0..8) -> their total <= 64
	movabsq	$0x0101010101010101, %r9
	imulq	%r9, %rax
	shrq	$56, %rax		# total bit count

	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rcx
	jne	.Lscalar

.Ldone:
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Llut:
	# popcount(nibble) for 0..15; duplicated for both 128-bit VPSHUFB lanes
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibmask:
	.quad	0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F

	.section	.note.GNU-stack,"",@progbits
