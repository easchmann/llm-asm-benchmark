	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0xffffffffffffffff
	.p2align 3
.Lone:
	.double	1.0
.Lhalf:
	.double	0.5
.Lquarter:
	.double	0.25
.Lthree:
	.double	3.0
.Lfour:
	.double	4.0
.Lfive:
	.double	5.0
.Lsix:
	.double	6.0
.Lseven:
	.double	7.0
.Leleven:
	.double	11.0
.Lthirteen_twelfths:
	.double	1.083333333333333333333333333333
.Lflat_floor:
	.double	1.0e-99
.Lwenoeps:
	.double	1.0e-36
.Lflat_085:
	.double	0.85
.Lflat_075:
	.double	0.75
.Ld01:
	.double	0.1
.Ld03:
	.double	0.3
.Ld06:
	.double	0.6

	.text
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
	movq	%rcx, %rbx		/* hybrid */
	movq	%r8, %r15		/* flux */

	/*
	 * Fixed local frame, relative to rbp:
	 *   -48 tiny, -56 smalldens, -64 smallpres, -72 cvisc
	 *   -80 flat base, -88 left base, -96 right base
	 *   -104 reconstruction temporary, -112 n+2
	 *   -120 SL, -128 SR, -136 qs, -144 ps
	 *   -152 S, -160 d, -200 h, -208 energy correction
	 *   -216 starred density, -224 nu
	 *   -384..-352 U_L, -344..-312 U_R
	 *   -304..-272 F_L, -264..-232 F_R
	 */
	subq	$472, %rsp
	movsd	%xmm0, -48(%rbp)
	movsd	%xmm1, -56(%rbp)
	movsd	%xmm2, -64(%rbp)
	movsd	%xmm3, -72(%rbp)

	/* Allocate flat[n+2], left[n+2][7], right[n+2][7]. */
	leaq	2(%r12), %rax
	movq	%rax, -112(%rbp)
	movq	%rax, %rcx
	imulq	$120, %rax, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp

	movq	%rsp, %rdx
	movq	%rdx, -80(%rbp)		/* flat */
	movq	%rcx, %rax
	shlq	$3, %rax
	leaq	(%rdx,%rax), %rsi
	movq	%rsi, -88(%rbp)		/* left */
	imulq	$56, %rcx, %rax
	leaq	(%rsi,%rax), %rdi
	movq	%rdi, -96(%rbp)		/* right */

	/*
	 * 1. Flattening coefficients.
	 * r10 points at cell j=c-1 on entry to each outer iteration.
	 */
	movq	-80(%rbp), %r9
	leaq	112(%r13), %r10
	movq	-112(%rbp), %rcx

.Lflat_cell:
	movsd	.Lone(%rip), %xmm15	/* m = 1 */
	movq	%r10, %r11
	movl	$3, %eax

.Lflat_j:
	movsd	88(%r11), %xmm0
	subsd	-24(%r11), %xmm0
	andpd	.Labs_mask(%rip), %xmm0	/* d1 */

	movsd	144(%r11), %xmm1
	subsd	-80(%r11), %xmm1
	andpd	.Labs_mask(%rip), %xmm1	/* d2 */

	movsd	.Lflat_floor(%rip), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm0, %xmm3
	divsd	%xmm2, %xmm3		/* beta */

	movsd	40(%r11), %xmm5
	mulsd	32(%r11), %xmm5
	movsd	%xmm0, %xmm7
	divsd	%xmm5, %xmm7		/* z */

	movsd	.Lflat_085(%rip), %xmm4
	subsd	%xmm3, %xmm4
	divsd	.Ld01(%rip), %xmm4
	minsd	.Lone(%rip), %xmm4
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm4		/* first g */

	movsd	64(%r11), %xmm5		/* u[j+1] */
	comisd	-48(%r11), %xmm5	/* compare with u[j-1] */
	jb	.Lflat_compression

	movsd	.Lone(%rip), %xmm4
	jmp	.Lflat_min

