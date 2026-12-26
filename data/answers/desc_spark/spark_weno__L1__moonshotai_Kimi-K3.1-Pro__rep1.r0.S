	.text
	.globl	spark_weno
	.type	spark_weno, @function
	.p2align	4
spark_weno:
	/* Preserve the scalar limits in registers unused by the WENO calculation. */
	vmovapd	%xmm0, %xmm14		/* smalldens */
	vmovapd	%xmm1, %xmm13		/* smallpres */

.Lcell_loop:
	vbroadcastsd	(%rdx), %ymm15	/* flat[i], replicated in four lanes */
	xorl	%r10d, %r10d

	/*
	 * Process variables 0..3, then variables 3..6.  Variable 3 is
	 * deliberately computed twice; the second store overwrites it with
	 * the identical value.
	 */
.Lblock:
	vmovupd	  0(%rsi,%r10), %ymm0	/* s0 */
	vmovupd	 56(%rsi,%r10), %ymm1	/* s1 */
	vmovupd	112(%rsi,%r10), %ymm2	/* s2 */
	vmovupd	168(%rsi,%r10), %ymm3	/* s3 */
	vmovupd	224(%rsi,%r10), %ymm4	/* s4 */

	/* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
	vmovapd	%ymm1, %ymm6
	vaddpd	%ymm6, %ymm6, %ymm6
	vmovapd	%ymm0, %ymm5
	vsubpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5

	vmovapd	%ymm1, %ymm6
	vaddpd	%ymm6, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm6, %ymm6
	vmovapd	%ymm0, %ymm7
	vsubpd	%ymm6, %ymm7, %ymm7
	vmovapd	%ymm2, %ymm6
	vaddpd	%ymm6, %ymm6, %ymm6
	vaddpd	%ymm2, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7

	vbroadcastsd	.LC_13_12(%rip), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vbroadcastsd	.LC_quarter(%rip), %ymm6
	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5	/* b1 */

	/* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
	vmovapd	%ymm2, %ymm7
	vaddpd	%ymm7, %ymm7, %ymm7
	vmovapd	%ymm1, %ymm6
	vsubpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm3, %ymm6, %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6

	vmovapd	%ymm1, %ymm7
	vsubpd	%ymm3, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7

	vbroadcastsd	.LC_13_12(%rip), %ymm8
	vmulpd	%ymm8, %ymm6, %ymm6
	vbroadcastsd	.LC_quarter(%rip), %ymm8
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6	/* b2 */

	/* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
	vmovapd	%ymm3, %ymm8
	vaddpd	%ymm8, %ymm8, %ymm8
	vmovapd	%ymm2, %ymm7
	vsubpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7

	vmovapd	%ymm3, %ymm8
	vaddpd	%ymm8, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm8, %ymm8
	vmovapd	%ymm2, %ymm9
	vaddpd	%ymm9, %ymm9, %ymm9
	vaddpd	%ymm2, %ymm9, %ymm9
	vsubpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm4, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9

	vbroadcastsd	.LC_13_12(%rip), %ymm8
	vmulpd	%ymm8, %ymm7, %ymm7
	vbroadcastsd	.LC_quarter(%rip), %ymm8
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm7, %ymm7	/* b3 */

	/* tau = abs(b1-b3) */
	vsubpd	%ymm7, %ymm5, %ymm8
	vandpd	.LC_abs_mask(%rip), %ymm8, %ymm8

	/* ck = 1 + tau/(bk+1e-36), stored in ymm5, ymm6, ymm7 */
	vbroadcastsd	.LC_epsilon(%rip), %ymm9
	vaddpd	%ymm5, %ymm9, %ymm9
	vdivpd	%ymm9, %ymm8, %ymm5
	vbroadcastsd	.LC_one(%rip), %ymm9
	vaddpd	%ymm9, %ymm5, %ymm5

	vbroadcastsd	.LC_epsilon(%rip), %ymm9
	vaddpd	%ymm6, %ymm9, %ymm9
	vdivpd	%ymm9, %ymm8, %ymm6
	vbroadcastsd	.LC_one(%rip), %ymm9
	vaddpd	%ymm9, %ymm6, %ymm6

	vbroadcastsd	.LC_epsilon(%rip), %ymm9
	vaddpd	%ymm7, %ymm9, %ymm9
	vdivpd	%ymm9, %ymm8, %ymm7
	vbroadcastsd	.LC_one(%rip), %ymm9
	vaddpd	%ymm9, %ymm7, %ymm7

	/* Right-face weights: (0.1, 0.6, 0.3)*ck, normalized. */
	vbroadcastsd	.LC_d01(%rip), %ymm9
	vmulpd	%ymm5, %ymm9, %ymm9
	vbroadcastsd	.LC_d06(%rip), %ymm10
	vmulpd	%ymm6, %ymm10, %ymm10
	vbroadcastsd	.LC_d03(%rip), %ymm11
	vmulpd	%ymm7, %ymm11, %ymm11

	vmovapd	%ymm9, %ymm12
	vaddpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm11, %ymm12, %ymm12
	vdivpd	%ymm12, %ymm9, %ymm9
	vdivpd	%ymm12, %ymm10, %ymm10
	vdivpd	%ymm12, %ymm11, %ymm11

	/* r = w1*(2*s0-7*s1+11*s2) + ...; division by 6 is below. */
	vmovapd	%ymm0, %ymm8
	vaddpd	%ymm8, %ymm8, %ymm8
	vbroadcastsd	.LC_seven(%rip), %ymm12
	vmulpd	%ymm1, %ymm12, %ymm12
	vsubpd	%ymm12, %ymm8, %ymm8
	vbroadcastsd	.LC_eleven(%rip), %ymm12
	vmulpd	%ymm2, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm8, %ymm8
	vmulpd	%ymm9, %ymm8, %ymm8

	vmovapd	%ymm2, %ymm12
	vaddpd	%ymm12, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm12, %ymm12
	vaddpd	%ymm2, %ymm12, %ymm12
	vsubpd	%ymm1, %ymm12, %ymm12
	vaddpd	%ymm3, %ymm12, %ymm12
	vaddpd	%ymm3, %ymm12, %ymm12
	vmulpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm8, %ymm8

	vmovapd	%ymm3, %ymm12
	vaddpd	%ymm12, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm12, %ymm12
	vaddpd	%ymm3, %ymm12, %ymm12
	vaddpd	%ymm2, %ymm12, %ymm12
	vaddpd	%ymm2, %ymm12, %ymm12
	vsubpd	%ymm4, %ymm12, %ymm12
	vmulpd	%ymm11, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm8, %ymm8

	vbroadcastsd	.LC_one_sixth(%rip), %ymm12
	vmulpd	%ymm12, %ymm8, %ymm8	/* right-face r */

	/* Left-face weights: (0.3, 0.6, 0.1)*ck, normalized. */
	vbroadcastsd	.LC_d03(%rip), %ymm9
	vmulpd	%ymm5, %ymm9, %ymm9
	vbroadcastsd	.LC_d06(%rip), %ymm10
	vmulpd	%ymm6, %ymm10, %ymm10
	vbroadcastsd	.LC_d01(%rip), %ymm11
	vmulpd	%ymm7, %ymm11, %ymm11

	vmovapd	%ymm9, %ymm12
	vaddpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm11, %ymm12, %ymm12
	vdivpd	%ymm12, %ymm9, %ymm9
	vdivpd	%ymm12, %ymm10, %ymm10
	vdivpd	%ymm12, %ymm11, %ymm11

	/* l = w1*(-s0+5*s1+2*s2) + ...; division by 6 is below. */
	vmovapd	%ymm1, %ymm12
	vaddpd	%ymm12, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm12, %ymm12
	vaddpd	%ymm1, %ymm12, %ymm12
	vsubpd	%ymm0, %ymm12, %ymm12
	vaddpd	%ymm2, %ymm12, %ymm12
	vaddpd	%ymm2, %ymm12, %ymm12
	vmulpd	%ymm12, %ymm9, %ymm9

	vmovapd	%ymm2, %ymm12
	vaddpd	%ymm12, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm12, %ymm12
	vaddpd	%ymm2, %ymm12, %ymm12
	vaddpd	%ymm1, %ymm12, %ymm12
	vaddpd	%ymm1, %ymm12, %ymm12
	vsubpd	%ymm3, %ymm12, %ymm12
	vmulpd	%ymm10, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm9, %ymm9

	vbroadcastsd	.LC_eleven(%rip), %ymm12
	vmulpd	%ymm2, %ymm12, %ymm12
	vbroadcastsd	.LC_seven(%rip), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0	/* s0 is no longer needed */
	vsubpd	%ymm0, %ymm12, %ymm12
	vaddpd	%ymm4, %ymm12, %ymm12
	vaddpd	%ymm4, %ymm12, %ymm12
	vmulpd	%ymm11, %ymm12, %ymm12
	vaddpd	%ymm12, %ymm9, %ymm9

	vbroadcastsd	.LC_one_sixth(%rip), %ymm12
	vmulpd	%ymm12, %ymm9, %ymm9	/* left-face l */

	/* Flattening: value = f*value + (1-f)*s2. */
	vbroadcastsd	.LC_one(%rip), %ymm11
	vsubpd	%ymm15, %ymm11, %ymm11	/* 1-f */

	vmulpd	%ymm15, %ymm8, %ymm8
	vmulpd	%ymm2, %ymm11, %ymm12
	vaddpd	%ymm12, %ymm8, %ymm8

	vmulpd	%ymm15, %ymm9, %ymm9
	vmulpd	%ymm2, %ymm11, %ymm12
	vaddpd	%ymm12, %ymm9, %ymm9

	/* Monotonicity limiter: mask = ((r-s2)*(s2-l) <= 0). */
	vmovapd	%ymm8, %ymm10
	vsubpd	%ymm2, %ymm10, %ymm10
	vmovapd	%ymm2, %ymm11
	vsubpd	%ymm9, %ymm11, %ymm11
	vmulpd	%ymm11, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vcmppd	$2, %ymm11, %ymm10, %ymm10

	/* Select s2 where the mask is set, otherwise retain r and l. */
	vandnpd	%ymm8, %ymm10, %ymm8
	vandpd	%ymm10, %ymm2, %ymm11
	vorpd	%ymm11, %ymm8, %ymm8

	vandnpd	%ymm9, %ymm10, %ymm9
	vandpd	%ymm10, %ymm2, %ymm11
	vorpd	%ymm11, %ymm9, %ymm9

	vmovupd	%ymm9, (%rcx,%r10)	/* qm: left face */
	vmovupd	%ymm8, (%r8,%r10)	/* qp: right face */

	testq	%r10, %r10
	jne	.Lcell_finish
	movl	$24, %r10d
	jmp	.Lblock

