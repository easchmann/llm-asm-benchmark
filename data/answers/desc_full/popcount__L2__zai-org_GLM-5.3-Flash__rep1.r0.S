/*
 * void popcount(long n, const unsigned long *a, long *counts)
 * counts_i = popcount(a_i) for 0 <= i < n
 *
 * GNU as, AT&T syntax, x86-64 Linux, SysV ABI.
 * Vector path uses AVX2 (nibble lookup + vpsadbw horizontal byte sums).
 * Runtime CPU detection with a portable SWAR scalar fallback.
 * No vzeroupper without AVX (it would fault), only on the AVX2 path.
 */
	.text
	.globl	popcount
	.p2align 4
popcount:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14

	mov	%rdi, %r12		/* r12 = n */
	mov	%rsi, %r13		/* r13 = a  */
	mov	%rdx, %r14		/* r14 = counts */

	/*
	 * CPU feature detection:
	 *  - leaf 1: OSXSAVE (bit 27) and AVX (bit 28)
	 *  - xgetbv: XMM+YMM state enabled by OS
	 *  - leaf 7: AVX2 (bit 5)
	 * Fall back to scalar SWAR popcount if anything is missing.
	 */
	mov	$1, %eax
	cpuid
	mov	%ecx, %eax
	and	$0x18000000, %eax	/* OSXSAVE | AVX */
	cmp	$0x18000000, %eax
	jne	.Ltail
	xor	%ecx, %ecx
	xgetbv				/* ecx = 0 -> XCR0 */
	and	$6, %eax		/* XMM | YMM state enabled */
	cmp	$6, %eax
	jne	.Ltail
	mov	$7, %eax
	xor	%ecx, %ecx
	cpuid
	test	$0x20, %ebx		/* AVX2 */
	jz	.Ltail

	/* AVX2 path: load constants */
	lea	.Lconsts(%rip), %rax
	vmovdqa	(%rax), %ymm4		/* per-dword 0x0f0f0f0f */
	vmovdqa	32(%rax), %ymm5		/* nibble popcount lookup (duplicated) */
	vpxor	%ymm6, %ymm6, %ymm6	/* zero */

.Lvec:
	cmp	$4, %r12
	jb	.Lveclast
	vmovdqu	(%r13), %ymm0
	vpsrld	$4, %ymm0, %ymm1
	vpand	%ymm4, %ymm1, %ymm1	/* high nibble of each byte */
	vpand	%ymm4, %ymm0, %ymm0	/* low nibble of each byte */
	vpshufb	%ymm0, %ymm5, %ymm0	/* lookup: popcount per nibble */
	vpshufb	%ymm1, %ymm5, %ymm1
	vpaddb	%ymm1, %ymm0, %ymm0	/* byte popcounts, each <= 8 */
	vpsadbw	%ymm6, %ymm0, %ymm0	/* sum 8 bytes per 64-bit lane */
	vmovdqu	%ymm0, (%r14)
	add	$32, %r13
	add	$32, %r14
	sub	$4, %r12
	jmp	.Lvec

.Lveclast:
	vzeroupper

	/*
	 * Scalar epilogue (also the no-AVX2 path): classic 64-bit SWAR
	 * popcount, no popcnt instruction needed.
	 */
.Ltail:
	movabs	$0x5555555555555555, %r8
	movabs	$0x3333333333333333, %r9
	movabs	$0x0f0f0f0f0f0f0f0f, %r10
	movabs	$0x0101010101010101, %r11
.Ltailloop:
	test	%r12, %r12
	jz	.Ldone
	mov	(%r13), %rax
	mov	%rax, %rcx
	shr	%rcx
	and	%r8, %rcx
	sub	%rcx, %rax		/* pairs */
	mov	%rax, %rcx
	shr	$2, %rcx
	and	%r9, %rax
	and	%r9, %rcx
	add	%rax, %rcx		/* nibbles */
	mov	%rcx, %rax
	shr	$4, %rax
	add	%rax, %rcx
	and	%r10, %rcx		/* byte popcounts in low nibbles */
	imul	%r11, %rcx
	shr	$56, %rcx		/* sum of bytes = popcount */
	mov	%rcx, (%r14)
	add	$8, %r13
	add	$8, %r14
	dec	%r12
	jmp	.Ltailloop

.Ldone:
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

/*
 * Constants:
 *  32 bytes of 0x0f0f0f0f (nibble mask)
 *  nibble popcount table 0..15, duplicated for both 128-bit lanes
 */
	.section .rodata
	.p2align 5
.Lconsts:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
