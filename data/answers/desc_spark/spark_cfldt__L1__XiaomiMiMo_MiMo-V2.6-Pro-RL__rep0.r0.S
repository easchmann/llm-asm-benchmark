/* spark_cfldt:  double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   q[7*i+0] = density      (rho)    > 0
 *   q[7*i+1] = x-velocity   (u)
 *   q[7*i+2] = y-velocity
 *   q[7*i+3] = z-velocity
 *   q[7*i+4] = pressure     (p)      >= 0
 *   q[7*i+5] = adiabatic index (gamma) > 1
 *   q[7*i+6] = internal energy per unit volume
 *
 *   rate(i) = (|u| + sqrt(gamma*p/rho)) * (1/dx)
 *   maxrate = max_i rate(i)
 *   return  (maxrate != 0) ? cfl / maxrate : DBL_MAX
 *
 * System V AMD64: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 * GNU assembler, AT&T syntax, x86-64 (SSE2).
 */

	/* ---- constants ------------------------------------------------ */
	.section	.rodata
	.align 8
.LC_ONE:
	.quad	0x3ff0000000000000		/* 1.0 */
.LC_DBL_MAX:
	.quad	0x7fefffffffffffff		/* DBL_MAX */

	/* ---- macro: two cells at base register %rcx ------------------- */
	.macro	PAIR_BODY
	movupd	0(%rcx), %xmm8			/* (rho0, u0) */
	movupd	32(%rcx), %xmm9			/* (p0,  gamma0) */
	movupd	56(%rcx), %xmm10		/* (rho1, u1) */
	movupd	88(%rcx), %xmm11		/* (p1,  gamma1) */
	movapd	%xmm8, %xmm12
	unpcklpd %xmm10, %xmm12			/* (rho0, rho1) */
	unpckhpd %xmm10, %xmm8			/* (u0,   u1) */
	movapd	%xmm9, %xmm13
	unpcklpd %xmm11, %xmm13			/* (p0,   p1) */
	unpckhpd %xmm11, %xmm9			/* (gamma0, gamma1) */
	mulpd	%xmm13, %xmm9			/* gamma * p */
	divpd	%xmm12, %xmm9			/* gamma * p / rho */
	sqrtpd	%xmm9, %xmm9			/* sound speed */
	andpd	%xmm4, %xmm8			/* |u| */
	addpd	%xmm9, %xmm8			/* |u| + sound speed */
	mulpd	%xmm3, %xmm8			/* rate = (...) * (1/dx) */
	maxpd	%xmm8, %xmm6			/* running max */
	.endm

	.text
	.p2align 4
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	/* xmm3 = 1.0 / dx, xmm2 = cfl */
	movsd	%xmm1, %xmm2
	movsd	.LC_ONE(%rip), %xmm3
	divsd	%xmm0, %xmm3

	/* xmm4 = |x| mask (both lanes) */
	pcmpeqd	%xmm4, %xmm4
	psrlq	$1, %xmm4

	pxor	%xmm6, %xmm6			/* max over the pair stream */
	pxor	%xmm5, %xmm5			/* max over the odd tail cell */

	movq	%rdi, %rdx
	andq	$1, %rdi			/* rdi = n & 1 (odd cell left) */
	shrq	$1, %rdx			/* rdx = n / 2 pairs */

	cmpq	$2, %rdx
	jb	.Lpair
	.p2align 4

	/* 4 cells (2 pairs) per iteration */
.Lloop:
	movq	%rsi, %rcx
	PAIR_BODY
	addq	$112, %rcx
	PAIR_BODY
	addq	$224, %rsi
	subq	$2, %rdx
	cmpq	$2, %rdx
	jae	.Lloop

	/* remaining single pair */
.Lpair:
	testq	%rdx, %rdx
	jz	.Ltail
	movq	%rsi, %rcx
	PAIR_BODY
	addq	$112, %rsi

	/* remaining single cell (n odd) */
.Ltail:
	testq	%rdi, %rdi
	jz	.Lreduce
	movsd	0(%rsi), %xmm7			/* rho */
	movsd	8(%rsi), %xmm8			/* u */
	movsd	32(%rsi), %xmm9			/* p */
	movsd	40(%rsi), %xmm10		/* gamma */
	mulsd	%xmm9, %xmm10			/* gamma * p */
	divsd	%xmm7, %xmm10			/* gamma * p / rho */
	sqrtsd	%xmm10, %xmm10			/* sound speed */
	andpd	%xmm4, %xmm8			/* |u| */
	addsd	%xmm10, %xmm8
	mulsd	%xmm3, %xmm8			/* rate */
	maxsd	%xmm8, %xmm5

	/* horizontal reduction of the two pair lanes */
.Lreduce:
	maxsd	%xmm5, %xmm6			/* fold the tail maximum in */
	movapd	%xmm6, %xmm7
	unpckhpd %xmm6, %xmm7			/* xmm7[0] = xmm6[1] */
	maxsd	%xmm7, %xmm6			/* xmm6[0] = maxrate */

	/* maxrate == 0 ? DBL_MAX : cfl / maxrate */
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm6
	je	.Lzero
	movapd	%xmm2, %xmm0
	divsd	%xmm6, %xmm0
	ret

.Lzero:
	movsd	.LC_DBL_MAX(%rip), %xmm0
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.note.GNU-stack,"",@progbits
