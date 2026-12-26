	.text
	.globl spark_riemann
	.type spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$336, %rsp

	/* Save arguments */
	movq	%rdi, -8(%rbp)			/* n */
	movq	%rsi, -16(%rbp)			/* qm */
	movq	%rdx, -24(%rbp)			/* qp */
	movq	%rcx, -32(%rbp)			/* shock */
	movq	%r8, -40(%rbp)			/* hybrid */
	movsd	%xmm0, -48(%rbp)		/* tiny */
	movq	16(%rbp), %rax
	movq	%rax, -56(%rbp)			/* flux */

	/* Constant 0.5 in xmm15 */
	movsd	.LC0(%rip), %xmm15

	xorl	%r15d, %r15d			/* face index f = 0 */

.Lface_loop:
	movq	-8(%rbp), %rax
	cmpq	%rax, %r15
	jg	.Ldone

	/* Compute left and right state pointers */
	movq	%r15, %r10
	movq	%r10, %rax
	imulq	$56, %rax, %rax
	movq	-24(%rbp), %rcx			/* qp */
	addq	%rax, %rcx			/* qpL = qp + 56*f */
	movq	%rcx, -64(%rbp)

	leaq	56(%rcx), %rax
	movq	-16(%rbp), %rcx			/* qm */
	addq	%rax, %rcx			/* qmR = qm + 56*(f+1) */
	movq	%rcx, -72(%rbp)

	/* Load left state */
	movq	-64(%rbp), %rax
	movsd	(%rax), %xmm1			/* rhoL */
	movsd	8(%rax), %xmm2			/* uL */
	movsd	16(%rax), %xmm3			/* vL */
	movsd	24(%rax), %xmm4			/* wL */
	movsd	32(%rax), %xmm5			/* pL */
	movsd	40(%rax), %xmm6			/* gammaL */
	movsd	48(%rax), %xmm7			/* einL */

	/* Load right state */
	movq	-72(%rbp), %rax
	movsd	(%rax), %xmm8			/* rhoR */
	movsd	8(%rax), %xmm9			/* uR */
	movsd	16(%rax), %xmm10		/* vR */
	movsd	24(%rax), %xmm11		/* wR */
	movsd	32(%rax), %xmm12		/* pR */
	movsd	40(%rax), %xmm13		/* gammaR */
	movsd	48(%rax), %xmm14		/* einR */

	/* Check tiny: if rhoL<tiny or rhoR<tiny or pL<tiny or pR<tiny => zero flux */
	movsd	-48(%rbp), %xmm0		/* tiny */
	ucomisd	%xmm0, %xmm1
	jb	.Lzero_flux
	ucomisd	%xmm0, %xmm8
	jb	.Lzero_flux
	ucomisd	%xmm0, %xmm5
	jb	.Lzero_flux
	ucomisd	%xmm0, %xmm12
	jb	.Lzero_flux

	/* Compute sound speeds: aL = sqrt(gammaL * pL / rhoL) */
	mulsd	%xmm5, %xmm6			/* gammaL*pL */
	divsd	%xmm1, %xmm6			/* /rhoL */
	sqrtsd	%xmm6, %xmm6			/* aL */

	/* aR */
	mulsd	%xmm12, %xmm13			/* gammaR*pR */
	divsd	%xmm8, %xmm13			/* /rhoR */
	sqrtsd	%xmm13, %xmm13			/* aR */

	/* SL = min(uL - aL, uR - aR) */
	movsd	%xmm2, %xmm0
	subsd	%xmm6, %xmm0			/* uL - aL */
	movsd	%xmm9, %xmm1
	subsd	%xmm13, %xmm1			/* uR - aR */
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -80(%rbp)		/* SL */

	/* SR = max(uL + aL, uR + aR) */
	addsd	%xmm6, %xmm2			/* uL + aL */
	addsd	%xmm13, %xmm9			/* uR + aR */
	maxsd	%xmm9, %xmm2
	movsd	%xmm2, -88(%rbp)		/* SR */

	/* Compute conserved and physical flux for left side */
	movq	-64(%rbp), %rax
	movsd	(%rax), %xmm0			/* rhoL */
	movsd	8(%rax), %xmm1			/* uL */
	movsd	16(%rax), %xmm2			/* vL */
	movsd	24(%rax), %xmm3			/* wL */
	movsd	32(%rax), %xmm4			/* pL */
	movsd	48(%rax), %xmm5			/* einL */

	/* E_L = 0.5*rho*(u^2+v^2+w^2) + ein */
	movsd	%xmm1, %xmm6
	mulsd	%xmm6, %xmm6			/* u^2 */
	movsd	%xmm2, %xmm7
	mulsd	%xmm7, %xmm7			/* v^2 */
	addsd	%xmm6, %xmm7
	movsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6			/* w^2 */
	addsd	%xmm7, %xmm6
	mulsd	%xmm0, %xmm6
	mulsd	%xmm15, %xmm6			/* *0.5 */
	addsd	%xmm5, %xmm6			/* + ein */
	movsd	%xmm6, -96(%rbp)		/* EL */

	/* Left conserved */
	movsd	%xmm0, -104(%rbp)		/* cL0 = rho */
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -112(%rbp)		/* cL1 = rho*u */
	movsd	(%rax), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -120(%rbp)		/* cL2 = rho*v */
	movsd	(%rax), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, -128(%rbp)		/* cL3 = rho*w */
	movsd	-96(%rbp), %xmm0
	movsd	%xmm0, -136(%rbp)		/* cL4 = E */

	/* Left physical flux */
	movsd	(%rax), %xmm0			/* rho */
	movsd	8(%rax), %xmm1			/* u */
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -144(%rbp)		/* fl0 = rho*u */
	movsd	8(%rax), %xmm1
	mulsd	%xmm1, %xmm1			/* u^2 */
	mulsd	%xmm0, %xmm1
	addsd	32(%rax), %xmm1			/* + p */
	movsd	%xmm1, -152(%rbp)		/* fl1 = rho*u^2+p */
	movsd	8(%rax), %xmm1
	mulsd	16(%rax), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -160(%rbp)		/* fl2 = rho*u*v */
	movsd	8(%rax), %xmm1
	mulsd	24(%rax), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -168(%rbp)		/* fl3 = rho*u*w */
	movsd	-96(%rbp), %xmm0
	addsd	32(%rax), %xmm0			/* E + p */
	mulsd	8(%rax), %xmm0			/* *u */
	movsd	%xmm0, -176(%rbp)		/* fl4 = (E+p)*u */

	/* Compute conserved and physical flux for right side */
	movq	-72(%rbp), %rax
	movsd	(%rax), %xmm0			/* rhoR */
	movsd	8(%rax), %xmm1			/* uR */
	movsd	16(%rax), %xmm2			/* vR */
	movsd	24(%rax), %xmm3			/* wR */
	movsd	32(%rax), %xmm4			/* pR */
	movsd	48(%rax), %xmm5			/* einR */

	/* E_R = 0.5*rho*(u^2+v^2+w^2) + ein */
	movsd	%xmm1, %xmm6
	mulsd	%xmm6, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm6, %xmm7
	movsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm7, %xmm6
	mulsd	%xmm0, %xmm6
	mulsd	%xmm15, %xmm6			/* *0.5 */
	addsd	%xmm5, %xmm6
	movsd	%xmm6, -184(%rbp)		/* ER */

	/* Right conserved */
	movsd	%xmm0, -192(%rbp)		/* cR0 = rho */
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -200(%rbp)		/* cR1 = rho*u */
	movsd	(%rax), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -208(%rbp)		/* cR2 = rho*v */
	movsd	(%rax), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, -216(%rbp)		/* cR3 = rho*w */
	movsd	-184(%rbp), %xmm0
	movsd	%xmm0, -224(%rbp)		/* cR4 = E */

	/* Right physical flux */
	movsd	(%rax), %xmm0			/* rho */
	movsd	8(%rax), %xmm1			/* u */
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -232(%rbp)		/* fr0 = rho*u */
	movsd	8(%rax), %xmm1
	mulsd	%xmm1, %xmm1			/* u^2 */
	mulsd	%xmm0, %xmm1
	addsd	32(%rax), %xmm1			/* + p */
	movsd	%xmm1, -240(%rbp)		/* fr1 = rho*u^2+p */
	movsd	8(%rax), %xmm1
	mulsd	16(%rax), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -248(%rbp)		/* fr2 = rho*u*v */
	movsd	8(%rax), %xmm1
	mulsd	24(%rax), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -256(%rbp)		/* fr3 = rho*u*w */
	movsd	-184(%rbp), %xmm0
	addsd	32(%rax), %xmm0			/* E + p */
	mulsd	8(%rax), %xmm0			/* *u */
	movsd	%xmm0, -264(%rbp)		/* fr4 = (E+p)*u */

	/* Check hybrid flags */
	movq	-40(%rbp), %rax
	testq	%rax, %rax
	je	.L_use_hllc

	/* Check shock flags: cell f-1 index = f, cell f index = f+1 */
	movq	-32(%rbp), %rcx
	movq	%r15, %rax
	movq	(%rcx,%rax,8), %r10
	testq	%r10, %r10
	jne	.L_use_hlle
	leaq	1(%r15), %rax
	movq	(%rcx,%rax,8), %r10
	testq	%r10, %r10
	jne	.L_use_hlle
	jmp	.L_use_hllc

