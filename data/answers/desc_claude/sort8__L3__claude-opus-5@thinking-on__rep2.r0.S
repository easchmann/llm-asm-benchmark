	.text

/* ---- scalar compare-exchange: x = min(x,y), y = max(x,y) ---- */
	.macro	SCE x, y
	mov	\x, %r12
	cmp	\y, \x
	cmovg	\y, \x
	cmovg	%r12, \y
	.endm

/* ---- vector compare-exchange (signed 64-bit, elementwise) ---- */
	.macro	VCE x, y
	vpcmpgtq \y, \x, %ymm13			/* m = (x >  y) */
	vblendvpd %ymm13, \x, \y, %ymm12	/* t = m ? x : y  = max */
	vblendvpd %ymm13, \y, \x, \x		/* x = m ? y : x  = min */
	vmovdqa	%ymm12, \y
	.endm

/* ---- in-place 4x4 transpose of 64-bit elements (involution) ---- */
	.macro	TR4 a, b, c, d
	vunpcklpd \b, \a, %ymm8
	vunpckhpd \b, \a, %ymm9
	vunpcklpd \d, \c, %ymm10
	vunpckhpd \d, \c, %ymm11
	vperm2i128 $0x20, %ymm10, %ymm8,  \a
	vperm2i128 $0x20, %ymm11, %ymm9,  \b
	vperm2i128 $0x31, %ymm10, %ymm8,  \c
	vperm2i128 $0x31, %ymm11, %ymm9,  \d
	.endm

/* ---- sort 4 consecutive groups of 8 starting at \base ---- */
	.macro	BLOCK base
	vmovdqu	0(\base),   %ymm0		/* g0[0..3] */
	vmovdqu	64(\base),  %ymm1		/* g1[0..3] */
	vmovdqu	128(\base), %ymm2		/* g2[0..3] */
	vmovdqu	192(\base), %ymm3		/* g3[0..3] */
	vmovdqu	32(\base),  %ymm4		/* g0[4..7] */
	vmovdqu	96(\base),  %ymm5		/* g1[4..7] */
	vmovdqu	160(\base), %ymm6		/* g2[4..7] */
	vmovdqu	224(\base), %ymm7		/* g3[4..7] */

	TR4	%ymm0, %ymm1, %ymm2, %ymm3
	TR4	%ymm4, %ymm5, %ymm6, %ymm7
	/* now ymm(i) = element i of each of the 4 groups */

	/* sort4 on slots 0..3 */
	VCE	%ymm0, %ymm1
	VCE	%ymm2, %ymm3
	VCE	%ymm0, %ymm2
	VCE	%ymm1, %ymm3
	VCE	%ymm1, %ymm2
	/* sort4 on slots 4..7 */
	VCE	%ymm4, %ymm5
	VCE	%ymm6, %ymm7
	VCE	%ymm4, %ymm6
	VCE	%ymm5, %ymm7
	VCE	%ymm5, %ymm6
	/* odd-even merge of the two sorted halves */
	VCE	%ymm0, %ymm4
	VCE	%ymm2, %ymm6
	VCE	%ymm2, %ymm4
	VCE	%ymm1, %ymm5
	VCE	%ymm3, %ymm7
	VCE	%ymm3, %ymm5
	VCE	%ymm1, %ymm2
	VCE	%ymm3, %ymm4
	VCE	%ymm5, %ymm6

	TR4	%ymm0, %ymm1, %ymm2, %ymm3
	TR4	%ymm4, %ymm5, %ymm6, %ymm7

	vmovdqu	%ymm0, 0(\base)
	vmovdqu	%ymm1, 64(\base)
	vmovdqu	%ymm2, 128(\base)
	vmovdqu	%ymm3, 192(\base)
	vmovdqu	%ymm4, 32(\base)
	vmovdqu	%ymm5, 96(\base)
	vmovdqu	%ymm6, 160(\base)
	vmovdqu	%ymm7, 224(\base)
	.endm

	.globl	sort8
	.type	sort8, @function
	.p2align 4
sort8:
	/* rdi = n (positive multiple of 8), rsi = a */
	mov	%rdi, %rdx
	shr	$3, %rdx			/* number of 8-element groups */
	cmp	$4, %rdx
	jb	.Lscalar

	lea	(%rsi,%rdi,8), %rcx		/* end  = a + n*8          */
	lea	-256(%rcx), %r8			/* last valid block start  */
	mov	%rsi, %rax			/* cursor                  */
	.p2align 4
.Lvloop:
	BLOCK	%rax
	add	$256, %rax
	cmp	%r8, %rax
	jbe	.Lvloop

	cmp	%rcx, %rax			/* everything covered?     */
	je	.Lvdone
	mov	%r8, %rax			/* redo last block (overlap,
						   sorting is idempotent)  */
	BLOCK	%rax
.Lvdone:
	vzeroupper
	ret

/* ---------- 1..3 groups: scalar sorting network ---------- */
.Lscalar:
	push	%rbx
	push	%r12
	/* rsi = a, rdx = group count (1..3); rdi is free now */
	.p2align 4
.Lsloop:
	mov	0(%rsi),  %rax			/* s0 */
	mov	8(%rsi),  %rcx			/* s1 */
	mov	16(%rsi), %r8			/* s2 */
	mov	24(%rsi), %r9			/* s3 */
	mov	32(%rsi), %r10			/* s4 */
	mov	40(%rsi), %r11			/* s5 */
	mov	48(%rsi), %rbx			/* s6 */
	mov	56(%rsi), %rdi			/* s7 */

	SCE	%rax, %rcx			/* (0,1) */
	SCE	%r8,  %r9			/* (2,3) */
	SCE	%rax, %r8			/* (0,2) */
	SCE	%rcx, %r9			/* (1,3) */
	SCE	%rcx, %r8			/* (1,2) */

	SCE	%r10, %r11			/* (4,5) */
	SCE	%rbx, %rdi			/* (6,7) */
	SCE	%r10, %rbx			/* (4,6) */
	SCE	%r11, %rdi			/* (5,7) */
	SCE	%r11, %rbx			/* (5,6) */

	SCE	%rax, %r10			/* (0,4) */
	SCE	%r8,  %rbx			/* (2,6) */
	SCE	%r8,  %r10			/* (2,4) */
	SCE	%rcx, %r11			/* (1,5) */
	SCE	%r9,  %rdi			/* (3,7) */
	SCE	%r9,  %r11			/* (3,5) */
	SCE	%rcx, %r8			/* (1,2) */
	SCE	%r9,  %r10			/* (3,4) */
	SCE	%r11, %rbx			/* (5,6) */

	mov	%rax, 0(%rsi)
	mov	%rcx, 8(%rsi)
	mov	%r8,  16(%rsi)
	mov	%r9,  24(%rsi)
	mov	%r10, 32(%rsi)
	mov	%r11, 40(%rsi)
	mov	%rbx, 48(%rsi)
	mov	%rdi, 56(%rsi)

	add	$64, %rsi
	dec	%rdx
	jnz	.Lsloop

	pop	%r12
	pop	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
