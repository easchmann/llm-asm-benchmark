/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 (Linux) ABI:
 *   %rdi = n       (number of 64-bit elements, n >= 1)
 *   %rsi = a       (input array, read-only)
 *   %rdx = counts  (output array, contents undefined on entry)
 *
 * Strategy:
 *   - Vector main loop: one 256-bit AVX2 chunk handles 4 elements.
 *     A per-byte popcount is produced with two vpshufb lookups (low
 *     nibble masked with 0x0f, high nibble isolated by a word-wide
 *     vpsrlw $4 -- there is no byte-granularity shift instruction --
 *     followed by the same 0x0f mask, which also strips the bits
 *     shifted in from the neighbouring byte).  The per-byte counts
 *     are added with vpaddb and summed per 64-bit lane with vpsadbw
 *     against a zero register.
 *   - The remaining n & 3 elements are done with a scalar SWAR
 *     popcount, so no bytes beyond the end of `a` are ever accessed.
 *
 * Clobbers: %rax, %rcx, %rsi, %rdi, %r8-%r11, %ymm0-%ymm5 (all
 * caller-saved in SysV). Returns nothing.
 */

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	/* --- constant setup (ymm3/ymm4/ymm5 stay live in the loops) --- */
	vpxor	%ymm5, %ymm5, %ymm5			/* ymm5 = 0                    */
	movl	$0x0f, %eax
	vmovd	%eax, %xmm4
	vpbroadcastb %xmm4, %ymm4			/* ymm4 = 0x0f in every byte   */
	vmovdqu	.Lpopcnt_tbl(%rip), %ymm3		/* ymm3 = popcount(0..15)      */

	movq	%rdi, %rcx
	shrq	$2, %rcx				/* rcx = number of 32-byte chunks */

	movq	%rcx, %rax
	shrq	$1, %rax				/* rax = pairs of chunks       */
	je	.Lsingle

	/* --- main loop: 2 chunks (8 elements) per iteration --- */
.Lpair:
	vmovdqu	(%rsi), %ymm0
	vpsrlw	$4, %ymm0, %ymm1			/* high nibbles (+ junk)       */
	vpand	%ymm4, %ymm1, %ymm1			/* isolate high nibbles        */
	vpand	%ymm4, %ymm0, %ymm2			/* low nibbles                 */
	vpshufb	%ymm2, %ymm3, %ymm2			/* popcount of low nibble      */
	vpshufb	%ymm1, %ymm3, %ymm1			/* popcount of high nibble     */
	vpaddb	%ymm1, %ymm2, %ymm2			/* per-byte population counts  */
	vpsadbw	%ymm5, %ymm2, %ymm0			/* sum 8 bytes per 64-bit lane */
	vmovdqu	%ymm0, (%rdx)

	vmovdqu	32(%rsi), %ymm0
	vpsrlw	$4, %ymm0, %ymm1
	vpand	%ymm4, %ymm1, %ymm1
	vpand	%ymm4, %ymm0, %ymm2
	vpshufb	%ymm2, %ymm3, %ymm2
	vpshufb	%ymm1, %ymm3, %ymm1
	vpaddb	%ymm1, %ymm2, %ymm2
	vpsadbw	%ymm5, %ymm2, %ymm0
	vmovdqu	%ymm0, 32(%rdx)

	addq	$64, %rsi
	addq	$64, %rdx
	subq	$1, %rax
	jne	.Lpair

	/* --- one leftover chunk (odd chunk count) --- */
.Lsingle:
	testb	$1, %cl
	je	.Ltail

	vmovdqu	(%rsi), %ymm0
	vpsrlw	$4, %ymm0, %ymm1
	vpand	%ymm4, %ymm1, %ymm1
	vpand	%ymm4, %ymm0, %ymm2
	vpshufb	%ymm2, %ymm3, %ymm2
	vpshufb	%ymm1, %ymm3, %ymm1
	vpaddb	%ymm1, %ymm2, %ymm2
	vpsadbw	%ymm5, %ymm2, %ymm0
	vmovdqu	%ymm0, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx

	/* --- 1..3 leftover elements: scalar SWAR popcount --- */
.Ltail:
	andl	$3, %edi
	je	.Ldone

	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	movabsq	$0x0101010101010101, %r11
.Lscalar:
	movq	(%rsi), %rax
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax				/* 2-bit fields hold counts    */
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rcx, %rax				/* 4-bit fields hold counts    */
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax				/* byte fields hold counts     */
	imulq	%r11, %rax				/* total ones -> top byte      */
	shrq	$56, %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	subl	$1, %edi
	jne	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	popcount, .-popcount

	.section	.rodata
	.balign	32
.Lpopcnt_tbl:
	/* popcount lookup for vpshufb; duplicated for both 128-bit lanes */
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

	.section	.note.GNU-stack,"",@progbits
