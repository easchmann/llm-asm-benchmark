/* popcount: void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * Counts the number of set bits in each 64-bit element of a[].
 * Uses the AVX2 nibble-table (vpshufb) method plus vpsadbw to reduce
 * the per-byte counts into per-qword counts; scalar SWAR tail.
 * No POPCNT / AVX-512 instructions are used.
 */

	.section .rodata
	.align 32
.Lnibble_lut:
	/* popcount of 0..15, duplicated into both 128-bit lanes */
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align 32
.Llow_mask:
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.text
	.globl popcount
	.type popcount, @function
popcount:
	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%eax, %eax		/* i = 0 */

	movq	%rdi, %r8
	andq	$-4, %r8		/* limit = n & ~3 */
	testq	%r8, %r8
	jz	.Lscalar

	vmovdqa	.Lnibble_lut(%rip), %ymm3	/* nibble popcount table   */
	vmovdqa	.Llow_mask(%rip), %ymm5		/* 0x0f in every byte      */
	vpxor	%xmm4, %xmm4, %xmm4		/* zero for vpsadbw        */

	.align 16
.Lvec_loop:
	vmovdqu	(%rsi,%rax,8), %ymm0		/* 4 x u64                 */
	vpand	%ymm5, %ymm0, %ymm1		/* low nibbles             */
	vpsrlw	$4, %ymm0, %ymm0
	vpand	%ymm5, %ymm0, %ymm0		/* high nibbles            */
	vpshufb	%ymm1, %ymm3, %ymm1		/* lut[low]                */
	vpshufb	%ymm0, %ymm3, %ymm0		/* lut[high]               */
	vpaddb	%ymm0, %ymm1, %ymm0		/* per-byte popcounts      */
	vpsadbw	%ymm4, %ymm0, %ymm0		/* sum 8 bytes -> per qword*/
	vmovdqu	%ymm0, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%r8, %rax
	jb	.Lvec_loop

	vzeroupper

.Lscalar:
	cmpq	%rdi, %rax
	jae	.Ldone

	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0f0f0f0f0f0f0f0f, %r11

	.align 16
.Ltail_loop:
	movq	(%rsi,%rax,8), %r8

	movq	%r8, %rcx
	shrq	$1, %rcx
	andq	%r9, %rcx
	subq	%rcx, %r8		/* pairs of bits             */

	movq	%r8, %rcx
	shrq	$2, %rcx
	andq	%r10, %rcx
	andq	%r10, %r8
	addq	%rcx, %r8		/* nibbles                   */

	movq	%r8, %rcx
	shrq	$4, %rcx
	addq	%rcx, %r8
	andq	%r11, %r8		/* bytes                     */

	movq	%r8, %rcx
	shrq	$8, %rcx
	addq	%rcx, %r8
	movq	%r8, %rcx
	shrq	$16, %rcx
	addq	%rcx, %r8
	movq	%r8, %rcx
	shrq	$32, %rcx
	addq	%rcx, %r8
	andq	$127, %r8		/* total, 0..64              */

	movq	%r8, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop

.Ldone:
	ret
	.size popcount, .-popcount
	.section .note.GNU-stack,"",@progbits
