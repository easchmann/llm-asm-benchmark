/* popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 ABI:  rdi = n, rsi = a, rdx = counts
 *
 * Vector kernel (AVX2): nibble LUT popcount, 4 unsigned longs per iteration.
 *   - split each byte into its low and high nibble
 *   - vpshufb lookup of the per-nibble popcount (0..4)
 *   - vpaddb -> per-byte popcount (0..8)
 *   - vpsadbw vs zero -> per-64-bit-lane sum (0..64) = popcount of that qword
 * Tail (n mod 4 elements): base-x86-64 SWAR scalar popcount, 8-byte stores.
 * No calls, no stack usage, no callee-saved registers, no AVX-512.
 */

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	/* defensive: nothing to do if n <= 0 (contract says n >= 1) */
	testq	%rdi, %rdi
	jle	.Ldone

	/* r8 = a + (n/4)*32  : exclusive end of the 4-element block loop
	   r9 = a + n*8       : exclusive end of the whole array            */
	movq	%rdi, %rax
	shrq	$2, %rax
	shlq	$5, %rax
	leaq	(%rsi,%rax), %r8
	leaq	(%rsi,%rdi,8), %r9

	/* constants (unaligned loads) */
	vmovdqu	.Llut(%rip), %ymm2		/* nibble popcount table, both 128-bit lanes */
	vmovdqu	.Lmask(%rip), %ymm3		/* 32 bytes of 0x0F */
	vpxor	%ymm4, %ymm4, %ymm4		/* zero for vpsadbw */

	cmpq	%r8, %rsi
	jae	.Ltail				/* n < 4: straight to the tail */

	.p2align 4
.Lvloop:
	vmovdqu	(%rsi), %ymm0			/* 4 x unsigned long */

	vpsrlq	$4, %ymm0, %ymm1		/* shifted copy */
	vpand	%ymm3, %ymm1, %ymm1		/* high nibbles (0x0F kills spillover) */
	vpand	%ymm3, %ymm0, %ymm0		/* low nibbles */

	vpshufb	%ymm0, %ymm2, %ymm0		/* popcount of low nibbles  */
	vpshufb	%ymm1, %ymm2, %ymm1		/* popcount of high nibbles */
	vpaddb	%ymm1, %ymm0, %ymm0		/* popcount of each byte (0..8) */

	vpsadbw	%ymm4, %ymm0, %ymm0		/* sum of 8 bytes per qword (0..64) */
	vmovdqu	%ymm0, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	cmpq	%r8, %rsi
	jb	.Lvloop

	/* remaining n mod 4 elements, one at a time */
.Ltail:
	cmpq	%r9, %rsi
	jae	.Ldone

	.p2align 4
.Ltloop:
	movq	(%rsi), %rax			/* x */

	movabs	$0x5555555555555555, %r10
	movq	%rax, %r11
	shrq	%r11
	andq	%r10, %r11
	subq	%r11, %rax			/* x -= (x >> 1) & 0x55..55 */

	movabs	$0x3333333333333333, %r10
	movq	%rax, %r11
	shrq	$2, %r11
	andq	%r10, %r11
	andq	%r10, %rax
	addq	%r11, %rax			/* 2-bit sums */

	movq	%rax, %r11
	shrq	$4, %r11
	addq	%r11, %rax

	movabs	$0x0F0F0F0F0F0F0F0F, %r10
	andq	%r10, %rax			/* 4-bit sums */

	movabs	$0x0101010101010101, %r10
	imulq	%r10, %rax
	shrq	$56, %rax			/* total popcount, 0..64 */

	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	cmpq	%r9, %rsi
	jb	.Ltloop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align 5
.Llut:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
	.fill	32, 1, 0x0F

	.section	.note.GNU-stack,"",@progbits
