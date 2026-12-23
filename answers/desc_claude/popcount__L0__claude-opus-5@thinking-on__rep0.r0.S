/* popcount: void popcount(long n, const unsigned long *a, long *counts)
 * AVX2 nibble-table (pshufb) implementation, 4 qwords per iteration,
 * with a scalar SWAR tail.  No POPCNT instruction used.
 *
 * System V AMD64: rdi = n, rsi = a, rdx = counts
 */

	.section .rodata
	.align 32
.Lnib:                                  /* popcount of each nibble, x2 lanes */
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align 32
.Lmask:                                 /* 0x0f in every byte */
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.text
	.globl popcount
	.type popcount,@function
popcount:
	testq	%rdi, %rdi
	jle	.Lret                   /* n <= 0: nothing to do */

	vmovdqa	.Lnib(%rip), %ymm3      /* nibble lookup table            */
	vmovdqa	.Lmask(%rip), %ymm4     /* low-nibble mask                */
	vpxor	%xmm5, %xmm5, %xmm5     /* zero for vpsadbw               */

	xorl	%eax, %eax              /* i = 0                          */
	movq	%rdi, %rcx
	andq	$-4, %rcx               /* vector trip count (multiple of 4) */
	jz	.Ltail

	.align 16
.Lvec:
	vmovdqu	(%rsi,%rax,8), %ymm0    /* 4 x unsigned long              */
	vpand	%ymm4, %ymm0, %ymm1     /* low nibbles                    */
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm4, %ymm2, %ymm2     /* high nibbles                   */
	vpshufb	%ymm1, %ymm3, %ymm1     /* popcnt(low nibble)  per byte    */
	vpshufb	%ymm2, %ymm3, %ymm2     /* popcnt(high nibble) per byte    */
	vpaddb	%ymm2, %ymm1, %ymm1     /* popcnt per byte (0..8)          */
	vpsadbw	%ymm5, %ymm1, %ymm1     /* horizontal sum of each 8 bytes  */
	vmovdqu	%ymm1, (%rdx,%rax,8)    /* 4 x long counts                 */
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvec

.Ltail:
	cmpq	%rdi, %rax
	jae	.Lend

	movabsq	$0x5555555555555555, %r10
	movabsq	$0x3333333333333333, %r11

	.align 16
.Lscalar:
	movq	(%rsi,%rax,8), %r8
	movq	%r8, %r9
	shrq	$1, %r9
	andq	%r10, %r9
	subq	%r9, %r8                /* v -= (v>>1) & 0x5555...        */

	movq	%r8, %r9
	shrq	$2, %r9
	andq	%r11, %r9
	andq	%r11, %r8
	addq	%r9, %r8                /* v = (v&0x3333)+((v>>2)&0x3333) */

	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	movabsq	$0x0f0f0f0f0f0f0f0f, %r9
	andq	%r9, %r8                /* v = (v+(v>>4)) & 0x0f0f...     */

	movabsq	$0x0101010101010101, %r9
	imulq	%r9, %r8
	shrq	$56, %r8                /* sum of bytes                    */

	movq	%r8, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lscalar

.Lend:
	vzeroupper
.Lret:
	ret
	.size popcount, .-popcount
	.section .note.GNU-stack,"",@progbits
