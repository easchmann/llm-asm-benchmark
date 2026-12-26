	.file	"popcount.S"
	.text
	.p2align 4
	.globl	popcount
	.type	popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n        (n >= 1)
#   rsi = a        (n unsigned long elements)
#   rdx = counts   (n long elements, output only)
#
# counts[i] = popcount64(a[i])
#
# Main loop: AVX2, 4 qwords per iteration.
#   per-byte popcounts via in-lane nibble LUT (vpshufb), then
#   vpsadbw against zero sums the 8 byte-counts of each qword lane.
# Tail (n % 4 elements): scalar SWAR, no POPCNT.
#
# Clobbers only caller-saved registers; no stack usage.

popcount:
	movq	%rdi, %r8
	andq	$-4, %r8		# r8 = n & -4 : main-loop bound
	xorl	%ecx, %ecx		# rcx = i = 0
	testq	%r8, %r8
	je	.Ltail_check		# n < 4: skip vector setup entirely

	# Hoisted vector constants
	vpxor	%xmm4, %xmm4, %xmm4	# ymm4 = 0 (for vpsadbw)
	vmovdqu	.Lmask0f(%rip), %ymm5	# ymm5 = 0x0F x 32
	vbroadcasti128 .Llut(%rip), %ymm6 # ymm6 = nibble popcount LUT, both lanes

	.p2align 4
.Lmain:
	vmovdqu	(%rsi,%rcx,8), %ymm0	# ymm0 = a[i..i+3]
	vpsrlw	$4, %ymm0, %ymm1
	vpand	%ymm5, %ymm0, %ymm2	# ymm2 = low nibbles
	vpand	%ymm5, %ymm1, %ymm1	# ymm1 = high nibbles
	vpshufb	%ymm2, %ymm6, %ymm2	# popcount of low nibbles
	vpshufb	%ymm1, %ymm6, %ymm1	# popcount of high nibbles
	vpaddb	%ymm1, %ymm2, %ymm2	# per-byte popcounts (0..8)
	vpsadbw	%ymm4, %ymm2, %ymm2	# sum bytes of each qword lane (0..64)
	vmovdqu	%ymm2, (%rdx,%rcx,8)	# counts[i..i+3]
	addq	$4, %rcx
	cmpq	%rcx, %r8
	jne	.Lmain

.Ltail_check:
	cmpq	%rcx, %rdi
	je	.Ldone			# n was a multiple of 4

	# Hoisted scalar masks: 1..3 tail iterations remain
	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0F0F0F0F0F0F0F0F, %r11

	.p2align 4
.Ltail:
	movq	(%rsi,%rcx,8), %rax	# rax = x = a[i]
	movq	%rax, %r8
	shrq	$1, %rax
	andq	%r9, %rax
	subq	%rax, %r8		# x - ((x>>1) & 0x55...)
	movq	%r8, %rax
	shrq	$2, %r8
	andq	%r10, %rax
	andq	%r10, %r8
	addq	%r8, %rax		# 4-bit partial sums
	movq	%rax, %r8
	shrq	$4, %r8
	addq	%r8, %rax
	andq	%r11, %rax		# per-byte popcounts
	movabsq	$0x0101010101010101, %r8
	imulq	%r8, %rax		# sum bytes into top byte
	shrq	$56, %rax		# rax = popcount (0..64)
	movq	%rax, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rcx, %rdi
	jne	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align 5
.Lmask0f:
	.fill	32, 1, 0x0F
	.p2align 4
.Llut:						# popcounts of nibbles 0..15
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

	.section	.note.GNU-stack,"",@progbits
