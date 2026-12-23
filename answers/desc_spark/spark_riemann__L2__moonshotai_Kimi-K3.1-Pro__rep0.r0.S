	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$512, %rsp

	/*
	 * Local storage, relative to %rsp:
	 *   8: hybrid
	 *  16: S_L             24: S_R
	 *  32: q*              40: p*
	 *  48: N_L             56: N_R
	 *  64: U_L[5]         104: U_R[5]
	 * 144: F_L[5]         184: F_R[5]
	 * 224: Ustar[5]
	 * 264: selected S     272: selected N     280: D
	 * 288: HLLE denominator                  296: S_R*S_L
	 */

	movapd	%xmm0, %xmm14		/* tiny */
	movq	%r8, 8(%rsp)		/* hybrid */
	leaq	56(%rsi), %r12		/* R = qm of cell 0 */
	movq	%rdx, %r13		/* L = qp of cell -1 */
	movq	%rcx, %r14		/* &shock[f] */
	movq	%r9, %r15		/* &flux[5*f] */
	movq	%rdi, %rbx
	incq	%rbx			/* n+1 faces */
	xorpd	%xmm15, %xmm15		/* 0.0 */

.Lface_loop:
	/* Vacuum/tiny-state test for the left state. */
	movsd	0(%r13), %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Lcheck_left_p
	ucomisd	%xmm14, %xmm0
	jb	.Lzero_flux
.Lcheck_left_p:
	movsd	32(%r13), %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Lcheck_right_rho
	ucomisd	%xmm14, %xmm0
	jb	.Lzero_flux

	/* Vacuum/tiny-state test for the right state. */
.Lcheck_right_rho:
	movsd	0(%r12), %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Lcheck_right_p
	ucomisd	%xmm14, %xmm0
	jb	.Lzero_flux
.Lcheck_right_p:
	movsd	32(%r12), %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Lstates_ok
	ucomisd	%xmm14, %xmm0
	jb	.Lzero_flux

.Lstates_ok:
	/* Construct U_L and F_L. */
	movsd	0(%r13), %xmm0		/* rho */
	movsd	%xmm0, 64(%rsp)
	movsd	8(%r13), %xmm1		/* u */
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2		/* rho*u */
	movsd	%xmm2, 72(%rsp)
	movsd	%xmm2, 144(%rsp)

	movapd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	32(%r13), %xmm3
	movsd	%xmm3, 152(%rsp)	/* rho*u*u+p */

	movsd	16(%r13), %xmm4		/* v */
	movapd	%xmm0, %xmm5
	mulsd	%xmm4, %xmm5
	movsd	%xmm5, 80(%rsp)		/* rho*v */
	movapd	%xmm2, %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm6, 160(%rsp)	/* rho*u*v */

	movsd	24(%r13), %xmm4		/* w */
	movapd	%xmm0, %xmm5
	mulsd	%xmm4, %xmm5
	movsd	%xmm5, 88(%rsp)		/* rho*w */
	movapd	%xmm2, %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm6, 168(%rsp)	/* rho*u*w */

	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5		/* u^2 */
	movsd	16(%r13), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	24(%r13), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5		/* |u|^2 */
	mulsd	%xmm0, %xmm5
	mulsd	.Lhalf(%rip), %xmm5
	addsd	48(%r13), %xmm5		/* E */
	movsd	%xmm5, 96(%rsp)
	addsd	32(%r13), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 176(%rsp)	/* (E+p)*u */

	/* Construct U_R and F_R. */
	movsd	0(%r12), %xmm0
	movsd	%xmm0, 104(%rsp)
	movsd	8(%r12), %xmm1
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, 112(%rsp)
	movsd	%xmm2, 184(%rsp)

	movapd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	32(%r12), %xmm3
	movsd	%xmm3, 192(%rsp)

	movsd	16(%r12), %xmm4
	movapd	%xmm0, %xmm5
	mulsd	%xmm4, %xmm5
	movsd	%xmm5, 120(%rsp)
	movapd	%xmm2, %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm6, 200(%rsp)

	movsd	24(%r12), %xmm4
	movapd	%xmm0, %xmm5
	mulsd	%xmm4, %xmm5
	movsd	%xmm5, 128(%rsp)
	movapd	%xmm2, %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm6, 208(%rsp)

	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	16(%r12), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	24(%r12), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm0, %xmm5
	mulsd	.Lhalf(%rip), %xmm5
	addsd	48(%r12), %xmm5
	movsd	%xmm5, 136(%rsp)
	addsd	32(%r12), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 216(%rsp)

	/* Sound speeds and the two outer wave speeds. */
	movsd	40(%r13), %xmm0
	mulsd	32(%r13), %xmm0
	divsd	0(%r13), %xmm0
	sqrtsd	%xmm0, %xmm0		/* c_L */

	movsd	40(%r12), %xmm1
	mulsd	32(%r12), %xmm1
	divsd	0(%r12), %xmm1
	sqrtsd	%xmm1, %xmm1		/* c_R */

	movsd	8(%r13), %xmm2
	movapd	%xmm2, %xmm3
	subsd	%xmm0, %xmm2		/* u_L-c_L */
	addsd	%xmm0, %xmm3		/* u_L+c_L */

	movsd	8(%r12), %xmm4
	movapd	%xmm4, %xmm5
	subsd	%xmm1, %xmm4		/* u_R-c_R */
	addsd	%xmm1, %xmm5		/* u_R+c_R */

	minsd	%xmm4, %xmm2
	maxsd	%xmm5, %xmm3
	movsd	%xmm2, 16(%rsp)		/* S_L */
	movsd	%xmm3, 24(%rsp)		/* S_R */

	/* Select HLLE only in hybrid mode next to a flagged shock. */
	cmpq	$0, 8(%rsp)
	je	.Luse_hllc
	movq	0(%r14), %rax
	orq	8(%r14), %rax
	jne	.Luse_hlle

