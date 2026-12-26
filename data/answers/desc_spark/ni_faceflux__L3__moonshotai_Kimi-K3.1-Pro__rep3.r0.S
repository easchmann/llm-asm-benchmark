	.text
	.globl	ni_faceflux
	.type	ni_faceflux,@function

	.equ	L_TINY,    -48
	.equ	L_SMALLD,  -56
	.equ	L_SMALLP,  -64
	.equ	L_CVISC,   -72
	.equ	L_HYBRID,  -80
	.equ	L_COEF,    -88
	.equ	L_AL,      -96
	.equ	L_AR,     -104
	.equ	L_SL,     -112
	.equ	L_SR,     -120
	.equ	L_QS,     -128
	.equ	L_PS,     -136
	.equ	L_S,      -144
	.equ	L_NU,     -152

	.equ	L_UL,     -208
	.equ	L_UR,     -256
	.equ	L_FL,     -304
	.equ	L_FR,     -352

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$384, %rsp

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* q */
	movq	%rdx, %r14		/* shock */
	movq	%rcx, L_HYBRID(%rbp)
	movq	%r8,  %r15		/* flux */
	movsd	%xmm0, L_TINY(%rbp)
	movsd	%xmm1, L_SMALLD(%rbp)
	movsd	%xmm2, L_SMALLP(%rbp)
	movsd	%xmm3, L_CVISC(%rbp)

	/*
	 * Reconstructed states for cells -1 through n.
	 * Each cell uses 14 doubles: right state, then left state.
	 */
	leaq	2(%r12), %rax
	imulq	$112, %rax, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, %rbx

	leaq	2(%r12), %r9		/* n+2 cells */
	leaq	112(%r13), %r10		/* q cell -1 */
	movq	%rbx, %r11		/* current reconstructed cell */

