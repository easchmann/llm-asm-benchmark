	.text
	.globl	sort8
	.type	sort8, @function

/* ---- vectorized compare-exchange -------------------------------------
 * X holds the "low" element, Y the "high" element, M is a free register
 * that receives min(X,Y).  Y receives max(X,Y).  %ymm8 is the mask temp.
 * Caller renames: afterwards element(lo) lives in M, element(hi) in Y,
 * and the old X register becomes the new free register.
 */
.macro VCE X, Y, M
	vpcmpgtq	\Y, \X, %ymm8		/* mask = (X > Y) */
	vblendvpd	%ymm8, \Y, \X, \M	/* M = mask ? Y : X  = min */
	vblendvpd	%ymm8, \X, \Y, \Y	/* Y = mask ? X : Y  = max */
.endm

/* ---- scalar compare-exchange (tail) ---------------------------------- */
.macro GCE X, Y
	movq	\X, %r11
	cmpq	\Y, \X
	cmovg	\Y, \X
	cmovg	%r11, \Y
.endm

sort8:
	pushq	%rbx
	pushq	%rbp
	movq	%rdi, %rdx		/* rdx = remaining element count */
	cmpq	$32, %rdx
	jl	.Ltail_check

	.p2align 4
.Lblock:
/* ---------- load groups 0..3, transpose the low halves (elems 0..3) ---- */
	vmovdqu	0(%rsi), %ymm0			/* g0[0..3] */
	vmovdqu	64(%rsi), %ymm1			/* g1[0..3] */
	vmovdqu	128(%rsi), %ymm2		/* g2[0..3] */
	vmovdqu	192(%rsi), %ymm3		/* g3[0..3] */
	vpunpcklqdq	%ymm1, %ymm0, %ymm8
	vpunpckhqdq	%ymm1, %ymm0, %ymm9
	vpunpcklqdq	%ymm3, %ymm2, %ymm10
	vpunpckhqdq	%ymm3, %ymm2, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8, %ymm0	/* v0 */
	vperm2i128	$0x31, %ymm10, %ymm8, %ymm2	/* v2 */
	vperm2i128	$0x20, %ymm11, %ymm9, %ymm1	/* v1 */
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm3	/* v3 */

/* ---------- transpose the high halves (elems 4..7) -------------------- */
	vmovdqu	32(%rsi), %ymm4
	vmovdqu	96(%rsi), %ymm5
	vmovdqu	160(%rsi), %ymm6
	vmovdqu	224(%rsi), %ymm7
	vpunpcklqdq	%ymm5, %ymm4, %ymm8
	vpunpckhqdq	%ymm5, %ymm4, %ymm9
	vpunpcklqdq	%ymm7, %ymm6, %ymm10
	vpunpckhqdq	%ymm7, %ymm6, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8, %ymm4	/* v4 */
	vperm2i128	$0x31, %ymm10, %ymm8, %ymm6	/* v6 */
	vperm2i128	$0x20, %ymm11, %ymm9, %ymm5	/* v5 */
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm7	/* v7 */

/* ---------- the 19-comparator network, 4 groups in parallel -----------
 * live map starts as e0..e7 -> ymm0..ymm7, free = ymm9, mask = ymm8
 */
	VCE	%ymm0, %ymm1, %ymm9		/* {0,1} */
	VCE	%ymm2, %ymm3, %ymm0		/* {2,3} */
	VCE	%ymm4, %ymm5, %ymm2		/* {4,5} */
	VCE	%ymm6, %ymm7, %ymm4		/* {6,7} */
	VCE	%ymm9, %ymm0, %ymm6		/* {0,2} */
	VCE	%ymm1, %ymm3, %ymm9		/* {1,3} */
	VCE	%ymm2, %ymm4, %ymm1		/* {4,6} */
	VCE	%ymm5, %ymm7, %ymm2		/* {5,7} */
	VCE	%ymm9, %ymm0, %ymm5		/* {1,2} */
	VCE	%ymm2, %ymm4, %ymm9		/* {5,6} */
	VCE	%ymm6, %ymm1, %ymm2		/* {0,4} */
	VCE	%ymm3, %ymm7, %ymm6		/* {3,7} */
	VCE	%ymm5, %ymm9, %ymm3		/* {1,5} */
	VCE	%ymm0, %ymm4, %ymm5		/* {2,6} */
	VCE	%ymm3, %ymm1, %ymm0		/* {1,4} */
	VCE	%ymm6, %ymm4, %ymm3		/* {3,6} */
	VCE	%ymm5, %ymm1, %ymm6		/* {2,4} */
	VCE	%ymm3, %ymm9, %ymm5		/* {3,5} */
	VCE	%ymm5, %ymm1, %ymm3		/* {3,4} */
