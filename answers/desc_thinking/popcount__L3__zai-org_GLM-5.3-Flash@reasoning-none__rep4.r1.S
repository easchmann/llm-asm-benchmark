/* popcount.S -- x86-64, GNU assembler, AT&T syntax, System V ABI
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 *   %rdi = n        (>= 1)
 *   %rsi = a        (input,  n * 8 bytes)
 *   %rdx = counts   (output, n * 8 bytes, no overlap with a)
 *
 * computes counts[i] = number of set bits in a[i].
 *
 * Main loop: AVX2, 4 x 64-bit words per iteration.  The population
 * count is computed with the classic SWAR identities (no POPCNT
 * instruction): 2-bit counts, 4-bit counts, then per-byte counts
 * (0..8).  Finally VPSADBW sums the 8 byte-counts of each 64-bit
 * lane, giving the full per-qword popcount in the low 16 bits of
 * each lane with all other bits zero -- so storing the ymm directly
 * writes valid plain long counts.  (Doing the half-dword sum with
 * vpaddq instead would leave the popcount of the high half as
 * garbage in bits 32.. of the stored value.)
 * Trailing n % 4 elements are handled one at a time with the same
 * SWAR identity in scalar 64-bit code.
 */

	.text
	.p2align 4
	.globl	popcount
	.type	popcount, @function
popcount:
	/* stash the pointers in caller-saved scratch registers */
	movq	%rsi, %r8			/* running input  pointer */
	movq	%rdx, %r9			/* running output pointer */

	/* ---- AVX2 masks, broadcast into %ymm4..%ymm6 ---- */
	movl	$0x55555555, %eax
	vmovd	%eax, %xmm0
	vpbroadcastd %xmm0, %ymm4		/* 0x55555555 in every dword */
	movl	$0x33333333, %eax
	vmovd	%eax, %xmm0
	vpbroadcastd %xmm0, %ymm5		/* 0x33333333 in every dword */
	movl	$0x0F0F0F0F, %eax
	vmovd	%eax, %xmm0
	vpbroadcastd %xmm0, %ymm6		/* 0x0F0F0F0F in every dword */

	vpxor	%ymm3, %ymm3, %ymm3		/* zero operand for VPSADBW */

	/* ---- split n into vector chunks and scalar tail ---- */
	movq	%rdi, %rax
	shrq	$2, %rax			/* %rax = n / 4 */
	movl	%edi, %ecx
	andl	$3, %ecx			/* %rcx = n % 4 */

	testq	%rax, %rax
	je	.Lscalar_tail

.Lvec_loop:
	vmovdqu	(%r8), %ymm0			/* 4 input words */

	vpsrld	$1, %ymm0, %ymm1
	vpand	%ymm4, %ymm1, %ymm1
	vpsubd	%ymm1, %ymm0, %ymm0		/* x - ((x>>1)&0x55..): 2-bit counts */
	vpsrld	$2, %ymm0, %ymm1
	vpand	%ymm5, %ymm1, %ymm1
	vpand	%ymm5, %ymm0, %ymm2
	vpaddd	%ymm1, %ymm2, %ymm0		/* 4-bit counts */
	vpsrld	$4, %ymm0, %ymm1
	vpaddb	%ymm1, %ymm0, %ymm0
	vpand	%ymm6, %ymm0, %ymm0		/* byte counts, 0..8 */
	vpsadbw	%ymm0, %ymm3, %ymm0		/* sum of 8 bytes per lane = qword popcount */

	vmovdqu	%ymm0, (%r9)			/* 4 output counts */
	addq	$32, %r8
	addq	$32, %r9
	subq	$1, %rax
	jne	.Lvec_loop

.Lscalar_tail:
	testq	%rcx, %rcx
	je	.Ldone

.Ltail_loop:
	movq	(%r8), %rdi			/* one input word */

	/* 64-bit SWAR popcount */
	movq	%rdi, %rax
	shrq	$1, %rax
	movabsq	$0x5555555555555555, %rsi
	andq	%rsi, %rax
	subq	%rax, %rdi			/* x -= (x>>1)&0x55.. : 2-bit counts */
	movq	%rdi, %rax
	shrq	$2, %rax
	movabsq	$0x3333333333333333, %rsi
	andq	%rsi, %rax
	andq	%rsi, %rdi
	addq	%rax, %rdi			/* 4-bit counts */
	movq	%rdi, %rax
	shrq	$4, %rax
	addq	%rax, %rdi
	movabsq	$0x0F0F0F0F0F0F0F0F, %rsi
	andq	%rsi, %rdi			/* byte counts */
	movabsq	$0x0101010101010101, %rsi
	imulq	%rsi, %rdi			/* byte 7 = total popcount */
	shrq	$56, %rdi
	movq	%rdi, (%r9)			/* store count */

	addq	$8, %r8
	addq	$8, %r9
	subq	$1, %rcx
	jne	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