.Luse_hllc:
	movsd	16(%rsp), %xmm0
	ucomisd	%xmm15, %xmm0
	jae	.Lcopy_fl			/* S_L >= 0 */

	/* N_R and N_L. */
	movsd	24(%rsp), %xmm0
	subsd	8(%r12), %xmm0
	movsd	%xmm0, 56(%rsp)		/* N_R = S_R-u_R */

	movsd	0(%r12), %xmm1		/* rho_R */
	movapd	%xmm1, %xmm2
	mulsd	8(%r12), %xmm2
	mulsd	%xmm0, %xmm2		/* rho_R*u_R*N_R */
	movapd	%xmm1, %xmm3
	mulsd	%xmm0, %xmm3		/* rho_R*N_R */

	movsd	16(%rsp), %xmm4
	subsd	8(%r13), %xmm4
	movsd	%xmm4, 48(%rsp)		/* N_L = S_L-u_L */

	movsd	0(%r13), %xmm5		/* rho_L */
	movapd	%xmm5, %xmm6
	mulsd	8(%r13), %xmm6
	mulsd	%xmm4, %xmm6		/* rho_L*u_L*N_L */
	subsd	%xmm6, %xmm2
	addsd	32(%r13), %xmm2
	subsd	32(%r12), %xmm2		/* q* numerator */

	mulsd	%xmm4, %xmm5		/* rho_L*N_L */
	subsd	%xmm5, %xmm3		/* q* denominator */
	divsd	%xmm3, %xmm2
	movsd	%xmm2, 32(%rsp)		/* q* */

	/* p* = rho_L*N_L*(q*-u_L)+p_L. */
	movsd	0(%r13), %xmm0
	mulsd	48(%rsp), %xmm0
	movapd	%xmm2, %xmm1
	subsd	8(%r13), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	32(%r13), %xmm0
	movsd	%xmm0, 40(%rsp)

	movsd	32(%rsp), %xmm0
	ucomisd	%xmm15, %xmm0
	jae	.Lstar_left		/* q* >= 0 */

	movsd	24(%rsp), %xmm0
	ucomisd	%xmm15, %xmm0
	jae	.Lstar_right		/* q* < 0 and S_R >= 0 */
	jmp	.Lcopy_fr

.Lstar_left:
	movq	%r13, %r10		/* state pointer */
	leaq	64(%rsp), %r11		/* U_L */
	leaq	144(%rsp), %rdi		/* F_L */
	movsd	16(%rsp), %xmm0
	movsd	%xmm0, 264(%rsp)	/* S_L */
	movsd	48(%rsp), %xmm0
	movsd	%xmm0, 272(%rsp)	/* N_L */
	jmp	.Lbuild_star

.Lstar_right:
	movq	%r12, %r10		/* state pointer */
	leaq	104(%rsp), %r11		/* U_R */
	leaq	184(%rsp), %rdi		/* F_R */
	movsd	24(%rsp), %xmm0
	movsd	%xmm0, 264(%rsp)	/* S_R */
	movsd	56(%rsp), %xmm0
	movsd	%xmm0, 272(%rsp)	/* N_R */

