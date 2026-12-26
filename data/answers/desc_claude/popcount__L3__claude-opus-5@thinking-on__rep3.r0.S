/* call-id: 993032 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * AVX2 nibble-LUT (vpshufb) population count, 8 elements per iteration,
 * plus a 4-element block and a scalar SWAR tail.  No POPCNT, no AVX-512.
 */

	.section .rodata
	.align 32
.Llut:                                  /* popcount of each 4-bit nibble */
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align 32
.Lm0f:
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.text
	.globl popcount
	.type	popcount, @function
popcount:
	testq	%rdi, %rdi
	jle	.Lret                   /* defensive: n <= 0 -> nothing to do */

	vmovdqa	.Llut(%rip), %ymm3      /* nibble table (both 128-bit lanes) */
	vmovdqa	.Lm0f(%rip), %ymm5      /* 0x0f broadcast                   */
	vpxor	%xmm4, %xmm4, %xmm4     /* zero for vpsadbw                 */

	xorl	%eax, %eax              /* i = 0 (element index)            */
	movq	%rdi, %r8
	andq	$-8, %r8                /* n8 = n & ~7                      */
	jz	.Lchk4

/* ---- main loop: 8 elements (64 bytes) per iteration ---- */
	.align 16
.Lloop8:
	vmovdqu	(%rsi,%rax,8), %ymm0
	vmovdqu	32(%rsi,%rax,8), %ymm6

	vpsrlw	$4, %ymm0, %ymm1
	vpsrlw	$4, %ymm6, %ymm7
	vpand	%ymm5, %ymm0, %ymm0     /* low nibbles  */
	vpand	%ymm5, %ymm1, %ymm1     /* high nibbles */
	vpand	%ymm5, %ymm6, %ymm6
	vpand	%ymm5, %ymm7, %ymm7

	vpshufb	%ymm0, %ymm3, %ymm0
	vpshufb	%ymm1, %ymm3, %ymm1
	vpshufb	%ymm6, %ymm3, %ymm6
	vpshufb	%ymm7, %ymm3, %ymm7

	vpaddb	%ymm1, %ymm0, %ymm0     /* per-byte popcounts (max 8)       */
	vpaddb	%ymm7, %ymm6, %ymm6

	vpsadbw	%ymm4, %ymm0, %ymm0     /* sum 8 bytes per 64-bit lane      */
	vpsadbw	%ymm4, %ymm6, %ymm6

	vmovdqu	%ymm0, (%rdx,%rax,8)
	vmovdqu	%ymm6, 32(%rdx,%rax,8)

	addq	$8, %rax
	cmpq	%r8, %rax
	jb	.Lloop8

/* ---- one optional 4-element block ---- */
.Lchk4:
	movq	%rdi, %r8
	subq	%rax, %r8
	cmpq	$4, %r8
	jb	.Ltail

	vmovdqu	(%rsi,%rax,8), %ymm0
	vpsrlw	$4, %ymm0, %ymm1
	vpand	%ymm5, %ymm0, %ymm0
	vpand	%ymm5, %ymm1, %ymm1
	vpshufb	%ymm0, %ymm3, %ymm0
	vpshufb	%ymm1, %ymm3, %ymm1
	vpaddb	%ymm1, %ymm0, %ymm0
	vpsadbw	%ymm4, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rax,8)
	addq	$4, %rax

/* ---- scalar SWAR tail: 0..3 elements ---- */
.Ltail:
	cmpq	%rdi, %rax
	jae	.Lend

	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0f0f0f0f0f0f0f0f, %r11

	.align 16
.Lloop1:
	movq	(%rsi,%rax,8), %rcx

	movq	%rcx, %r8
	shrq	$1, %r8
	andq	%r9, %r8
	subq	%r8, %rcx               /* 2-bit field sums */

	movq	%rcx, %r8
	shrq	$2, %r8
	andq	%r10, %r8
	andq	%r10, %rcx
	addq	%r8, %rcx               /* 4-bit field sums */

	movq	%rcx, %r8
	shrq	$4, %r8
	addq	%r8, %rcx
	andq	%r11, %rcx              /* byte sums (each <= 8) */

	movq	%rcx, %r8
	shrq	$8, %r8
	addq	%r8, %rcx
	movq	%rcx, %r8
	shrq	$16, %r8
	addq	%r8, %rcx
	movq	%rcx, %r8
	shrq	$32, %r8
	addq	%r8, %rcx
	andq	$127, %rcx              /* total in low byte (<= 64) */

	movq	%rcx, (%rdx,%rax,8)

	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lloop1

.Lend:
	vzeroupper
.Lret:
	ret
	.size	popcount, .-popcount
	.section .note.GNU-stack,"",@progbits
