	/* spark_riemann(n, qm, qp, shock, hybrid, tiny, flux)
	   System V ABI:  rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid
	                  xmm0=tiny  r9=flux

	   Stack usage (16*16 = 256 bytes):
	     rsp+  0 : UL[5]
	     rsp+ 40 : UR[5]
	     rsp+ 80 : FL[5]
	     rsp+120 : FR[5]
	     rsp+160 : US[5]
	     rsp+200 : SL       rsp+208 : SR
	     rsp+216 : nL       rsp+224 : nR
	     rsp+232 : ps       rsp+240 : S
	     rsp+248 : qs
	*/

	.section	.rodata
	.p2align	3
.Lhalf:
	.double	0.5

	.text
	.p2align	4
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	subq	$256, %rsp

	movq	%rdi, %rax
	incq	%rax
	imulq	$40, %rax
	addq	%r9, %rax
	movq	%rax, %rdi
	addq	$56, %rsi

	/* rdi = flux + 40*(n+1) : end of faces (excl.)
	   rsi = R = qm + 56 + 56*f
	   rdx = L = qp + 56*f
	   rcx = &shock[f]
	   r9  = F = flux + 40*f */

	jmp	.Ltest

.Lface:
	movsd	0(%rsi), %xmm1			/* rL */
	movsd	8(%rsi), %xmm2			/* uL */
	movsd	32(%rsi), %xmm3			/* pL */
	movsd	0(%rdx), %xmm4			/* rR */
	movsd	8(%rdx), %xmm5			/* uR */
	movsd	32(%rdx), %xmm6			/* pR */

	xorpd	%xmm7, %xmm7			/* 0.0 */

	/* vacuum / tiny check */
	ucomisd	%xmm7, %xmm1
	jbe	.Lc2
	ucomisd	%xmm0, %xmm1
	jb	.Lzero_flux
.Lc2:
	ucomisd	%xmm7, %xmm4
	jbe	.Lc3
	ucomisd	%xmm0, %xmm4
	jb	.Lzero_flux
.Lc3:
	ucomisd	%xmm7, %xmm3
	jbe	.Lc4
	ucomisd	%xmm0, %xmm3
	jb	.Lzero_flux
.Lc4:
	ucomisd	%xmm7, %xmm6
	jbe	.Lnovac
	ucomisd	%xmm0, %xmm6
	jb	.Lzero_flux

