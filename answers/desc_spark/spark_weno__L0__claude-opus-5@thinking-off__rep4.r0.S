	.text
	.globl	spark_weno
	.type	spark_weno, @function

/* void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *   rdi=n  rsi=q  rdx=flat  xmm0=smalldens  xmm1=smallpres  rcx=qm  r8=qp
 */
spark_weno:
	testq	%rdi, %rdi
	jle	.Lret

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vmovsd	%xmm0, %xmm0, %xmm14	/* smalldens */
	vmovsd	%xmm1, %xmm1, %xmm15	/* smallpres */

	movq	%rdi, %r9		/* n (loop counter) */
	movq	%rsi, %r11		/* &Q(i-2,0) : q + 56*i, starts at q */
	movq	%rcx, %r12		/* qm + 56*i */
	movq	%r8,  %r13		/* qp + 56*i */
	movq	%rdx, %r15		/* flat + 8*i */

.Lrow:
	xorl	%ebx, %ebx		/* v = 0 */

.Lvar:
	leaq	(%r11,%rbx,8), %r14

	vmovsd	(%r14), %xmm0		/* s0 */
	vmovsd	56(%r14), %xmm1		/* s1 */
	vmovsd	112(%r14), %xmm2	/* s2 */
	vmovsd	168(%r14), %xmm3	/* s3 */
	vmovsd	224(%r14), %xmm4	/* s4 */

