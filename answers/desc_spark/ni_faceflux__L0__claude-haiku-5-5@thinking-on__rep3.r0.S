/*
 * ni_faceflux: x86-64 SysV, GNU as (AT&T).
 * Straight-line translation of the C reference (flattening, WENO-Z style
 * reconstruction, HLL/HLLC Riemann solver, optional artificial viscosity).
 * Uses SSE2 scalar double only; no external calls.
 */

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

/* ---- stack frame offsets (bytes from rsp) ---- */
	.set O_PREVP, 0
	.set O_QM, 56
	.set O_QP, 112
	.set O_CP1, 168
	.set O_CP2, 176
	.set O_CP3, 184
	.set O_CM1, 192
	.set O_CM2, 200
	.set O_CM3, 208
	.set O_B1, 216
	.set O_B2, 224
	.set O_B3, 232
	.set O_NB1, 240
	.set O_NB2, 248
	.set O_NB3, 256
	.set O_UP, 264
	.set O_F, 280
	.set O_G, 288
	.set O_SD, 296
	.set O_SP, 304
	.set O_TINY, 312
	.set O_CVISC, 320
	.set O_HLL, 328
	.set O_UL, 336
	.set O_UR, 376
	.set O_FL, 416
	.set O_FR, 456
	.set O_US, 496
	.set O_SL, 536
	.set O_SR, 544
	.set O_LM, 552
	.set O_RM, 560
	.set O_CONTACT, 568
	.set O_PSTAR, 576
	.set O_NU, 584
	.set O_UA, 592
	.set O_UB, 632
	.set O_FRAME, 672

/* ---- macros ---- */

/* cons(q, u): B = base register, D = displacement of q, DST = frame offset of u */
	.macro CONS B, D, DST
	movsd	\D(\B), %xmm0
	movsd	\D+8(\B), %xmm1
	movsd	\D+16(\B), %xmm2
	movsd	\D+24(\B), %xmm3
	movsd	\D+48(\B), %xmm4
	movsd	%xmm0, \DST(%rsp)
	movapd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, \DST+8(%rsp)
	movapd	%xmm0, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, \DST+16(%rsp)
	movapd	%xmm0, %xmm5
	mulsd	%xmm3, %xmm5
	movsd	%xmm5, \DST+24(%rsp)
	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	movsd	kc05(%rip), %xmm6
	mulsd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, \DST+32(%rsp)
	.endm

