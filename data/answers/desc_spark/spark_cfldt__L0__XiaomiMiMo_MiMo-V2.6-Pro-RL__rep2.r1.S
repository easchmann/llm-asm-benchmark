	.file	"spark_cfldt.S"
/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * System V AMD64 ABI:
 *   n   in %rdi
 *   q   in %rsi
 *   dx  in %xmm0
 *   cfl in %xmm1
 *   result returned in %xmm0
 *
 * inv = 1.0 / dx;  maxrate = 0.0;
 * for (i = 0; i < n; i++) {
 *     u    = fabs(c[VELX]);
 *     rate = (u + sqrt(c[GAMC]*c[PRES]/c[DENS])) * inv;
 *     t    = rate * cfl;
 *     if (t > maxrate * cfl) { maxrate = rate; }
 * }
 * return maxrate != 0.0 ? cfl / maxrate : DBL_MAX;
 *
 * Cell layout: 7 doubles per cell, 56 bytes each:
 *   0  DENS, 8  VELX, 16 VELY, 24 VELZ, 32 PRES, 40 GAMC, 48 RHOE
 *
 * Register map used inside the function:
 *   %xmm2  = inv = 1.0/dx
 *   %xmm1  = cfl (kept untouched)
 *   %xmm3  = mask that clears the sign bit (fabs)
 *   %xmm14 = running maxrate
 *   %xmm15 = running maxrate * cfl
 *   %xmm4 - %xmm7, %xmm9 = scratch
 *
 * The comparison "rate*cfl > maxrate*cfl" is done literally with ucomisd
 * plus a "jbe" branch, which also reproduces the C behaviour on NaNs and
 * on equal values (no update on ties / unordered).
 *
 * Two cells are processed per main loop iteration; a short tail handles
 * the odd cell.  Only SSE2 instructions are used.  No calls are made and
 * no callee-saved registers are touched.
 */

	.text
	.p2align 4
	.globl	spark_cfldt
	.type	spark_cfldt,@function
spark_cfldt:

	/* ---- constants ---------------------------------------------- */
	movabsq	$0x3FF0000000000000, %rax	/* bit pattern of 1.0 */
	movq	%rax, %xmm2
	divsd	%xmm0, %xmm2			/* %xmm2 = inv = 1.0/dx */

	movabsq	$0x7FFFFFFFFFFFFFFF, %rax	/* sign-bit clear mask */
	movq	%rax, %xmm3			/* %xmm3 = fabs mask   */

	pxor	%xmm14, %xmm14			/* maxrate     = 0.0 */
	pxor	%xmm15, %xmm15			/* maxrate*cfl = 0.0 */

	/* ---- main loop: two cells per iteration ---------------------- */
	cmpq	$2, %rdi
	jb	.Ltail

	.p2align 4
.Lloop:
	/* ---- cell i (offset 0) ------------------------------------- */
	movsd	  0(%rsi), %xmm4		/* c[DENS] */
	movsd	  8(%rsi), %xmm5		/* c[VELX] */
	movsd	 32(%rsi), %xmm6		/* c[PRES] */
	movsd	 40(%rsi), %xmm7		/* c[GAMC] */
	andpd	%xmm3, %xmm5			/* u = |c[VELX]|          */
	mulsd	%xmm7, %xmm6			/* c[GAMC]*c[PRES]        */
	divsd	%xmm4, %xmm6			/* ... / c[DENS]          */
	sqrtsd	%xmm6, %xmm6			/* sqrt(...)              */
	addsd	%xmm5, %xmm6			/* u + sqrt(...)          */
	mulsd	%xmm2, %xmm6			/* rate = (...) * inv     */
	movapd	%xmm6, %xmm9
	mulsd	%xmm1, %xmm9			/* t = rate * cfl         */
	ucomisd	%xmm15, %xmm9			/* t ? maxrate*cfl        */
	jbe	.Lno0
	movapd	%xmm6, %xmm14			/* maxrate     = rate     */
	movapd	%xmm9, %xmm15			/* maxrate*cfl = t        */
.Lno0:

	/* ---- cell i+1 (offset 56) ---------------------------------- */
	movsd	 56(%rsi), %xmm4		/* c[DENS] */
	movsd	 64(%rsi), %xmm5		/* c[VELX] */
	movsd	 88(%rsi), %xmm6		/* c[PRES] */
	movsd	 96(%rsi), %xmm7		/* c[GAMC] */
	andpd	%xmm3, %xmm5			/* u = |c[VELX]|          */
	mulsd	%xmm7, %xmm6			/* c[GAMC]*c[PRES]        */
	divsd	%xmm4, %xmm6			/* ... / c[DENS]          */
	sqrtsd	%xmm6, %xmm6			/* sqrt(...)              */
	addsd	%xmm5, %xmm6			/* u + sqrt(...)          */
	mulsd	%xmm2, %xmm6			/* rate = (...) * inv     */
	movapd	%xmm6, %xmm9
	mulsd	%xmm1, %xmm9			/* t = rate * cfl         */
	ucomisd	%xmm15, %xmm9			/* t ? maxrate*cfl        */
	jbe	.Lno1
	movapd	%xmm6, %xmm14			/* maxrate     = rate     */
	movapd	%xmm9, %xmm15			/* maxrate*cfl = t        */
.Lno1:

	addq	$112, %rsi
	subq	$2, %rdi
	cmpq	$2, %rdi
	jae	.Lloop

	/* ---- tail: at most one cell left ---------------------------- */
.Ltail:
	testq	%rdi, %rdi
	jle	.Lend

	movsd	  0(%rsi), %xmm4		/* c[DENS] */
	movsd	  8(%rsi), %xmm5		/* c[VELX] */
	movsd	 32(%rsi), %xmm6		/* c[PRES] */
	movsd	 40(%rsi), %xmm7		/* c[GAMC] */
	andpd	%xmm3, %xmm5			/* u = |c[VELX]|          */
	mulsd	%xmm7, %xmm6			/* c[GAMC]*c[PRES]        */
	divsd	%xmm4, %xmm6			/* ... / c[DENS]          */
	sqrtsd	%xmm6, %xmm6			/* sqrt(...)              */
	addsd	%xmm5, %xmm6			/* u + sqrt(...)          */
	mulsd	%xmm2, %xmm6			/* rate = (...) * inv     */
	movapd	%xmm6, %xmm9
	mulsd	%xmm1, %xmm9			/* t = rate * cfl         */
	ucomisd	%xmm15, %xmm9			/* t ? maxrate*cfl        */
	jbe	.Lno2
	movapd	%xmm6, %xmm14			/* maxrate = rate         */
	movapd	%xmm9, %xmm15			/* maxrate*cfl = t        */
.Lno2:

	/* ---- maxrate != 0.0 ? cfl / maxrate : DBL_MAX --------------- */
.Lend:
	pxor	%xmm0, %xmm0			/* 0.0      */
	ucomisd	%xmm0, %xmm14			/* maxrate ? 0.0 */
	jp	.Ldivide			/* NaN : 0.0 is true -> divide */
	je	.Lmax				/* 0.0 or -0.0   -> DBL_MAX    */
.Ldivide:
	movapd	%xmm1, %xmm0			/* cfl           */
	divsd	%xmm14, %xmm0			/* cfl / maxrate */
	ret
.Lmax:
	movabsq	$0x7FEFFFFFFFFFFFFF, %rax	/* DBL_MAX */
	movq	%rax, %xmm0
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.note.GNU-stack,"",@progbits
