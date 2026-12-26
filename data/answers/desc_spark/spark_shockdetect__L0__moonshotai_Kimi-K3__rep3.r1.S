	.text
	.p2align 4
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

/*
 * long n                    : %rdi
 * const double *q           : %rsi
 * double tiny               : %xmm0
 * long *shock               : %rdx
 *
 * Clobbers only caller-saved registers (%xmm1-%xmm10, %rsi is an arg
 * register we advance, %rdx likewise, %rdi is the counter).
 */
spark_shockdetect:
	movapd	%xmm0, %xmm10		/* tiny */

.Lloop:
	movsd	.Ldbl_max(%rip), %xmm8	/* minp = DBL_MAX */
	movsd	.Ldbl_max(%rip), %xmm9	/* minc = DBL_MAX */

	/* Cell i - 1: %rsi[0 .. 6] */
	movsd	32(%rsi), %xmm2		/* pressure */
	movsd	0(%rsi), %xmm3		/* density */
	movapd	%xmm10, %xmm4
	maxsd	%xmm3, %xmm4		/* max(density, tiny) */
	movsd	40(%rsi), %xmm5		/* gamma */
	mulsd	%xmm2, %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm5		/* sound speed */
	minsd	%xmm2, %xmm8		/* minp */
	minsd	%xmm5, %xmm9		/* minc */

	/* Cell i: %rsi[7 .. 13] */
	movsd	88(%rsi), %xmm2		/* pressure */
	movsd	56(%rsi), %xmm3		/* density */
	movapd	%xmm10, %xmm4
	maxsd	%xmm3, %xmm4
	movsd	96(%rsi), %xmm5		/* gamma */
	mulsd	%xmm2, %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm5
	minsd	%xmm2, %xmm8
	minsd	%xmm5, %xmm9

	/* Cell i + 1: %rsi[14 .. 20] */
	movsd	144(%rsi), %xmm2	/* pressure */
	movsd	112(%rsi), %xmm3	/* density */
	movapd	%xmm10, %xmm4
	maxsd	%xmm3, %xmm4
	movsd	152(%rsi), %xmm5	/* gamma */
	mulsd	%xmm2, %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm5
	minsd	%xmm2, %xmm8
	minsd	%xmm5, %xmm9

	/* divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX)) */
	movsd	120(%rsi), %xmm1
	subsd	8(%rsi), %xmm1
	mulsd	.Lhalf(%rip), %xmm1

	/* gradp = fabs(0.5 * (Q(i+1, PRES) - Q(i-1, PRES))) */
	movsd	144(%rsi), %xmm2
	subsd	32(%rsi), %xmm2
	mulsd	.Lhalf(%rip), %xmm2
	andpd	.Labs_mask(%rip), %xmm2

	/* Result defaults to false. */
	movq	$0, (%rdx)

	mulsd	.Lhalf(%rip), %xmm8	/* 0.5 * minp */

	/* gradp >= 0.5 * minp  (jb also taken on unordered -> false) */
	ucomisd	%xmm8, %xmm2
	jb	.Lnot_shock

	mulsd	.Ltenth(%rip), %xmm9	/* 0.1 * minc */
	xorpd	.Lsign_mask(%rip), %xmm9 /* -(0.1 * minc) */

	/* -(0.1 * minc) >= divv  (jb also taken on unordered -> false) */
	ucomisd	%xmm1, %xmm9
	jb	.Lnot_shock

	movq	$1, (%rdx)

.Lnot_shock:
	addq	$56, %rsi		/* advance one cell (7 doubles) */
	addq	$8, %rdx
	subq	$1, %rdi
	jne	.Lloop
	ret

	.section .rodata.cst8, "aM", @progbits, 8
	.p2align 3
.Lhalf:
	.double	0.5
.Ltenth:
	.double	0.1
.Ldbl_max:
	.quad	0x7fefffffffffffff	/* DBL_MAX bit pattern */

	.section .rodata.cst16, "aM", @progbits, 16
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lsign_mask:
	.quad	0x8000000000000000
	.quad	0x8000000000000000

	.size	spark_shockdetect, .-spark_shockdetect
