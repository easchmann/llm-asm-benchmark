	.section .rodata
	.p2align 4
.L_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 3
.L_zero:
	.double	0.0
.L_one:
	.double	1.0
.L_half:
	.double	0.5
.L_quarter:
	.double	0.25
.L_two:
	.double	2.0
.L_three:
	.double	3.0
.L_four:
	.double	4.0
.L_third:
	.double	0.333333333333333333333333333333
.L_sixth:
	.double	0.166666666666666666666666666667
.L_five_sixth:
	.double	0.833333333333333333333333333333
.L_seven_sixth:
	.double	1.166666666666666666666666666667
.L_eleven_sixth:
	.double	1.833333333333333333333333333333
.L_thirteen_twelfth:
	.double	1.083333333333333333333333333333
.L_085:
	.double	0.85
.L_075:
	.double	0.75
.L_flatden:
	.double	0.1
.L_g01:
	.double	0.1
.L_g03:
	.double	0.3
.L_g06:
	.double	0.6
.L_eta:
	.double	1.0e-99
.L_wenoeps:
	.double	1.0e-36

	.text
	.p2align 4
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* q */
	movq	%rdx, %r14		/* shock */
	movq	%r8, %r15		/* flux */

	/*
	 * Stack layout:
	 *   0..511       scalar temporaries and saved arguments
	 *   512..        Q+ array, (n+2) cells * 56 bytes
	 *                Q- array, (n+2) cells * 56 bytes
	 *                flattening array, (n+4) doubles
	 */
	movq	%r12, %rax
	imulq	$120, %rax, %rax
	addq	$768, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp

	movsd	%xmm0, 0(%rsp)		/* tiny */
	movsd	%xmm1, 8(%rsp)		/* smalldens */
	movsd	%xmm2, 16(%rsp)		/* smallpres */
	movsd	%xmm3, 24(%rsp)		/* cvisc */
	movq	%rcx, 32(%rsp)		/* hybrid */

	leaq	512(%rsp), %rbx		/* Q+ base */
	leaq	2(%r12), %rax
	imulq	$56, %rax, %rax
	leaq	(%rbx,%rax), %rdx	/* Q- base */
	movq	%rdx, 48(%rsp)
	leaq	(%rdx,%rax), %rcx	/* flattening base */
	movq	%rcx, 56(%rsp)

	/* Compute f~_j for j = -2, ..., n+1. */
	movq	%rcx, %r8
	leaq	112(%r13), %r9		/* q cell -2 */
	leaq	4(%r12), %rcx
.Lflatten_loop:
	movsd	88(%r9), %xmm0		/* p[j+1] - p[j-1] */
	subsd	-24(%r9), %xmm0
	andpd	.L_absmask(%rip), %xmm0	/* Delta p */

	movsd	144(%r9), %xmm1		/* p[j+2] - p[j-2] */
	subsd	-80(%r9), %xmm1
	andpd	.L_absmask(%rip), %xmm1
	maxsd	.L_eta(%rip), %xmm1

	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* b */

	movsd	.L_085(%rip), %xmm3
	subsd	%xmm2, %xmm3
	divsd	.L_flatden(%rip), %xmm3
	minsd	.L_one(%rip), %xmm3
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm3		/* a */

	movsd	40(%r9), %xmm4		/* gamma[j] * p[j] */
	mulsd	32(%r9), %xmm4
	movsd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5		/* Z */

	movsd	.L_075(%rip), %xmm4
	subsd	%xmm5, %xmm4
	divsd	.L_half(%rip), %xmm4
	minsd	.L_one(%rip), %xmm4
	maxsd	%xmm4, %xmm3

	movsd	64(%r9), %xmm0		/* u[j+1] */
	comisd	-48(%r9), %xmm0		/* compare with u[j-1] */
	jb	.Lflatten_store
	movsd	.L_one(%rip), %xmm3