.Lnovac:
	/* cL = sqrt(gammaL*pL/rL), cR = sqrt(gammaR*pR/rR) */
	movsd	40(%rsi), %xmm7
	mulsd	%xmm3, %xmm7
	divsd	%xmm1, %xmm7
	sqrtsd	%xmm7, %xmm7			/* cL */
	movsd	40(%rdx), %xmm8
	mulsd	%xmm6, %xmm8
	divsd	%xmm4, %xmm8
	sqrtsd	%xmm8, %xmm8			/* cR */

	/* SL = (uL-cL < uR-cR) ? uL-cL : uR-cR */
	movapd	%xmm2, %xmm9
	subsd	%xmm7, %xmm9
	movapd	%xmm5, %xmm10
	subsd	%xmm8, %xmm10
	minsd	%xmm10, %xmm9
	movsd	%xmm9, 200(%rsp)		/* SL */

	/* SR = (uL+cL > uR+cR) ? uL+cL : uR+cR */
	movapd	%xmm2, %xmm9
	addsd	%xmm7, %xmm9
	movapd	%xmm5, %xmm10
	addsd	%xmm8, %xmm10
	maxsd	%xmm10, %xmm9
	movsd	%xmm9, 208(%rsp)		/* SR */

	/* ---------- left state and flux ---------- */
	movsd	16(%rsi), %xmm7			/* uLy */
	movsd	24(%rsi), %xmm8			/* uLz */

	movapd	%xmm2, %xmm9
	mulsd	%xmm9, %xmm9			/* uLx^2 */
	movapd	%xmm7, %xmm10
	mulsd	%xmm10, %xmm10			/* uLy^2 */
	addsd	%xmm10, %xmm9
	movapd	%xmm8, %xmm10
	mulsd	%xmm10, %xmm10			/* uLz^2 */
	addsd	%xmm10, %xmm9			/* u2L */

	movsd	.Lhalf(%rip), %xmm10
	mulsd	%xmm1, %xmm10			/* 0.5*rL */
	mulsd	%xmm9, %xmm10			/* 0.5*rL*u2L */
	addsd	48(%rsi), %xmm10		/* + rhoE */
	movsd	%xmm10, 32(%rsp)		/* UL[4] */

	movsd	%xmm1, 0(%rsp)			/* UL[0] */
	movapd	%xmm1, %xmm9
	mulsd	%xmm2, %xmm9			/* rL*uLx */
	movsd	%xmm9, 8(%rsp)			/* UL[1] */
	movapd	%xmm1, %xmm10
	mulsd	%xmm7, %xmm10
	movsd	%xmm10, 16(%rsp)		/* UL[2] */
	movapd	%xmm1, %xmm10
	mulsd	%xmm8, %xmm10
	movsd	%xmm10, 24(%rsp)		/* UL[3] */

	movsd	%xmm9, 80(%rsp)			/* FL[0] */
	movapd	%xmm9, %xmm10
	mulsd	%xmm2, %xmm10
	addsd	%xmm3, %xmm10
	movsd	%xmm10, 88(%rsp)		/* FL[1] */
	movapd	%xmm9, %xmm10
	mulsd	%xmm7, %xmm10
	movsd	%xmm10, 96(%rsp)		/* FL[2] */
	movapd	%xmm9, %xmm10
	mulsd	%xmm8, %xmm10
	movsd	%xmm10, 104(%rsp)		/* FL[3] */
	movsd	32(%rsp), %xmm10
	addsd	%xmm3, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	%xmm10, 112(%rsp)		/* FL[4] */

	/* ---------- right state and flux ---------- */
	movsd	16(%rdx), %xmm7			/* uRy */
	movsd	24(%rdx), %xmm8			/* uRz */

	movapd	%xmm5, %xmm9
	mulsd	%xmm9, %xmm9
	movapd	%xmm7, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm8, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9			/* u2R */

	movsd	.Lhalf(%rip), %xmm10
	mulsd	%xmm4, %xmm10
	mulsd	%xmm9, %xmm10
	addsd	48(%rdx), %xmm10
	movsd	%xmm10, 72(%rsp)		/* UR[4] */

	movsd	%xmm4, 40(%rsp)			/* UR[0] */
	movapd	%xmm4, %xmm9
	mulsd	%xmm5, %xmm9			/* rR*uRx */
	movsd	%xmm9, 48(%rsp)			/* UR[1] */
	movapd	%xmm4, %xmm10
	mulsd	%xmm7, %xmm10
	movsd	%xmm10, 56(%rsp)		/* UR[2] */
	movapd	%xmm4, %xmm10
	mulsd	%xmm8, %xmm10
	movsd	%xmm10, 64(%rsp)		/* UR[3] */

	movsd	%xmm9, 120(%rsp)		/* FR[0] */
	movapd	%xmm9, %xmm10
	mulsd	%xmm5, %xmm10
	addsd	%xmm6, %xmm10
	movsd	%xmm10, 128(%rsp)		/* FR[1] */
	movapd	%xmm9, %xmm10
	mulsd	%xmm7, %xmm10
	movsd	%xmm10, 136(%rsp)		/* FR[2] */
	movapd	%xmm9, %xmm10
	mulsd	%xmm8, %xmm10
	movsd	%xmm10, 144(%rsp)		/* FR[3] */
	movsd	72(%rsp), %xmm10
	addsd	%xmm6, %xmm10
	mulsd	%xmm5, %xmm10
	movsd	%xmm10, 152(%rsp)		/* FR[4] */

	/* ---------- dispatch ---------- */
	testq	%r8, %r8
	je	.Lstd
	movq	(%rcx), %rax
	orq	8(%rcx), %rax
	je	.Lstd

	/* hybrid shock branch */
	movsd	200(%rsp), %xmm7		/* SL */
	xorpd	%xmm11, %xmm11
	ucomisd	%xmm11, %xmm7
	jbe	.Lhyb_sr			/* !(SL > 0) */
	leaq	80(%rsp), %r11			/* F = FL */
	jmp	.Lcopy5