/* now: e0=ymm2 e1=ymm0 e2=ymm6 e3=ymm3 e4=ymm1 e5=ymm9 e6=ymm4 e7=ymm7 */

/* ---------- inverse transpose + store, low halves --------------------- */
	vpunpcklqdq	%ymm0, %ymm2, %ymm8
	vpunpckhqdq	%ymm0, %ymm2, %ymm10
	vpunpcklqdq	%ymm3, %ymm6, %ymm11
	vpunpckhqdq	%ymm3, %ymm6, %ymm12
	vperm2i128	$0x20, %ymm11, %ymm8, %ymm13	/* g0[0..3] */
	vperm2i128	$0x31, %ymm11, %ymm8, %ymm14	/* g2[0..3] */
	vperm2i128	$0x20, %ymm12, %ymm10, %ymm15	/* g1[0..3] */
	vperm2i128	$0x31, %ymm12, %ymm10, %ymm5	/* g3[0..3] */
	vmovdqu	%ymm13, 0(%rsi)
	vmovdqu	%ymm15, 64(%rsi)
	vmovdqu	%ymm14, 128(%rsi)
	vmovdqu	%ymm5, 192(%rsi)

/* ---------- inverse transpose + store, high halves -------------------- */
	vpunpcklqdq	%ymm9, %ymm1, %ymm8
	vpunpckhqdq	%ymm9, %ymm1, %ymm10
	vpunpcklqdq	%ymm7, %ymm4, %ymm11
	vpunpckhqdq	%ymm7, %ymm4, %ymm12
	vperm2i128	$0x20, %ymm11, %ymm8, %ymm13	/* g0[4..7] */
	vperm2i128	$0x31, %ymm11, %ymm8, %ymm14	/* g2[4..7] */
	vperm2i128	$0x20, %ymm12, %ymm10, %ymm15	/* g1[4..7] */
	vperm2i128	$0x31, %ymm12, %ymm10, %ymm5	/* g3[4..7] */
	vmovdqu	%ymm13, 32(%rsi)
	vmovdqu	%ymm15, 96(%rsi)
	vmovdqu	%ymm14, 160(%rsi)
	vmovdqu	%ymm5, 224(%rsi)

	addq	$256, %rsi
	subq	$32, %rdx
	cmpq	$32, %rdx
	jge	.Lblock

/* ---------- scalar tail: 0..3 remaining groups of 8 ------------------- */
.Ltail_check:
	testq	%rdx, %rdx
	jz	.Ldone

	.p2align 4
.Ltail:
	movq	0(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdi
	movq	24(%rsi), %rbx
	movq	32(%rsi), %rbp
	movq	40(%rsi), %r8
	movq	48(%rsi), %r9
	movq	56(%rsi), %r10

	GCE	%rax, %rcx		/* {0,1} */
	GCE	%rdi, %rbx		/* {2,3} */
	GCE	%rbp, %r8		/* {4,5} */
	GCE	%r9, %r10		/* {6,7} */
	GCE	%rax, %rdi		/* {0,2} */
	GCE	%rcx, %rbx		/* {1,3} */
	GCE	%rbp, %r9		/* {4,6} */
	GCE	%r8, %r10		/* {5,7} */
	GCE	%rcx, %rdi		/* {1,2} */
	GCE	%r8, %r9		/* {5,6} */
	GCE	%rax, %rbp		/* {0,4} */
	GCE	%rbx, %r10		/* {3,7} */
	GCE	%rcx, %r8		/* {1,5} */
	GCE	%rdi, %r9		/* {2,6} */
	GCE	%rcx, %rbp		/* {1,4} */
	GCE	%rbx, %r9		/* {3,6} */
	GCE	%rdi, %rbp		/* {2,4} */
	GCE	%rbx, %r8		/* {3,5} */
	GCE	%rbx, %rbp		/* {3,4} */

	movq	%rax, 0(%rsi)
	movq	%rcx, 8(%rsi)
	movq	%rdi, 16(%rsi)
	movq	%rbx, 24(%rsi)
	movq	%rbp, 32(%rsi)
	movq	%r8, 40(%rsi)
	movq	%r9, 48(%rsi)
	movq	%r10, 56(%rsi)

	addq	$64, %rsi
	subq	$8, %rdx
	jnz	.Ltail

.Ldone:
	vzeroupper
	popq	%rbp
	popq	%rbx
	ret
	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
