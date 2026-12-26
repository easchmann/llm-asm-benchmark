/* ==== spark_cfldt =====================================================
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   q[7*i+0] = density rho            (> 0)
 *   q[7*i+1] = x-velocity u
 *   q[7*i+2] = y-velocity
 *   q[7*i+3] = z-velocity
 *   q[7*i+4] = pressure p             (>= 0)
 *   q[7*i+5] = adiabatic index gamma  (> 1)
 *   q[7*i+6] = internal energy per unit volume
 *
 *   rate(i)  = (|u[i]| + sqrt(gamma[i]*p[i]/rho[i])) * (1/dx)
 *   maxrate  = max_i rate(i)
 *   result   = (maxrate != 0) ? cfl / maxrate : DBL_MAX
 *
 * System V AMD64: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * GNU assembler, AT&T syntax, x86-64, SSE2 only.
 * ==================================================================== */

	.section	.rodata
	.align	8
.LC_ONE:
	.quad	0x3ff0000000000000		/* 1.0 */
.LC_DBL_MAX:
	.quad	0x7fefffffffffffff		/* DBL_MAX */

	.text
	.p2align 4
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	/*
	 * rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
	 */

	/* xmm2 = (1/dx, 1/dx)  -- both lanes must hold the reciprocal! */
	movsd	.LC_ONE(%rip), %xmm2
	divsd	%xmm0, %xmm2			/* low lane = 1/dx */
	unpcklpd %xmm2, %xmm2			/* broadcast to both lanes */

	/* xmm3 = 0x7fffffffffffffff in both lanes (|x| mask) */
	pcmpeqd	%xmm3, %xmm3
	psrlq	$1, %xmm3

	/* xmm6 = running maximum over both lanes */
	pxor	%xmm6, %xmm6

	movq	%rdi, %rdx			/* rdx = number of full pairs */
	andq	$1, %rdi			/* rdi = 1 if one cell remains */
	shrq	$1, %rdx

	testq	%rdx, %rdx
	jz	.Ltail

	.p2align 4
.Lpair:
	/* two consecutive cells (112 bytes) at %rsi */
	movupd	0(%rsi), %xmm8			/* (rho0, u0)      */
	movupd	32(%rsi), %xmm9			/* (p0,   gamma0)  */
	movupd	56(%rsi), %xmm10		/* (rho1, u1)      */
	movupd	88(%rsi), %xmm11		/* (p1,   gamma1)  */

	movapd	%xmm8, %xmm12
	unpcklpd %xmm10, %xmm12			/* (rho0, rho1)    */
	unpckhpd %xmm10, %xmm8			/* (u0,   u1)      */

	movapd	%xmm9, %xmm13
	unpcklpd %xmm11, %xmm13			/* (p0,   p1)      */
	unpckhpd %xmm11, %xmm9			/* (gamma0, gamma1) */

	mulpd	%xmm13, %xmm9			/* gamma * p               */
	divpd	%xmm12, %xmm9			/* gamma * p / rho         */
	sqrtpd	%xmm9, %xmm9			/* sound speed             */

	andpd	%xmm3, %xmm8			/* |u|                     */
	addpd	%xmm9, %xmm8			/* |u| + sound speed       */
	mulpd	%xmm2, %xmm8			/* rate = (...) * (1/dx)   */
	maxpd	%xmm8, %xmm6			/* update running max      */

	addq	$112, %rsi
	subq	$1, %rdx
	jnz	.Lpair

	/* ---- optional single trailing cell (n odd) -------------------- */
.Ltail:
	testq	%rdi, %rdi
	jz	.Lreduce

	movsd	0(%rsi), %xmm7			/* rho    */
	movsd	8(%rsi), %xmm8			/* u      */
	movsd	32(%rsi), %xmm9			/* p      */
	movsd	40(%rsi), %xmm10		/* gamma  */
	mulsd	%xmm9, %xmm10			/* gamma * p        */
	divsd	%xmm7, %xmm10			/* gamma * p / rho  */
	sqrtsd	%xmm10, %xmm10			/* sound speed      */
	andpd	%xmm3, %xmm8			/* |u|              */
	addsd	%xmm10, %xmm8			/* |u| + cs         */
	mulsd	%xmm2, %xmm8			/* rate             */
	maxsd	%xmm8, %xmm6			/* fold into low lane */

	/* ---- horizontal maximum over the two lanes -------------------- */
.Lreduce:
	movapd	%xmm6, %xmm7
	unpckhpd %xmm6, %xmm7			/* xmm7 = (high, high) */
	maxsd	%xmm7, %xmm6			/* low lane = maxrate  */

	/* result = (maxrate != 0) ? cfl / maxrate : DBL_MAX */
	pxor	%xmm5, %xmm5
	ucomisd	%xmm5, %xmm6
	je	.Lzero

	movapd	%xmm1, %xmm0
	divsd	%xmm6, %xmm0			/* cfl / maxrate */
	ret

.Lzero:
	movsd	.LC_DBL_MAX(%rip), %xmm0
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.note.GNU-stack,"",@progbits