.Lflat_compression:
	movsd	.Lflat_075(%rip), %xmm6
	subsd	%xmm7, %xmm6
	divsd	.Lhalf(%rip), %xmm6
	minsd	.Lone(%rip), %xmm6
	maxsd	%xmm6, %xmm4

.Lflat_min:
	minsd	%xmm4, %xmm15
	addq	$56, %r11
	decl	%eax
	jnz	.Lflat_j

	movsd	%xmm15, (%r9)
	addq	$8, %r9
	addq	$56, %r10
	decq	%rcx
	jnz	.Lflat_cell

	/*
	 * 2. Fifth-order face-state reconstruction.
	 * r10 = address of s0's cell, with variable-byte offset in rdx.
	 * r11 and rdi are the current right and left output states.
	 */
	movq	-96(%rbp), %r11
	movq	-88(%rbp), %rdi
	movq	-80(%rbp), %r9
	leaq	56(%r13), %r10
	movq	-112(%rbp), %rcx

.Lstate_cell:
	xorl	%edx, %edx

.Lstate_variable:
	movsd	0(%r10,%rdx), %xmm0	/* s0 */
	movsd	56(%r10,%rdx), %xmm1	/* s1 */
	movsd	112(%r10,%rdx), %xmm2	/* s2 */
	movsd	168(%r10,%rdx), %xmm3	/* s3 */
	movsd	224(%r10,%rdx), %xmm4	/* s4 */

	/* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
	movsd	%xmm1, %xmm12
	addsd	%xmm12, %xmm12
	movsd	%xmm0, %xmm5
	subsd	%xmm12, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.Lthirteen_twelfths(%rip), %xmm5

	movsd	%xmm1, %xmm12
	mulsd	.Lfour(%rip), %xmm12
	movsd	%xmm2, %xmm13
	mulsd	.Lthree(%rip), %xmm13
	movsd	%xmm0, %xmm14
	subsd	%xmm12, %xmm14
	addsd	%xmm13, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	.Lquarter(%rip), %xmm14
	addsd	%xmm14, %xmm5

	/* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
	movsd	%xmm2, %xmm12
	addsd	%xmm12, %xmm12
	movsd	%xmm1, %xmm6
	subsd	%xmm12, %xmm6
	addsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.Lthirteen_twelfths(%rip), %xmm6

	movsd	%xmm1, %xmm14
	subsd	%xmm3, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	.Lquarter(%rip), %xmm14
	addsd	%xmm14, %xmm6

	/* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
	movsd	%xmm3, %xmm12
	addsd	%xmm12, %xmm12
	movsd	%xmm2, %xmm7
	subsd	%xmm12, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.Lthirteen_twelfths(%rip), %xmm7

	movsd	%xmm2, %xmm12
	mulsd	.Lthree(%rip), %xmm12
	movsd	%xmm3, %xmm13
	mulsd	.Lfour(%rip), %xmm13
	subsd	%xmm13, %xmm12
	addsd	%xmm4, %xmm12
	mulsd	%xmm12, %xmm12
	mulsd	.Lquarter(%rip), %xmm12
	addsd	%xmm12, %xmm7

	movsd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	andpd	.Labs_mask(%rip), %xmm8	/* tau */

	/* Right nonlinear weights, d=(0.1,0.6,0.3). */
	movsd	%xmm5, %xmm12
	addsd	.Lwenoeps(%rip), %xmm12
	movsd	%xmm8, %xmm9
	divsd	%xmm12, %xmm9
	addsd	.Lone(%rip), %xmm9
	mulsd	.Ld01(%rip), %xmm9

	movsd	%xmm6, %xmm12
	addsd	.Lwenoeps(%rip), %xmm12
	movsd	%xmm8, %xmm10
	divsd	%xmm12, %xmm10
	addsd	.Lone(%rip), %xmm10
	mulsd	.Ld06(%rip), %xmm10

	movsd	%xmm7, %xmm12
	addsd	.Lwenoeps(%rip), %xmm12
	movsd	%xmm8, %xmm11
	divsd	%xmm12, %xmm11
	addsd	.Lone(%rip), %xmm11
	mulsd	.Ld03(%rip), %xmm11

	movsd	%xmm9, %xmm12
	addsd	%xmm10, %xmm12
	addsd	%xmm11, %xmm12
	divsd	%xmm12, %xmm9
	divsd	%xmm12, %xmm10
	divsd	%xmm12, %xmm11

	/* Right candidate, first stencil. */
	movsd	%xmm0, %xmm12
	addsd	%xmm12, %xmm12
	movsd	%xmm1, %xmm13
	mulsd	.Lseven(%rip), %xmm13
	subsd	%xmm13, %xmm12
	movsd	%xmm2, %xmm14
	mulsd	.Leleven(%rip), %xmm14
	addsd	%xmm14, %xmm12
	divsd	.Lsix(%rip), %xmm12
	mulsd	%xmm9, %xmm12

	/* Right candidate, second stencil. */
	movsd	%xmm2, %xmm13
	mulsd	.Lfive(%rip), %xmm13
	subsd	%xmm1, %xmm13
	movsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm13
	divsd	.Lsix(%rip), %xmm13
	mulsd	%xmm10, %xmm13
	addsd	%xmm13, %xmm12

	/* Right candidate, third stencil. */
	movsd	%xmm2, %xmm13
	addsd	%xmm13, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	.Lfive(%rip), %xmm14
	addsd	%xmm14, %xmm13
	subsd	%xmm4, %xmm13
	divsd	.Lsix(%rip), %xmm13
	mulsd	%xmm11, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm12, -104(%rbp)	/* save r */

	/* Left nonlinear weights, d=(0.3,0.6,0.1). */
	movsd	%xmm5, %xmm12
	addsd	.Lwenoeps(%rip), %xmm12
	movsd	%xmm8, %xmm9
	divsd	%xmm12, %xmm9
	addsd	.Lone(%rip), %xmm9
	mulsd	.Ld03(%rip), %xmm9

	movsd	%xmm6, %xmm12
	addsd	.Lwenoeps(%rip), %xmm12
	movsd	%xmm8, %xmm10
	divsd	%xmm12, %xmm10
	addsd	.Lone(%rip), %xmm10
	mulsd	.Ld06(%rip), %xmm10

	movsd	%xmm7, %xmm12
	addsd	.Lwenoeps(%rip), %xmm12
	movsd	%xmm8, %xmm11
	divsd	%xmm12, %xmm11
	addsd	.Lone(%rip), %xmm11
	mulsd	.Ld01(%rip), %xmm11

	movsd	%xmm9, %xmm12
	addsd	%xmm10, %xmm12
	addsd	%xmm11, %xmm12
	divsd	%xmm12, %xmm9
	divsd	%xmm12, %xmm10
	divsd	%xmm12, %xmm11

	/* Left candidate, first stencil. */
	movsd	%xmm1, %xmm13
	mulsd	.Lfive(%rip), %xmm13
	subsd	%xmm0, %xmm13
	movsd	%xmm2, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm13
	divsd	.Lsix(%rip), %xmm13
	mulsd	%xmm9, %xmm13
	movsd	%xmm13, %xmm12

	/* Left candidate, second stencil. */
	movsd	%xmm1, %xmm13
	addsd	%xmm13, %xmm13
	movsd	%xmm2, %xmm14
	mulsd	.Lfive(%rip), %xmm14
	addsd	%xmm14, %xmm13
	subsd	%xmm3, %xmm13
	divsd	.Lsix(%rip), %xmm13
	mulsd	%xmm10, %xmm13
	addsd	%xmm13, %xmm12

	/* Left candidate, third stencil. */
	movsd	%xmm2, %xmm13
	mulsd	.Leleven(%rip), %xmm13
	movsd	%xmm3, %xmm14
	mulsd	.Lseven(%rip), %xmm14
	subsd	%xmm14, %xmm13
	movsd	%xmm4, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm13
	divsd	.Lsix(%rip), %xmm13
	mulsd	%xmm11, %xmm13
	addsd	%xmm13, %xmm12		/* l */

	/* Blend both candidates with s2 using the flattening coefficient. */
	movsd	-104(%rbp), %xmm13	/* r */
	movsd	(%r9), %xmm14		/* flat */
	movsd	.Lone(%rip), %xmm15
	subsd	%xmm14, %xmm15		/* 1-flat */

	mulsd	%xmm14, %xmm13
	movsd	%xmm2, %xmm9
	mulsd	%xmm15, %xmm9
	addsd	%xmm9, %xmm13

	mulsd	%xmm14, %xmm12
	movsd	%xmm2, %xmm9
	mulsd	%xmm15, %xmm9
	addsd	%xmm9, %xmm12

	/* Monotonicity safeguard. */
	movsd	%xmm13, %xmm9
	subsd	%xmm2, %xmm9
	movsd	%xmm2, %xmm10
	subsd	%xmm12, %xmm10
	mulsd	%xmm10, %xmm9
	xorpd	%xmm11, %xmm11
	comisd	%xmm11, %xmm9
	jbe	.Lstate_set_s2
	jmp	.Lstate_store

