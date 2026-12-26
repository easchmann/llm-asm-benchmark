	.text
	.globl	spark_weno
	.type	spark_weno, @function

/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * rdi = n
 * rsi = q
 * rdx = flat
 * xmm0 = smalldens
 * xmm1 = smallpres
 * rcx = qm
 * r8  = qp
 */

/* Process one group of four stencil variables.
 *
 * Inputs:
 *   ymm0..ymm4 = s0..s4
 *   ymm6       = f (broadcast)
 *   ymm7       = 1-f (broadcast)
 *
 * Outputs:
 *   ymm11 = qp group
 *   ymm10 = qm group
 *
 * The floor argument is either 0 or 8, selecting smalldens or smallpres
 * from the two values saved on the stack.  Only lane zero is floored;
 * this is density for variables 0..3 and pressure for variables 4..6.
 */
.macro WENO_CORE floor_off
	/* b1:
	 * t = s0 - 2*s1 + s2
	 * u = s0 - 4*s1 + 3*s2
	 * b1 = 13/12*t*t + 1/4*u*u
	 */
	vmulpd	.LC_two(%rip), %ymm1, %ymm5
	vsubpd	%ymm5, %ymm0, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5

	vmulpd	.LC_four(%rip), %ymm1, %ymm8
	vsubpd	%ymm8, %ymm0, %ymm8
	vmulpd	.LC_three(%rip), %ymm2, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8

	vmulpd	%ymm5, %ymm5, %ymm10
	vmulpd	%ymm8, %ymm8, %ymm11
	vmulpd	.LC_13_12(%rip), %ymm10, %ymm10
	vmulpd	.LC_quarter(%rip), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm8	/* raw b1 */

	/* b2:
	 * t = s1 - 2*s2 + s3
	 * u = s1 - s3
	 */
	vmulpd	.LC_two(%rip), %ymm2, %ymm5
	vsubpd	%ymm5, %ymm1, %ymm5
	vaddpd	%ymm3, %ymm5, %ymm5

	vsubpd	%ymm3, %ymm1, %ymm11

	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm11, %ymm11, %ymm11
	vmulpd	.LC_13_12(%rip), %ymm5, %ymm5
	vmulpd	.LC_quarter(%rip), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm5, %ymm9	/* raw b2 */

	/* b3:
	 * t = s2 - 2*s3 + s4
	 * u = 3*s2 - 4*s3 + s4
	 */
	vmulpd	.LC_two(%rip), %ymm3, %ymm5
	vsubpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5

	vmulpd	.LC_three(%rip), %ymm2, %ymm11
	vmulpd	.LC_four(%rip), %ymm3, %ymm5
	vsubpd	%ymm5, %ymm11, %ymm11
	vaddpd	%ymm4, %ymm11, %ymm11

	/* The preceding t was in ymm5; recompute its final value. */
	vmulpd	.LC_two(%rip), %ymm3, %ymm15
	vsubpd	%ymm15, %ymm2, %ymm15
	vaddpd	%ymm4, %ymm15, %ymm15

	vmulpd	%ymm15, %ymm15, %ymm15
	vmulpd	%ymm11, %ymm11, %ymm11
	vmulpd	.LC_13_12(%rip), %ymm15, %ymm15
	vmulpd	.LC_quarter(%rip), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm15, %ymm10	/* raw b3 */

	/* tau = fabs(b1 - b3), then
	 * bi = 1 + tau / (bi + 1e-36)
	 */
	vsubpd	%ymm10, %ymm8, %ymm11
	vandpd	.LC_abs_mask(%rip), %ymm11, %ymm11

	vaddpd	.LC_epsilon(%rip), %ymm8, %ymm8
	vdivpd	%ymm8, %ymm11, %ymm15
	vaddpd	.LC_one(%rip), %ymm15, %ymm12	/* transformed b1 */

	vaddpd	.LC_epsilon(%rip), %ymm9, %ymm9
	vdivpd	%ymm9, %ymm11, %ymm15
	vaddpd	.LC_one(%rip), %ymm15, %ymm13	/* transformed b2 */

	vaddpd	.LC_epsilon(%rip), %ymm10, %ymm10
	vdivpd	%ymm10, %ymm11, %ymm15
	vaddpd	.LC_one(%rip), %ymm15, %ymm14	/* transformed b3 */

	/* Right-face reconstruction up:
	 * a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
	 */
	vmulpd	.LC_point_1(%rip), %ymm12, %ymm8
	vmulpd	.LC_point_6(%rip), %ymm13, %ymm9
	vmulpd	.LC_point_3(%rip), %ymm14, %ymm10

	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11
	vmovapd	.LC_one(%rip), %ymm5
	vdivpd	%ymm11, %ymm5, %ymm5	/* inv */

	/* p1 = (2/6)s0 - (7/6)s1 + (11/6)s2 */
	vmulpd	.LC_2_6(%rip), %ymm0, %ymm11
	vmulpd	.LC_neg7_6(%rip), %ymm1, %ymm15
	vaddpd	%ymm15, %ymm11, %ymm11
	vmulpd	.LC_11_6(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm11, %ymm11

	vmulpd	%ymm8, %ymm5, %ymm15
	vmulpd	%ymm11, %ymm15, %ymm15	/* inv*a1*p1 */

	/* p2 = -(1/6)s1 + (5/6)s2 + (2/6)s3 */
	vmulpd	.LC_neg1_6(%rip), %ymm1, %ymm8
	vmulpd	.LC_5_6(%rip), %ymm2, %ymm11
	vaddpd	%ymm11, %ymm8, %ymm8
	vmulpd	.LC_2_6(%rip), %ymm3, %ymm11
	vaddpd	%ymm11, %ymm8, %ymm8

	vmulpd	%ymm9, %ymm5, %ymm11
	vmulpd	%ymm8, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm15, %ymm15	/* first two terms */

	/* p3 = (2/6)s2 + (5/6)s3 - (1/6)s4 */
	vmulpd	.LC_2_6(%rip), %ymm2, %ymm8
	vmulpd	.LC_5_6(%rip), %ymm3, %ymm11
	vaddpd	%ymm11, %ymm8, %ymm8
	vmulpd	.LC_neg1_6(%rip), %ymm4, %ymm11
	vaddpd	%ymm11, %ymm8, %ymm8

	vmulpd	%ymm10, %ymm5, %ymm11
	vmulpd	%ymm8, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm15, %ymm15	/* full reconstructed value */

	vmulpd	%ymm6, %ymm15, %ymm15
	vmulpd	%ymm7, %ymm2, %ymm11
	vaddpd	%ymm11, %ymm15, %ymm11	/* up */

	/* Left-face reconstruction um:
	 * a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
	 */
	vmulpd	.LC_point_3(%rip), %ymm12, %ymm8
	vmulpd	.LC_point_6(%rip), %ymm13, %ymm9
	vmulpd	.LC_point_1(%rip), %ymm14, %ymm10

	vaddpd	%ymm9, %ymm8, %ymm15
	vaddpd	%ymm10, %ymm15, %ymm15
	vmovapd	.LC_one(%rip), %ymm5
	vdivpd	%ymm15, %ymm5, %ymm5	/* inv */

	/* p1 = -(1/6)s0 + (5/6)s1 + (2/6)s2 */
	vmulpd	.LC_neg1_6(%rip), %ymm0, %ymm15
	vmulpd	.LC_5_6(%rip), %ymm1, %ymm12
	vaddpd	%ymm12, %ymm15, %ymm15
	vmulpd	.LC_2_6(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm15, %ymm15

	vmulpd	%ymm8, %ymm5, %ymm12
	vmulpd	%ymm15, %ymm12, %ymm12	/* inv*a1*p1 */

	/* p2 = (2/6)s1 + (5/6)s2 - (1/6)s3 */
	vmulpd	.LC_2_6(%rip), %ymm1, %ymm8
	vmulpd	.LC_5_6(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm8, %ymm8
	vmulpd	.LC_neg1_6(%rip), %ymm3, %ymm15
	vaddpd	%ymm15, %ymm8, %ymm8

	vmulpd	%ymm9, %ymm5, %ymm15
	vmulpd	%ymm8, %ymm15, %ymm15
	vaddpd	%ymm15, %ymm12, %ymm12	/* first two terms */

	/* p3 = (11/6)s2 - (7/6)s3 + (2/6)s4 */
	vmulpd	.LC_11_6(%rip), %ymm2, %ymm9
	vmulpd	.LC_neg7_6(%rip), %ymm3, %ymm15
	vaddpd	%ymm15, %ymm9, %ymm9
	vmulpd	.LC_2_6(%rip), %ymm4, %ymm15
	vaddpd	%ymm15, %ymm9, %ymm9

	vmulpd	%ymm10, %ymm5, %ymm15
	vmulpd	%ymm9, %ymm15, %ymm15
	vaddpd	%ymm15, %ymm12, %ymm12	/* full reconstructed value */

	vmulpd	%ymm6, %ymm12, %ymm12
	vmulpd	%ymm7, %ymm2, %ymm15
	vaddpd	%ymm15, %ymm12, %ymm10	/* um */

	/* if ((up - s2) * (s2 - um) <= 0) up = um = s2 */
	vsubpd	%ymm2, %ymm11, %ymm5
	vsubpd	%ymm10, %ymm2, %ymm8
	vmulpd	%ymm8, %ymm5, %ymm5

	vxorpd	%ymm9, %ymm9, %ymm9
	vcmppd	$0x12, %ymm9, %ymm5, %ymm9	/* <=, quiet/ordered */

	vmovapd	.LC_all_ones(%rip), %ymm8
	vxorpd	%ymm9, %ymm8, %ymm8	/* inverse mask */

	vandpd	%ymm8, %ymm11, %ymm15
	vandpd	%ymm9, %ymm2, %ymm5
	vorpd	%ymm5, %ymm15, %ymm11

	vandpd	%ymm8, %ymm10, %ymm15
	vandpd	%ymm9, %ymm2, %ymm5
	vorpd	%ymm5, %ymm15, %ymm10

	/* Apply the density or pressure floor to lane zero only. */
	vbroadcastsd	\floor_off(%rsp), %ymm8

	vcmppd	$0x11, %ymm8, %ymm11, %ymm9	/* up < floor */
	vandpd	.LC_lane_zero(%rip), %ymm9, %ymm9
	vandpd	%ymm9, %ymm8, %ymm5
	vxorpd	.LC_all_ones(%rip), %ymm9, %ymm9
	vandpd	%ymm9, %ymm11, %ymm11
	vorpd	%ymm5, %ymm11, %ymm11

	vcmppd	$0x11, %ymm8, %ymm10, %ymm9	/* um < floor */
	vandpd	.LC_lane_zero(%rip), %ymm9, %ymm9
	vandpd	%ymm9, %ymm8, %ymm5
	vxorpd	.LC_all_ones(%rip), %ymm9, %ymm9
	vandpd	%ymm9, %ymm10, %ymm10
	vorpd	%ymm5, %ymm10, %ymm10
.endm

spark_weno:
	subq	$16, %rsp
	vmovsd	%xmm0, 0(%rsp)		/* smalldens */
	vmovsd	%xmm1, 8(%rsp)		/* smallpres */

	movq	%rdi, %r9		/* remaining cells */

.Lcell_loop:
	/* Broadcast flat[i], and form 1-flat[i] once per cell. */
	vbroadcastsd	(%rdx), %ymm6
	vmovapd	.LC_one(%rip), %ymm7
	vsubpd	%ymm6, %ymm7, %ymm7

	/* Variables 0..3: complete four-lane stencils. */
	vmovupd	0(%rsi), %ymm0
	vmovupd	56(%rsi), %ymm1
	vmovupd	112(%rsi), %ymm2
	vmovupd	168(%rsi), %ymm3
	vmovupd	224(%rsi), %ymm4

	WENO_CORE 0

	/* Store density through z-velocity. */
	vmovupd	%ymm11, 0(%r8)
	vmovupd	%ymm10, 0(%rcx)

	/* Variables 4..6.  Construct three valid lanes and a zero dummy
	 * lane; a full fourth lane of s4 would read one double past q on
	 * the final cell.
	 */
	vmovupd	32(%rsi), %xmm0
	vmovsd	48(%rsi), %xmm15
	vinsertf128	$1, %xmm15, %ymm0, %ymm0

	vmovupd	88(%rsi), %xmm1
	vmovsd	104(%rsi), %xmm15
	vinsertf128	$1, %xmm15, %ymm1, %ymm1

	vmovupd	144(%rsi), %xmm2
	vmovsd	160(%rsi), %xmm15
	vinsertf128	$1, %xmm15, %ymm2, %ymm2

	vmovupd	200(%rsi), %xmm3
	vmovsd	216(%rsi), %xmm15
	vinsertf128	$1, %xmm15, %ymm3, %ymm3

	vmovupd	256(%rsi), %xmm4
	vmovsd	272(%rsi), %xmm15
	vinsertf128	$1, %xmm15, %ymm4, %ymm4

	WENO_CORE 8

	/* Store pressure, gamma and internal energy (three doubles). */
	vmovupd	%xmm11, 32(%r8)
	vextractf128	$1, %ymm11, %xmm8
	vmovsd	%xmm8, 48(%r8)

	vmovupd	%xmm10, 32(%rcx)
	vextractf128	$1, %ymm10, %xmm8
	vmovsd	%xmm8, 48(%rcx)

	addq	$56, %rsi
	addq	$8, %rdx
	addq	$56, %rcx
	addq	$56, %r8

	subq	$1, %r9
	jne	.Lcell_loop

	addq	$16, %rsp
	vzeroupper
	ret
	.size	spark_weno, .-spark_weno

	.section .rodata
	.align 32
.LC_zero:
	.double	0.0, 0.0, 0.0, 0.0
.LC_one:
	.double	1.0, 1.0, 1.0, 1.0
.LC_two:
	.double	2.0, 2.0, 2.0, 2.0
.LC_three:
	.double	3.0, 3.0, 3.0, 3.0
.LC_four:
	.double	4.0, 4.0, 4.0, 4.0
.LC_quarter:
	.double	0.25, 0.25, 0.25, 0.25
.LC_13_12:
	.double	1.0833333333333333, 1.0833333333333333
	.double	1.0833333333333333, 1.0833333333333333
.LC_epsilon:
	.double	1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
.LC_point_1:
	.double	0.1, 0.1, 0.1, 0.1
.LC_point_3:
	.double	0.3, 0.3, 0.3, 0.3
.LC_point_6:
	.double	0.6, 0.6, 0.6, 0.6
.LC_2_6:
	.double	0.3333333333333333, 0.3333333333333333
	.double	0.3333333333333333, 0.3333333333333333
.LC_5_6:
	.double	0.8333333333333333, 0.8333333333333333
	.double	0.8333333333333333, 0.8333333333333333
.LC_11_6:
	.double	1.8333333333333333, 1.8333333333333333
	.double	1.8333333333333333, 1.8333333333333333
.LC_neg1_6:
	.double	-0.1666666666666667, -0.1666666666666667
	.double	-0.1666666666666667, -0.1666666666666667
.LC_neg7_6:
	.double	-1.1666666666666667, -1.1666666666666667
	.double	-1.1666666666666667, -1.1666666666666667

.LC_abs_mask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.LC_all_ones:
	.quad	-1, -1, -1, -1
.LC_lane_zero:
	.quad	-1, 0, 0, 0

	.section .note.GNU-stack,"",@progbits