/* ---------------- b1 ---------------- */
	vaddsd	%xmm1, %xmm1, %xmm5	/* 2 s1 */
	vsubsd	%xmm5, %xmm0, %xmm5
	vaddsd	%xmm2, %xmm5, %xmm5	/* t */
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC13_12(%rip), %xmm5, %xmm5

	vmovsd	.LC4(%rip), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6	/* 4 s1 */
	vsubsd	%xmm6, %xmm0, %xmm6
	vmovsd	.LC3(%rip), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7	/* 3 s2 */
	vaddsd	%xmm7, %xmm6, %xmm6	/* u */
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LCquarter(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm8	/* b1 */

/* ---------------- b2 ---------------- */
	vaddsd	%xmm2, %xmm2, %xmm5	/* 2 s2 */
	vsubsd	%xmm5, %xmm1, %xmm5
	vaddsd	%xmm3, %xmm5, %xmm5	/* t */
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC13_12(%rip), %xmm5, %xmm5

	vsubsd	%xmm3, %xmm1, %xmm6	/* u = s1 - s3 */
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LCquarter(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm9	/* b2 */

/* ---------------- b3 ---------------- */
	vaddsd	%xmm3, %xmm3, %xmm5	/* 2 s3 */
	vsubsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5	/* t */
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC13_12(%rip), %xmm5, %xmm5

	vmovsd	.LC3(%rip), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6	/* 3 s2 */
	vmovsd	.LC4(%rip), %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7	/* 4 s3 */
	vsubsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6	/* u */
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LCquarter(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm10	/* b3 */

/* ------------- tau and weights ------------- */
	vsubsd	%xmm10, %xmm8, %xmm5
	vandpd	.LCabs(%rip), %xmm5, %xmm5	/* tau = |b1-b3| */

	vmovsd	.LCtiny(%rip), %xmm7
	vmovsd	.LCone(%rip), %xmm11

	vaddsd	%xmm7, %xmm8, %xmm8
	vdivsd	%xmm8, %xmm5, %xmm8
	vaddsd	%xmm11, %xmm8, %xmm8	/* b1 */

	vaddsd	%xmm7, %xmm9, %xmm9
	vdivsd	%xmm9, %xmm5, %xmm9
	vaddsd	%xmm11, %xmm9, %xmm9	/* b2 */

	vaddsd	%xmm7, %xmm10, %xmm10
	vdivsd	%xmm10, %xmm5, %xmm10
	vaddsd	%xmm11, %xmm10, %xmm10	/* b3 */

/* ---- polynomial reconstructions (independent of weights) ---- */
	/* p1u = 2/6 s0 - 7/6 s1 + 11/6 s2 */
	vmovsd	.LCp2_6(%rip), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm12
	vmovsd	.LCm7_6(%rip), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12
	vmovsd	.LCp11_6(%rip), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12	/* P1up */
	vmovsd	%xmm12, -8(%rsp)

	/* p2u = -1/6 s1 + 5/6 s2 + 2/6 s3 */
	vmovsd	.LCm1_6(%rip), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm12
	vmovsd	.LCp5_6(%rip), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12
	vmovsd	.LCp2_6(%rip), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12	/* P2up */
	vmovsd	%xmm12, -16(%rsp)

	/* p3u = 2/6 s2 + 5/6 s3 - 1/6 s4 */
	vmovsd	.LCp2_6(%rip), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm12
	vmovsd	.LCp5_6(%rip), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12
	vmovsd	.LCm1_6(%rip), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12	/* P3up */
	vmovsd	%xmm12, -24(%rsp)

	/* p1m = -1/6 s0 + 5/6 s1 + 2/6 s2 */
	vmovsd	.LCm1_6(%rip), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm12
	vmovsd	.LCp5_6(%rip), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12
	vmovsd	.LCp2_6(%rip), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12	/* P1um */
	vmovsd	%xmm12, -32(%rsp)

	/* p2m = 2/6 s1 + 5/6 s2 - 1/6 s3 */
	vmovsd	.LCp2_6(%rip), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm12
	vmovsd	.LCp5_6(%rip), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12
	vmovsd	.LCm1_6(%rip), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12	/* P2um */
	vmovsd	%xmm12, -40(%rsp)

	/* p3m = 11/6 s2 - 7/6 s3 + 2/6 s4 */
	vmovsd	.LCp11_6(%rip), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm12
	vmovsd	.LCm7_6(%rip), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12
	vmovsd	.LCp2_6(%rip), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12	/* P3um */
	vmovsd	%xmm12, -48(%rsp)

/* ---------------- up ---------------- */
	vmovsd	.LC0_1(%rip), %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5		/* a1 = 0.1 b1 */
	vmovsd	.LC0_6(%rip), %xmm6
	vmulsd	%xmm9, %xmm6, %xmm6		/* a2 = 0.6 b2 */
	vmovsd	.LC0_3(%rip), %xmm7
	vmulsd	%xmm10, %xmm7, %xmm7		/* a3 = 0.3 b3 */

	vaddsd	%xmm6, %xmm5, %xmm11
	vaddsd	%xmm7, %xmm11, %xmm11		/* sum */
	vmovsd	.LCone(%rip), %xmm12
	vdivsd	%xmm11, %xmm12, %xmm11		/* inv */

	vmulsd	%xmm11, %xmm5, %xmm5		/* inv*a1 */
	vmulsd	%xmm11, %xmm6, %xmm6		/* inv*a2 */
	vmulsd	%xmm11, %xmm7, %xmm7		/* inv*a3 */

	vmulsd	-8(%rsp), %xmm5, %xmm5
	vmulsd	-16(%rsp), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	-24(%rsp), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5		/* up (raw) */

	/* up = f*up + (1-f)*s2 */
	vmovsd	(%r15), %xmm13			/* f */
	vmovsd	.LCone(%rip), %xmm12
	vsubsd	%xmm13, %xmm12, %xmm12		/* 1-f */
	vmulsd	%xmm13, %xmm5, %xmm5
	vmulsd	%xmm12, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5		/* up */

/* ---------------- um ---------------- */
	vmovsd	.LC0_3(%rip), %xmm0
	vmulsd	%xmm8, %xmm0, %xmm0		/* a1 = 0.3 b1 */
	vmovsd	.LC0_6(%rip), %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1		/* a2 = 0.6 b2 */
	vmovsd	.LC0_1(%rip), %xmm3
	vmulsd	%xmm10, %xmm3, %xmm3		/* a3 = 0.1 b3 */

	vaddsd	%xmm1, %xmm0, %xmm11
	vaddsd	%xmm3, %xmm11, %xmm11
	vmovsd	.LCone(%rip), %xmm4
	vdivsd	%xmm11, %xmm4, %xmm11		/* inv */

	vmulsd	%xmm11, %xmm0, %xmm0
	vmulsd	%xmm11, %xmm1, %xmm1
	vmulsd	%xmm11, %xmm3, %xmm3

	vmulsd	-32(%rsp), %xmm0, %xmm0
	vmulsd	-40(%rsp), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	-48(%rsp), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0		/* um (raw) */

	vmulsd	%xmm13, %xmm0, %xmm0
	vmulsd	%xmm12, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0		/* um */

/* ---------- monotonicity check ---------- */
	/* if ((up - s2)*(s2 - um) <= 0) { up = s2; um = s2; } */
	vsubsd	%xmm2, %xmm5, %xmm6		/* up - s2 */
	vsubsd	%xmm0, %xmm2, %xmm7		/* s2 - um */
	vmulsd	%xmm7, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	/* mask = (prod > 0) ? all-ones : 0  --> keep up/um where mask set */
	vcmpnlesd %xmm7, %xmm6, %xmm6		/* prod > 0 (false if NaN) */
	vblendvpd %xmm6, %xmm5, %xmm2, %xmm5	/* up = prod>0 ? up : s2 */
	vblendvpd %xmm6, %xmm0, %xmm2, %xmm0	/* um = prod>0 ? um : s2 */

/* ---------- store ---------- */
	vmovsd	%xmm5, (%r13,%rbx,8)		/* qp[7i+v] */
	vmovsd	%xmm0, (%r12,%rbx,8)		/* qm[7i+v] */

	incq	%rbx
	cmpq	$7, %rbx
	jb	.Lvar

/* ---------- floors on DENS (v=0) and PRES (v=4) ---------- */
	vmovsd	(%r13), %xmm0
	vmaxsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13)
	vmovsd	32(%r13), %xmm0
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r13)

	vmovsd	(%r12), %xmm0
	vmaxsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12)
	vmovsd	32(%r12), %xmm0
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r12)

	addq	$56, %r11
	addq	$56, %r12
	addq	$56, %r13
	addq	$8, %r15
	decq	%r9
	jne	.Lrow

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
.Lret:
	ret
	.size	spark_weno, .-spark_weno

	.section	.rodata
	.align	16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LCone:
	.double	1.0
.LC3:
	.double	3.0
.LC4:
	.double	4.0
.LCquarter:
	.double	0.25
.LC13_12:
	.double	1.0833333333333333333333333333333333
.LCtiny:
	.double	1e-36
.LC0_1:
	.double	0.1
.LC0_3:
	.double	0.3
.LC0_6:
	.double	0.6
.LCp2_6:
	.double	0.33333333333333333333333333333333333
.LCm7_6:
	.double	-1.1666666666666666666666666666666667
.LCp11_6:
	.double	1.8333333333333333333333333333333333
.LCm1_6:
	.double	-0.16666666666666666666666666666666667
.LCp5_6:
	.double	0.83333333333333333333333333333333333

	.section	.note.GNU-stack,"",@progbits