.Lbuild_star:
	/* D = S-q*, and the first star-state component. */
	movsd	264(%rsp), %xmm0
	subsd	32(%rsp), %xmm0
	movsd	%xmm0, 280(%rsp)

	movsd	0(%r10), %xmm1
	mulsd	272(%rsp), %xmm1	/* rho*N */
	movapd	%xmm1, %xmm2
	divsd	%xmm0, %xmm2		/* rho* */
	movsd	%xmm2, 224(%rsp)

	movapd	%xmm2, %xmm3
	mulsd	32(%rsp), %xmm3
	movsd	%xmm3, 232(%rsp)	/* rho* q* */

	movsd	0(%r10), %xmm3
	mulsd	16(%r10), %xmm3
	mulsd	272(%rsp), %xmm3
	divsd	%xmm0, %xmm3
	movsd	%xmm3, 240(%rsp)	/* rho*v*N/D */

	movsd	0(%r10), %xmm3
	mulsd	24(%r10), %xmm3
	mulsd	272(%rsp), %xmm3
	divsd	%xmm0, %xmm3
	movsd	%xmm3, 248(%rsp)	/* rho*w*N/D */

	movsd	32(%r11), %xmm3		/* E */
	mulsd	272(%rsp), %xmm3	/* E*N */
	movsd	40(%rsp), %xmm4
	mulsd	32(%rsp), %xmm4		/* p* q* */
	addsd	%xmm4, %xmm3
	movsd	32(%r10), %xmm4
	mulsd	8(%r10), %xmm4		/* p*u */
	subsd	%xmm4, %xmm3
	divsd	%xmm0, %xmm3
	movsd	%xmm3, 256(%rsp)

	/* F = F_s + S*(Ustar-U_s), component by component. */
	xorl	%eax, %eax
.Lstar_output_loop:
	movsd	264(%rsp), %xmm0
	movsd	224(%rsp,%rax), %xmm1
	subsd	0(%r11,%rax), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	0(%rdi,%rax), %xmm0
	movsd	%xmm0, 0(%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lstar_output_loop
	jmp	.Ladvance

.Luse_hlle:
	movsd	16(%rsp), %xmm0
	ucomisd	%xmm15, %xmm0
	ja	.Lcopy_fl			/* S_L > 0 */

	movsd	24(%rsp), %xmm0
	ucomisd	%xmm15, %xmm0
	jb	.Lcopy_fr			/* S_L <= 0 and S_R < 0 */

	/* Denominator S_R-S_L and product S_R*S_L. */
	movsd	24(%rsp), %xmm0
	subsd	16(%rsp), %xmm0
	movsd	%xmm0, 288(%rsp)
	movsd	24(%rsp), %xmm0
	mulsd	16(%rsp), %xmm0
	movsd	%xmm0, 296(%rsp)

	xorl	%eax, %eax
.Lhlle_output_loop:
	movsd	24(%rsp), %xmm0
	mulsd	144(%rsp,%rax), %xmm0	/* S_R*F_L */
	movsd	16(%rsp), %xmm1
	mulsd	184(%rsp,%rax), %xmm1	/* S_L*F_R */
	subsd	%xmm1, %xmm0

	movsd	104(%rsp,%rax), %xmm2
	subsd	64(%rsp,%rax), %xmm2	/* U_R-U_L */
	mulsd	296(%rsp), %xmm2
	addsd	%xmm2, %xmm0
	divsd	288(%rsp), %xmm0
	movsd	%xmm0, 0(%r15,%rax)

	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lhlle_output_loop
	jmp	.Ladvance

.Lcopy_fl:
	movupd	144(%rsp), %xmm0
	movupd	%xmm0, 0(%r15)
	movupd	160(%rsp), %xmm0
	movupd	%xmm0, 16(%r15)
	movsd	176(%rsp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Ladvance

.Lcopy_fr:
	movupd	184(%rsp), %xmm0
	movupd	%xmm0, 0(%r15)
	movupd	200(%rsp), %xmm0
	movupd	%xmm0, 16(%r15)
	movsd	216(%rsp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Ladvance

.Lzero_flux:
	pxor	%xmm0, %xmm0
	movupd	%xmm0, 0(%r15)
	movupd	%xmm0, 16(%r15)
	movsd	%xmm0, 32(%r15)

.Ladvance:
	addq	$56, %r12
	addq	$56, %r13
	addq	$8, %r14
	addq	$40, %r15
	decq	%rbx
	jne	.Lface_loop

	addq	$512, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	spark_riemann, .-spark_riemann

	.section	.rodata
	.p2align	3
.Lhalf:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