.Lflatten_store:
	movsd	%xmm3, (%r8)
	addq	$8, %r8
	addq	$56, %r9
	decq	%rcx
	jnz	.Lflatten_loop

	/*
	 * Reconstruct all seven variables for C = -1, ..., n.
	 * Polynomials and nonlinear weights are scalar temporaries at 64..184.
	 */
	movq	56(%rsp), %r10		/* f~[C-1] */
	leaq	168(%r13), %r9		/* q cell C, initially C=-1 */
	movq	%rbx, %r11		/* current Q+ cell */
	movq	48(%rsp), %rdx		/* current Q- cell */
	leaq	2(%r12), %rdi		/* cell count */
.Lrecon_cell:
	movsd	(%r10), %xmm0
	minsd	8(%r10), %xmm0
	minsd	16(%r10), %xmm0
	movsd	%xmm0, 40(%rsp)		/* f_C */

	xorl	%r8d, %r8d		/* variable byte offset */
.Lrecon_variable:
	movsd	-112(%r9,%r8), %xmm0	/* q[-2] */
	movsd	-56(%r9,%r8), %xmm1	/* q[-1] */
	movsd	(%r9,%r8), %xmm2	/* q[0] */
	movsd	56(%r9,%r8), %xmm3	/* q[1] */
	movsd	112(%r9,%r8), %xmm4	/* q[2] */

	/* P1 = q[-2]/3 - 7 q[-1]/6 + 11 q[0]/6. */
	movsd	%xmm0, %xmm5
	mulsd	.L_third(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.L_seven_sixth(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.L_eleven_sixth(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 64(%rsp)

	/* P2 = -q[-1]/6 + 5 q[0]/6 + q[1]/3. */
	movsd	%xmm2, %xmm5
	mulsd	.L_five_sixth(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.L_sixth(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.L_third(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 72(%rsp)

	/* P3 = q[0]/3 + 5 q[1]/6 - q[2]/6. */
	movsd	%xmm2, %xmm5
	mulsd	.L_third(%rip), %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.L_five_sixth(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm4, %xmm6
	mulsd	.L_sixth(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, 80(%rsp)

	/* M1 = -q[-2]/6 + 5 q[-1]/6 + q[0]/3. */
	movsd	%xmm1, %xmm5
	mulsd	.L_five_sixth(%rip), %xmm5
	movsd	%xmm0, %xmm6
	mulsd	.L_sixth(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.L_third(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 88(%rsp)

	/* M2 = q[-1]/3 + 5 q[0]/6 - q[1]/6. */
	movsd	%xmm1, %xmm5
	mulsd	.L_third(%rip), %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.L_five_sixth(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.L_sixth(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, 96(%rsp)

	/* M3 = 11 q[0]/6 - 7 q[1]/6 + q[2]/3. */
	movsd	%xmm2, %xmm5
	mulsd	.L_eleven_sixth(%rip), %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.L_seven_sixth(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm4, %xmm6
	mulsd	.L_third(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 104(%rsp)

	/* beta1. */
	movsd	%xmm0, %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.L_two(%rip), %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5

	movsd	%xmm0, %xmm6
	movsd	%xmm1, %xmm7
	mulsd	.L_four(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.L_three(%rip), %xmm7
	addsd	%xmm7, %xmm6
	mulsd	%xmm6, %xmm6

	mulsd	.L_thirteen_twelfth(%rip), %xmm5
	mulsd	.L_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 112(%rsp)

	/* beta2. */
	movsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.L_two(%rip), %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5
	mulsd	%xmm5, %xmm5

	movsd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6

	mulsd	.L_thirteen_twelfth(%rip), %xmm5
	mulsd	.L_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 120(%rsp)

	/* beta3. */
	movsd	%xmm2, %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.L_two(%rip), %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5
	mulsd	%xmm5, %xmm5

	movsd	%xmm2, %xmm6
	mulsd	.L_three(%rip), %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.L_four(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm6

	mulsd	.L_thirteen_twelfth(%rip), %xmm5
	mulsd	.L_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 128(%rsp)

	/* tau5 = |beta1-beta3|. */
	movsd	112(%rsp), %xmm0
	subsd	128(%rsp), %xmm0
	andpd	.L_absmask(%rip), %xmm0
	movsd	%xmm0, 136(%rsp)

	xorpd	%xmm7, %xmm7		/* sum of plus alphas */
	xorpd	%xmm8, %xmm8		/* sum of minus alphas */

	/* k=1: g+ = 0.1, g- = 0.3. */
	movsd	112(%rsp), %xmm0
	addsd	.L_wenoeps(%rip), %xmm0
	movsd	136(%rsp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_one(%rip), %xmm1
	movsd	%xmm1, %xmm2
	mulsd	.L_g01(%rip), %xmm2
	movsd	%xmm2, 144(%rsp)
	addsd	%xmm2, %xmm7
	movsd	%xmm1, %xmm3
	mulsd	.L_g03(%rip), %xmm3
	movsd	%xmm3, 168(%rsp)
	addsd	%xmm3, %xmm8

	/* k=2: g+ = g- = 0.6. */
	movsd	120(%rsp), %xmm0
	addsd	.L_wenoeps(%rip), %xmm0
	movsd	136(%rsp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_one(%rip), %xmm1
	movsd	%xmm1, %xmm2
	mulsd	.L_g06(%rip), %xmm2
	movsd	%xmm2, 152(%rsp)
	addsd	%xmm2, %xmm7
	movsd	%xmm1, %xmm3
	mulsd	.L_g06(%rip), %xmm3
	movsd	%xmm3, 176(%rsp)
	addsd	%xmm3, %xmm8

	/* k=3: g+ = 0.3, g- = 0.1. */
	movsd	128(%rsp), %xmm0
	addsd	.L_wenoeps(%rip), %xmm0
	movsd	136(%rsp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_one(%rip), %xmm1
	movsd	%xmm1, %xmm2
	mulsd	.L_g03(%rip), %xmm2
	movsd	%xmm2, 160(%rsp)
	addsd	%xmm2, %xmm7
	movsd	%xmm1, %xmm3
	mulsd	.L_g01(%rip), %xmm3
	movsd	%xmm3, 184(%rsp)
	addsd	%xmm3, %xmm8

	/* Weighted plus polynomial. */
	movsd	144(%rsp), %xmm0
	mulsd	64(%rsp), %xmm0
	movsd	152(%rsp), %xmm1
	mulsd	72(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	160(%rsp), %xmm1
	mulsd	80(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0

	/* Weighted minus polynomial. */
	movsd	168(%rsp), %xmm2
	mulsd	88(%rsp), %xmm2
	movsd	176(%rsp), %xmm1
	mulsd	96(%rsp), %xmm1
	addsd	%xmm1, %xmm2
	movsd	184(%rsp), %xmm1
	mulsd	104(%rsp), %xmm1
	addsd	%xmm1, %xmm2
	divsd	%xmm8, %xmm2

	/* Flattening blend. */
	movsd	(%r9,%r8), %xmm6	/* q0 */
	movsd	40(%rsp), %xmm4		/* f */
	movsd	.L_one(%rip), %xmm5
	subsd	%xmm4, %xmm5		/* 1-f */

	mulsd	%xmm4, %xmm0
	movsd	%xmm6, %xmm1
	mulsd	%xmm5, %xmm1
	addsd	%xmm1, %xmm0		/* q+ */

	mulsd	%xmm4, %xmm2
	movsd	%xmm6, %xmm1
	mulsd	%xmm5, %xmm1
	addsd	%xmm1, %xmm2		/* q- */

	/* If (q+ - q0)(q0 - q-) <= 0, use q0 on both sides. */
	movsd	%xmm0, %xmm7
	subsd	%xmm6, %xmm7
	movsd	%xmm6, %xmm8
	subsd	%xmm2, %xmm8
	mulsd	%xmm8, %xmm7
	xorpd	%xmm8, %xmm8
	comisd	%xmm8, %xmm7
	jbe	.Lrecon_fallback

	movsd	%xmm0, (%r11,%r8)
	movsd	%xmm2, (%rdx,%r8)
	jmp	.Lrecon_next_variable
.Lrecon_fallback:
	movsd	%xmm6, (%r11,%r8)
	movsd	%xmm6, (%rdx,%r8)
.Lrecon_next_variable:
	addq	$8, %r8
	cmpq	$56, %r8
	jne	.Lrecon_variable

	addq	$56, %r9
	addq	$8, %r10
	addq	$56, %r11
	addq	$56, %rdx
	decq	%rdi
	jnz	.Lrecon_cell

	/* Prepare face traversal. */
	movq	%rbx, %r8		/* Q+[f-1] */
	movq	48(%rsp), %r9
	addq	$56, %r9		/* Q-[f] */
	leaq	168(%r13), %r10		/* raw cell f-1 */
	movq	%r14, %r11		/* &shock[f] */
	leaq	1(%r12), %r12		/* n+1 faces */

	/*
	 * Face temporaries:
	 *   L state 48..104, R state 112..168
	 *   SL/SR/q*/p* 176..200
	 *   UL 208..240, UR 248..280
	 *   FL 288..320, FR 328..360, result 368..400
	 *   sound speeds and general temporaries 408..456
	 *   U* 464..496
	 */
.Lface_loop:
	movq	(%r11), %rax
	orq	8(%r11), %rax
	movq	%rax, 40(%rsp)		/* H */

	/* Left reconstructed state, with density and pressure floors. */
	movsd	0(%r8), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 48(%rsp)
	movsd	8(%r8), %xmm0
	movsd	%xmm0, 56(%rsp)
	movsd	16(%r8), %xmm0
	movsd	%xmm0, 64(%rsp)
	movsd	24(%r8), %xmm0
	movsd	%xmm0, 72(%rsp)
	movsd	32(%r8), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 80(%rsp)
	movsd	40(%r8), %xmm0
	movsd	%xmm0, 88(%rsp)
	movsd	48(%r8), %xmm0
	movsd	%xmm0, 96(%rsp)

	/* Right reconstructed state. */
	movsd	0(%r9), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 112(%rsp)
	movsd	8(%r9), %xmm0
	movsd	%xmm0, 120(%rsp)
	movsd	16(%r9), %xmm0
	movsd	%xmm0, 128(%rsp)
	movsd	24(%r9), %xmm0
	movsd	%xmm0, 136(%rsp)
	movsd	32(%r9), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 144(%rsp)
	movsd	40(%r9), %xmm0
	movsd	%xmm0, 152(%rsp)
	movsd	48(%r9), %xmm0
	movsd	%xmm0, 160(%rsp)

	/* Vacuum/small-state test on either side. */
	movsd	48(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lface_check_lp
	comisd	0(%rsp), %xmm0
	jb	.Lzero_riemann
.Lface_check_lp:
	movsd	80(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jbe	.Lface_check_rr
	comisd	0(%rsp), %xmm0
	jb	.Lzero_riemann
.Lface_check_rr:
	movsd	112(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jbe	.Lface_check_rp
	comisd	0(%rsp), %xmm0
	jb	.Lzero_riemann
.Lface_check_rp:
	movsd	144(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jbe	.Lriemann_states
	comisd	0(%rsp), %xmm0
	jb	.Lzero_riemann

.Lriemann_states:
	/* Left total energy. */
	movsd	56(%rsp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	64(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	72(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.L_half(%rip), %xmm0
	mulsd	48(%rsp), %xmm0
	addsd	96(%rsp), %xmm0
	movsd	%xmm0, 104(%rsp)

	/* Right total energy. */
	movsd	120(%rsp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	128(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	136(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.L_half(%rip), %xmm0
	mulsd	112(%rsp), %xmm0
	addsd	160(%rsp), %xmm0
	movsd	%xmm0, 168(%rsp)

	/* Physical conserved states UL and UR (including transverse momenta). */
	movsd	48(%rsp), %xmm0
	movsd	%xmm0, 208(%rsp)
	mulsd	56(%rsp), %xmm0
	movsd	%xmm0, 216(%rsp)
	movsd	%xmm0, 288(%rsp)	/* FL mass */
	movsd	48(%rsp), %xmm0
	mulsd	64(%rsp), %xmm0
	movsd	%xmm0, 224(%rsp)
	movsd	48(%rsp), %xmm0
	mulsd	72(%rsp), %xmm0
	movsd	%xmm0, 232(%rsp)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 240(%rsp)

	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 248(%rsp)
	mulsd	120(%rsp), %xmm0
	movsd	%xmm0, 256(%rsp)
	movsd	%xmm0, 328(%rsp)	/* FR mass */
	movsd	112(%rsp), %xmm0
	mulsd	128(%rsp), %xmm0
	movsd	%xmm0, 264(%rsp)
	movsd	112(%rsp), %xmm0
	mulsd	136(%rsp), %xmm0
	movsd	%xmm0, 272(%rsp)
	movsd	168(%rsp), %xmm0
	movsd	%xmm0, 280(%rsp)

	/* FL and FR. */
	movsd	216(%rsp), %xmm0
	mulsd	56(%rsp), %xmm0
	addsd	80(%rsp), %xmm0
	movsd	%xmm0, 296(%rsp)
	movsd	216(%rsp), %xmm0
	mulsd	64(%rsp), %xmm0
	movsd	%xmm0, 304(%rsp)
	movsd	216(%rsp), %xmm0
	mulsd	72(%rsp), %xmm0
	movsd	%xmm0, 312(%rsp)
	movsd	104(%rsp), %xmm0
	addsd	80(%rsp), %xmm0
	mulsd	56(%rsp), %xmm0
	movsd	%xmm0, 320(%rsp)

	movsd	256(%rsp), %xmm0
	mulsd	120(%rsp), %xmm0
	addsd	144(%rsp), %xmm0
	movsd	%xmm0, 336(%rsp)
	movsd	256(%rsp), %xmm0
	mulsd	128(%rsp), %xmm0
	movsd	%xmm0, 344(%rsp)
	movsd	256(%rsp), %xmm0
	mulsd	136(%rsp), %xmm0
	movsd	%xmm0, 352(%rsp)
	movsd	168(%rsp), %xmm0
	addsd	144(%rsp), %xmm0
	mulsd	120(%rsp), %xmm0
	movsd	%xmm0, 360(%rsp)

	/* Sound speeds. */
	movsd	88(%rsp), %xmm0
	mulsd	80(%rsp), %xmm0
	divsd	48(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 408(%rsp)

	movsd	152(%rsp), %xmm0
	mulsd	144(%rsp), %xmm0
	divsd	112(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 416(%rsp)

	/* SL and SR. */
	movsd	56(%rsp), %xmm0
	subsd	408(%rsp), %xmm0
	movsd	120(%rsp), %xmm1
	subsd	416(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 176(%rsp)

	movsd	56(%rsp), %xmm0
	addsd	408(%rsp), %xmm0
	movsd	120(%rsp), %xmm1
	addsd	416(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 184(%rsp)

	/* Hybrid shocked faces use HLL instead of HLLC. */
	cmpq	$0, 32(%rsp)
	je	.Lstandard_riemann
	cmpq	$0, 40(%rsp)
	je	.Lstandard_riemann

	movsd	176(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lcopy_fl
	movsd	184(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lcopy_fr

	/* Full five-component HLL flux. */
	movsd	184(%rsp), %xmm0
	mulsd	176(%rsp), %xmm0
	movsd	%xmm0, 424(%rsp)	/* SR*SL */
	movsd	184(%rsp), %xmm0
	subsd	176(%rsp), %xmm0
	movsd	%xmm0, 432(%rsp)	/* SR-SL */

	xorl	%ecx, %ecx
.Lhll_component:
	movsd	288(%rsp,%rcx), %xmm0
	mulsd	184(%rsp), %xmm0	/* SR*FL */
	movsd	328(%rsp,%rcx), %xmm1
	mulsd	176(%rsp), %xmm1	/* SL*FR */
	subsd	%xmm1, %xmm0
	movsd	248(%rsp,%rcx), %xmm1
	subsd	208(%rsp,%rcx), %xmm1
	mulsd	424(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	432(%rsp), %xmm0
	movsd	%xmm0, 368(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.Lhll_component
	jmp	.Lafter_riemann

.Lstandard_riemann:
	/* AR = rhoR*(SR-uR), AL = rhoL*(SL-uL). */
	movsd	184(%rsp), %xmm0
	subsd	120(%rsp), %xmm0
	mulsd	112(%rsp), %xmm0
	movsd	%xmm0, 424(%rsp)

	movsd	176(%rsp), %xmm1
	subsd	56(%rsp), %xmm1
	mulsd	48(%rsp), %xmm1
	movsd	%xmm1, 432(%rsp)

	/* Contact speed q*. */
	movsd	424(%rsp), %xmm2
	mulsd	120(%rsp), %xmm2
	movsd	432(%rsp), %xmm3
	mulsd	56(%rsp), %xmm3
	subsd	%xmm3, %xmm2
	addsd	80(%rsp), %xmm2
	subsd	144(%rsp), %xmm2
	movsd	424(%rsp), %xmm4
	subsd	432(%rsp), %xmm4
	divsd	%xmm4, %xmm2
	movsd	%xmm2, 192(%rsp)

	/* p* = AL*(q*-uL)+pL. */
	movsd	%xmm2, %xmm0
	subsd	56(%rsp), %xmm0
	mulsd	432(%rsp), %xmm0
	addsd	80(%rsp), %xmm0
	movsd	%xmm0, 200(%rsp)

	movsd	176(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lcopy_fl			/* SL >= 0 */

	movsd	192(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lstar_left			/* q* >= 0 */

	movsd	184(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lstar_right			/* SR >= 0 */
	jmp	.Lcopy_fr

.Lstar_left:
	/* NL and DL. */
	movsd	176(%rsp), %xmm0
	subsd	56(%rsp), %xmm0
	movsd	%xmm0, 408(%rsp)
	movsd	176(%rsp), %xmm0
	subsd	192(%rsp), %xmm0
	movsd	%xmm0, 416(%rsp)

	/* fac = rhoL*NL/DL = rho*_L. */
	movsd	48(%rsp), %xmm0
	mulsd	408(%rsp), %xmm0
	divsd	416(%rsp), %xmm0
	movsd	%xmm0, 424(%rsp)
	movsd	%xmm0, 464(%rsp)

	movsd	424(%rsp), %xmm0
	mulsd	192(%rsp), %xmm0
	movsd	%xmm0, 472(%rsp)
	movsd	424(%rsp), %xmm0
	mulsd	64(%rsp), %xmm0
	movsd	%xmm0, 480(%rsp)
	movsd	424(%rsp), %xmm0
	mulsd	72(%rsp), %xmm0
	movsd	%xmm0, 488(%rsp)

	/* Starred left energy. */
	movsd	104(%rsp), %xmm0
	mulsd	408(%rsp), %xmm0
	movsd	200(%rsp), %xmm1
	mulsd	192(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	80(%rsp), %xmm1
	mulsd	56(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	divsd	416(%rsp), %xmm0
	movsd	%xmm0, 496(%rsp)

	xorl	%ecx, %ecx
.Lstar_left_component:
	movsd	464(%rsp,%rcx), %xmm0
	subsd	208(%rsp,%rcx), %xmm0
	mulsd	176(%rsp), %xmm0
	addsd	288(%rsp,%rcx), %xmm0
	movsd	%xmm0, 368(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.Lstar_left_component
	jmp	.Lafter_riemann

.Lstar_right:
	/* NR and DR. */
	movsd	184(%rsp), %xmm0
	subsd	120(%rsp), %xmm0
	movsd	%xmm0, 408(%rsp)
	movsd	184(%rsp), %xmm0
	subsd	192(%rsp), %xmm0
	movsd	%xmm0, 416(%rsp)

	/* fac = rhoR*NR/DR = rho*_R. */
	movsd	112(%rsp), %xmm0
	mulsd	408(%rsp), %xmm0
	divsd	416(%rsp), %xmm0
	movsd	%xmm0, 424(%rsp)
	movsd	%xmm0, 464(%rsp)

	movsd	424(%rsp), %xmm0
	mulsd	192(%rsp), %xmm0
	movsd	%xmm0, 472(%rsp)
	movsd	424(%rsp), %xmm0
	mulsd	128(%rsp), %xmm0
	movsd	%xmm0, 480(%rsp)
	movsd	424(%rsp), %xmm0
	mulsd	136(%rsp), %xmm0
	movsd	%xmm0, 488(%rsp)

	/* Starred right energy. */
	movsd	168(%rsp), %xmm0
	mulsd	408(%rsp), %xmm0
	movsd	200(%rsp), %xmm1
	mulsd	192(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	144(%rsp), %xmm1
	mulsd	120(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	divsd	416(%rsp), %xmm0
	movsd	%xmm0, 496(%rsp)

	xorl	%ecx, %ecx
.Lstar_right_component:
	movsd	464(%rsp,%rcx), %xmm0
	subsd	248(%rsp,%rcx), %xmm0
	mulsd	184(%rsp), %xmm0
	addsd	328(%rsp,%rcx), %xmm0
	movsd	%xmm0, 368(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.Lstar_right_component
	jmp	.Lafter_riemann

.Lcopy_fl:
	xorl	%ecx, %ecx
.Lcopy_fl_loop:
	movsd	288(%rsp,%rcx), %xmm0
	movsd	%xmm0, 368(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.Lcopy_fl_loop
	jmp	.Lafter_riemann

.Lcopy_fr:
	xorl	%ecx, %ecx
.Lcopy_fr_loop:
	movsd	328(%rsp,%rcx), %xmm0
	movsd	%xmm0, 368(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.Lcopy_fr_loop
	jmp	.Lafter_riemann

.Lzero_riemann:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 368(%rsp)
	movsd	%xmm0, 376(%rsp)
	movsd	%xmm0, 384(%rsp)
	movsd	%xmm0, 392(%rsp)
	movsd	%xmm0, 400(%rsp)

.Lafter_riemann:
	/* nu = cvisc * max(u_A-u_B, 0), using unreconstructed cells. */
	movsd	8(%r10), %xmm0
	subsd	64(%r10), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	24(%rsp), %xmm0
	movsd	%xmm0, 424(%rsp)

	/* Raw total energy in cell A. */
	movsd	8(%r10), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%r10), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%r10), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.L_half(%rip), %xmm0
	mulsd	0(%r10), %xmm0
	addsd	48(%r10), %xmm0
	movsd	%xmm0, 432(%rsp)

	/* Raw total energy in cell B. */
	movsd	64(%r10), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	72(%r10), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	80(%r10), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.L_half(%rip), %xmm0
	mulsd	56(%r10), %xmm0
	addsd	104(%r10), %xmm0
	movsd	%xmm0, 440(%rsp)

	/* Mass viscosity term: nu*(rhoA-rhoB). */
	movsd	0(%r10), %xmm0
	subsd	56(%r10), %xmm0
	mulsd	424(%rsp), %xmm0
	movsd	368(%rsp), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 368(%rsp)

	/* X-momentum viscosity term: nu*(rhoA*uA-rhoB*uB). */
	movsd	0(%r10), %xmm0
	mulsd	8(%r10), %xmm0
	movsd	56(%r10), %xmm1
	mulsd	64(%r10), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	424(%rsp), %xmm0
	movsd	376(%rsp), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 376(%rsp)

	/* Energy viscosity term: nu*(EA-EB). */
	movsd	432(%rsp), %xmm0
	subsd	440(%rsp), %xmm0
	mulsd	424(%rsp), %xmm0
	movsd	400(%rsp), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 400(%rsp)

	/* Store all five flux components. */
	xorl	%ecx, %ecx
.Lstore_flux:
	movsd	368(%rsp,%rcx), %xmm0
	movsd	%xmm0, (%r15,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.Lstore_flux

	addq	$56, %r8
	addq	$56, %r9
	addq	$56, %r10
	addq	$8, %r11
	addq	$40, %r15
	decq	%r12
	jnz	.Lface_loop

	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section .note.GNU-stack,"",@progbits
