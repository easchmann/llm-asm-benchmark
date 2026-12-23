# popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64:
#   rdi = n
#   rsi = a
#   rdx = counts
#
# Main loop: 4 elements (32 bytes) per iteration using AVX2.
#   - nibble popcount LUT via vpshufb (per 128-bit lane)
#   - per-qword horizontal byte sum via vpsadbw against zero
# Tail (n mod 4 elements): branch-free scalar SWAR popcount.
#
# Leaf function: no calls, no stack use, no callee-saved registers touched.

	.text
	.globl	popcount
	.type	popcount, @function

popcount:
	# --- constants ---
	vbroadcasti128	.Llut(%rip), %ymm3	# nibble popcount LUT, both lanes
	vbroadcasti128	.Lmask(%rip), %ymm2	# 0x0F byte mask, both lanes
	vpxor		%xmm5, %xmm5, %xmm5	# zero for vpsadbw

	# n4 = n & -4  (exclusive upper bound of the vector loop)
	movq		%rdi, %rcx
	andq		$-4, %rcx

	xorl		%eax, %eax		# i = 0 (element index)

	# --- vector loop: while (i < n4) ---
	.p2align	4
.Lvec:
	cmpq		%rcx, %rax
	jge		.Ltail_setup

	vmovdqu		(%rsi,%rax,8), %ymm0	# ymm0 = a[i..i+3]

	# low nibbles
	vpand		%ymm2, %ymm0, %ymm1	# ymm1 = v & 0x0F per byte

	# high nibbles: word-shift right by 4, then mask
	vpsrlw		$4, %ymm0, %ymm0
	vpand		%ymm2, %ymm0, %ymm0	# ymm0 = (v >> 4) & 0x0F per byte

	# LUT lookups: popcount of each nibble
	vpshufb		%ymm1, %ymm3, %ymm1	# popcnt(low nibble) per byte
	vpshufb		%ymm0, %ymm3, %ymm0	# popcnt(high nibble) per byte

	# per-byte popcounts (0..8)
	vpaddb		%ymm0, %ymm1, %ymm1

	# sum the 8 bytes of each qword -> four qword counts (0..64)
	vpsadbw		%ymm5, %ymm1, %ymm1

	vmovdqu		%ymm1, (%rdx,%rax,8)	# counts[i..i+3] = results

	addq		$4, %rax
	jmp		.Lvec

	# --- scalar tail: i = n4; while (i < n) ---  (0..3 iterations)
.Ltail_setup:
	movq		%rcx, %rax		# i = n4
.Ltail:
	cmpq		%rdi, %rax
	jge		.Ldone

	movq		(%rsi,%rax,8), %r8	# v = a[i]

	# SWAR popcount of %r8 (scratch: %r9, constants: %r10)
	movabsq		$0x5555555555555555, %r10
	movq		%r8, %r9
	shrq		$1, %r9
	andq		%r10, %r9
	subq		%r9, %r8		# v -= (v >> 1) & 0x55...

	movabsq		$0x3333333333333333, %r10
	movq		%r8, %r9
	andq		%r10, %r8		# v & 0x33...
	shrq		$2, %r9
	andq		%r10, %r9		# (v >> 2) & 0x33...
	addq		%r9, %r8

	movabsq		$0x0F0F0F0F0F0F0F0F, %r10
	movq		%r8, %r9
	shrq		$4, %r9
	addq		%r9, %r8
	andq		%r10, %r8		# (v + (v >> 4)) & 0x0F...

	movabsq		$0x0101010101010101, %r10
	imulq		%r10, %r8		# sum bytes into top byte
	shrq		$56, %r8		# c = result (0..64)

	movq		%r8, (%rdx,%rax,8)	# counts[i] = c

	addq		$1, %rax
	jmp		.Ltail

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	4
.Llut:						# popcount of each 4-bit value
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lmask:						# 0x0F repeated 16 times
	.byte	0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
	.byte	0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

	.section	.note.GNU-stack,"",@progbits
