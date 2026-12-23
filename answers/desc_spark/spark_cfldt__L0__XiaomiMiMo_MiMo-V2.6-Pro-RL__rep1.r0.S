	.file	"spark_cfldt.s"
	.text

	.globl	spark_cfldt
	.type	spark_cfldt, @function
	.p2align	4
spark_cfldt:
	/*
	 * double spark_cfldt(long n, const double *q, double dx, double cfl)
	 *
	 * System V AMD64 ABI:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
	 *                      result returned in xmm0
	 *
	 * q holds n cells, 7 doubles each, stride 56 bytes:
	 *   DENS +0, VELX +8, VELY +16, VELZ +24, PRES +32, GAMC +40, RHOE +48
	 *
	 * Implementation notes:
	 *   The C test is  "rate*cfl > maxrate*cfl".  Since cfl does not change,
	 *   we may keep maxt = fl(maxrate*cfl) instead of recomputing it every
	 *   iteration: the value is bit-identical because the same operands are
	 *   multiplied.  This saves one multiply per cell while reproducing the
	 *   reference semantics exactly (including the ordering/tie behaviour).
	 */

	test	%rdi, %rdi
	jle	.Lret_max		/* n <= 0: loop body never runs */

	movabs	$0x3FF0000000000000, %rax	/* bit pattern of 1.0 */
	movq	%rax, %xmm2
	divsd	%xmm0, %xmm2		/* xmm2 = inv = 1.0 / dx   */

	movapd	%xmm1, %xmm4		/* xmm4 = cfl              */
	xorpd	%xmm5, %xmm5		/* xmm5 = maxt = 0.0       */
	mulsd	%xmm4, %xmm5		/* maxt = 0.0 * cfl (as in the C code) */
	xorpd	%xmm6, %xmm6		/* xmm6 = maxrate = 0.0    */

	movabs	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm3		/* mask that clears the sign bit */

	.p2align	4
.Lloop:
	movsd	8(%rsi), %xmm8		/* c[VELX]                     */
	andpd	%xmm3, %xmm8		/* u = |c[VELX]|               */
	movsd	(%rsi), %xmm9		/* c[DENS]                     */
	movsd	32(%rsi), %xmm10	/* c[PRES]                     */
	movsd	40(%rsi), %xmm11	/* c[GAMC]                     */

	mulsd	%xmm10, %xmm11		/* c[GAMC] * c[PRES]           */
	divsd	%xmm9, %xmm11		/* c[GAMC] * c[PRES] / c[DENS] */
	sqrtsd	%xmm11, %xmm11		/* cs = sqrt(...)              */
	addsd	%xmm8, %xmm11		/* u + cs                      */
	mulsd	%xmm2, %xmm11		/* rate = (u + cs) * inv       */

	movapd	%xmm11, %xmm12
	mulsd	%xmm4, %xmm12		/* t = rate * cfl              */
	ucomisd	%xmm5, %xmm12		/* t compare maxt              */
	jbe	.Lnext			/* update only when t > maxt   */
	movapd	%xmm11, %xmm6		/* maxrate = rate              */
	movapd	%xmm12, %xmm5		/* maxt = t                    */
.Lnext:
	addq	$56, %rsi
	decq	%rdi
	jnz	.Lloop

	/* return maxrate != 0.0 ? cfl / maxrate : DBL_MAX */
	xorpd	%xmm8, %xmm8
	ucomisd	%xmm8, %xmm6		/* maxrate vs 0.0 */
	je	.Lret_max
	divsd	%xmm6, %xmm4		/* cfl / maxrate  */
	movapd	%xmm4, %xmm0
	ret

	.p2align	4
.Lret_max:
	movabs	$0x7FEFFFFFFFFFFFFF, %rax	/* DBL_MAX */
	movq	%rax, %xmm0
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.note.GNU-stack,"",@progbits