.Lcell_loop:
	/* Pressure-flattening coefficient. */
	movsd	88(%r10), %xmm0		/* p[c+1] - p[c-1] */
	subsd	-24(%r10), %xmm0
	andpd	.Labs_mask(%rip), %xmm0	/* d */

	movsd	144(%r10), %xmm1	/* p[c+2] - p[c-2] */
	subsd	-80(%r10), %xmm1
	andpd	.Labs_mask(%rip), %xmm1
	maxsd	.Lc_1em99(%rip), %xmm1

	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* b */

	movsd	32(%r10), %xmm1
	mulsd	40(%r10), %xmm1		/* gamma[c] * p[c] */
	movsd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3		/* z */

	movsd	64(%r10), %xmm4		/* u[c+1] */
	comisd	8(%r10), %xmm4		/* compare with u[c] */
	jnb	.Lcoef_one

	movsd	.Lc_085(%rip), %xmm4
	subsd	%xmm2, %xmm4
	divsd	.Lc_010(%rip), %xmm4
	xorpd	%xmm5, %xmm5
	maxsd	%xmm5, %xmm4
	minsd	.Lc_one(%rip), %xmm4

	movsd	.Lc_075(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	.Lc_half(%rip), %xmm6
	minsd	.Lc_one(%rip), %xmm6

	maxsd	%xmm6, %xmm4
	minsd	.Lc_one(%rip), %xmm4
	movsd	%xmm4, L_COEF(%rbp)
	jmp	.Lcoef_done

.Lcoef_one:
	movsd	.Lc_one(%rip), %xmm4
	movsd	%xmm4, L_COEF(%rbp)

.Lcoef_done:
	xorl	%r8d, %r8d		/* variable number */

.Lvariable_loop:
	leaq	(%r10,%r8,8), %rax
	movsd	-112(%rax), %xmm0	/* s0 */
	movsd	-56(%rax), %xmm1	/* s1 */
	movsd	0(%rax), %xmm2		/* s2 */
	movsd	56(%rax), %xmm3		/* s3 */
	movsd	112(%rax), %xmm4	/* s4 */

	/* b1 = 13/12*A1^2 + 1/4*B1^2. */
	movsd	%xmm0, %xmm8
	movsd	%xmm1, %xmm9
	addsd	%xmm9, %xmm9
	subsd	%xmm9, %xmm8
	addsd	%xmm2, %xmm8		/* A1 */

	movsd	%xmm0, %xmm9
	movsd	%xmm1, %xmm10
	mulsd	.Lc_four(%rip), %xmm10
	subsd	%xmm10, %xmm9
	movsd	%xmm2, %xmm10
	mulsd	.Lc_three(%rip), %xmm10
	addsd	%xmm10, %xmm9		/* B1 */

	mulsd	%xmm8, %xmm8
	mulsd	.Lc_13_12(%rip), %xmm8
	mulsd	%xmm9, %xmm9
	mulsd	.Lc_quarter(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movsd	%xmm8, %xmm5		/* b1 */

	/* b2. */
	movsd	%xmm1, %xmm8
	movsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm9
	subsd	%xmm9, %xmm8
	addsd	%xmm3, %xmm8		/* A2 */

	movsd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9		/* B2 */

	mulsd	%xmm8, %xmm8
	mulsd	.Lc_13_12(%rip), %xmm8
	mulsd	%xmm9, %xmm9
	mulsd	.Lc_quarter(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movsd	%xmm8, %xmm6		/* b2 */

	/* b3. */
	movsd	%xmm2, %xmm8
	movsd	%xmm3, %xmm9
	addsd	%xmm9, %xmm9
	subsd	%xmm9, %xmm8
	addsd	%xmm4, %xmm8		/* A3 */

	movsd	%xmm2, %xmm9
	mulsd	.Lc_three(%rip), %xmm9
	movsd	%xmm3, %xmm10
	mulsd	.Lc_four(%rip), %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm4, %xmm9		/* B3 */

	mulsd	%xmm8, %xmm8
	mulsd	.Lc_13_12(%rip), %xmm8
	mulsd	%xmm9, %xmm9
	mulsd	.Lc_quarter(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movsd	%xmm8, %xmm7		/* b3 */

	/* tau and the three nonlinear coefficients. */
	movsd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	andpd	.Labs_mask(%rip), %xmm8	/* tau */

	movsd	%xmm8, %xmm9
	movsd	%xmm5, %xmm10
	addsd	.Lc_1em36(%rip), %xmm10
	divsd	%xmm10, %xmm9
	addsd	.Lc_one(%rip), %xmm9	/* c1 */

	movsd	%xmm8, %xmm10
	movsd	%xmm6, %xmm11
	addsd	.Lc_1em36(%rip), %xmm11
	divsd	%xmm11, %xmm10
	addsd	.Lc_one(%rip), %xmm10	/* c2 */

	movsd	%xmm8, %xmm11
	movsd	%xmm7, %xmm12
	addsd	.Lc_1em36(%rip), %xmm12
	divsd	%xmm12, %xmm11
	addsd	.Lc_one(%rip), %xmm11	/* c3 */

	/* Right-face weights: 0.1*c1, 0.6*c2, 0.3*c3. */
	movsd	%xmm9, %xmm12
	mulsd	.Lc_01(%rip), %xmm12
	movsd	%xmm10, %xmm13
	mulsd	.Lc_06(%rip), %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm11, %xmm13
	mulsd	.Lc_03(%rip), %xmm13
	addsd	%xmm13, %xmm12		/* right denominator */

	/* (2*s0 - 7*s1 + 11*s2)/6. */
	movsd	%xmm0, %xmm5
	mulsd	.Lc_two(%rip), %xmm5
	movsd	%xmm1, %xmm13
	mulsd	.Lc_seven(%rip), %xmm13
	subsd	%xmm13, %xmm5
	movsd	%xmm2, %xmm13
	mulsd	.Lc_eleven(%rip), %xmm13
	addsd	%xmm13, %xmm5
	divsd	.Lc_six(%rip), %xmm5

	movsd	%xmm9, %xmm14
	mulsd	.Lc_01(%rip), %xmm14
	mulsd	%xmm5, %xmm14

	/* (-s1 + 5*s2 + 2*s3)/6. */
	movsd	%xmm2, %xmm5
	mulsd	.Lc_five(%rip), %xmm5
	movsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm5
	subsd	%xmm1, %xmm5
	divsd	.Lc_six(%rip), %xmm5

	movsd	%xmm10, %xmm13
	mulsd	.Lc_06(%rip), %xmm13
	mulsd	%xmm5, %xmm13
	addsd	%xmm13, %xmm14

	/* (2*s2 + 5*s3 - s4)/6. */
	movsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm5
	movsd	%xmm3, %xmm13
	mulsd	.Lc_five(%rip), %xmm13
	addsd	%xmm13, %xmm5
	subsd	%xmm4, %xmm5
	divsd	.Lc_six(%rip), %xmm5

	movsd	%xmm11, %xmm13
	mulsd	.Lc_03(%rip), %xmm13
	mulsd	%xmm5, %xmm13
	addsd	%xmm13, %xmm14

	movsd	%xmm14, %xmm8
	divsd	%xmm12, %xmm8		/* reconstructed right value */

	/* Left-face weights: 0.3*c1, 0.6*c2, 0.1*c3. */
	movsd	%xmm9, %xmm12
	mulsd	.Lc_03(%rip), %xmm12
	movsd	%xmm10, %xmm13
	mulsd	.Lc_06(%rip), %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm11, %xmm13
	mulsd	.Lc_01(%rip), %xmm13
	addsd	%xmm13, %xmm12		/* left denominator */

	/* (-s0 + 5*s1 + 2*s2)/6. */
	movsd	%xmm1, %xmm5
	mulsd	.Lc_five(%rip), %xmm5
	movsd	%xmm2, %xmm13
	addsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm5
	subsd	%xmm0, %xmm5
	divsd	.Lc_six(%rip), %xmm5

	movsd	%xmm9, %xmm14
	mulsd	.Lc_03(%rip), %xmm14
	mulsd	%xmm5, %xmm14

	/* (2*s1 + 5*s2 - s3)/6. */
	movsd	%xmm1, %xmm5
	addsd	%xmm5, %xmm5
	movsd	%xmm2, %xmm13
	mulsd	.Lc_five(%rip), %xmm13
	addsd	%xmm13, %xmm5
	subsd	%xmm3, %xmm5
	divsd	.Lc_six(%rip), %xmm5

	movsd	%xmm10, %xmm13
	mulsd	.Lc_06(%rip), %xmm13
	mulsd	%xmm5, %xmm13
	addsd	%xmm13, %xmm14

	/* (11*s2 - 7*s3 + 2*s4)/6. */
	movsd	%xmm2, %xmm5
	mulsd	.Lc_eleven(%rip), %xmm5
	movsd	%xmm3, %xmm13
	mulsd	.Lc_seven(%rip), %xmm13
	subsd	%xmm13, %xmm5
	movsd	%xmm4, %xmm13
	addsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm5
	divsd	.Lc_six(%rip), %xmm5

	movsd	%xmm11, %xmm13
	mulsd	.Lc_01(%rip), %xmm13
	mulsd	%xmm5, %xmm13
	addsd	%xmm13, %xmm14
	divsd	%xmm12, %xmm14		/* reconstructed left value */

	/* Mix with s2 using the flattening coefficient. */
	movsd	L_COEF(%rbp), %xmm15
	mulsd	%xmm15, %xmm8
	movsd	.Lc_one(%rip), %xmm13
	subsd	%xmm15, %xmm13		/* 1-coefficient */
	movsd	%xmm2, %xmm12
	mulsd	%xmm13, %xmm12
	addsd	%xmm12, %xmm8

	mulsd	%xmm15, %xmm14
	movsd	%xmm2, %xmm12
	mulsd	%xmm13, %xmm12
	addsd	%xmm12, %xmm14

	/* Monotonicity test. */
	movsd	%xmm8, %xmm12
	subsd	%xmm2, %xmm12
	movsd	%xmm2, %xmm13
	subsd	%xmm14, %xmm13
	mulsd	%xmm13, %xmm12
	xorpd	%xmm13, %xmm13
	comisd	%xmm13, %xmm12
	jbe	.Lrecon_use_s2
	jmp	.Lrecon_clamp

.Lrecon_use_s2:
	movsd	%xmm2, %xmm8
	movsd	%xmm2, %xmm14

.Lrecon_clamp:
	testq	%r8, %r8
	jne	.Lrecon_check_pressure
	maxsd	L_SMALLD(%rbp), %xmm8
	maxsd	L_SMALLD(%rbp), %xmm14
	jmp	.Lrecon_store

.Lrecon_check_pressure:
	cmpq	$4, %r8
	jne	.Lrecon_store
	maxsd	L_SMALLP(%rbp), %xmm8
	maxsd	L_SMALLP(%rbp), %xmm14

.Lrecon_store:
	movsd	%xmm8, 0(%r11,%r8,8)	/* right state */
	movsd	%xmm14, 56(%r11,%r8,8)	/* left state */

	incq	%r8
	cmpq	$7, %r8
	jne	.Lvariable_loop

	addq	$56, %r10
	addq	$112, %r11
	decq	%r9
	jne	.Lcell_loop

	/* Face loop. */
	leaq	1(%r12), %r9		/* n+1 faces */
	movq	%rbx, %r10		/* right state of cell f-1 */
	leaq	112(%r13), %r11		/* original q cell f-1 */
	movq	%r14, %rdx		/* &shock[f] */
	movq	%r15, %r8		/* current five output doubles */

.Lface_loop:
	/* Left state is at r10; right state is 168 bytes later. */
	movsd	0(%r10), %xmm0
	minsd	168(%r10), %xmm0
	minsd	32(%r10), %xmm0
	minsd	200(%r10), %xmm0
	comisd	L_TINY(%rbp), %xmm0
	jb	.Lzero_flux

	/* Left conserved vector and physical flux. */
	movsd	0(%r10), %xmm0		/* rho */
	movsd	8(%r10), %xmm1		/* u */
	movsd	16(%r10), %xmm2		/* v */
	movsd	24(%r10), %xmm3		/* w */
	movsd	32(%r10), %xmm4		/* p */

	movsd	%xmm0, L_UL(%rbp)

	movsd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, L_UL+8(%rbp)

	movsd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, L_UL+16(%rbp)

	movsd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, L_UL+24(%rbp)

	movsd	%xmm1, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm2, %xmm10
	mulsd	%xmm2, %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm3, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	.Lc_half(%rip), %xmm9
	mulsd	%xmm0, %xmm9
	addsd	48(%r10), %xmm9
	movsd	%xmm9, L_UL+32(%rbp)

	movsd	%xmm6, L_FL(%rbp)

	movsd	%xmm6, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, L_FL+8(%rbp)

	movsd	%xmm7, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, L_FL+16(%rbp)

	movsd	%xmm8, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, L_FL+24(%rbp)

	movsd	%xmm9, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, L_FL+32(%rbp)

	movsd	40(%r10), %xmm5
	mulsd	%xmm4, %xmm5
	divsd	%xmm0, %xmm5
	sqrtsd	%xmm5, %xmm5
	movsd	%xmm5, L_AL(%rbp)

	/* Right conserved vector and physical flux. */
	leaq	168(%r10), %rsi
	movsd	0(%rsi), %xmm0
	movsd	8(%rsi), %xmm1
	movsd	16(%rsi), %xmm2
	movsd	24(%rsi), %xmm3
	movsd	32(%rsi), %xmm4

	movsd	%xmm0, L_UR(%rbp)

	movsd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, L_UR+8(%rbp)

	movsd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, L_UR+16(%rbp)

	movsd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, L_UR+24(%rbp)

	movsd	%xmm1, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm2, %xmm10
	mulsd	%xmm2, %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm3, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	.Lc_half(%rip), %xmm9
	mulsd	%xmm0, %xmm9
	addsd	48(%rsi), %xmm9
	movsd	%xmm9, L_UR+32(%rbp)

	movsd	%xmm6, L_FR(%rbp)

	movsd	%xmm6, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, L_FR+8(%rbp)

	movsd	%xmm7, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, L_FR+16(%rbp)

	movsd	%xmm8, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, L_FR+24(%rbp)

	movsd	%xmm9, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, L_FR+32(%rbp)

	movsd	40(%rsi), %xmm5
	mulsd	%xmm4, %xmm5
	divsd	%xmm0, %xmm5
	sqrtsd	%xmm5, %xmm5
	movsd	%xmm5, L_AR(%rbp)

	/* Davis signal speeds. */
	movsd	8(%r10), %xmm0
	subsd	L_AL(%rbp), %xmm0
	movsd	176(%r10), %xmm1
	subsd	L_AR(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, L_SL(%rbp)

	movsd	8(%r10), %xmm0
	addsd	L_AL(%rbp), %xmm0
	movsd	176(%r10), %xmm1
	addsd	L_AR(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, L_SR(%rbp)

	cmpq	$0, L_HYBRID(%rbp)
	je	.Lhllc_solver
	movq	0(%rdx), %rax
	orq	8(%rdx), %rax
	testq	%rax, %rax
	jne	.Lhll_solver
	jmp	.Lhllc_solver

.Lhll_solver:
	movsd	L_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lcopy_left_flux	/* SL > 0 */

	movsd	L_SR(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lcopy_right_flux	/* SR < 0 */

	movsd	L_SR(%rbp), %xmm5
	movsd	L_SL(%rbp), %xmm6
	movsd	%xmm5, %xmm7
	subsd	%xmm6, %xmm7		/* SR-SL */
	xorl	%eax, %eax

.Lhll_average_loop:
	movsd	L_FL(%rbp,%rax,8), %xmm0
	mulsd	%xmm5, %xmm0
	movsd	L_FR(%rbp,%rax,8), %xmm1
	mulsd	%xmm6, %xmm1
	subsd	%xmm1, %xmm0

	movsd	%xmm5, %xmm2
	mulsd	%xmm6, %xmm2
	movsd	L_UR(%rbp,%rax,8), %xmm3
	subsd	L_UL(%rbp,%rax,8), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, (%r8,%rax,8)

	incq	%rax
	cmpq	$5, %rax
	jne	.Lhll_average_loop
	jmp	.Lviscosity

.Lhllc_solver:
	movsd	L_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lcopy_left_flux	/* SL >= 0 */

	movsd	L_SR(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lcopy_right_flux	/* SR < 0 */

	/* mL and mR. */
	movsd	L_SL(%rbp), %xmm10
	subsd	8(%r10), %xmm10
	mulsd	0(%r10), %xmm10		/* mL */

	movsd	L_SR(%rbp), %xmm11
	subsd	176(%r10), %xmm11
	mulsd	168(%r10), %xmm11	/* mR */

	/* Contact speed qs. */
	movsd	%xmm11, %xmm2
	mulsd	176(%r10), %xmm2	/* mR*uR */
	movsd	%xmm10, %xmm3
	mulsd	8(%r10), %xmm3		/* mL*uL */
	subsd	%xmm3, %xmm2
	addsd	32(%r10), %xmm2		/* +pL */
	subsd	200(%r10), %xmm2	/* -pR */
	movsd	%xmm11, %xmm4
	subsd	%xmm10, %xmm4
	divsd	%xmm4, %xmm2
	movsd	%xmm2, L_QS(%rbp)

	/* Star pressure ps. */
	movsd	%xmm2, %xmm3
	subsd	8(%r10), %xmm3
	mulsd	%xmm10, %xmm3
	addsd	32(%r10), %xmm3
	movsd	%xmm3, L_PS(%rbp)

	movsd	L_QS(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lstar_left

	/* Right star state, S = SR. */
	movsd	L_SR(%rbp), %xmm0
	movsd	%xmm0, L_S(%rbp)
	leaq	168(%r10), %rsi
	leaq	L_UR(%rbp), %rdi
	leaq	L_FR(%rbp), %rcx
	jmp	.Lstar_common

.Lstar_left:
	movsd	L_SL(%rbp), %xmm0
	movsd	%xmm0, L_S(%rbp)
	movq	%r10, %rsi
	leaq	L_UL(%rbp), %rdi
	leaq	L_FL(%rbp), %rcx

.Lstar_common:
	movsd	L_S(%rbp), %xmm5	/* S */
	movsd	L_QS(%rbp), %xmm6	/* qs */
	movsd	8(%rsi), %xmm12		/* u */

	movsd	%xmm5, %xmm8
	subsd	%xmm12, %xmm8		/* k = S-u */
	movsd	%xmm5, %xmm9
	subsd	%xmm6, %xmm9		/* d = S-qs */

	movsd	0(%rsi), %xmm11		/* rho */
	movsd	%xmm11, %xmm10
	mulsd	%xmm8, %xmm10
	divsd	%xmm9, %xmm10		/* star density */

	/* Mass flux. */
	movsd	0(%rcx), %xmm0
	movsd	%xmm10, %xmm1
	subsd	0(%rdi), %xmm1
	mulsd	%xmm5, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 0(%r8)

	/* X-momentum flux. */
	movsd	8(%rcx), %xmm0
	movsd	%xmm10, %xmm1
	mulsd	%xmm6, %xmm1
	subsd	8(%rdi), %xmm1
	mulsd	%xmm5, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 8(%r8)

	/* Y-momentum flux. */
	movsd	16(%rcx), %xmm0
	movsd	%xmm10, %xmm1
	mulsd	16(%rsi), %xmm1
	subsd	16(%rdi), %xmm1
	mulsd	%xmm5, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 16(%r8)

	/* Z-momentum flux. */
	movsd	24(%rcx), %xmm0
	movsd	%xmm10, %xmm1
	mulsd	24(%rsi), %xmm1
	subsd	24(%rdi), %xmm1
	mulsd	%xmm5, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 24(%r8)

	/* Energy flux. */
	movsd	32(%rdi), %xmm0
	mulsd	%xmm8, %xmm0		/* E*k */
	movsd	L_PS(%rbp), %xmm1
	mulsd	%xmm6, %xmm1
	addsd	%xmm1, %xmm0		/* +ps*qs */
	movsd	32(%rsi), %xmm1
	mulsd	%xmm12, %xmm1
	subsd	%xmm1, %xmm0		/* -p*u */
	divsd	%xmm9, %xmm0		/* star energy */
	subsd	32(%rdi), %xmm0
	mulsd	%xmm5, %xmm0
	addsd	32(%rcx), %xmm0
	movsd	%xmm0, 32(%r8)
	jmp	.Lviscosity

.Lcopy_left_flux:
	leaq	L_FL(%rbp), %rcx
	jmp	.Lcopy_physical_flux

.Lcopy_right_flux:
	leaq	L_FR(%rbp), %rcx

.Lcopy_physical_flux:
	xorl	%eax, %eax
.Lcopy_flux_loop:
	movsd	(%rcx,%rax,8), %xmm0
	movsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lcopy_flux_loop
	jmp	.Lviscosity

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r8)
	movsd	%xmm0, 8(%r8)
	movsd	%xmm0, 16(%r8)
	movsd	%xmm0, 24(%r8)
	movsd	%xmm0, 32(%r8)

.Lviscosity:
	movsd	L_CVISC(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lface_done

	/* nu = cvisc * max(uA-uB,0). */
	movsd	8(%r11), %xmm0
	subsd	64(%r11), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	L_CVISC(%rbp), %xmm0
	movsd	%xmm0, L_NU(%rbp)

	/* Conserved vector of original cell A. */
	movsd	0(%r11), %xmm0
	movsd	8(%r11), %xmm1
	movsd	16(%r11), %xmm2
	movsd	24(%r11), %xmm3

	movsd	%xmm0, L_UL(%rbp)

	movsd	%xmm0, %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, L_UL+8(%rbp)

	movsd	%xmm0, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, L_UL+16(%rbp)

	movsd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, L_UL+24(%rbp)

	movsd	%xmm1, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm3, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7
	mulsd	.Lc_half(%rip), %xmm7
	mulsd	%xmm0, %xmm7
	addsd	48(%r11), %xmm7
	movsd	%xmm7, L_UL+32(%rbp)

	/* Conserved vector of original cell B. */
	leaq	56(%r11), %rsi
	movsd	0(%rsi), %xmm0
	movsd	8(%rsi), %xmm1
	movsd	16(%rsi), %xmm2
	movsd	24(%rsi), %xmm3

	movsd	%xmm0, L_UR(%rbp)

	movsd	%xmm0, %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, L_UR+8(%rbp)

	movsd	%xmm0, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, L_UR+16(%rbp)

	movsd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, L_UR+24(%rbp)

	movsd	%xmm1, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm3, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7
	mulsd	.Lc_half(%rip), %xmm7
	mulsd	%xmm0, %xmm7
	addsd	48(%rsi), %xmm7
	movsd	%xmm7, L_UR+32(%rbp)

	xorl	%eax, %eax
.Lvisc_add_loop:
	movsd	L_UL(%rbp,%rax,8), %xmm0
	subsd	L_UR(%rbp,%rax,8), %xmm0
	mulsd	L_NU(%rbp), %xmm0
	addsd	(%r8,%rax,8), %xmm0
	movsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lvisc_add_loop

.Lface_done:
	addq	$112, %r10
	addq	$56, %r11
	addq	$8, %rdx
	addq	$40, %r8
	decq	%r9
	jne	.Lface_loop

	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section	.rodata
	.align	16
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.align	8
.Lc_one:
	.double	1.0
.Lc_two:
	.double	2.0
.Lc_three:
	.double	3.0
.Lc_four:
	.double	4.0
.Lc_five:
	.double	5.0
.Lc_six:
	.double	6.0
.Lc_seven:
	.double	7.0
.Lc_eleven:
	.double	11.0
.Lc_half:
	.double	0.5
.Lc_quarter:
	.double	0.25
.Lc_13_12:
	.double	1.0833333333333333333333333333333333
.Lc_01:
	.double	0.1
.Lc_03:
	.double	0.3
.Lc_06:
	.double	0.6
.Lc_010:
	.double	0.10
.Lc_075:
	.double	0.75
.Lc_085:
	.double	0.85
.Lc_1em36:
	.double	1e-36
.Lc_1em99:
	.double	1e-99

	.section	.note.GNU-stack,"",@progbits