.Lhyb_sr:
	movsd	208(%rsp), %xmm8		/* SR */
	ucomisd	%xmm11, %xmm8
	jnb	.Lhyb_mid			/* !(SR < 0) */
	jp	.Lhyb_mid			/* unordered */
	leaq	120(%rsp), %r11			/* F = FR */
	jmp	.Lcopy5

.Lhyb_mid:
	movsd	200(%rsp), %xmm7
	movsd	208(%rsp), %xmm8
	movapd	%xmm8, %xmm9
	mulsd	%xmm7, %xmm9			/* SR*SL */
	movapd	%xmm8, %xmm10
	subsd	%xmm7, %xmm10			/* SR-SL */
	xorl	%eax, %eax
.Lhloop:
	movsd	80(%rsp,%rax,8), %xmm11
	mulsd	%xmm8, %xmm11			/* SR*FL[v] */
	movsd	120(%rsp,%rax,8), %xmm12
	mulsd	%xmm7, %xmm12			/* SL*FR[v] */
	subsd	%xmm12, %xmm11
	movsd	40(%rsp,%rax,8), %xmm12
	subsd	(%rsp,%rax,8), %xmm12		/* UR[v]-UL[v] */
	mulsd	%xmm9, %xmm12
	addsd	%xmm12, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%xmm11, (%r9,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lhloop
	jmp	.Ladvance

	/* ---------- standard (non hybrid) path ---------- */
.Lstd:
	movsd	200(%rsp), %xmm7		/* SL */
	xorpd	%xmm11, %xmm11
	ucomisd	%xmm11, %xmm7
	jb	.Lstar				/* !(SL >= 0) */
	leaq	80(%rsp), %r11			/* F = FL */
	jmp	.Lcopy5

.Lstar:
	movsd	200(%rsp), %xmm7		/* SL */
	movsd	208(%rsp), %xmm8		/* SR */
	movapd	%xmm7, %xmm9
	subsd	%xmm2, %xmm9
	movsd	%xmm9, 216(%rsp)		/* nL */
	movapd	%xmm8, %xmm9
	subsd	%xmm5, %xmm9
	movsd	%xmm9, 224(%rsp)		/* nR */

	/* num = ((rR*uR)*nR - (rL*uL)*nL) + pL - pR */
	movapd	%xmm4, %xmm10
	mulsd	%xmm5, %xmm10
	mulsd	224(%rsp), %xmm10
	movapd	%xmm1, %xmm11
	mulsd	%xmm2, %xmm11
	mulsd	216(%rsp), %xmm11
	subsd	%xmm11, %xmm10
	addsd	%xmm3, %xmm10
	subsd	%xmm6, %xmm10

	/* den = (rR*nR) - (rL*nL) */
	movapd	%xmm4, %xmm12
	mulsd	224(%rsp), %xmm12
	movapd	%xmm1, %xmm13
	mulsd	216(%rsp), %xmm13
	subsd	%xmm13, %xmm12

	divsd	%xmm12, %xmm10
	movsd	%xmm10, 248(%rsp)		/* qs */

	/* ps = ((rL*nL)*(qs-uL)) + pL */
	movapd	%xmm1, %xmm11
	mulsd	216(%rsp), %xmm11
	movapd	%xmm10, %xmm12
	subsd	%xmm2, %xmm12
	mulsd	%xmm12, %xmm11
	addsd	%xmm3, %xmm11
	movsd	%xmm11, 232(%rsp)		/* ps */

	xorpd	%xmm14, %xmm14
	ucomisd	%xmm14, %xmm10			/* qs ? 0 */
	jae	.Lleft
	ucomisd	%xmm14, %xmm8			/* SR ? 0 */
	jae	.Lright
	leaq	120(%rsp), %r11			/* F = FR */
	jmp	.Lcopy5

.Lleft:
	movsd	200(%rsp), %xmm7		/* S = SL */
	movsd	%xmm7, 240(%rsp)
	movsd	216(%rsp), %xmm9		/* nL */
	movapd	%xmm7, %xmm10
	subsd	248(%rsp), %xmm10		/* dL */

	movsd	0(%rsp), %xmm11
	mulsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%xmm11, 160(%rsp)		/* US[0] */
	movapd	%xmm11, %xmm12
	mulsd	248(%rsp), %xmm12
	movsd	%xmm12, 168(%rsp)		/* US[1] */
	movsd	16(%rsp), %xmm11
	mulsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%xmm11, 176(%rsp)		/* US[2] */
	movsd	24(%rsp), %xmm11
	mulsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%xmm11, 184(%rsp)		/* US[3] */
	movsd	32(%rsp), %xmm11
	mulsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	232(%rsp), %xmm12
	mulsd	248(%rsp), %xmm12
	movapd	%xmm3, %xmm13
	mulsd	%xmm2, %xmm13
	subsd	%xmm13, %xmm12
	divsd	%xmm10, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm11, 192(%rsp)		/* US[4] */

	leaq	0(%rsp), %r10			/* U = UL */
	leaq	80(%rsp), %r11			/* FF = FL */
	jmp	.Lcombine

.Lright:
	movsd	208(%rsp), %xmm7		/* S = SR */
	movsd	%xmm7, 240(%rsp)
	movsd	224(%rsp), %xmm9		/* nR */
	movapd	%xmm7, %xmm10
	subsd	248(%rsp), %xmm10		/* dR */

	movsd	40(%rsp), %xmm11
	mulsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%xmm11, 160(%rsp)		/* US[0] */
	movapd	%xmm11, %xmm12
	mulsd	248(%rsp), %xmm12
	movsd	%xmm12, 168(%rsp)		/* US[1] */
	movsd	56(%rsp), %xmm11
	mulsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%xmm11, 176(%rsp)		/* US[2] */
	movsd	64(%rsp), %xmm11
	mulsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%xmm11, 184(%rsp)		/* US[3] */
	movsd	72(%rsp), %xmm11
	mulsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	232(%rsp), %xmm12
	mulsd	248(%rsp), %xmm12
	movapd	%xmm6, %xmm13
	mulsd	%xmm5, %xmm13
	subsd	%xmm13, %xmm12
	divsd	%xmm10, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm11, 192(%rsp)		/* US[4] */

	leaq	40(%rsp), %r10			/* U = UR */
	leaq	120(%rsp), %r11			/* FF = FR */

	/* F[v] = FF[v] + S*(US[v]-U[v]) */
.Lcombine:
	movsd	240(%rsp), %xmm14		/* S */
	xorl	%eax, %eax
.Lc5loop:
	movsd	160(%rsp,%rax,8), %xmm15
	subsd	(%r10,%rax,8), %xmm15
	mulsd	%xmm14, %xmm15
	addsd	(%r11,%rax,8), %xmm15
	movsd	%xmm15, (%r9,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lc5loop
	jmp	.Ladvance

	/* copy 5 doubles from (%r11) to (%r9) */
.Lcopy5:
	xorl	%eax, %eax
.Lc5copy:
	movsd	(%r11,%rax,8), %xmm11
	movsd	%xmm11, (%r9,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lc5copy
	jmp	.Ladvance

	/* zero flux */
.Lzero_flux:
	xorpd	%xmm11, %xmm11
	movsd	%xmm11, 0(%r9)
	movsd	%xmm11, 8(%r9)
	movsd	%xmm11, 16(%r9)
	movsd	%xmm11, 24(%r9)
	movsd	%xmm11, 32(%r9)

.Ladvance:
	addq	$56, %rsi
	addq	$56, %rdx
	addq	$40, %r9
	addq	$8, %rcx

.Ltest:
	cmpq	%rdi, %r9
	jne	.Lface

.Ldone:
	addq	$256, %rsp
	ret

	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