.Lcell_finish:
	/* Density and pressure floors for both output states. */
	vmovsd	(%rcx), %xmm12
	vmaxsd	%xmm14, %xmm12, %xmm12
	vmovsd	%xmm12, (%rcx)
	vmovsd	(%r8), %xmm12
	vmaxsd	%xmm14, %xmm12, %xmm12
	vmovsd	%xmm12, (%r8)

	vmovsd	32(%rcx), %xmm12
	vmaxsd	%xmm13, %xmm12, %xmm12
	vmovsd	%xmm12, 32(%rcx)
	vmovsd	32(%r8), %xmm12
	vmaxsd	%xmm13, %xmm12, %xmm12
	vmovsd	%xmm12, 32(%r8)

	addq	$56, %rsi
	addq	$8, %rdx
	addq	$56, %rcx
	addq	$56, %r8
	decq	%rdi
	jne	.Lcell_loop

	vzeroupper
	ret
	.size	spark_weno, .-spark_weno

	.section	.rodata
	.p2align	3
.LC_13_12:
	.double	1.083333333333333333333333333333
.LC_quarter:
	.double	0.25
.LC_epsilon:
	.double	1.0e-36
.LC_one:
	.double	1.0
.LC_d01:
	.double	0.1
.LC_d06:
	.double	0.6
.LC_d03:
	.double	0.3
.LC_seven:
	.double	7.0
.LC_eleven:
	.double	11.0
.LC_one_sixth:
	.double	0.166666666666666666666666666667

	.p2align	5
.LC_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
