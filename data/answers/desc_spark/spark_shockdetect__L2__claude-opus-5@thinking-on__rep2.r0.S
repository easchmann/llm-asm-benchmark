/* spark_shockdetect: shock detector
 *
 *   void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q layout: 7 doubles per cell, cells -1 .. n
 *   0: density, 8: u, 16: v, 24: w, 32: pressure, 40: gamma, 48: eint
 *   cell j starts at q + 56*(j+1)
 *
 * call-id: 729219
 */

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

/* dst = sqrt( gamma*p / max(rho,tiny) ) for the cell at %rax + off
 * clobbers %xmm7, uses %xmm0 = tiny */
.macro	CSOUND dst, off
	movsd	\off+40(%rax), \dst	/* gamma            */
	mulsd	\off+32(%rax), \dst	/* gamma * p        */
	movsd	\off+0(%rax), %xmm7	/* rho              */
	maxsd	%xmm0, %xmm7		/* max(rho, tiny)   */
	divsd	%xmm7, \dst
	sqrtsd	\dst, \dst
.endm

spark_shockdetect:
	.cfi_startproc
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rsi, %rax		/* %rax -> cell i-1 ( = q + 56*i ), i = 0 */
	xorq	%rcx, %rcx		/* i = 0 */

	movsd	.Lhalf(%rip), %xmm8	/* 0.5  */
	movsd	.Lmtenth(%rip), %xmm9	/* -0.1 */
	movapd	.Labsmask(%rip), %xmm10

	/* initial sound speeds: c_{-1}, c_0, c_1 */
	CSOUND	%xmm1, 0
	CSOUND	%xmm2, 56
	CSOUND	%xmm3, 112

	.p2align 4
.Lloop:
	/* ---- p_min = min(p_{i-1}, p_i, p_{i+1}) ---- */
	movsd	32(%rax), %xmm4		/* p_{i-1} */
	movsd	88(%rax), %xmm5		/* p_i     */
	minsd	%xmm5, %xmm4
	movsd	144(%rax), %xmm5	/* p_{i+1} */
	minsd	%xmm5, %xmm4		/* xmm4 = p_min */

	/* ---- c_min = min(c_{i-1}, c_i, c_{i+1}) ---- */
	movapd	%xmm1, %xmm5
	minsd	%xmm2, %xmm5
	minsd	%xmm3, %xmm5		/* xmm5 = c_min */

	/* ---- D_i = 0.5*(u_{i+1} - u_{i-1}) ---- */
	movsd	120(%rax), %xmm6	/* u_{i+1} */
	subsd	8(%rax), %xmm6		/* - u_{i-1} */
	mulsd	%xmm8, %xmm6		/* xmm6 = D_i */

	/* ---- G_i = |0.5*(p_{i+1} - p_{i-1})| ---- */
	movsd	144(%rax), %xmm7	/* p_{i+1} */
	subsd	32(%rax), %xmm7		/* - p_{i-1} */
	mulsd	%xmm8, %xmm7
	andpd	%xmm10, %xmm7		/* xmm7 = G_i */

	/* thresholds */
	mulsd	%xmm8, %xmm4		/* 0.5 * p_min  */
	mulsd	%xmm9, %xmm5		/* -0.1 * c_min */

	xorl	%r8d, %r8d
	comisd	%xmm4, %xmm7		/* G_i vs 0.5*p_min */
	jb	.Lstore			/* G_i <  thresh -> 0 */
	comisd	%xmm5, %xmm6		/* D_i vs -0.1*c_min */
	ja	.Lstore			/* D_i >  thresh -> 0 */
	movl	$1, %r8d
.Lstore:
	movq	%r8, (%rdx,%rcx,8)

	/* ---- advance ---- */
	incq	%rcx
	cmpq	%rdi, %rcx
	jge	.Ldone

	addq	$56, %rax		/* now points at cell i-1 for the new i */
	movapd	%xmm2, %xmm1		/* c_{i-1} */
	movapd	%xmm3, %xmm2		/* c_i     */
	CSOUND	%xmm3, 112		/* c_{i+1} (cell index i+1 <= n, in range) */
	jmp	.Lloop

.Ldone:
	ret
	.cfi_endproc
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align 4
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lhalf:
	.double	0.5
.Lmtenth:
	.double	-0.1

	.section	.note.GNU-stack,"",@progbits
