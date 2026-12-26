/* spark_shockdetect: shock detection over n cells with one guard cell each side.
 *
 *   void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi = n, rsi = q (points at cell -1), xmm0 = tiny, rdx = shock
 *
 * Cell i starts at q + 56*(i+1) bytes; fields:
 *   +0  DENS   +8  VELX   +16 VELY   +24 VELZ
 *   +32 PRES   +40 GAMC   +48 RHOE
 */

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

/* Compute pressure and sound speed of the cell at \off(%rsi).
 * Clobbers %xmm0 and %xmm7.  Requires tiny in %xmm15. */
.macro	CELLP	off, pres, snd
	movsd	\off(%rsi), %xmm0		/* dens            */
	maxsd	%xmm15, %xmm0			/* r > tiny ? r : tiny */
	movsd	(\off+32)(%rsi), \pres		/* pres            */
	movsd	(\off+40)(%rsi), %xmm7		/* gamc            */
	mulsd	\pres, %xmm7			/* gamc*pres       */
	divsd	%xmm0, %xmm7			/* /r              */
	sqrtsd	%xmm7, \snd			/* sound speed     */
.endm

spark_shockdetect:
	testq	%rdi, %rdi
	jle	.Ldone

	movapd	%xmm0, %xmm15			/* tiny            */
	movsd	.Lhalf(%rip), %xmm12		/* 0.5             */
	movsd	.Lnegtenth(%rip), %xmm13	/* -0.1            */
	movapd	.Labsmask(%rip), %xmm14		/* |x| mask        */
	xorl	%r9d, %r9d			/* i = 0           */

	/* prime the sliding window with cells -1, 0, 1 */
	CELLP	0,   %xmm1, %xmm2		/* p,c of cell i-1 */
	CELLP	56,  %xmm3, %xmm4		/* p,c of cell i   */
	CELLP	112, %xmm5, %xmm6		/* p,c of cell i+1 */

	.p2align 4
.Lloop:
	/* 0.5 * min(p[i-1], p[i], p[i+1]) */
	movapd	%xmm3, %xmm8
	minsd	%xmm1, %xmm8
	minsd	%xmm5, %xmm8
	mulsd	%xmm12, %xmm8

	/* -(0.1 * min(c[i-1], c[i], c[i+1])) */
	movapd	%xmm4, %xmm9
	minsd	%xmm2, %xmm9
	minsd	%xmm6, %xmm9
	mulsd	%xmm13, %xmm9

	/* gradp = |0.5 * (P(i+1) - P(i-1))| */
	movsd	144(%rsi), %xmm10		/* P(i+1) = 112+32 */
	subsd	32(%rsi), %xmm10		/* P(i-1) =   0+32 */
	mulsd	%xmm12, %xmm10
	andpd	%xmm14, %xmm10

	/* divv = 0.5 * (VX(i+1) - VX(i-1)) */
	movsd	120(%rsi), %xmm11		/* VX(i+1) = 112+8 */
	subsd	8(%rsi), %xmm11			/* VX(i-1) =   0+8 */
	mulsd	%xmm12, %xmm11

	xorl	%eax, %eax
	comisd	%xmm8, %xmm10			/* gradp >= 0.5*minp ? */
	setae	%al
	xorl	%r8d, %r8d
	comisd	%xmm11, %xmm9			/* -(0.1*minc) >= divv ? */
	setae	%r8b
	andl	%r8d, %eax
	movq	%rax, (%rdx,%r9,8)

	incq	%r9
	cmpq	%rdi, %r9
	jge	.Ldone

	/* slide the window one cell forward */
	movapd	%xmm3, %xmm1
	movapd	%xmm4, %xmm2
	movapd	%xmm5, %xmm3
	movapd	%xmm6, %xmm4
	addq	$56, %rsi
	CELLP	112, %xmm5, %xmm6		/* new cell i+1    */
	jmp	.Lloop

.Ldone:
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.align	16
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lhalf:
	.double	0.5
.Lnegtenth:
	.double	-0.1

	.section .note.GNU-stack,"",@progbits