.Lstate_set_s2:
	movsd	%xmm2, %xmm13
	movsd	%xmm2, %xmm12

.Lstate_store:
	movsd	%xmm13, 0(%r11,%rdx)
	movsd	%xmm12, 0(%rdi,%rdx)
	addq	$8, %rdx
	cmpq	$56, %rdx
	jne	.Lstate_variable

	/* Density and pressure floors in both face states. */
	movsd	0(%r11), %xmm0
	maxsd	-56(%rbp), %xmm0
	movsd	%xmm0, 0(%r11)
	movsd	32(%r11), %xmm0
	maxsd	-64(%rbp), %xmm0
	movsd	%xmm0, 32(%r11)

	movsd	0(%rdi), %xmm0
	maxsd	-56(%rbp), %xmm0
	movsd	%xmm0, 0(%rdi)
	movsd	32(%rdi), %xmm0
	maxsd	-64(%rbp), %xmm0
	movsd	%xmm0, 32(%rdi)

	addq	$56, %r11
	addq	$56, %rdi
	addq	$56, %r10
	addq	$8, %r9
	decq	%rcx
	jnz	.Lstate_cell

	/*
	 * 3 and 4. Riemann fluxes and artificial viscosity.
	 * r9=L state, r10=R state, r11=output face, rsi=shock[f],
	 * rdi=q cell f-1, r8=number of faces remaining.
	 */
	movq	-96(%rbp), %r9
	movq	-88(%rbp), %r10
	addq	$56, %r10
	movq	%r15, %r11
	movq	%r14, %rsi
	leaq	168(%r13), %rdi
	leaq	1(%r12), %r8

