	.text
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	subq	$8, %rsp

	/* Preserve the scalar floating-point arguments in scratch registers. */
	movsd	%xmm0, %xmm14		/* smalldens */
	movsd	%xmm1, %xmm13		/* smallpres */

	movq	%rsi, %r9		/* q stencil base for current cell */
	movq	%rdx, %r10		/* current flat element */

.Lcell_loop:
	movsd	(%r10), %xmm15		/* f */
	xorl	%eax, %eax		/* v = 0 */

.Lvariable_loop:
	/* Load s0 through s4. */
	movsd	0(%r9,%rax,8), %xmm0
	movsd	56(%r9,%rax,8), %xmm1
	movsd	112(%r9,%rax,8), %xmm2
	movsd	168(%r9,%rax,8), %xmm3
	movsd	224(%r9,%rax,8), %xmm4
	movsd	%xmm2, %xmm12		/* preserve s2 */

	/* b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2. */
	movsd	%xmm0, %xmm5
	movsd	%xmm1, %xmm7
	mulsd	.LC_two(%rip), %xmm7
	subsd	%xmm7, %xmm5
	addsd	%xmm2, %xmm5

	movsd	%xmm0, %xmm6
	movsd	%xmm1, %xmm7
	mulsd	.LC_four(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.LC_three(%rip), %xmm7
	addsd	%xmm7, %xmm6

	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.LC_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm8		/* b1 */

	/* b2: t = s1 - 2*s2 + s3, u = s1 - s3. */
	movsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm7
	mulsd	.LC_two(%rip), %xmm7
	subsd	%xmm7, %xmm5
	addsd	%xmm3, %xmm5

	movsd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6

	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.LC_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm9		/* b2 */

	/* b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4. */
	movsd	%xmm2, %xmm5
	movsd	%xmm3, %xmm7
	mulsd	.LC_two(%rip), %xmm7
	subsd	%xmm7, %xmm5
	addsd	%xmm4, %xmm5

	movsd	%xmm2, %xmm6
	mulsd	.LC_three(%rip), %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.LC_four(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6

	mulsd	%xmm5, %xmm5
	mulsd	.LC_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.LC_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm10		/* b3 */

	/* tau = abs(b1 - b3). */
	movsd	%xmm8, %xmm11
	subsd	%xmm10, %xmm11
	andpd	.LC_absmask(%rip), %xmm11

	/* b1 = 1 + tau / (b1 + 1e-36). */
	movsd	%xmm8, %xmm0
	addsd	.LC_epsilon(%rip), %xmm0
	movsd	%xmm11, %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_one(%rip), %xmm1
	movsd	%xmm1, %xmm8

	/* b2 = 1 + tau / (b2 + 1e-36). */
	movsd	%xmm9, %xmm0
	addsd	.LC_epsilon(%rip), %xmm0
	movsd	%xmm11, %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_one(%rip), %xmm1
	movsd	%xmm1, %xmm9

	/* b3 = 1 + tau / (b3 + 1e-36). */
	movsd	%xmm10, %xmm0
	addsd	.LC_epsilon(%rip), %xmm0
	movsd	%xmm11, %xmm1
	divsd	%xmm0, %xmm1
	addsd	.LC_one(%rip), %xmm1
	movsd	%xmm1, %xmm10

	/* Right-face weights: a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3. */
	movsd	%xmm8, %xmm0
	mulsd	.LC_0_1(%rip), %xmm0
	movsd	%xmm9, %xmm1
	mulsd	.LC_0_6(%rip), %xmm1
	movsd	%xmm10, %xmm2
	mulsd	.LC_0_3(%rip), %xmm2

	movsd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movsd	.LC_one(%rip), %xmm4
	divsd	%xmm3, %xmm4		/* inv */

	/* Form inv*a1, inv*a2, and inv*a3. */
	mulsd	%xmm4, %xmm0
	mulsd	%xmm4, %xmm1
	mulsd	%xmm4, %xmm2

	/* First right-face candidate polynomial. */
	movsd	0(%r9,%rax,8), %xmm5
	mulsd	.LC_2_6(%rip), %xmm5
	movsd	56(%r9,%rax,8), %xmm6
	mulsd	.LC_m7_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	112(%r9,%rax,8), %xmm6
	mulsd	.LC_11_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm5, %xmm0

	/* Second right-face candidate polynomial. */
	movsd	56(%r9,%rax,8), %xmm5
	mulsd	.LC_m1_6(%rip), %xmm5
	movsd	112(%r9,%rax,8), %xmm6
	mulsd	.LC_5_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	168(%r9,%rax,8), %xmm6
	mulsd	.LC_2_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm5, %xmm1

	/* Third right-face candidate polynomial. */
	movsd	112(%r9,%rax,8), %xmm5
	mulsd	.LC_2_6(%rip), %xmm5
	movsd	168(%r9,%rax,8), %xmm6
	mulsd	.LC_5_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	224(%r9,%rax,8), %xmm6
	mulsd	.LC_m1_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm5, %xmm2

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0		/* unlimited up */

	/* up = f*up + (1-f)*s2. */
	movsd	%xmm15, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	.LC_one(%rip), %xmm4
	subsd	%xmm15, %xmm4
	mulsd	%xmm12, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, 0(%rsp)		/* save up */

	/* Left-face weights: a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3. */
	movsd	%xmm8, %xmm0
	mulsd	.LC_0_3(%rip), %xmm0
	movsd	%xmm9, %xmm1
	mulsd	.LC_0_6(%rip), %xmm1
	movsd	%xmm10, %xmm2
	mulsd	.LC_0_1(%rip), %xmm2

	movsd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movsd	.LC_one(%rip), %xmm4
	divsd	%xmm3, %xmm4		/* inv */

	mulsd	%xmm4, %xmm0
	mulsd	%xmm4, %xmm1
	mulsd	%xmm4, %xmm2

	/* First left-face candidate polynomial. */
	movsd	0(%r9,%rax,8), %xmm5
	mulsd	.LC_m1_6(%rip), %xmm5
	movsd	56(%r9,%rax,8), %xmm6
	mulsd	.LC_5_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	112(%r9,%rax,8), %xmm6
	mulsd	.LC_2_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm5, %xmm0

	/* Second left-face candidate polynomial. */
	movsd	56(%r9,%rax,8), %xmm5
	mulsd	.LC_2_6(%rip), %xmm5
	movsd	112(%r9,%rax,8), %xmm6
	mulsd	.LC_5_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	168(%r9,%rax,8), %xmm6
	mulsd	.LC_m1_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm5, %xmm1

	/* Third left-face candidate polynomial. */
	movsd	112(%r9,%rax,8), %xmm5
	mulsd	.LC_11_6(%rip), %xmm5
	movsd	168(%r9,%rax,8), %xmm6
	mulsd	.LC_m7_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	224(%r9,%rax,8), %xmm6
	mulsd	.LC_2_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm5, %xmm2

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0		/* unlimited um */

	/* um = f*um + (1-f)*s2. */
	movsd	%xmm15, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	.LC_one(%rip), %xmm4
	subsd	%xmm15, %xmm4
	mulsd	%xmm12, %xmm4
	addsd	%xmm4, %xmm3		/* um */

	/* Apply the monotonicity test.  NaNs make the C condition false. */
	movsd	0(%rsp), %xmm4		/* up */
	movsd	%xmm4, %xmm5
	subsd	%xmm12, %xmm5		/* up - s2 */
	movsd	%xmm12, %xmm6
	subsd	%xmm3, %xmm6		/* s2 - um */
	mulsd	%xmm6, %xmm5
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm7, %xmm5
	jp	.Lkeep_limited
	ja	.Lkeep_limited		/* product > 0 */
	movsd	%xmm12, %xmm4
	movsd	%xmm12, %xmm3

.Lkeep_limited:
	movsd	%xmm4, (%r8,%rax,8)	/* qp[7*i+v] */
	movsd	%xmm3, (%rcx,%rax,8)	/* qm[7*i+v] */

	incq	%rax
	cmpq	$7, %rax
	jne	.Lvariable_loop

	/* Density and pressure floors.  Unordered comparisons do not clamp. */
	movsd	0(%r8), %xmm0
	ucomisd	%xmm0, %xmm14
	jbe	.Lqp_density_ok
	movsd	%xmm14, 0(%r8)
.Lqp_density_ok:

	movsd	32(%r8), %xmm0
	ucomisd	%xmm0, %xmm13
	jbe	.Lqp_pressure_ok
	movsd	%xmm13, 32(%r8)
.Lqp_pressure_ok:

	movsd	0(%rcx), %xmm0
	ucomisd	%xmm0, %xmm14
	jbe	.Lqm_density_ok
	movsd	%xmm14, 0(%rcx)
.Lqm_density_ok:

	movsd	32(%rcx), %xmm0
	ucomisd	%xmm0, %xmm13
	jbe	.Lqm_pressure_ok
	movsd	%xmm13, 32(%rcx)
.Lqm_pressure_ok:

	addq	$56, %r9
	addq	$8, %r10
	addq	$56, %rcx
	addq	$56, %r8
	decq	%rdi
	jne	.Lcell_loop

	addq	$8, %rsp
	ret
	.size	spark_weno, .-spark_weno

	.section	.rodata
	.p2align	3
.LC_two:
	.double	2.0
.LC_three:
	.double	3.0
.LC_four:
	.double	4.0
.LC_13_12:
	.double	1.0833333333333333333333333333333333
.LC_quarter:
	.double	0.25
.LC_epsilon:
	.double	1.0e-36
.LC_one:
	.double	1.0
.LC_0_1:
	.double	0.1
.LC_0_6:
	.double	0.6
.LC_0_3:
	.double	0.3
.LC_2_6:
	.double	0.3333333333333333333333333333333333
.LC_m7_6:
	.double	-1.1666666666666666666666666666666667
.LC_11_6:
	.double	1.8333333333333333333333333333333333
.LC_m1_6:
	.double	-0.1666666666666666666666666666666667
.LC_5_6:
	.double	0.8333333333333333333333333333333333

	.p2align	4
.LC_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