/* phys(q, u, f): Q = q displacement, U = u frame offset, FO = f frame offset */
	.macro PHYS Q, U, FO
	movsd	\Q+8(%rsp), %xmm7
	movsd	\U+0(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \FO+0(%rsp)
	movsd	\U+8(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	\Q+32(%rsp), %xmm0
	movsd	%xmm0, \FO+8(%rsp)
	movsd	\U+16(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \FO+16(%rsp)
	movsd	\U+24(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \FO+24(%rsp)
	movsd	\U+32(%rsp), %xmm0
	addsd	\Q+32(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \FO+32(%rsp)
	.endm

/* one component of F = FLX + BND*(us - U) */
	.macro FSTEP K, U, FLX, BND
	movsd	O_US+\K(%rsp), %xmm0
	subsd	\U+\K(%rsp), %xmm0
	mulsd	\BND(%rsp), %xmm0
	addsd	\FLX+\K(%rsp), %xmm0
	movsd	%xmm0, \K(%r11)
	.endm

/* star() followed by the flux combination */
	.macro STARF Q, U, FLX, BND
	movsd	\BND(%rsp), %xmm0
	movsd	\Q+8(%rsp), %xmm1
	movapd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	movapd	%xmm0, %xmm3
	subsd	O_CONTACT(%rsp), %xmm3
	movsd	\Q(%rsp), %xmm4
	mulsd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, O_US(%rsp)
	movapd	%xmm4, %xmm5
	mulsd	O_CONTACT(%rsp), %xmm5
	movsd	%xmm5, O_US+8(%rsp)
	movsd	\U+16(%rsp), %xmm4
	mulsd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, O_US+16(%rsp)
	movsd	\U+24(%rsp), %xmm4
	mulsd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, O_US+24(%rsp)
	movsd	\U+32(%rsp), %xmm4
	mulsd	%xmm2, %xmm4
	movsd	O_PSTAR(%rsp), %xmm5
	mulsd	O_CONTACT(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movsd	\Q+32(%rsp), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	%xmm5, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, O_US+32(%rsp)
	FSTEP	0, \U, \FLX, \BND
	FSTEP	8, \U, \FLX, \BND
	FSTEP	16, \U, \FLX, \BND
	FSTEP	24, \U, \FLX, \BND
	FSTEP	32, \U, \FLX, \BND
	.endm

/* HLL flux component K */
	.macro HLLV K
	movsd	O_SR(%rsp), %xmm0
	mulsd	O_FL+\K(%rsp), %xmm0
	movsd	O_SL(%rsp), %xmm1
	mulsd	O_FR+\K(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	O_UR+\K(%rsp), %xmm2
	subsd	O_UL+\K(%rsp), %xmm2
	mulsd	%xmm5, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm4, %xmm0
	movsd	%xmm0, \K(%r11)
	.endm

	.macro COPYF SRC
	movsd	\SRC+0(%rsp), %xmm0
	movsd	%xmm0, 0(%r11)
	movsd	\SRC+8(%rsp), %xmm0
	movsd	%xmm0, 8(%r11)
	movsd	\SRC+16(%rsp), %xmm0
	movsd	%xmm0, 16(%r11)
	movsd	\SRC+24(%rsp), %xmm0
	movsd	%xmm0, 24(%r11)
	movsd	\SRC+32(%rsp), %xmm0
	movsd	%xmm0, 32(%r11)
	.endm

	.macro ZEROF
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r11)
	movsd	%xmm0, 8(%r11)
	movsd	%xmm0, 16(%r11)
	movsd	%xmm0, 24(%r11)
	movsd	%xmm0, 32(%r11)
	.endm

	.macro VISCV K
	movsd	O_UA+\K(%rsp), %xmm0
	subsd	O_UB+\K(%rsp), %xmm0
	mulsd	O_NU(%rsp), %xmm0
	addsd	\K(%r11), %xmm0
	movsd	%xmm0, \K(%r11)
	.endm

/* ---- entry ----
 * rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
 * xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * r15=n, r12=q, r13=shock, rbx=hybrid, r14=flux, rbp=c
 */
ni_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$O_FRAME, %rsp

	movq	%rdi, %r15
	movq	%rsi, %r12
	movq	%rdx, %r13
	movq	%rcx, %rbx
	movq	%r8, %r14
	movsd	%xmm0, O_TINY(%rsp)
	movsd	%xmm1, O_SD(%rsp)
	movsd	%xmm2, O_SP(%rsp)
	movsd	%xmm3, O_CVISC(%rsp)

	movq	$-1, %rbp
.Lcloop:
	cmpq	%r15, %rbp
	jg	.Lcend

	/* rax = &Q(c,0) */
	leaq	3(%rbp), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax

	/* ---- flattening(q, c) -> O_F, O_G ---- */
	movsd	88(%rax), %xmm0
	subsd	-24(%rax), %xmm0
	movsd	144(%rax), %xmm1
	subsd	-80(%rax), %xmm1
	pcmpeqd	%xmm7, %xmm7
	psrlq	$1, %xmm7
	andpd	%xmm7, %xmm0
	andpd	%xmm7, %xmm1
	movsd	kc1e99(%rip), %xmm2
	ucomisd	%xmm2, %xmm1
	jbe	.Lfl_a
	movapd	%xmm1, %xmm2
.Lfl_a:
	movapd	%xmm0, %xmm3
	divsd	%xmm2, %xmm3
	movsd	40(%rax), %xmm4
	mulsd	32(%rax), %xmm4
	movapd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5
	movsd	kc085(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	kc01(%rip), %xmm6
	movsd	kc1(%rip), %xmm9
	ucomisd	%xmm6, %xmm9
	ja	.Lfl_b
	movapd	%xmm9, %xmm6
.Lfl_b:
	xorpd	%xmm10, %xmm10
	ucomisd	%xmm10, %xmm6
	ja	.Lfl_c
	movapd	%xmm10, %xmm6
.Lfl_c:
	movsd	kc1(%rip), %xmm8
	movsd	8(%rax), %xmm11
	ucomisd	64(%rax), %xmm11
	jbe	.Lfl_end
	movsd	kc075(%rip), %xmm7
	subsd	%xmm5, %xmm7
	divsd	kc05(%rip), %xmm7
	movsd	kc1(%rip), %xmm9
	ucomisd	%xmm7, %xmm9
	ja	.Lfl_d
	movapd	%xmm9, %xmm7
.Lfl_d:
	movapd	%xmm7, %xmm8
	ucomisd	%xmm7, %xmm6
	jbe	.Lfl_e
	movapd	%xmm6, %xmm8
.Lfl_e:
.Lfl_end:
	movsd	kc1(%rip), %xmm9
	ucomisd	%xmm8, %xmm9
	ja	.Lfl_f
	movapd	%xmm9, %xmm8
.Lfl_f:
	movsd	%xmm8, O_F(%rsp)
	movsd	kc1(%rip), %xmm9
	subsd	%xmm8, %xmm9
	movsd	%xmm9, O_G(%rsp)

	/* ---- reconstruct(q, c, f) -> O_QM, O_QP ---- */
	xorl	%r10d, %r10d
.Lrloop:
	movsd	-112(%rax,%r10), %xmm0
	movsd	-56(%rax,%r10), %xmm1
	movsd	(%rax,%r10), %xmm2
	movsd	56(%rax,%r10), %xmm3
	movsd	112(%rax,%r10), %xmm4

	/* candidate polynomials */
	movsd	kc2(%rip), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	kc7(%rip), %xmm6
	mulsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm5
	movsd	kc11(%rip), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	divsd	kc6(%rip), %xmm5
	movsd	%xmm5, O_CP1(%rsp)

	movsd	kc5(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	subsd	%xmm1, %xmm5
	movsd	kc2(%rip), %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	divsd	kc6(%rip), %xmm5
	movsd	%xmm5, O_CP2(%rsp)

	movsd	kc2(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	kc5(%rip), %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm4, %xmm5
	divsd	kc6(%rip), %xmm5
	movsd	%xmm5, O_CP3(%rsp)

	movsd	kc5(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	%xmm0, %xmm5
	movsd	kc2(%rip), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	divsd	kc6(%rip), %xmm5
	movsd	%xmm5, O_CM1(%rsp)

	movsd	kc2(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	kc5(%rip), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm3, %xmm5
	divsd	kc6(%rip), %xmm5
	movsd	%xmm5, O_CM2(%rsp)

	movsd	kc11(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	kc7(%rip), %xmm6
	mulsd	%xmm3, %xmm6
	subsd	%xmm6, %xmm5
	movsd	kc2(%rip), %xmm6
	mulsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm5
	divsd	kc6(%rip), %xmm5
	movsd	%xmm5, O_CM3(%rsp)

	/* smoothness indicators */
	movsd	kc2(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6
	movsd	kc4(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7
	movsd	kc3(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm7
	mulsd	%xmm6, %xmm6
	mulsd	%xmm7, %xmm7
	movsd	kc1312(%rip), %xmm5
	mulsd	%xmm6, %xmm5
	movsd	kc025(%rip), %xmm6
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, O_B1(%rsp)

	movsd	kc2(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7
	mulsd	%xmm6, %xmm6
	mulsd	%xmm7, %xmm7
	movsd	kc1312(%rip), %xmm5
	mulsd	%xmm6, %xmm5
	movsd	kc025(%rip), %xmm6
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, O_B2(%rsp)

	movsd	kc2(%rip), %xmm5
	mulsd	%xmm3, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	movsd	kc3(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	kc4(%rip), %xmm7
	mulsd	%xmm3, %xmm7
	subsd	%xmm7, %xmm5
	addsd	%xmm4, %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	%xmm5, %xmm5
	movsd	kc1312(%rip), %xmm7
	mulsd	%xmm6, %xmm7
	movsd	kc025(%rip), %xmm6
	mulsd	%xmm5, %xmm6
	addsd	%xmm6, %xmm7
	movsd	%xmm7, O_B3(%rsp)

	/* tau = |b1 - b3|; nb_k = 1 + tau/(b_k + 1e-36) */
	movsd	O_B1(%rsp), %xmm5
	subsd	O_B3(%rsp), %xmm5
	pcmpeqd	%xmm6, %xmm6
	psrlq	$1, %xmm6
	andpd	%xmm6, %xmm5

	movsd	O_B1(%rsp), %xmm6
	addsd	kc1e36(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	kc1(%rip), %xmm7
	movsd	%xmm7, O_NB1(%rsp)

	movsd	O_B2(%rsp), %xmm6
	addsd	kc1e36(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	kc1(%rip), %xmm7
	movsd	%xmm7, O_NB2(%rsp)

	movsd	O_B3(%rsp), %xmm6
	addsd	kc1e36(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	kc1(%rip), %xmm7
	movsd	%xmm7, O_NB3(%rsp)

	/* up */
	movsd	kc01(%rip), %xmm0
	mulsd	O_NB1(%rsp), %xmm0
	movsd	kc06(%rip), %xmm1
	mulsd	O_NB2(%rsp), %xmm1
	movsd	kc03(%rip), %xmm2
	mulsd	O_NB3(%rsp), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	mulsd	O_CP1(%rsp), %xmm4
	movapd	%xmm1, %xmm5
	divsd	%xmm3, %xmm5
	mulsd	O_CP2(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movapd	%xmm2, %xmm5
	divsd	%xmm3, %xmm5
	mulsd	O_CP3(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, O_UP(%rsp)

	/* um */
	movsd	kc03(%rip), %xmm0
	mulsd	O_NB1(%rsp), %xmm0
	movsd	kc06(%rip), %xmm1
	mulsd	O_NB2(%rsp), %xmm1
	movsd	kc01(%rip), %xmm2
	mulsd	O_NB3(%rsp), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	mulsd	O_CM1(%rsp), %xmm4
	movapd	%xmm1, %xmm5
	divsd	%xmm3, %xmm5
	mulsd	O_CM2(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movapd	%xmm2, %xmm5
	divsd	%xmm3, %xmm5
	mulsd	O_CM3(%rsp), %xmm5
	addsd	%xmm5, %xmm4

	/* um = f*um + (1-f)*s2 ; up = f*up + (1-f)*s2 */
	mulsd	O_F(%rsp), %xmm4
	movsd	(%rax,%r10), %xmm5
	mulsd	O_G(%rsp), %xmm5
	addsd	%xmm5, %xmm4

	movsd	O_UP(%rsp), %xmm6
	mulsd	O_F(%rsp), %xmm6
	movsd	(%rax,%r10), %xmm5
	mulsd	O_G(%rsp), %xmm5
	addsd	%xmm5, %xmm6

	/* if ((up - s2)*(s2 - um) <= 0) um = up = s2 */
	movsd	(%rax,%r10), %xmm2
	movapd	%xmm6, %xmm7
	subsd	%xmm2, %xmm7
	movapd	%xmm2, %xmm8
	subsd	%xmm4, %xmm8
	mulsd	%xmm8, %xmm7
	xorpd	%xmm8, %xmm8
	ucomisd	%xmm7, %xmm8
	jb	.Lnoclamp
	movapd	%xmm2, %xmm4
	movapd	%xmm2, %xmm6
.Lnoclamp:
	movsd	%xmm4, O_QM(%rsp,%r10)
	movsd	%xmm6, O_QP(%rsp,%r10)

	addq	$8, %r10
	cmpq	$56, %r10
	jne	.Lrloop

	/* smalldens / smallpres clamps */
	movsd	O_SD(%rsp), %xmm0
	ucomisd	O_QM+0(%rsp), %xmm0
	jbe	.Lc1
	movsd	%xmm0, O_QM+0(%rsp)
.Lc1:
	movsd	O_SP(%rsp), %xmm0
	ucomisd	O_QM+32(%rsp), %xmm0
	jbe	.Lc2
	movsd	%xmm0, O_QM+32(%rsp)
.Lc2:
	movsd	O_SD(%rsp), %xmm0
	ucomisd	O_QP+0(%rsp), %xmm0
	jbe	.Lc3
	movsd	%xmm0, O_QP+0(%rsp)
.Lc3:
	movsd	O_SP(%rsp), %xmm0
	ucomisd	O_QP+32(%rsp), %xmm0
	jbe	.Lc4
	movsd	%xmm0, O_QP+32(%rsp)
.Lc4:

	/* ---- if c >= 0: riemann + viscosity ---- */
	testq	%rbp, %rbp
	js	.Lafterflux

	leaq	(%rbp,%rbp,4), %r11
	leaq	(%r14,%r11,8), %r11

	movq	$0, O_HLL(%rsp)
	testq	%rbx, %rbx
	jz	.Lhll_set
	movq	(%r13,%rbp,8), %rax
	testq	%rax, %rax
	jnz	.Lhll_on
	movq	8(%r13,%rbp,8), %rax
	testq	%rax, %rax
	jz	.Lhll_set
.Lhll_on:
	movq	$1, O_HLL(%rsp)
.Lhll_set:

	/* m = min(L.d, R.d, L.p, R.p) */
	movsd	56(%rsp), %xmm0
	ucomisd	0(%rsp), %xmm0
	jbe	.Lmin1
	movsd	0(%rsp), %xmm0
.Lmin1:
	movsd	32(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lmin2
	movapd	%xmm0, %xmm1
.Lmin2:
	movsd	88(%rsp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	.Lmin3
	movapd	%xmm1, %xmm2
.Lmin3:
	movsd	O_TINY(%rsp), %xmm3
	ucomisd	%xmm2, %xmm3
	jbe	.Lmin4
	ZEROF
	jmp	.Lriemdone
.Lmin4:

	/* al = sqrt(L.g*L.p/L.d), ar = sqrt(R.g*R.p/R.d) */
	movsd	40(%rsp), %xmm4
	mulsd	32(%rsp), %xmm4
	divsd	0(%rsp), %xmm4
	sqrtsd	%xmm4, %xmm4
	movsd	96(%rsp), %xmm5
	mulsd	88(%rsp), %xmm5
	divsd	56(%rsp), %xmm5
	sqrtsd	%xmm5, %xmm5

	/* sl = min(Lv-al, Rv-ar) */
	movsd	8(%rsp), %xmm6
	subsd	%xmm4, %xmm6
	movsd	64(%rsp), %xmm7
	subsd	%xmm5, %xmm7
	ucomisd	%xmm6, %xmm7
	ja	.Lsl1
	movapd	%xmm7, %xmm6
.Lsl1:
	movsd	%xmm6, O_SL(%rsp)

	/* sr = max(Lv+al, Rv+ar) */
	movsd	8(%rsp), %xmm6
	addsd	%xmm4, %xmm6
	movsd	64(%rsp), %xmm7
	addsd	%xmm5, %xmm7
	ucomisd	%xmm7, %xmm6
	ja	.Lsr1
	movapd	%xmm7, %xmm6
.Lsr1:
	movsd	%xmm6, O_SR(%rsp)

	/* ul, ur, fl, fr */
	CONS	%rsp, 0, O_UL
	CONS	%rsp, 56, O_UR
	PHYS	0, O_UL, O_FL
	PHYS	56, O_UR, O_FR

	cmpq	$0, O_HLL(%rsp)
	je	.Lnonhll

	/* HLL */
	xorpd	%xmm7, %xmm7
	movsd	O_SL(%rsp), %xmm0
	ucomisd	%xmm7, %xmm0
	ja	.Lcopyfl
	ucomisd	O_SR(%rsp), %xmm7
	ja	.Lcopyfr
	movsd	O_SR(%rsp), %xmm4
	subsd	O_SL(%rsp), %xmm4
	movsd	O_SR(%rsp), %xmm5
	mulsd	O_SL(%rsp), %xmm5
	HLLV	0
	HLLV	8
	HLLV	16
	HLLV	24
	HLLV	32
	jmp	.Lriemdone

.Lnonhll:
	xorpd	%xmm7, %xmm7
	movsd	O_SL(%rsp), %xmm0
	ucomisd	%xmm7, %xmm0
	jae	.Lcopyfl
	ucomisd	O_SR(%rsp), %xmm7
	ja	.Lcopyfr

	/* lm, rm */
	movsd	O_SL(%rsp), %xmm0
	subsd	8(%rsp), %xmm0
	mulsd	0(%rsp), %xmm0
	movsd	%xmm0, O_LM(%rsp)
	movsd	O_SR(%rsp), %xmm1
	subsd	64(%rsp), %xmm1
	mulsd	56(%rsp), %xmm1
	movsd	%xmm1, O_RM(%rsp)

	/* contact = (rm*Rv - lm*Lv + Lp - Rp)/(rm - lm) */
	movsd	O_RM(%rsp), %xmm2
	mulsd	64(%rsp), %xmm2
	movsd	O_LM(%rsp), %xmm3
	mulsd	8(%rsp), %xmm3
	subsd	%xmm3, %xmm2
	addsd	32(%rsp), %xmm2
	subsd	88(%rsp), %xmm2
	movsd	O_RM(%rsp), %xmm4
	subsd	O_LM(%rsp), %xmm4
	divsd	%xmm4, %xmm2
	movsd	%xmm2, O_CONTACT(%rsp)

	/* pstar = lm*(contact - Lv) + Lp */
	movapd	%xmm2, %xmm3
	subsd	8(%rsp), %xmm3
	mulsd	O_LM(%rsp), %xmm3
	addsd	32(%rsp), %xmm3
	movsd	%xmm3, O_PSTAR(%rsp)

	/* if (contact >= 0) left star else right star */
	ucomisd	%xmm7, %xmm2
	jb	.Lelse
	STARF	0, O_UL, O_FL, O_SL
	jmp	.Lriemdone
.Lelse:
	STARF	56, O_UR, O_FR, O_SR
	jmp	.Lriemdone

.Lcopyfl:
	COPYF	O_FL
	jmp	.Lriemdone
.Lcopyfr:
	COPYF	O_FR

.Lriemdone:
	/* ---- artificial viscosity ---- */
	movsd	O_CVISC(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jp	.Lvisc
	je	.Lafterflux
.Lvisc:
	leaq	3(%rbp), %r9
	imulq	$56, %r9, %r9
	addq	%r12, %r9
	leaq	-56(%r9), %r8
	movsd	8(%r8), %xmm0
	subsd	8(%r9), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lvd1
	xorpd	%xmm0, %xmm0
.Lvd1:
	movsd	O_CVISC(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, O_NU(%rsp)
	CONS	%r8, 0, O_UA
	CONS	%r9, 0, O_UB
	VISCV	0
	VISCV	8
	VISCV	16
	VISCV	24
	VISCV	32

.Lafterflux:
	/* prevp = qp */
	xorl	%r10d, %r10d
.Lcp:
	movsd	O_QP(%rsp,%r10), %xmm0
	movsd	%xmm0, O_PREVP(%rsp,%r10)
	addq	$8, %r10
	cmpq	$56, %r10
	jne	.Lcp

	incq	%rbp
	jmp	.Lcloop

.Lcend:
	addq	$O_FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	ni_faceflux, .-ni_faceflux

/* ---- constants ---- */
	.section .rodata
	.align 8
kc1:	.double 1.0
kc2:	.double 2.0
kc3:	.double 3.0
kc4:	.double 4.0
kc5:	.double 5.0
kc6:	.double 6.0
kc7:	.double 7.0
kc11:	.double 11.0
kc025:	.double 0.25
kc05:	.double 0.5
kc01:	.double 0.1
kc06:	.double 0.6
kc03:	.double 0.3
kc075:	.double 0.75
kc085:	.double 0.85
kc1e36:	.double 1e-36
kc1e99:	.double 1e-99
kc1312:	.quad 0x3FF1555555555555	/* 13.0/12.0 */

	.section .note.GNU-stack,"",@progbits
