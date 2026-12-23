# popcount --- count set bits of each 64-bit element of an array.
#
# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64:  n in %rdi, a in %rsi, counts in %rdx.
# Uses AVX2 (no AVX-512), no calls, no callee-saved registers.

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# --- argument muxing -------------------------------------------------
	# rdi = n, rsi = a, rdx = counts
	# r8  = n & ~3   : number of elements processed by the 4-wide main loop
	# edi = n & 3    : leftover element count (0..3) for the tail
	movq	%rdi, %r8
	andq	$-4, %r8
	andl	$3, %edi

	# --- vector constants (all volatile, nothing to save) ----------------
	vpxor	%ymm0, %ymm0, %ymm0		# ymm0 = 0 (vpsadbw partner)
	leaq	.Llut(%rip), %r10
	vmovdqu	(%r10), %xmm4			# 16-byte popcount LUT
	vpermq	$0x44, %ymm4, %ymm4		# replicate into both 128-bit lanes
	movl	$15, %r11d
	vmovd	%r11d, %xmm5
	vpbroadcastb %xmm5, %ymm5		# ymm5 = 0x0f in every byte lane

	testq	%r8, %r8
	jz	.Ltail			# n < 4: main loop never runs

.Lloop:
	vmovdqu	(%rsi), %ymm1			# load 4 unsigned longs
	vpsrlw	$4, %ymm1, %ymm2		# per-byte >>4 (bytes preserved after mask)
	vpand	%ymm5, %ymm2, %ymm2		# low nibbles
	vpand	%ymm5, %ymm1, %ymm6		# high nibbles
	vpshufb	%ymm4, %ymm2, %ymm2		# LUT lookup of low nibbles
	vpshufb	%ymm4, %ymm6, %ymm6		# LUT lookup of high nibbles
	vpaddb	%ymm2, %ymm6, %ymm1		# per-byte popcount
	vpsadbw	%ymm0, %ymm1, %ymm1		# per-qword byte sums = per-qword popcounts
	vmovdqu	%ymm1, (%rdx)			# store 4 longs (all 4 slots are valid here)
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %r8
	jnz	.Lloop

.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone			# n divisible by 4: nothing to do

	# Build the lane mask for vpmaskmovq.  NOTE: vpmaskmovq uses the most
	# significant bit of each 64-bit element (NOT an (1<<k)-1 bit mask).
	# So we build a vector whose first k qword lanes are all-ones:
	#   k=1: [-1,  0,  0,  0] ,  k=2: [-1, -1,  0,  0] ,  k=3: [-1, -1, -1, 0]
	movq	$-1, %rax
	vmovq	%rax, %xmm3			# VEX-128: upper bits zeroed
						# ymm3 = [-1, 0, 0, 0]  == mask for k=1
						# (also correct mask for k=2)
	cmpl	$2, %edi
	jbe	.Lhave_mask
	vpermq	$0x84, %ymm3, %ymm3		# k=3: lanes <- [q0, q1, q0, q2]
.Lhave_mask:

	vpmaskmovq	(%rsi), %ymm3, %ymm1	# load only first k qwords, rest = 0
	vpsrlw	$4, %ymm1, %ymm2
	vpand	%ymm5, %ymm2, %ymm2
	vpand	%ymm5, %ymm1, %ymm6
	vpshufb	%ymm4, %ymm2, %ymm2
	vpshufb	%ymm4, %ymm6, %ymm6
	vpaddb	%ymm2, %ymm6, %ymm1
	vpsadbw	%ymm0, %ymm1, %ymm1
	vpmaskmovq	%ymm1, %ymm3, (%rdx)	# store only first k qwords of counts

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
.Llut:
	# popcount of a 4-bit nibble: index = nibble value
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
