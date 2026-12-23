/* call-id: 421339 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * AVX2 nibble-LUT (pshufb) popcount + vpsadbw horizontal sum per qword.
 * No POPCNT instruction is used; scalar tail uses a SWAR sequence.
 */

	.section .rodata
	.p2align 5
.Lnib:                                  /* popcount of each nibble, x2 lanes */
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.p2align 5
.Lmask:                                 /* 0x0f in every byte */
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.text
	.p2align 4
	.globl popcount
	.type popcount,@function
popcount:
	testq	%rdi, %rdi
	jle	.Ldone

	vmovdqa	.Lnib(%rip), %ymm6          /* nibble LUT  */
	vmovdqa	.Lmask(%rip), %ymm7         /* 0x0f mask   */
	vpxor	%xmm8, %xmm8, %xmm8         /* zero (ymm8) */

	xorl	%eax, %eax                  /* i = 0 */

	/* ---------- main loop: 8 elements per iteration ---------- */
	movq	%rdi, %rcx
	andq	$-8, %rcx
	jz	.Ltail4_setup

	.p2align 4
.L8:
	vmovdqu	(%rsi,%rax,8), %ymm0
	vmovdqu	32(%rsi,%rax,8), %ymm1

	vpand	%ymm7, %ymm0, %ymm2         /* low nibbles  */
	vpsrlw	$4, %ymm0, %ymm3
	vpand	%ymm7, %ymm3, %ymm3         /* high nibbles */
	vpshufb	%ymm2, %ymm6, %ymm2
	vpshufb	%ymm3, %ymm6, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm2         /* per-byte popcounts (0..8) */
	vpsadbw	%ymm8, %ymm2, %ymm2         /* per-qword sums */

	vpand	%ymm7, %ymm1, %ymm4
	vpsrlw	$4, %ymm1, %ymm5
	vpand	%ymm7, %ymm5, %ymm5
	vpshufb	%ymm4, %ymm6, %ymm4
	vpshufb	%ymm5, %ymm6, %ymm5
	vpaddb	%ymm5, %ymm4, %ymm4
	vpsadbw	%ymm8, %ymm4, %ymm4

	vmovdqu	%ymm2, (%rdx,%rax,8)
	vmovdqu	%ymm4, 32(%rdx,%rax,8)

	addq	$8, %rax
	cmpq	%rcx, %rax
	jb	.L8

	/* ---------- 4 elements per iteration ---------- */
.Ltail4_setup:
	movq	%rdi, %rcx
	andq	$-4, %rcx
	cmpq	%rcx, %rax
	jae	.Lscalar_setup

	.p2align 4
.L4:
	vmovdqu	(%rsi,%rax,8), %ymm0
	vpand	%ymm7, %ymm0, %ymm2
	vpsrlw	$4, %ymm0, %ymm3
	vpand	%ymm7, %ymm3, %ymm3
	vpshufb	%ymm2, %ymm6, %ymm2
	vpshufb	%ymm3, %ymm6, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm2
	vpsadbw	%ymm8, %ymm2, %ymm2
	vmovdqu	%ymm2, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.L4

	/* ---------- scalar tail (0..3 elements) ---------- */
.Lscalar_setup:
	vzeroupper
	cmpq	%rdi, %rax
	jae	.Ldone2

	movabsq	$0x5555555555555555, %r10
	movabsq	$0x3333333333333333, %r11
	.p2align 4
.L1:
	movq	(%rsi,%rax,8), %r8

	movq	%r8, %r9
	shrq	$1, %r9
	andq	%r10, %r9
	subq	%r9, %r8                    /* pairs */

	movq	%r8, %r9
	shrq	$2, %r9
	andq	%r11, %r9
	andq	%r11, %r8
	addq	%r9, %r8                    /* nibbles */

	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	movabsq	$0x0f0f0f0f0f0f0f0f, %r9
	andq	%r9, %r8                    /* bytes */

	movabsq	$0x0101010101010101, %r9
	imulq	%r9, %r8
	shrq	$56, %r8                    /* total */

	movq	%r8, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.L1

.Ldone2:
	ret
.Ldone:
	ret
	.size popcount, .-popcount
	.section .note.GNU-stack,"",@progbits
