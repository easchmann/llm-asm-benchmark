/* popcount.S -- void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n, rsi = a, rdx = counts
 *
 * AVX2 main loop: nibble table lookup (vpshufb) + vpsadbw horizontal sums,
 * producing 4 qword counts per 256-bit vector.
 * Scalar tail: SWAR bit-twiddling popcount (no POPCNT instruction needed).
 */

	.section .rodata
	.align 16
.Lnibtab:                       /* popcount of each 4-bit nibble */
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align 16
.Lmask0f:
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.text
	.globl popcount
	.type popcount, @function
popcount:
	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%eax, %eax              /* element index */

	cmpq	$4, %rdi
	jb	.Lscalar_setup

	/* ---------------- AVX2 vector loop (4 qwords per iteration) -------- */
	vbroadcasti128	.Lnibtab(%rip), %ymm3   /* nibble popcount table   */
	vbroadcasti128	.Lmask0f(%rip), %ymm2   /* 0x0f in every byte      */
	vpxor		%xmm4, %xmm4, %xmm4     /* zero (for vpsadbw)      */

	movq	%rdi, %rcx
	andq	$-4, %rcx                       /* vectorizable count      */

.Lvloop:
	vmovdqu	(%rsi,%rax,8), %ymm0            /* 4 x unsigned long       */
	vpsrlw	$4, %ymm0, %ymm1                /* high nibbles (shifted)  */
	vpand	%ymm2, %ymm0, %ymm0             /* low nibbles             */
	vpand	%ymm2, %ymm1, %ymm1             /* high nibbles            */
	vpshufb	%ymm0, %ymm3, %ymm0             /* table lookup            */
	vpshufb	%ymm1, %ymm3, %ymm1
	vpaddb	%ymm1, %ymm0, %ymm0             /* per-byte popcount (0..8) */
	vpsadbw	%ymm4, %ymm0, %ymm0             /* sum 8 bytes -> qword     */
	vmovdqu	%ymm0, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvloop

	vzeroupper

	/* ---------------- scalar tail -------------------------------------- */
.Lscalar_setup:
	cmpq	%rdi, %rax
	jae	.Ldone
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10

.Lstail:
	movq	(%rsi,%rax,8), %rcx
	movq	%rcx, %r11
	shrq	$1, %r11
	andq	%r8, %r11
	subq	%r11, %rcx              /* pairs */

	movq	%rcx, %r11
	shrq	$2, %r11
	andq	%r9, %r11
	andq	%r9, %rcx
	addq	%r11, %rcx              /* nibbles */

	movq	%rcx, %r11
	shrq	$4, %r11
	addq	%r11, %rcx
	andq	%r10, %rcx              /* bytes (each 0..8) */

	movq	%rcx, %r11
	shrq	$8, %r11
	addq	%r11, %rcx
	movq	%rcx, %r11
	shrq	$16, %r11
	addq	%r11, %rcx
	movq	%rcx, %r11
	shrq	$32, %r11
	addq	%r11, %rcx
	andq	$127, %rcx              /* final count 0..64 */

	movq	%rcx, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lstail

.Ldone:
	ret
	.size popcount, .-popcount
	.section .note.GNU-stack,"",@progbits
