/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * System V AMD64:  n in %rdi, q in %rsi, dx in %xmm0, cfl in %xmm1
 * Returns the result in %xmm0.
 *
 *   inv = 1.0 / dx;  maxrate = 0.0;
 *   for (i = 0; i < n; i++) {
 *       u    = |c[VELX]|
 *       rate = (u + sqrt(c[GAMC]*c[PRES]/c[DENS])) * inv
 *       if (rate*cfl > maxrate*cfl) maxrate = rate;
 *   }
 *   return maxrate != 0.0 ? cfl / maxrate : DBL_MAX;
 *
 * Two cells are processed per main-loop iteration; the odd cell is done
 * in a short tail loop.  SSE2 only (no VEX, no AVX-512), the loop-carried
 * maximum is updated branch free with conditional moves on the bit
 * patterns, so the comparison exactly mirrors "rate*cfl > maxrate*cfl".
 */

/* RATE off,d,v,p,g :
 *   rate of the cell at (%rsi)+off is computed into p.
 *   d,v,p,g are scratch xmm registers, %xmm7 = inv, %xmm8 = fabs mask. */
	.macro	RATE off, d, v, p, g
	movsd	\off(%rsi), \d		/* c[DENS] */
	movsd	\off+8(%rsi), \v	/* c[VELX] */
	movsd	\off+32(%rsi), \p	/* c[PRES] */
	movsd	\off+40(%rsi), \g	/* c[GAMC] */
	andpd	\xmm8, \v		/* u = |c[VELX]| */
	mulsd	\g, \p			/* c[GAMC]*c[PRES] */
	divsd	\d, \p			/* ... / c[DENS] */
	sqrtsd	\p, \p			/* sqrt(...) */
	addsd	\v, \p			/* u + sqrt(...) */
	mulsd	\xmm7, \p		/* * inv  -> rate */
	.endm

/* SELMAX rate,t,rtmp,ttmp :
 *   if (rate*cfl > maxrate*cfl) maxrate = rate;
 *   fixed state: %r10 = bits of maxrate, %xmm14 = maxrate*cfl, %r11 = its bits,
 *   %xmm1 = cfl. */
	.macro	SELMAX rate, t, rtmp, ttmp
	movapd	\rate, \t
	mulsd	\xmm1, \t		/* t = rate*cfl */
	movq	\t, \ttmp		/* bits of rate*cfl */
	movq	\rate, \rtmp		/* bits of rate */
	movq	\xmm14, %r11		/* bits of running maxrate*cfl */
	ucomisd	\xmm14, \t		/* rate*cfl ? maxrate*cfl  (unordered -> none) */
	cmova	\ttmp, %r11		/* maxrate*cfl = rate*cfl */
	cmova	\rtmp, %r10		/* maxrate     = rate      */
	movq	%r11, \xmm14		/* keep running maxrate*cfl */
	.endm

	.text
	.p2align 4
	.globl	spark_cfldt
	.type	spark_cfldt,@function
spark_cfldt:
	/* ---- constants ------------------------------------------------ */
	movabsq	$0x3FF0000000000000, %r8	/* bit pattern of 1.0 */
	movq	%r8, \xmm7
	divsd	%xmm0, \xmm7			/* xmm7 = inv = 1.0/dx */

	movabsq	$0x7FFFFFFFFFFFFFFF, %r8	/* mask clearing the sign bit */
	movq	%r8, \xmm8

	xorl	%r10d, %r10d			/* maxrate = 0.0        */
	pxor	\xmm14, \xmm14			/* maxrate*cfl = 0.0    */

	/* ---- main loop: 2 cells per pass ------------------------------ */
	cmpq	$2, %rdi
	jb	.Ltail

	.p2align 4
.Lloop:
	RATE 0, %xmm2, %xmm3, %xmm4, %xmm5		/* cell i   */
	RATE 56, %xmm6, %xmm11, %xmm12, %xmm13		/* cell i+1 */
	SELMAX %xmm4, %xmm2, %r8, %rax
	SELMAX %xmm12, %xmm3, %r9, %rax

	addq	$112, %rsi
	subq	$2, %rdi
	cmpq	$2, %rdi
	jae	.Lloop

	/* ---- tail: at most one cell left ------------------------------ */
.Ltail:
	testq	%rdi, %rdi
	jle	.Lend

	RATE 0, %xmm2, %xmm3, %xmm4, %xmm5
	SELMAX %xmm4, %xmm2, %r8, %rax

	/* ---- maxrate != 0.0 ? cfl / maxrate : DBL_MAX ----------------- */
.Lend:
	movq	%r10, %xmm0			/* maxrate */
	pxor	\xmm2, %xmm2			/* 0.0     */
	ucomisd	\xmm2, %xmm0			/* maxrate ? 0.0 */
	jp	.Ldivide			/* NaN != 0.0  */
	je	.Lmax				/* 0.0 or -0.0 */
.Ldivide:
	divsd	%xmm0, %xmm1			/* cfl / maxrate */
	movapd	\xmm1, %xmm0
	ret
.Lmax:
	movabsq	$0x7FEFFFFFFFFFFFFF, %r8	/* DBL_MAX */
	movq	%r8, %xmm0
	ret

	.size	spark_cfldt, .-spark_cfldt
	.section	.note.GNU-stack,"",@progbits
