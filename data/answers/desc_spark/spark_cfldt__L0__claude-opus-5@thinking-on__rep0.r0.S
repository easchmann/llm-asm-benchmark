/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * layout: 7 doubles per cell: DENS,VELX,VELY,VELZ,PRES,GAMC,RHOE  (56 bytes/cell)
 *
 * Fast path: vectorized (4 cells / iteration) computation of
 *   R = max_i rate_i,  rate_i = (|vx| + sqrt(gamc*pres/dens)) * (1/dx)
 * Since cfl > 0, x -> x*cfl is monotone non-decreasing, so max_i (rate_i*cfl)
 * == R*cfl, and whenever R*cfl is a normal finite number the reference loop
 * ends up with maxrate == R (no overflow/underflow induced ties), so the
 * result is cfl/R.  In every other (degenerate) case we fall back to an exact
 * bit-for-bit sequential emulation of the reference loop.
 */

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
	.align	16
spark_cfldt:
	mov	%rsi, %r8			/* save q */
	mov	%rdi, %r9			/* save n */

	vmovsd	.LCone(%rip), %xmm2
	vdivsd	%xmm0, %xmm2, %xmm2		/* inv = 1.0 / dx */
	vbroadcastsd %xmm2, %ymm2		/* inv in all lanes */
	vmovupd	.LCabs(%rip), %ymm3		/* |x| mask */
	vxorpd	%xmm0, %xmm0, %xmm0		/* accumulator = 0.0 */

	mov	%rdi, %rdx			/* remaining cells */
	cmp	$4, %rdx
	jl	.Lreduce

	.align	16
.Lloop4:
	/* dens -> ymm4 */
	vmovsd	0(%rsi), %xmm4
	vmovhpd	56(%rsi), %xmm4, %xmm4
	vmovsd	112(%rsi), %xmm5
	vmovhpd	168(%rsi), %xmm5, %xmm5
	vinsertf128 $1, %xmm5, %ymm4, %ymm4
	/* pres -> ymm6 */
	vmovsd	32(%rsi), %xmm6
	vmovhpd	88(%rsi), %xmm6, %xmm6
	vmovsd	144(%rsi), %xmm7
	vmovhpd	200(%rsi), %xmm7, %xmm7
	vinsertf128 $1, %xmm7, %ymm6, %ymm6
	/* gamc -> ymm8 */
	vmovsd	40(%rsi), %xmm8
	vmovhpd	96(%rsi), %xmm8, %xmm8
	vmovsd	152(%rsi), %xmm9
	vmovhpd	208(%rsi), %xmm9, %xmm9
	vinsertf128 $1, %xmm9, %ymm8, %ymm8
	/* velx -> ymm5 */
	vmovsd	8(%rsi), %xmm5
	vmovhpd	64(%rsi), %xmm5, %xmm5
	vmovsd	120(%rsi), %xmm7
	vmovhpd	176(%rsi), %xmm7, %xmm7
	vinsertf128 $1, %xmm7, %ymm5, %ymm5

	vmulpd	%ymm6, %ymm8, %ymm8		/* gamc * pres */
	vdivpd	%ymm4, %ymm8, %ymm8		/* / dens */
	vsqrtpd	%ymm8, %ymm8			/* sqrt(...) */
	vandpd	%ymm3, %ymm5, %ymm5		/* |velx| */
	vaddpd	%ymm5, %ymm8, %ymm8		/* |velx| + c */
	vmulpd	%ymm2, %ymm8, %ymm8		/* * inv  = rate */
	vmaxpd	%ymm8, %ymm0, %ymm0

	add	$224, %rsi
	sub	$4, %rdx
	cmp	$4, %rdx
	jge	.Lloop4

.Lreduce:
	vextractf128 $1, %ymm0, %xmm4
	vmaxpd	%xmm4, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm4
	vmaxsd	%xmm4, %xmm0, %xmm0		/* xmm0 = R so far */

	test	%rdx, %rdx
	jle	.Lhave

	.align	16
.Ltail:
	vmovsd	40(%rsi), %xmm4			/* gamc */
	vmulsd	32(%rsi), %xmm4, %xmm4		/* * pres */
	vdivsd	0(%rsi), %xmm4, %xmm4		/* / dens */
	vsqrtsd	%xmm4, %xmm4, %xmm4
	vmovsd	8(%rsi), %xmm5
	vandpd	%xmm3, %xmm5, %xmm5		/* |velx| */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4		/* rate */
	vmaxsd	%xmm4, %xmm0, %xmm0
	add	$56, %rsi
	dec	%rdx
	jnz	.Ltail

.Lhave:
	/* xmm0 = R = max rate ; classify M = R*cfl */
	vmulsd	%xmm1, %xmm0, %xmm5
	vandpd	%xmm3, %xmm5, %xmm5		/* |M| */
	vucomisd .LCdblmin(%rip), %xmm5
	jp	.Lslow				/* NaN -> exact emulation */
	jb	.Lslow				/* zero / subnormal -> exact */
	vucomisd .LCinf(%rip), %xmm5
	jae	.Lslow				/* infinite -> exact */

	/* M is normal and finite: result is cfl / R */
	vdivsd	%xmm0, %xmm1, %xmm0
	vzeroupper
	ret

/* ---- exact sequential emulation of the reference loop ---- */
	.align	16
.Lslow:
	vxorpd	%xmm0, %xmm0, %xmm0		/* maxrate = 0.0 */
	mov	%r8, %rsi
	mov	%r9, %rdx
	test	%rdx, %rdx
	jle	.Lsdone

	.align	16
.Lsloop:
	vmovsd	40(%rsi), %xmm4			/* gamc */
	vmulsd	32(%rsi), %xmm4, %xmm4		/* * pres */
	vdivsd	0(%rsi), %xmm4, %xmm4		/* / dens */
	vsqrtsd	%xmm4, %xmm4, %xmm4
	vmovsd	8(%rsi), %xmm5
	vandpd	%xmm3, %xmm5, %xmm5		/* |velx| */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4		/* rate */

	vmulsd	%xmm1, %xmm4, %xmm6		/* rate * cfl */
	vmulsd	%xmm1, %xmm0, %xmm7		/* maxrate * cfl */
	vucomisd %xmm7, %xmm6
	jbe	.Lsnext				/* not (rate*cfl > maxrate*cfl) */
	vmovapd	%xmm4, %xmm0			/* maxrate = rate */
.Lsnext:
	add	$56, %rsi
	dec	%rdx
	jnz	.Lsloop

.Lsdone:
	vxorpd	%xmm4, %xmm4, %xmm4
	vucomisd %xmm4, %xmm0
	je	.Lretmax			/* maxrate == 0.0 */
	vdivsd	%xmm0, %xmm1, %xmm0
	vzeroupper
	ret

.Lretmax:
	vmovsd	.LCdblmax(%rip), %xmm0
	vzeroupper
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section .rodata
	.align	32
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LCone:
	.quad	0x3ff0000000000000		/* 1.0 */
.LCdblmin:
	.quad	0x0010000000000000		/* DBL_MIN (2^-1022) */
.LCinf:
	.quad	0x7ff0000000000000		/* +inf */
.LCdblmax:
	.quad	0x7fefffffffffffff		/* DBL_MAX */

	.section .note.GNU-stack,"",@progbits