.L_use_hlle:
	/* SL, SR already computed */
	movsd	-80(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm0, %xmm1
	ja	.L_use_left_flux		/* SL > 0 */

	movsd	-88(%rbp), %xmm0
	ucomisd	%xmm0, %xmm1
	ja	.L_use_right_flux		/* SR < 0 */

	/* HLLE formula: (SR*FL - SL*FR + SR*SL*(CR-CL))/(SR-SL) */
	movsd	-88(%rbp), %xmm15		/* SR */
	movsd	-80(%rbp), %xmm14		/* SL */
	movsd	%xmm15, %xmm13
	subsd	%xmm14, %xmm13			/* SR - SL */

	/* Component 0 */
	movsd	-144(%rbp), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	-232(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-192(%rbp), %xmm1
	subsd	-104(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	mulsd	%xmm15, %xmm1
	addsd	%xmm0, %xmm1
	divsd	%xmm13, %xmm1
	movq	-56(%rbp), %rax
	movsd	%xmm1, (%rax,%r15,8)

	/* Component 1 */
	movsd	-152(%rbp), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	-240(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-200(%rbp), %xmm1
	subsd	-112(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	mulsd	%xmm15, %xmm1
	addsd	%xmm0, %xmm1
	divsd	%xmm13, %xmm1
	movq	-56(%rbp), %rax
	movsd	%xmm1, 8(%rax,%r15,8)

	/* Component 2 */
	movsd	-160(%rbp), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	-248(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-208(%rbp), %xmm1
	subsd	-120(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	mulsd	%xmm15, %xmm1
	addsd	%xmm0, %xmm1
	divsd	%xmm13, %xmm1
	movq	-56(%rbp), %rax
	movsd	%xmm1, 16(%rax,%r15,8)

	/* Component 3 */
	movsd	-168(%rbp), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	-256(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-216(%rbp), %xmm1
	subsd	-128(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	mulsd	%xmm15, %xmm1
	addsd	%xmm0, %xmm1
	divsd	%xmm13, %xmm1
	movq	-56(%rbp), %rax
	movsd	%xmm1, 24(%rax,%r15,8)

	/* Component 4 */
	movsd	-176(%rbp), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	-264(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-224(%rbp), %xmm1
	subsd	-136(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	mulsd	%xmm15, %xmm1
	addsd	%xmm0, %xmm1
	divsd	%xmm13, %xmm1
	movq	-56(%rbp), %rax
	movsd	%xmm1, 32(%rax,%r15,8)

	jmp	.L_next_face

.L_use_left_flux:
	movq	-56(%rbp), %rax
	movsd	-144(%rbp), %xmm0
	movsd	%xmm0, (%rax,%r15,8)
	movsd	-152(%rbp), %xmm0
	movsd	%xmm0, 8(%rax,%r15,8)
	movsd	-160(%rbp), %xmm0
	movsd	%xmm0, 16(%rax,%r15,8)
	movsd	-168(%rbp), %xmm0
	movsd	%xmm0, 24(%rax,%r15,8)
	movsd	-176(%rbp), %xmm0
	movsd	%xmm0, 32(%rax,%r15,8)
	jmp	.L_next_face

.L_use_right_flux:
	movq	-56(%rbp), %rax
	movsd	-232(%rbp), %xmm0
	movsd	%xmm0, (%rax,%r15,8)
	movsd	-240(%rbp), %xmm0
	movsd	%xmm0, 8(%rax,%r15,8)
	movsd	-248(%rbp), %xmm0
	movsd	%xmm0, 16(%rax,%r15,8)
	movsd	-256(%rbp), %xmm0
	movsd	%xmm0, 24(%rax,%r15,8)
	movsd	-264(%rbp), %xmm0
	movsd	%xmm0, 32(%rax,%r15,8)
	jmp	.L_next_face

.L_use_hllc:
	/* SL >= 0 => left flux */
	movsd	-80(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm0, %xmm1
	ja	.L_use_left_flux		/* SL >= 0 */

	/* Compute qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
	 *               (rhoR*(SR-uR) - rhoL*(SL-uL))
	 */
	movq	-72(%rbp), %rax
	movsd	(%rax), %xmm0			/* rhoR */
	movsd	8(%rax), %xmm1			/* uR */
	movsd	-88(%rbp), %xmm2
	subsd	%xmm1, %xmm2			/* SR-uR */
	mulsd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2			/* rhoR*uR*(SR-uR) */

	movq	-64(%rbp), %rax
	movsd	(%rax), %xmm0			/* rhoL */
	movsd	8(%rax), %xmm1			/* uL */
	movsd	-80(%rbp), %xmm3
	subsd	%xmm1, %xmm3			/* SL-uL */
	mulsd	%xmm0, %xmm3
	mulsd	%xmm1, %xmm3			/* rhoL*uL*(SL-uL) */

	subsd	%xmm3, %xmm2
	movq	-64(%rbp), %rax
	addsd	32(%rax), %xmm2			/* + pL */
	movq	-72(%rbp), %rax
	subsd	32(%rax), %xmm2			/* - pR */

	/* Denominator */
	movq	-72(%rbp), %rax
	movsd	(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	-88(%rbp), %xmm3
	subsd	%xmm1, %xmm3
	mulsd	%xmm0, %xmm3

	movq	-64(%rbp), %rax
	movsd	(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	-80(%rbp), %xmm4
	subsd	%xmm1, %xmm4
	mulsd	%xmm0, %xmm4

	subsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm2
	movsd	%xmm2, -272(%rbp)		/* qs */

	/* ps = rhoL*(SL-uL)*(qs-uL) + pL */
	movq	-64(%rbp), %rax
	movsd	(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	-80(%rbp), %xmm2
	subsd	%xmm1, %xmm2			/* SL-uL */
	mulsd	%xmm0, %xmm2			/* rhoL*(SL-uL) */
	movsd	-272(%rbp), %xmm0
	subsd	%xmm1, %xmm0			/* qs-uL */
	mulsd	%xmm2, %xmm0
	addsd	32(%rax), %xmm0
	movsd	%xmm0, -280(%rbp)		/* ps */

	/* Decide side */
	movsd	-272(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm0, %xmm1
	ja	.L_check_right

	/* Left side, S = SL */
	movsd	-80(%rbp), %xmm14
	movq	-64(%rbp), %rax
	movsd	(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	16(%rax), %xmm2
	movsd	24(%rax), %xmm3
	movsd	48(%rax), %xmm4
	movsd	-96(%rbp), %xmm5
	movsd	-280(%rbp), %xmm6
	movsd	-272(%rbp), %xmm7
	jmp	.L_star_flux

.L_check_right:
	movsd	-88(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm0, %xmm1
	ja	.L_use_right_flux		/* SR < 0 */

	/* Right side, S = SR */
	movsd	-88(%rbp), %xmm14
	movq	-72(%rbp), %rax
	movsd	(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	16(%rax), %xmm2
	movsd	24(%rax), %xmm3
	movsd	48(%rax), %xmm4
	movsd	-184(%rbp), %xmm5
	movsd	-280(%rbp), %xmm6
	movsd	-272(%rbp), %xmm7
	jmp	.L_star_flux

.L_star_flux:
	/* r = (S - u) / (S - qs) */
	movsd	%xmm14, %xmm8
	subsd	%xmm1, %xmm8			/* S-u */
	movsd	%xmm14, %xmm9
	subsd	%xmm7, %xmm9			/* S-qs */
	divsd	%xmm9, %xmm8			/* r */

	/* Star conserved */
	movsd	%xmm0, %xmm10
	mulsd	%xmm8, %xmm10			/* rho*r */
	movsd	%xmm10, -296(%rbp)
	mulsd	%xmm7, %xmm10			/* rho*r*qs */
	movsd	%xmm10, -304(%rbp)
	movsd	%xmm0, %xmm10
	mulsd	%xmm2, %xmm10			/* rho*v */
	mulsd	%xmm8, %xmm10
	movsd	%xmm10, -312(%rbp)
	movsd	%xmm0, %xmm10
	mulsd	%xmm3, %xmm10
	mulsd	%xmm8, %xmm10
	movsd	%xmm10, -320(%rbp)

	movsd	%xmm5, %xmm10
	mulsd	%xmm8, %xmm10			/* E*r */
	movsd	%xmm6, %xmm11
	mulsd	%xmm7, %xmm11			/* ps*qs */
	movsd	%xmm1, %xmm12
	mulsd	%xmm4, %xmm12			/* p*u */
	subsd	%xmm12, %xmm11
	divsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11
	movsd	%xmm11, -328(%rbp)

	/* Write flux: physical flux + S*(star - conserved) */
	imulq	$5, %r15, %rbx

	/* Check which side we're on by comparing S with SL */
	movsd	-80(%rbp), %xmm0
	ucomisd	%xmm0, %xmm14
	je	.L_use_left_for_star

	/* Right side */
	movq	-56(%rbp), %rax
	movsd	-232(%rbp), %xmm0
	movsd	-296(%rbp), %xmm1
	subsd	-192(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%rax,%rbx,8)

	movsd	-240(%rbp), %xmm0
	movsd	-304(%rbp), %xmm1
	subsd	-200(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 8(%rax,%rbx,8)

	movsd	-248(%rbp), %xmm0
	movsd	-312(%rbp), %xmm1
	subsd	-208(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 16(%rax,%rbx,8)

	movsd	-256(%rbp), %xmm0
	movsd	-320(%rbp), %xmm1
	subsd	-216(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 24(%rax,%rbx,8)

	movsd	-264(%rbp), %xmm0
	movsd	-328(%rbp), %xmm1
	subsd	-224(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%rax,%rbx,8)
	jmp	.L_next_face

.L_use_left_for_star:
	movq	-56(%rbp), %rax
	movsd	-144(%rbp), %xmm0
	movsd	-296(%rbp), %xmm1
	subsd	-104(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%rax,%rbx,8)

	movsd	-152(%rbp), %xmm0
	movsd	-304(%rbp), %xmm1
	subsd	-112(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 8(%rax,%rbx,8)

	movsd	-160(%rbp), %xmm0
	movsd	-312(%rbp), %xmm1
	subsd	-120(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 16(%rax,%rbx,8)

	movsd	-168(%rbp), %xmm0
	movsd	-320(%rbp), %xmm1
	subsd	-128(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 24(%rax,%rbx,8)

	movsd	-176(%rbp), %xmm0
	movsd	-328(%rbp), %xmm1
	subsd	-136(%rbp), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%rax,%rbx,8)
	jmp	.L_next_face

.L_zero_flux:
	movq	-56(%rbp), %rax
	imulq	$5, %r15, %rcx
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%rax,%rcx,8)
	movsd	%xmm0, 8(%rax,%rcx,8)
	movsd	%xmm0, 16(%rax,%rcx,8)
	movsd	%xmm0, 24(%rax,%rcx,8)
	movsd	%xmm0, 32(%rax,%rcx,8)

.L_next_face:
	incq	%r15
	jmp	.Lface_loop

.Ldone:
	addq	$336, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
.LC0:
	.double 0.5

	.size spark_riemann, .-spark_riemann

	.section .note.GNU-stack,"",@progbits