.Lface_loop:
	/* Check the four small positive state values. */
	movsd	0(%r9), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Ltiny_check_2
	comisd	-48(%rbp), %xmm0
	jb	.Lzero_flux
.Ltiny_check_2:
	movsd	0(%r10), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Ltiny_check_3
	comisd	-48(%rbp), %xmm0
	jb	.Lzero_flux
.Ltiny_check_3:
	movsd	32(%r9), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Ltiny_check_4
	comisd	-48(%rbp), %xmm0
	jb	.Lzero_flux
.Ltiny_check_4:
	movsd	32(%r10), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Ltiny_checks_done
	comisd	-48(%rbp), %xmm0
	jb	.Lzero_flux

.Ltiny_checks_done:
	/* Sound speeds and signal speeds. */
	movsd	40(%r9), %xmm0
	mulsd	32(%r9), %xmm0
	divsd	0(%r9), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, %xmm14		/* c_L */

	movsd	40(%r10), %xmm0
	mulsd	32(%r10), %xmm0
	divsd	0(%r10), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, %xmm15		/* c_R */

	movsd	8(%r9), %xmm0
	subsd	%xmm14, %xmm0
	movsd	8(%r10), %xmm1
	subsd	%xmm15, %xmm1
	movsd	%xmm0, %xmm2
	minsd	%xmm1, %xmm2
	movsd	%xmm2, -120(%rbp)	/* SL */

	movsd	8(%r9), %xmm0
	addsd	%xmm14, %xmm0
	movsd	8(%r10), %xmm1
	addsd	%xmm15, %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -128(%rbp)	/* SR */

	/* Construct U_L and F_L. */
	movsd	0(%r9), %xmm0		/* rho */
	movsd	8(%r9), %xmm1		/* u */
	movsd	16(%r9), %xmm2		/* v */
	movsd	24(%r9), %xmm3		/* w */
	movsd	32(%r9), %xmm4		/* p */
	movsd	48(%r9), %xmm5		/* re */

	movsd	%xmm1, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	mulsd	.Lhalf(%rip), %xmm6
	mulsd	%xmm0, %xmm6
	addsd	%xmm5, %xmm6		/* E_L */

	movsd	%xmm0, %xmm7
	mulsd	%xmm1, %xmm7		/* rho*u */
	movsd	%xmm0, %xmm8
	mulsd	%xmm2, %xmm8		/* rho*v */
	movsd	%xmm0, %xmm9
	mulsd	%xmm3, %xmm9		/* rho*w */

	movsd	%xmm0, -384(%rbp)
	movsd	%xmm7, -376(%rbp)
	movsd	%xmm8, -368(%rbp)
	movsd	%xmm9, -360(%rbp)
	movsd	%xmm6, -352(%rbp)

	movsd	%xmm7, -304(%rbp)
	movsd	%xmm7, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, -296(%rbp)
	movsd	%xmm7, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	%xmm10, -288(%rbp)
	movsd	%xmm7, %xmm10
	mulsd	%xmm3, %xmm10
	movsd	%xmm10, -280(%rbp)
	movsd	%xmm6, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -272(%rbp)

	/* Construct U_R and F_R. */
	movsd	0(%r10), %xmm0
	movsd	8(%r10), %xmm1
	movsd	16(%r10), %xmm2
	movsd	24(%r10), %xmm3
	movsd	32(%r10), %xmm4
	movsd	48(%r10), %xmm5

	movsd	%xmm1, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	mulsd	.Lhalf(%rip), %xmm6
	mulsd	%xmm0, %xmm6
	addsd	%xmm5, %xmm6		/* E_R */

	movsd	%xmm0, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm0, %xmm8
	mulsd	%xmm2, %xmm8
	movsd	%xmm0, %xmm9
	mulsd	%xmm3, %xmm9

	movsd	%xmm0, -344(%rbp)
	movsd	%xmm7, -336(%rbp)
	movsd	%xmm8, -328(%rbp)
	movsd	%xmm9, -320(%rbp)
	movsd	%xmm6, -312(%rbp)

	movsd	%xmm7, -264(%rbp)
	movsd	%xmm7, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, -256(%rbp)
	movsd	%xmm7, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	%xmm10, -248(%rbp)
	movsd	%xmm7, %xmm10
	mulsd	%xmm3, %xmm10
	movsd	%xmm10, -240(%rbp)
	movsd	%xmm6, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, -232(%rbp)

	/* Select hybrid HLL when requested at a marked shock face. */
	testq	%rbx, %rbx
	je	.Lnormal_riemann
	cmpq	$0, 0(%rsi)
	jne	.Lhybrid_hll
	cmpq	$0, 8(%rsi)
	je	.Lnormal_riemann

