# popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#
# Counts the number of 1 bits of each 64-bit element of a[] and stores the
# result in the corresponding element of counts[].
#
# Algorithm: classic 64-bit SWAR bit count (no POPCNT instruction, no
# vector instructions, no calls):
#     c =  (x       & 0x5555555555555555) + ((x >> 1) & 0x5555555555555555)
#     c =  (c       & 0x3333333333333333) + ((c >> 2) & 0x3333333333333333)
#     c =  (c + (c >> 4)) & 0x0F0F0F0F0F0F0F0F
#     c = (c * 0x0101010101010101) >> 56
# Every intermediate stays within its field (2-bit fields hold <= 2,
# 4-bit fields <= 4, byte fields <= 8), so no carry leaks between fields
# and the final >>56 of the multiply sums all eight per-byte counts.
#
# All instructions are correct for any n >= 1; 1..3-element tails and
# unaligned pointers are handled naturally by the per-element 8-byte
# loads/stores (n >> 2 / n & 3 special casing is unnecessary in this
# formulation, and the loop counter uses rdi = n directly).
#
# Register map (all caller-saved under SysV, so nothing needs saving):
#   rdi = n, used as the loop counter (destroyed)
#   rsi = a,        advanced by 8 bytes per iteration
#   rdx = counts,   advanced by 8 bytes per iteration
#   rax, rcx        temporaries
#   r8  = 0x5555555555555555
#   r9  = 0x3333333333333333
#   r10 = 0x0F0F0F0F0F0F0F0F
#   r11 = 0x0101010101010101

	.text
	.globl popcount
	.type  popcount, @function
	.align 16
popcount:
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movabsq	$0x0101010101010101, %r11

L_loop:
	movq	(%rsi), %rax		# x = a[i]

	# pairwise bit sums into 2-bit fields (each field <= 2)
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rax
	andq	%r8, %rcx
	addq	%rcx, %rax

	# pairwise sums into 4-bit fields (each field <= 4)
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rcx, %rax

	# pairwise sums into byte fields (each byte <= 8)
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# horizontal byte sum via multiply: byte 7 of the product is the total
	imulq	%r11, %rax
	shrq	$56, %rax		# full popcount (0..64) in rax

	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	L_loop

	ret
	.size	popcount, .-popcount
