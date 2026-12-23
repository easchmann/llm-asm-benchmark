	.section .rodata
	.p2align 5
.LC_TWO:
	.double 2.0, 2.0, 2.0, 2.0
.LC_THREE:
	.double 3.0, 3.0, 3.0, 3.0
.LC_FOUR:
	.double 4.0, 4.0, 4.0, 4.0
.LC_13_12:
	.double 1.0833333333333333333333333333333333
	.double 1.0833333333333333333333333333333333
	.double 1.0833333333333333333333333333333333
	.double 1.0833333333333333333333333333333333
.LC_QUARTER:
	.double 0.25, 0.25, 0.25, 0.25
.LC_ONE:
	.double 1.0, 1.0, 1.0, 1.0
.LC_EPS:
	.double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
.LC_D01:
	.double 0.1, 0.1, 0.1, 0.1
.LC_D06:
	.double 0.6, 0.6, 0.6, 0.6
.LC_D03:
	.double 0.3, 0.3, 0.3, 0.3
.LC_2_6:
	.double 0.3333333333333333333333333333333333
	.double 0.3333333333333333333333333333333333
	.double 0.3333333333333333333333333333333333
	.double 0.3333333333333333333333333333333333
.LC_M7_6:
	.double -1.1666666666666666666666666666666667
	.double -1.1666666666666666666666666666666667
	.double -1.1666666666666666666666666666666667
	.double -1.1666666666666666666666666666666667
.LC_11_6:
	.double 1.8333333333333333333333333333333333
	.double 1.8333333333333333333333333333333333
	.double 1.8333333333333333333333333333333333
	.double 1.8333333333333333333333333333333333
.LC_M1_6:
	.double -0.1666666666666666666666666666666667
	.double -0.1666666666666666666666666666666667
	.double -0.1666666666666666666666666666666667
	.double -0.1666666666666666666666666666666667
.LC_5_6:
	.double 0.8333333333333333333333333333333333
	.double 0.8333333333333333333333333333333333
	.double 0.8333333333333333333333333333333333
	.double 0.8333333333333333333333333333333333