.Lhybrid_hll:
	movsd	-120(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lcopy_FL

	movsd	-128(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lcopy_FR

	/* Component-wise HLL flux. */
	movsd	-128(%rbp), %xmm4
	subsd	-120(%rbp), %xmm4	/* SR-SL */
	xorl	%eax, %eax
.Lhll_components:
	movsd	-128(%rbp), %xmm0
	mulsd	-304(%rbp,%rax,8), %xmm0
	movsd	-120(%rbp), %xmm1
	mulsd	-264(%rbp,%rax,8), %xmm1
	subsd	%xmm1, %xmm0

	movsd	-128(%rbp), %xmm2
	mulsd	-120(%rbp), %xmm2
	movsd	-344(%rbp,%rax,8), %xmm3
	subsd	-384(%rbp,%rax,8), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm0
	divsd	%xmm4, %xmm0
	movsd	%xmm0, (%r11,%rax,8)

	incq	%rax
	cmpq	$5, %rax
	jne	.Lhll_components
	jmp	.Lviscosity

.Lnormal_riemann:
	movsd	-120(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lcopy_FL

	/* Contact-wave speed qs. */
	movsd	-128(%rbp), %xmm0
	subsd	8(%r10), %xmm0		/* SR-u_R */
	movsd	-120(%rbp), %xmm1
	subsd	8(%r9), %xmm1		/* SL-u_L */

	movsd	-344(%rbp), %xmm2
	mulsd	%xmm0, %xmm2		/* rho_R*(SR-u_R) */
	movsd	-384(%rbp), %xmm3
	mulsd	%xmm1, %xmm3		/* rho_L*(SL-u_L) */
	movsd	%xmm2, %xmm4
	subsd	%xmm3, %xmm4		/* denominator */

	movsd	-336(%rbp), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	-376(%rbp), %xmm6
	mulsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm5
	addsd	32(%r9), %xmm5
	subsd	32(%r10), %xmm5
	divsd	%xmm4, %xmm5
	movsd	%xmm5, -136(%rbp)	/* qs */

	movsd	%xmm5, %xmm7
	subsd	8(%r9), %xmm7
	mulsd	%xmm3, %xmm7
	addsd	32(%r9), %xmm7
	movsd	%xmm7, -144(%rbp)	/* ps */

	movsd	-136(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lhllc_use_L

	movsd	-128(%rbp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lhllc_use_R
	jmp	.Lcopy_FR

.Lhllc_use_L:
	movq	%r9, %rdx
	leaq	-384(%rbp), %rax
	leaq	-304(%rbp), %rcx
	movsd	-120(%rbp), %xmm0
	movsd	%xmm0, -152(%rbp)
	jmp	.Lhllc_common

.Lhllc_use_R:
	movq	%r10, %rdx
	leaq	-344(%rbp), %rax
	leaq	-264(%rbp), %rcx
	movsd	-128(%rbp), %xmm0
	movsd	%xmm0, -152(%rbp)

.Lhllc_common:
	/* h=(S-u_K)/(S-qs), and the energy-star correction. */
	movsd	-152(%rbp), %xmm0
	subsd	-136(%rbp), %xmm0
	movsd	%xmm0, -160(%rbp)	/* d */

	movsd	-152(%rbp), %xmm1
	subsd	8(%rdx), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, -200(%rbp)	/* h */

	movsd	-144(%rbp), %xmm2
	mulsd	-136(%rbp), %xmm2
	movsd	32(%rdx), %xmm3
	mulsd	8(%rdx), %xmm3
	subsd	%xmm3, %xmm2
	divsd	%xmm0, %xmm2
	movsd	%xmm2, -208(%rbp)

	/* Starred density. */
	movsd	0(%rdx), %xmm0
	mulsd	-200(%rbp), %xmm0
	movsd	%xmm0, -216(%rbp)

	/* Mass flux. */
	subsd	0(%rax), %xmm0
	mulsd	-152(%rbp), %xmm0
	addsd	0(%rcx), %xmm0
	movsd	%xmm0, 0(%r11)

	/* X-momentum flux. */
	movsd	-216(%rbp), %xmm0
	mulsd	-136(%rbp), %xmm0
	subsd	8(%rax), %xmm0
	mulsd	-152(%rbp), %xmm0
	addsd	8(%rcx), %xmm0
	movsd	%xmm0, 8(%r11)

	/* Y-momentum flux. */
	movsd	-216(%rbp), %xmm0
	mulsd	16(%rdx), %xmm0
	subsd	16(%rax), %xmm0
	mulsd	-152(%rbp), %xmm0
	addsd	16(%rcx), %xmm0
	movsd	%xmm0, 16(%r11)

	/* Z-momentum flux. */
	movsd	-216(%rbp), %xmm0
	mulsd	24(%rdx), %xmm0
	subsd	24(%rax), %xmm0
	mulsd	-152(%rbp), %xmm0
	addsd	24(%rcx), %xmm0
	movsd	%xmm0, 24(%r11)

	/* Energy flux. */
	movsd	32(%rax), %xmm0
	mulsd	-200(%rbp), %xmm0
	addsd	-208(%rbp), %xmm0
	subsd	32(%rax), %xmm0
	mulsd	-152(%rbp), %xmm0
	addsd	32(%rcx), %xmm0
	movsd	%xmm0, 32(%r11)
	jmp	.Lviscosity

.Lcopy_FL:
	leaq	-304(%rbp), %rdx
	jmp	.Lcopy_flux
.Lcopy_FR:
	leaq	-264(%rbp), %rdx
.Lcopy_flux:
	movsd	0(%rdx), %xmm0
	movsd	%xmm0, 0(%r11)
	movsd	8(%rdx), %xmm0
	movsd	%xmm0, 8(%r11)
	movsd	16(%rdx), %xmm0
	movsd	%xmm0, 16(%r11)
	movsd	24(%rdx), %xmm0
	movsd	%xmm0, 24(%r11)
	movsd	32(%rdx), %xmm0
	movsd	%xmm0, 32(%r11)
	jmp	.Lviscosity

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r11)
	movsd	%xmm0, 8(%r11)
	movsd	%xmm0, 16(%r11)
	movsd	%xmm0, 24(%r11)
	movsd	%xmm0, 32(%r11)

.Lviscosity:
	/* nu = cvisc * max(-(u_B-u_A),0). */
	movsd	64(%rdi), %xmm0
	subsd	8(%rdi), %xmm0
	xorpd	%xmm1, %xmm1
	subsd	%xmm0, %xmm1
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm1
	mulsd	-72(%rbp), %xmm1
	movsd	%xmm1, -224(%rbp)

	/* Mass viscosity. */
	movsd	0(%rdi), %xmm0
	subsd	56(%rdi), %xmm0
	mulsd	-224(%rbp), %xmm0
	addsd	0(%r11), %xmm0
	movsd	%xmm0, 0(%r11)

	/* X-momentum viscosity. */
	movsd	0(%rdi), %xmm0
	mulsd	8(%rdi), %xmm0
	movsd	56(%rdi), %xmm1
	mulsd	64(%rdi), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	-224(%rbp), %xmm0
	addsd	8(%r11), %xmm0
	movsd	%xmm0, 8(%r11)

	/* Y-momentum viscosity. */
	movsd	0(%rdi), %xmm0
	mulsd	16(%rdi), %xmm0
	movsd	56(%rdi), %xmm1
	mulsd	72(%rdi), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	-224(%rbp), %xmm0
	addsd	16(%r11), %xmm0
	movsd	%xmm0, 16(%r11)

	/* Z-momentum viscosity. */
	movsd	0(%rdi), %xmm0
	mulsd	24(%rdi), %xmm0
	movsd	56(%rdi), %xmm1
	mulsd	80(%rdi), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	-224(%rbp), %xmm0
	addsd	24(%r11), %xmm0
	movsd	%xmm0, 24(%r11)

	/* Conserved total energy of cell A. */
	movsd	8(%rdi), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%rdi), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%rdi), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	.Lhalf(%rip), %xmm0
	mulsd	0(%rdi), %xmm0
	addsd	48(%rdi), %xmm0

	/* Conserved total energy of cell B, then energy viscosity. */
	movsd	64(%rdi), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	72(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	80(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	.Lhalf(%rip), %xmm1
	mulsd	56(%rdi), %xmm1
	addsd	104(%rdi), %xmm1

	subsd	%xmm1, %xmm0
	mulsd	-224(%rbp), %xmm0
	addsd	32(%r11), %xmm0
	movsd	%xmm0, 32(%r11)

	addq	$56, %r9
	addq	$56, %r10
	addq	$40, %r11
	addq	$56, %rdi
	addq	$8, %rsi
	decq	%r8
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
