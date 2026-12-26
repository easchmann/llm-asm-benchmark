/*
 * popcount.S
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n          (>= 1)
 *   rsi = a          (n elements, unsigned long)
 *   rdx = counts     (n elements, long, output only)
 *
 * For each i: counts[i] = number of 1-bits in a[i].
 *
 * Algorithm (AVX2 nibble LUT):
 *   per byte  : popcount = lut[b & 0x0F] + lut[b >> 4]   (vpshufb)
 *   per qword : sum the 8 byte-counts                    (vpsadbw vs 0)
 * vpsadbw leaves the per-element count directly in each 64-bit lane,
 * so results are stored straight to counts.  Counts are 0..64, hence
 * exact as signed longs.
 *
 * Only caller-saved registers are used; there are no calls, no stack
 * frame, and no stack accesses.  Loads/stores are unaligned-safe
 * (vmovdqu) and every stage touches exactly as many bytes as the
 * elements it consumes (32 / 16 / 8), so nothing accesses memory
 * past either array.
 */

	# in : four u64 at \off(%rsi)          (clobbers ymm0, ymm1)
	# out: four counts at \off(%rdx)       (uses ymm2=lut, ymm3=0x0F, ymm4=0)
	.macro	PP4	off
	vmovdqu	\off(%rsi), %ymm0
	vpsrlw	$4, %ymm0, %ymm1	# high nibble of each byte (+ neighbor bits)
	vpand	%ymm3, %ymm0, %ymm0	# low nibbles
	vpand	%ymm3, %ymm1, %ymm1	# high nibbles, contamination removed
	vpshufb	%ymm0, %ymm2, %ymm0	# popcount of each low nibble
	vpshufb	%ymm1, %ymm2, %ymm1	# popcount of each high nibble
	vpaddb	%ymm1, %ymm0, %ymm0	# per-byte popcounts, 0..8
	vpsadbw	%ymm4, %ymm0, %ymm0	# per-qword sums = final counts
	vmovdqu	%ymm0, \off(%rdx)
	.endm

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# ---- constants -------------------------------------------------
	vmovdqa	.Llut(%rip), %ymm2	# nibble popcount table, both lanes
	vmovdqa	.Lmsk(%rip), %ymm3	# 32 x 0x0F
	vpxor	%ymm4, %ymm4, %ymm4	# zero (vpsadbw operand)

	# ---- derive counters from n ------------------------------------
	movq	%rdi, %rax
	shrq	$4, %rax		# rax = n / 16          (main loop trips)
	movq	%rdi, %rcx
	shrq	$2, %rcx
	andq	$3, %rcx		# rcx = (n % 16) / 4    (0..3 vectors)
	movq	%rdi, %r8
	andq	$3, %r8			# r8  = n % 4           (bit1: 2, bit0: 1)
	# rdi is dead from here on

	# ---- stage 1: 16 elements per iteration ------------------------
	testq	%rax, %rax
	jz	.Ltail4
	.p2align 4
.Lloop16:
	PP4	0
	PP4	32
	PP4	64
	PP4	96
	addq	$128, %rsi
	addq	$128, %rdx
	subq	$1, %rax
	jnz	.Lloop16

	# ---- stage 2: 4 elements per iteration (0..3 times) ------------
.Ltail4:
	testq	%rcx, %rcx
	jz	.Ltail2
	.p2align 4
.Lloop4:
	PP4	0
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$1, %rcx
	jnz	.Lloop4

	# ---- stage 3: 2 elements, once, iff n & 2 ----------------------
	# same kernel in VEX.128 form; xmm2/xmm3/xmm4 are the low halves of
	# the constants already in ymm2/ymm3/ymm4, so nothing is reloaded
.Ltail2:
	testq	$2, %r8
	jz	.Ltail1
	vmovdqu	(%rsi), %xmm0
	vpsrlw	$4, %xmm0, %xmm1
	vpand	%xmm3, %xmm0, %xmm0
	vpand	%xmm3, %xmm1, %xmm1
	vpshufb	%xmm0, %xmm2, %xmm0
	vpshufb	%xmm1, %xmm2, %xmm1
	vpaddb	%xmm1, %xmm0, %xmm0
	vpsadbw	%xmm4, %xmm0, %xmm0
	vmovdqu	%xmm0, (%rdx)
	addq	$16, %rsi
	addq	$16, %rdx

	# ---- stage 4: 1 element, once, iff n & 1 -----------------------
	# 8-byte load/store only: never touches memory past the element
.Ltail1:
	testq	$1, %r8
	jz	.Lret
	vmovq	(%rsi), %xmm0
	vpsrlw	$4, %xmm0, %xmm1
	vpand	%xmm3, %xmm0, %xmm0
	vpand	%xmm3, %xmm1, %xmm1
	vpshufb	%xmm0, %xmm2, %xmm0
	vpshufb	%xmm1, %xmm2, %xmm1
	vpaddb	%xmm1, %xmm0, %xmm0
	vpsadbw	%xmm4, %xmm0, %xmm0
	vmovq	%xmm0, (%rdx)

.Lret:
	vzeroupper
	ret
	.size	popcount, .-popcount

	# ---- read-only data --------------------------------------------
	.section .rodata
	.p2align 5
.Llut:					# popcount of nibble values 0..15, x2
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.p2align 5
.Lmsk:
	.fill	32, 1, 0x0F

	.section .note.GNU-stack,"",@progbits
