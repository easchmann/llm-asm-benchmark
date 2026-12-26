/* call-id: 958150 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * Vectorized (AVX2) nibble-lookup population count, 4 qwords per iteration,
 * with a scalar SWAR tail.  No POPCNT / AVX-512 instructions are used.
 */

	.section .rodata
	.align 32
.Lnib:                                  /* popcount of each nibble value, dup'd per 128-bit lane */
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align 32
.Lmask0f:
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.text
	.globl popcount
	.type popcount, @function
popcount:
	testq	%rdi, %rdi
	jle	.Lret                   /* nothing to do (n is documented >= 1) */

	xorl	%eax, %eax              /* i = 0 */
	movq	%rdi, %rcx
	andq	$-4, %rcx               /* number of elements done by the vector loop */
	jz	.Ltail

	vmovdqa	.Lnib(%rip), %ymm3      /* nibble table            */
	vmovdqa	.Lmask0f(%rip), %ymm4   /* 0x0f broadcast          */
	vpxor	%xmm5, %xmm5, %xmm5     /* zero for vpsadbw         */

	.align 16
.Lvec:
	vmovdqu	(%rsi,%rax,8), %ymm0    /* 4 x u64                  */
	vpand	%ymm0, %ymm4, %ymm1     /* low nibbles              */
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm2, %ymm4, %ymm2     /* high nibbles             */
	vpshufb	%ymm1, %ymm3, %ymm1     /* table lookup (low)       */
	vpshufb	%ymm2, %ymm3, %ymm2     /* table lookup (high)      */
	vpaddb	%ymm2, %ymm1, %ymm1     /* per-byte popcounts (<=8) */
	vpsadbw	%ymm5, %ymm1, %ymm1     /* horizontal sum per qword */
	vmovdqu	%ymm1, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvec

	vzeroupper

.Ltail:
	cmpq	%rdi, %rax
	jae	.Lret

	movabsq	$0x5555555555555555, %r11

	.align 16
.Ltailloop:
	movq	(%rsi,%rax,8), %r8
	movq	%r8, %r9
	shrq	$1, %r9
	andq	%r11, %r9
	subq	%r9, %r8                /* 2-bit field sums                 */

	movabsq	$0x3333333333333333, %r10
	movq	%r8, %r9
	andq	%r10, %r9
	shrq	$2, %r8
	andq	%r10, %r8
	addq	%r9, %r8                /* 4-bit field sums                 */

	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	andq	%r10, %r8               /* 8-bit field sums                 */

	movabsq	$0x0101010101010101, %r10
	imulq	%r10, %r8
	shrq	$56, %r8                /* sum of all bytes                 */

	movq	%r8, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltailloop

.Lret:
	ret
	.size popcount, .-popcount
	.section .note.GNU-stack,"",@progbits
