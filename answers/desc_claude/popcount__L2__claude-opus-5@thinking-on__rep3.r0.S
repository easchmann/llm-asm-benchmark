/* call-id: 653507 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *   counts[i] = population count of a[i]
 *
 *   rdi = n, rsi = a, rdx = counts
 *
 * Main loop: 4 qwords per iteration using the AVX2 nibble-lookup
 * (vpshufb) popcount followed by vpsadbw to reduce the 8 per-byte
 * counts of every qword into one 64-bit sum.
 * Tail: scalar SWAR popcount (no POPCNT instruction used).
 */

	.section .rodata
	.align 32
.LNIBBLE_LUT:
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align 32
.LMASK0F:
	.quad 0x0f0f0f0f0f0f0f0f
	.quad 0x0f0f0f0f0f0f0f0f
	.quad 0x0f0f0f0f0f0f0f0f
	.quad 0x0f0f0f0f0f0f0f0f

	.text
	.globl popcount
	.type popcount,@function
popcount:
	mov	%rdi, %rcx		/* rcx = remaining element count */
	xor	%eax, %eax		/* rax = current index           */

	cmp	$4, %rcx
	jl	.Lcheck_tail

	vmovdqa	.LNIBBLE_LUT(%rip), %ymm4	/* nibble popcount table  */
	vmovdqa	.LMASK0F(%rip), %ymm5		/* 0x0f byte mask         */
	vpxor	%xmm6, %xmm6, %xmm6		/* zero for vpsadbw       */

	.align	16
.Lloop4:
	vmovdqu	(%rsi,%rax,8), %ymm0		/* 4 x unsigned long      */
	vpsrlw	$4, %ymm0, %ymm1		/* high nibbles down      */
	vpand	%ymm5, %ymm0, %ymm0		/* low nibbles            */
	vpand	%ymm5, %ymm1, %ymm1		/* high nibbles           */
	vpshufb	%ymm0, %ymm4, %ymm0		/* popcount(low nibble)   */
	vpshufb	%ymm1, %ymm4, %ymm1		/* popcount(high nibble)  */
	vpaddb	%ymm1, %ymm0, %ymm0		/* per-byte popcounts     */
	vpsadbw	%ymm6, %ymm0, %ymm0		/* sum 8 bytes per qword  */
	vmovdqu	%ymm0, (%rdx,%rax,8)		/* store 4 x long         */

	add	$4, %rax
	sub	$4, %rcx
	cmp	$4, %rcx
	jge	.Lloop4

	vzeroupper

.Lcheck_tail:
	test	%rcx, %rcx
	jle	.Ldone

	.align	16
.Ltail:
	mov	(%rsi,%rax,8), %r8

	/* x -= (x >> 1) & 0x5555555555555555 */
	mov	%r8, %r9
	shr	$1, %r9
	movabs	$0x5555555555555555, %r10
	and	%r10, %r9
	sub	%r9, %r8

	/* x = (x & 0x3333..) + ((x >> 2) & 0x3333..) */
	movabs	$0x3333333333333333, %r10
	mov	%r8, %r9
	and	%r10, %r9
	shr	$2, %r8
	and	%r10, %r8
	add	%r9, %r8

	/* x = (x + (x >> 4)) & 0x0f0f.. */
	mov	%r8, %r9
	shr	$4, %r9
	add	%r9, %r8
	movabs	$0x0f0f0f0f0f0f0f0f, %r10
	and	%r10, %r8

	/* count = (x * 0x0101010101010101) >> 56 */
	movabs	$0x0101010101010101, %r10
	imul	%r10, %r8
	shr	$56, %r8

	mov	%r8, (%rdx,%rax,8)

	add	$1, %rax
	sub	$1, %rcx
	jnz	.Ltail

.Ldone:
	ret

	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