.LC_ABS:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC_ZERO:
	.double 0.0, 0.0, 0.0, 0.0

	/*
	 * Reconstruct four consecutive variables, starting at byte offset "off"
	 * within a seven-double cell.  The second invocation starts at variable 3,
	 * so VELZ is deliberately computed twice.
	 *
	 * Register allocation:
	 *   ymm0..ymm4  = s0..s4
	 *   ymm5        = broadcast flatness f
	 *   ymm6..ymm8  = b1..b3
	 *   ymm10       = final up
	 *   ymm11       = final um
	 */
	.macro WENO4 off
	leaq	\off(%rsi,%r9), %r10
	vmovupd	  0(%r10), %ymm0
	vmovupd	 56(%r10), %ymm1
	vmovupd	112(%r10), %ymm2
	vmovupd	168(%r10), %ymm3
	vmovupd	224(%r10), %ymm4

	/* b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2. */
	vmulpd	.LC_TWO(%rip), %ymm1, %ymm9
	vsubpd	%ymm9, %ymm0, %ymm9
	vaddpd	%ymm2, %ymm9, %ymm9
	vmulpd	.LC_FOUR(%rip), %ymm1, %ymm10
	vsubpd	%ymm10, %ymm0, %ymm10
	vmulpd	.LC_THREE(%rip), %ymm2, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm10
	vmulpd	%ymm9, %ymm9, %ymm6
	vmulpd	.LC_13_12(%rip), %ymm6, %ymm6
	vmulpd	%ymm10, %ymm10, %ymm7
	vmulpd	.LC_QUARTER(%rip), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6

	/* b2: t = s1 - 2*s2 + s3, u = s1 - s3. */
	vmulpd	.LC_TWO(%rip), %ymm2, %ymm9
	vsubpd	%ymm9, %ymm1, %ymm9
	vaddpd	%ymm3, %ymm9, %ymm9
	vsubpd	%ymm3, %ymm1, %ymm10
	vmulpd	%ymm9, %ymm9, %ymm7
	vmulpd	.LC_13_12(%rip), %ymm7, %ymm7
	vmulpd	%ymm10, %ymm10, %ymm11
	vmulpd	.LC_QUARTER(%rip), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm7, %ymm7

	/* b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4. */
	vmulpd	.LC_TWO(%rip), %ymm3, %ymm9
	vsubpd	%ymm9, %ymm2, %ymm9
	vaddpd	%ymm4, %ymm9, %ymm9
	vmulpd	.LC_THREE(%rip), %ymm2, %ymm10
	vmulpd	.LC_FOUR(%rip), %ymm3, %ymm11
	vsubpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm4, %ymm10, %ymm10
	vmulpd	%ymm9, %ymm9, %ymm8
	vmulpd	.LC_13_12(%rip), %ymm8, %ymm8
	vmulpd	%ymm10, %ymm10, %ymm11
	vmulpd	.LC_QUARTER(%rip), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm8, %ymm8

	/* tau = abs(b1-b3), followed by the three WENO-Z modifiers. */
	vsubpd	%ymm8, %ymm6, %ymm9
	vandpd	.LC_ABS(%rip), %ymm9, %ymm9

	vaddpd	.LC_EPS(%rip), %ymm6, %ymm10
	vdivpd	%ymm10, %ymm9, %ymm10
	vaddpd	.LC_ONE(%rip), %ymm10, %ymm6

	vaddpd	.LC_EPS(%rip), %ymm7, %ymm10
	vdivpd	%ymm10, %ymm9, %ymm10
	vaddpd	.LC_ONE(%rip), %ymm10, %ymm7

	vaddpd	.LC_EPS(%rip), %ymm8, %ymm10
	vdivpd	%ymm10, %ymm9, %ymm10
	vaddpd	.LC_ONE(%rip), %ymm10, %ymm8

	/* Right-face weights: 0.1*b1, 0.6*b2, 0.3*b3. */
	vmulpd	.LC_D01(%rip), %ymm6, %ymm10
	vmulpd	.LC_D06(%rip), %ymm7, %ymm11
	vmulpd	.LC_D03(%rip), %ymm8, %ymm12
	vaddpd	%ymm11, %ymm10, %ymm13
	vaddpd	%ymm12, %ymm13, %ymm13
	vmovapd	.LC_ONE(%rip), %ymm14
	vdivpd	%ymm13, %ymm14, %ymm14
	vmulpd	%ymm14, %ymm10, %ymm10
	vmulpd	%ymm14, %ymm11, %ymm11
	vmulpd	%ymm14, %ymm12, %ymm12

	/* First right-face candidate polynomial. */
	vmulpd	.LC_2_6(%rip), %ymm0, %ymm13
	vmulpd	.LC_M7_6(%rip), %ymm1, %ymm15
	vaddpd	%ymm15, %ymm13, %ymm13
	vmulpd	.LC_11_6(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm13, %ymm13
	vmulpd	%ymm13, %ymm10, %ymm10

	/* Second right-face candidate polynomial. */
	vmulpd	.LC_M1_6(%rip), %ymm1, %ymm13
	vmulpd	.LC_5_6(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm13, %ymm13
	vmulpd	.LC_2_6(%rip), %ymm3, %ymm15
	vaddpd	%ymm15, %ymm13, %ymm13
	vmulpd	%ymm13, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm10

	/* Third right-face candidate polynomial. */
	vmulpd	.LC_2_6(%rip), %ymm2, %ymm13
	vmulpd	.LC_5_6(%rip), %ymm3, %ymm15
	vaddpd	%ymm15, %ymm13, %ymm13
	vmulpd	.LC_M1_6(%rip), %ymm4, %ymm15
	vaddpd	%ymm15, %ymm13, %ymm13
	vmulpd	%ymm13, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm10, %ymm10

	/* up = f*up + (1-f)*s2. */
	vmulpd	%ymm5, %ymm10, %ymm10
	vmovapd	.LC_ONE(%rip), %ymm13
	vsubpd	%ymm5, %ymm13, %ymm13
	vmulpd	%ymm2, %ymm13, %ymm13
	vaddpd	%ymm13, %ymm10, %ymm10

	/* Left-face weights: 0.3*b1, 0.6*b2, 0.1*b3. */
	vmulpd	.LC_D03(%rip), %ymm6, %ymm11
	vmulpd	.LC_D06(%rip), %ymm7, %ymm12
	vmulpd	.LC_D01(%rip), %ymm8, %ymm13
	vaddpd	%ymm12, %ymm11, %ymm14
	vaddpd	%ymm13, %ymm14, %ymm14
	vmovapd	.LC_ONE(%rip), %ymm9
	vdivpd	%ymm14, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm11, %ymm11
	vmulpd	%ymm9, %ymm12, %ymm12
	vmulpd	%ymm9, %ymm13, %ymm13

	/* First left-face candidate polynomial. */
	vmulpd	.LC_M1_6(%rip), %ymm0, %ymm14
	vmulpd	.LC_5_6(%rip), %ymm1, %ymm15
	vaddpd	%ymm15, %ymm14, %ymm14
	vmulpd	.LC_2_6(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm14, %ymm14
	vmulpd	%ymm14, %ymm11, %ymm11

	/* Second left-face candidate polynomial. */
	vmulpd	.LC_2_6(%rip), %ymm1, %ymm14
	vmulpd	.LC_5_6(%rip), %ymm2, %ymm15
	vaddpd	%ymm15, %ymm14, %ymm14
	vmulpd	.LC_M1_6(%rip), %ymm3, %ymm15
	vaddpd	%ymm15, %ymm14, %ymm14
	vmulpd	%ymm14, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11

	/* Third left-face candidate polynomial. */
	vmulpd	.LC_11_6(%rip), %ymm2, %ymm14
	vmulpd	.LC_M7_6(%rip), %ymm3, %ymm15
	vaddpd	%ymm15, %ymm14, %ymm14
	vmulpd	.LC_2_6(%rip), %ymm4, %ymm15
	vaddpd	%ymm15, %ymm14, %ymm14
	vmulpd	%ymm14, %ymm13, %ymm13
	vaddpd	%ymm13, %ymm11, %ymm11

	/* um = f*um + (1-f)*s2. */
	vmulpd	%ymm5, %ymm11, %ymm11
	vmovapd	.LC_ONE(%rip), %ymm14
	vsubpd	%ymm5, %ymm14, %ymm14
	vmulpd	%ymm2, %ymm14, %ymm14
	vaddpd	%ymm14, %ymm11, %ymm11

	/* Per-lane monotonicity limiter. */
	vsubpd	%ymm2, %ymm10, %ymm13
	vsubpd	%ymm11, %ymm2, %ymm14
	vmulpd	%ymm14, %ymm13, %ymm15
	vcmppd	$2, .LC_ZERO(%rip), %ymm15, %ymm15

	/* If the mask is set, replace up with s2. */
	vxorpd	%ymm2, %ymm10, %ymm13
	vandpd	%ymm15, %ymm13, %ymm13
	vxorpd	%ymm13, %ymm10, %ymm10

	/* If the mask is set, replace um with s2. */
	vxorpd	%ymm2, %ymm11, %ymm13
	vandpd	%ymm15, %ymm13, %ymm13
	vxorpd	%ymm13, %ymm11, %ymm11

	leaq	\off(%r8,%r9), %r11
	leaq	\off(%rcx,%r9), %r10
	vmovupd	%ymm10, 0(%r11)
	vmovupd	%ymm11, 0(%r10)
	.endm

	.text
	.p2align 4
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
	/* Preserve the two scalar floating-point arguments before using ymm0/1. */
	subq	$24, %rsp
	vmovsd	%xmm0, 0(%rsp)
	vmovsd	%xmm1, 8(%rsp)

	xorl	%eax, %eax		/* i */
	xorl	%r9d, %r9d		/* 56*i */

.Lcell_loop:
	vbroadcastsd	(%rdx,%rax,8), %ymm5

	WENO4	0			/* DENS through VELZ */
	WENO4	24			/* VELZ through RHOE */

	/* Apply the four density/pressure floors in the original order. */
	vmovsd	0(%rsp), %xmm0
	vcomisd	0(%r8,%r9), %xmm0
	jbe	.Lqp_density_ok
	vmovsd	%xmm0, 0(%r8,%r9)
.Lqp_density_ok:

	vmovsd	8(%rsp), %xmm1
	vcomisd	32(%r8,%r9), %xmm1
	jbe	.Lqp_pressure_ok
	vmovsd	%xmm1, 32(%r8,%r9)
.Lqp_pressure_ok:

	vcomisd	0(%rcx,%r9), %xmm0
	jbe	.Lqm_density_ok
	vmovsd	%xmm0, 0(%rcx,%r9)
.Lqm_density_ok:

	vcomisd	32(%rcx,%r9), %xmm1
	jbe	.Lqm_pressure_ok
	vmovsd	%xmm1, 32(%rcx,%r9)
.Lqm_pressure_ok:

	incq	%rax
	addq	$56, %r9
	cmpq	%rdi, %rax
	jl	.Lcell_loop

	vzeroupper
	addq	$24, %rsp
	ret
	.size spark_weno, .-spark_weno

	.section .note.GNU-stack,"",@progbits
