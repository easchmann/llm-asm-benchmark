/* call-id: 945370 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * counts[i] = number of set bits in a[i]
 *
 * Vector path: AVX2 nibble-table (vpshufb) popcount + vpsadbw to reduce
 * the 8 byte-counts of each 64-bit lane into one 64-bit result.
 * Scalar tail: SWAR popcount (no POPCNT instruction used).
 */

	.section .rodata
	.align 32
.LCnib:                                 /* popcount of each nibble, both lanes */
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align 32
.LCmaskf:
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.align 8
.LCm55:	.quad 0x5555555555555555
.LCm33:	.quad 0x3333333333333333
.LCm0f:	.quad 0x0f0f0f0f0f0f0f0f
.LCm01:	.quad 0x0101010101010101

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	testq	%rdi, %rdi
	jle	.Lret                       /* n < 1: nothing to do */

	vmovdqa	.LCnib(%rip), %ymm6         /* nibble lookup table   */
	vmovdqa	.LCmaskf(%rip), %ymm7       /* 0x0f per byte         */
	vpxor	%xmm5, %xmm5, %xmm5         /* zero (ymm5)           */

	xorl	%eax, %eax                  /* i = 0 */

	movq	%rdi, %rcx
	andq	$-8, %rcx                   /* elements done 8 at a time */
	jz	.Ltail4

	.align 16
.Lloop8:
	vmovdqu	(%rsi,%rax,8), %ymm0        /* a[i+0..3] */
	vmovdqu	32(%rsi,%rax,8), %ymm1      /* a[i+4..7] */

	vpsrlw	$4, %ymm0, %ymm2
	vpsrlw	$4, %ymm1, %ymm3
	vpand	%ymm7, %ymm0, %ymm0         /* low nibbles  */
	vpand	%ymm7, %ymm1, %ymm1
	vpand	%ymm7, %ymm2, %ymm2         /* high nibbles */
	vpand	%ymm7, %ymm3, %ymm3

	vpshufb	%ymm0, %ymm6, %ymm0
	vpshufb	%ymm1, %ymm6, %ymm1
	vpshufb	%ymm2, %ymm6, %ymm2
	vpshufb	%ymm3, %ymm6, %ymm3

	vpaddb	%ymm2, %ymm0, %ymm0         /* per-byte counts (0..8) */
	vpaddb	%ymm3, %ymm1, %ymm1

	vpsadbw	%ymm5, %ymm0, %ymm0         /* per-qword sums */
	vpsadbw	%ymm5, %ymm1, %ymm1

	vmovdqu	%ymm0, (%rdx,%rax,8)
	vmovdqu	%ymm1, 32(%rdx,%rax,8)

	addq	$8, %rax
	cmpq	%rcx, %rax
	jb	.Lloop8

.Ltail4:
	movq	%rdi, %rcx
	andq	$-4, %rcx
	cmpq	%rcx, %rax
	jae	.Ltail1

	vmovdqu	(%rsi,%rax,8), %ymm0        /* one more block of 4 */
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm7, %ymm0, %ymm0
	vpand	%ymm7, %ymm2, %ymm2
	vpshufb	%ymm0, %ymm6, %ymm0
	vpshufb	%ymm2, %ymm6, %ymm2
	vpaddb	%ymm2, %ymm0, %ymm0
	vpsadbw	%ymm5, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rax,8)
	addq	$4, %rax

.Ltail1:
	cmpq	%rdi, %rax
	jae	.Lend

	.align 16
.Lscalar:
	movq	(%rsi,%rax,8), %r8
	movq	%r8, %r9
	shrq	$1, %r9
	andq	.LCm55(%rip), %r9
	subq	%r9, %r8                    /* pairs */
	movq	%r8, %r9
	shrq	$2, %r9
	andq	.LCm33(%rip), %r8
	andq	.LCm33(%rip), %r9
	addq	%r9, %r8                    /* nibbles */
	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	andq	.LCm0f(%rip), %r8           /* bytes */
	imulq	.LCm01(%rip), %r8
	shrq	$56, %r8
	movq	%r8, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lscalar

.Lend:
	vzeroupper
.Lret:
	ret
	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
