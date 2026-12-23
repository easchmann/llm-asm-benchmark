	.text
	.globl	sort8
	.type	sort8, @function

/* compare-exchange of logical values held in \x (low) and \y (high).
 * \m = scratch mask register, \f = known-free register.
 * After the macro: min is in \x, max is in \f, and register \y is free. */
	.macro	CX x, y, m, f
	vpcmpgtq	\y, \x, \m	/* m = (x > y) */
	vpblendvb	\m, \x, \y, \f	/* f = m ? x : y  = max */
	vpblendvb	\m, \y, \x, \x	/* x = m ? y : x  = min */
	.endm

/* void sort8(long n, long *a)   rdi = n, rsi = a */
sort8:
	mov	%rdi, %rax
	shr	$3, %rax		/* rax = number of 8-element groups */
	mov	%rax, %rcx
	shr	$2, %rcx		/* rcx = number of 4-group blocks */
	jz	.Ltail

	.p2align 4
.Lblock:
	/* ---- load + transpose elements 0..3 of the 4 groups ---- */
	vmovdqu	0(%rsi), %ymm0			/* g0 e0..e3 */
	vmovdqu	64(%rsi), %ymm1			/* g1 e0..e3 */
	vmovdqu	128(%rsi), %ymm2		/* g2 e0..e3 */
	vmovdqu	192(%rsi), %ymm3		/* g3 e0..e3 */
	vpunpcklqdq	%ymm1, %ymm0, %ymm4
	vpunpckhqdq	%ymm1, %ymm0, %ymm5
	vpunpcklqdq	%ymm3, %ymm2, %ymm6
	vpunpckhqdq	%ymm3, %ymm2, %ymm7
	vperm2i128	$0x20, %ymm6, %ymm4, %ymm0	/* e0 of g0..g3 */
	vperm2i128	$0x20, %ymm7, %ymm5, %ymm1	/* e1 */
	vperm2i128	$0x31, %ymm6, %ymm4, %ymm2	/* e2 */
	vperm2i128	$0x31, %ymm7, %ymm5, %ymm3	/* e3 */

	/* ---- load + transpose elements 4..7 of the 4 groups ---- */
	vmovdqu	32(%rsi), %ymm4			/* g0 e4..e7 */
	vmovdqu	96(%rsi), %ymm5			/* g1 e4..e7 */
	vmovdqu	160(%rsi), %ymm6		/* g2 e4..e7 */
	vmovdqu	224(%rsi), %ymm7		/* g3 e4..e7 */
	vpunpcklqdq	%ymm5, %ymm4, %ymm8
	vpunpckhqdq	%ymm5, %ymm4, %ymm9
	vpunpcklqdq	%ymm7, %ymm6, %ymm10
	vpunpckhqdq	%ymm7, %ymm6, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8, %ymm4	/* e4 */
	vperm2i128	$0x20, %ymm11, %ymm9, %ymm5	/* e5 */
	vperm2i128	$0x31, %ymm10, %ymm8, %ymm6	/* e6 */
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm7	/* e7 */

	/* ================= Batcher odd-even network, 19 comparators =======
	 * logical element -> physical register is tracked in the comments;
	 * ymm8 is the mask scratch, the last operand is the free register.  */

	/* sort [0..3] and [4..7] */
	CX	%ymm0, %ymm1, %ymm8, %ymm9	/* (0,1): e0=y0 e1=y9  free y1 */
	CX	%ymm2, %ymm3, %ymm8, %ymm1	/* (2,3): e2=y2 e3=y1  free y3 */
	CX	%ymm4, %ymm5, %ymm8, %ymm3	/* (4,5): e4=y4 e5=y3  free y5 */
	CX	%ymm6, %ymm7, %ymm8, %ymm5	/* (6,7): e6=y6 e7=y5  free y7 */
	CX	%ymm0, %ymm2, %ymm8, %ymm7	/* (0,2): e0=y0 e2=y7  free y2 */
	CX	%ymm9, %ymm1, %ymm8, %ymm2	/* (1,3): e1=y9 e3=y2  free y1 */
	CX	%ymm4, %ymm6, %ymm8, %ymm1	/* (4,6): e4=y4 e6=y1  free y6 */
	CX	%ymm3, %ymm5, %ymm8, %ymm6	/* (5,7): e5=y3 e7=y6  free y5 */
	CX	%ymm9, %ymm7, %ymm8, %ymm5	/* (1,2): e1=y9 e2=y5  free y7 */
	CX	%ymm3, %ymm1, %ymm8, %ymm7	/* (5,6): e5=y3 e6=y7  free y1 */

	/* odd-even merge of the two sorted halves */
	CX	%ymm0, %ymm4, %ymm8, %ymm1	/* (0,4): e0=y0 e4=y1  free y4 */
	CX	%ymm9, %ymm3, %ymm8, %ymm4	/* (1,5): e1=y9 e5=y4  free y3 */
	CX	%ymm5, %ymm7, %ymm8, %ymm3	/* (2,6): e2=y5 e6=y3  free y7 */
	CX	%ymm2, %ymm6, %ymm8, %ymm7	/* (3,7): e3=y2 e7=y7  free y6 */
	CX	%ymm5, %ymm1, %ymm8, %ymm6	/* (2,4): e2=y5 e4=y6  free y1 */
	CX	%ymm2, %ymm4, %ymm8, %ymm1	/* (3,5): e3=y2 e5=y1  free y4 */
	CX	%ymm9, %ymm5, %ymm8, %ymm4	/* (1,2): e1=y9 e2=y4  free y5 */
	CX	%ymm2, %ymm6, %ymm8, %ymm5	/* (3,4): e3=y2 e4=y5  free y6 */
	CX	%ymm1, %ymm3, %ymm8, %ymm6	/* (5,6): e5=y1 e6=y6  free y3 */

	/* now: e0=y0 e1=y9 e2=y4 e3=y2 e4=y5 e5=y1 e6=y6 e7=y7 */

	/* ---- transpose back and store elements 0..3 ---- */
	vpunpcklqdq	%ymm9, %ymm0, %ymm3
	vpunpckhqdq	%ymm9, %ymm0, %ymm8
	vpunpcklqdq	%ymm2, %ymm4, %ymm10
	vpunpckhqdq	%ymm2, %ymm4, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm3, %ymm12	/* g0 e0..e3 */
	vperm2i128	$0x20, %ymm11, %ymm8, %ymm13	/* g1 e0..e3 */
	vperm2i128	$0x31, %ymm10, %ymm3, %ymm14	/* g2 e0..e3 */
	vperm2i128	$0x31, %ymm11, %ymm8, %ymm15	/* g3 e0..e3 */
	vmovdqu	%ymm12, 0(%rsi)
	vmovdqu	%ymm13, 64(%rsi)
	vmovdqu	%ymm14, 128(%rsi)
	vmovdqu	%ymm15, 192(%rsi)

	/* ---- transpose back and store elements 4..7 ---- */
	vpunpcklqdq	%ymm1, %ymm5, %ymm3
	vpunpckhqdq	%ymm1, %ymm5, %ymm8
	vpunpcklqdq	%ymm7, %ymm6, %ymm10
	vpunpckhqdq	%ymm7, %ymm6, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm3, %ymm12	/* g0 e4..e7 */
	vperm2i128	$0x20, %ymm11, %ymm8, %ymm13	/* g1 e4..e7 */
	vperm2i128	$0x31, %ymm10, %ymm3, %ymm14	/* g2 e4..e7 */
	vperm2i128	$0x31, %ymm11, %ymm8, %ymm15	/* g3 e4..e7 */
	vmovdqu	%ymm12, 32(%rsi)
	vmovdqu	%ymm13, 96(%rsi)
	vmovdqu	%ymm14, 160(%rsi)
	vmovdqu	%ymm15, 224(%rsi)

	add	$256, %rsi
	dec	%rcx
	jnz	.Lblock

.Ltail:
	and	$3, %rax		/* remaining groups: 0..3 */
	jz	.Ldone

	.p2align 4
.Ltailgroup:
	/* scalar insertion sort of the 8 longs at (%rsi) */
	mov	$1, %rcx			/* i = 1 */
.Lins_i:
	mov	(%rsi,%rcx,8), %r8		/* key = a[i] */
	mov	%rcx, %rdx			/* j = i */
.Lins_j:
	mov	-8(%rsi,%rdx,8), %r9		/* v = a[j-1] */
	cmp	%r8, %r9
	jle	.Lins_place			/* v <= key -> stop */
	mov	%r9, (%rsi,%rdx,8)		/* a[j] = v */
	dec	%rdx
	jnz	.Lins_j
.Lins_place:
	mov	%r8, (%rsi,%rdx,8)		/* a[j] = key */
	inc	%rcx
	cmp	$8, %rcx
	jb	.Lins_i

	add	$64, %rsi
	dec	%rax
	jnz	.Ltailgroup

.Ldone:
	vzeroupper
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
