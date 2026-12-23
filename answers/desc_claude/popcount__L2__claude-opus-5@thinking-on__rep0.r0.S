/* call-id: 844654 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *   counts[i] = popcount(a[i])
 *
 * rdi = n, rsi = a, rdx = counts
 *
 * AVX2 path: nibble-table lookup (vpshufb) + vpsadbw horizontal sum
 * per 64-bit lane, 8 elements per iteration, then 4, then a scalar
 * SWAR tail.  No AVX-512, no POPCNT dependency, no calls.
 */

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%eax, %eax			/* element index i = 0 */

	vpxor		%xmm2, %xmm2, %xmm2		/* zero for vpsadbw   */
	vbroadcasti128	.LCnib(%rip), %ymm4		/* nibble popcounts   */
	vbroadcasti128	.LCmask(%rip), %ymm5		/* 0x0f broadcast     */

	/* ---------- 8 elements (two ymm) per iteration ---------- */
	leaq	-7(%rdi), %r8			/* i must satisfy i < n-7 */
	cmpq	%r8, %rax
	jge	.Lcheck4
.Lloop8:
	vmovdqu	(%rsi,%rax,8), %ymm0		/* a[i+0 .. i+3] */
	vmovdqu	32(%rsi,%rax,8), %ymm1		/* a[i+4 .. i+7] */

	vpsrlw	$4, %ymm0, %ymm6
	vpsrlw	$4, %ymm1, %ymm7
	vpand	%ymm5, %ymm0, %ymm0		/* low nibbles  */
	vpand	%ymm5, %ymm1, %ymm1
	vpand	%ymm5, %ymm6, %ymm6		/* high nibbles */
	vpand	%ymm5, %ymm7, %ymm7

	vpshufb	%ymm0, %ymm4, %ymm0		/* table lookup */
	vpshufb	%ymm1, %ymm4, %ymm1
	vpshufb	%ymm6, %ymm4, %ymm6
	vpshufb	%ymm7, %ymm4, %ymm7

	vpaddb	%ymm6, %ymm0, %ymm0		/* per-byte popcounts (<=8) */
	vpaddb	%ymm7, %ymm1, %ymm1

	vpsadbw	%ymm2, %ymm0, %ymm0		/* sum 8 bytes per qword */
	vpsadbw	%ymm2, %ymm1, %ymm1

	vmovdqu	%ymm0, (%rdx,%rax,8)
	vmovdqu	%ymm1, 32(%rdx,%rax,8)

	addq	$8, %rax
	cmpq	%r8, %rax
	jl	.Lloop8

	/* ---------- 4 elements (one ymm) per iteration ---------- */
.Lcheck4:
	leaq	-3(%rdi), %r8			/* i must satisfy i < n-3 */
	cmpq	%r8, %rax
	jge	.Lscalar
.Lloop4:
	vmovdqu	(%rsi,%rax,8), %ymm0
	vpsrlw	$4, %ymm0, %ymm6
	vpand	%ymm5, %ymm0, %ymm0
	vpand	%ymm5, %ymm6, %ymm6
	vpshufb	%ymm0, %ymm4, %ymm0
	vpshufb	%ymm6, %ymm4, %ymm6
	vpaddb	%ymm6, %ymm0, %ymm0
	vpsadbw	%ymm2, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lloop4

	/* ---------- scalar SWAR tail (0..3 elements) ---------- */
.Lscalar:
	cmpq	%rdi, %rax
	jge	.Ldone
.Lsloop:
	movq	(%rsi,%rax,8), %r9

	movq	%r9, %r10
	shrq	$1, %r10
	movabsq	$0x5555555555555555, %r11
	andq	%r11, %r10
	subq	%r10, %r9			/* pairs */

	movabsq	$0x3333333333333333, %r11
	movq	%r9, %r10
	shrq	$2, %r9
	andq	%r11, %r9
	andq	%r11, %r10
	addq	%r10, %r9			/* nibbles */

	movq	%r9, %r10
	shrq	$4, %r10
	addq	%r10, %r9
	movabsq	$0x0f0f0f0f0f0f0f0f, %r11
	andq	%r11, %r9			/* bytes */

	movabsq	$0x0101010101010101, %r11
	imulq	%r11, %r9
	shrq	$56, %r9			/* sum of bytes */

	movq	%r9, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
	.align	16
.LCnib:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align	16
.LCmask:
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte	0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.section .note.GNU-stack,"",@progbits
