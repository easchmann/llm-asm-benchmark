/*
 * spark_shockdetect
 *
 *   void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64 ABI:
 *    rdi  = n      (long)            number of real cells
 *    rsi  = q      (const double *)  7 doubles per cell, cells -1 .. n,
 *                                    value v of cell i at q[7*(i+1)+v]
 *                                    0=rho 1=u 2=v 3=w 4=p 5=gamma 6=energy
 *    xmm0 = tiny   (double)
 *    rdx  = shock  (long *)          output array, shock[i] for cell i
 *
 * For j = -1 .. n:    c[j] = sqrt(gamma[j]*p[j] / max(rho[j], tiny))
 * For i = 0 .. n-1:   pmin = min(p[i-1],p[i],p[i+1])
 *                     cmin = min(c[i-1],c[i],c[i+1])
 *                     div  = 0.5*(u[i+1]-u[i-1])
 *                     grad = fabs(0.5*(p[i+1]-p[i-1]))
 *                     shock[i] = (grad >= 0.5*pmin) && (-(0.1*cmin) >= div)
 *
 * The sound speeds are generated with a sliding window of three values
 * (c[i-1], c[i], c[i+1]), so no extra storage is required and each c[j]
 * is computed exactly once.  SSE2 only, no calls, no stack usage.
 */

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

spark_shockdetect:
	movapd	%xmm0, %xmm15			/* xmm15 = tiny               */

	testq	%rdi, %rdi
	jle	.Ldone

	movsd	.Lhalf(%rip), %xmm14		/* 0.5                        */
	movsd	.Lmtenth(%rip), %xmm13		/* -0.1                       */
	movsd	.Labs(%rip), %xmm12		/* 0x7fffffffffffffff         */

	/* rsi -> &q[7*(0+1)] , the base of cell 0 (cell j base = q+56*(j+1)) */
	addq	$56, %rsi

	/* ---------- c[-1] : cell -1 base is rsi-56 ------------------- */
	movsd	-56(%rsi), %xmm6		/* rho                        */
	maxsd	%xmm15, %xmm6			/* max(rho, tiny)             */
	movsd	-24(%rsi), %xmm8		/* p                          */
	mulsd	-16(%rsi), %xmm8		/* p * gamma                  */
	divsd	%xmm6, %xmm8			/* p*gamma / max(rho,tiny)    */
	sqrtsd	%xmm8, %xmm8			/* xmm8 = c[i-1] = c[-1]      */

	/* ---------- c[0] : cell 0 base is rsi ------------------------ */
	movsd	0(%rsi), %xmm6			/* rho                        */
	maxsd	%xmm15, %xmm6			/* max(rho, tiny)             */
	movsd	32(%rsi), %xmm9			/* p                          */
	mulsd	40(%rsi), %xmm9			/* p * gamma                  */
	divsd	%xmm6, %xmm9
	sqrtsd	%xmm9, %xmm9			/* xmm9 = c[i] = c[0]         */

	.p2align 4
.Lloop:
	/* ---------- c[i+1] -> xmm7  (cell i+1 base is rsi+56) ------- */
	movsd	56(%rsi), %xmm6			/* rho[i+1]                   */
	maxsd	%xmm15, %xmm6			/* max(rho[i+1], tiny)        */
	movsd	88(%rsi), %xmm7			/* p[i+1]                     */
	mulsd	96(%rsi), %xmm7			/* p[i+1] * gamma[i+1]        */
	divsd	%xmm6, %xmm7
	sqrtsd	%xmm7, %xmm7			/* xmm7 = c[i+1]              */

	/* ---------- pressure stencil --------------------------------- */
	movsd	-24(%rsi), %xmm1		/* p[i-1]                     */
	movsd	32(%rsi), %xmm0			/* p[i]                       */
	movsd	88(%rsi), %xmm2			/* p[i+1]                     */

	movapd	%xmm1, %xmm4			/* pmin = min(p[i-1],p[i],    */
	minsd	%xmm0, %xmm4			/*                p[i+1])     */
	minsd	%xmm2, %xmm4

	/* ---------- cmin = min(c[i-1],c[i],c[i+1]) -> xmm6 ---------- */
	movapd	%xmm8, %xmm6
	minsd	%xmm9, %xmm6
	minsd	%xmm7, %xmm6

	/* ---------- div = 0.5*(u[i+1]-u[i-1]) -> xmm3 ---------------- */
	movsd	64(%rsi), %xmm3			/* u[i+1]                     */
	subsd	-48(%rsi), %xmm3		/* u[i+1] - u[i-1]            */
	mulsd	%xmm14, %xmm3			/* * 0.5                      */

	/* ---------- grad = |0.5*(p[i+1]-p[i-1])| -> xmm5 ------------- */
	movapd	%xmm2, %xmm5
	subsd	%xmm1, %xmm5			/* p[i+1] - p[i-1]            */
	mulsd	%xmm14, %xmm5			/* * 0.5                      */
	andpd	%xmm12, %xmm5			/* | . |                      */

	/* ---------- test 1: grad >= 0.5*pmin ------------------------- */
	mulsd	%xmm14, %xmm4			/* 0.5 * pmin                 */
	cmpsd	$5, %xmm4, %xmm5		/* mask1 = (grad >= 0.5*pmin) */

	/* ---------- test 2: -(0.1*cmin) >= div ----------------------- */
	mulsd	%xmm13, %xmm6			/* -0.1 * cmin                */
	cmpsd	$5, %xmm3, %xmm6		/* mask2 = (-0.1cmin >= div)  */

	/* ---------- combine and store 0 / 1 -------------------------- */
	pand	%xmm6, %xmm5			/* both tests                 */
	movmskpd %xmm5, %eax
	andl	$1, %eax
	movq	%rax, (%rdx)

	/* ---------- slide the window and advance --------------------- */
	addq	$56, %rsi
	addq	$8, %rdx
	movapd	%xmm9, %xmm8			/* c[i-1] <- c[i]             */
	movapd	%xmm7, %xmm9			/* c[i]   <- c[i+1]           */
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret

	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.align	8
.Lhalf:		.double	0.5
.Lmtenth:	.double	-0.1
.Labs:		.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
