/* spark_riemann: SPARK-style HLLC-type Riemann flux at n+1 faces.
 * SysV AMD64 ABI. Scalar SSE2 only; no calls. */

	.section .rodata
	.align	8
.Lhalf:
	.double	0.5

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

/* CONS ptr, rr, uu, pp, ub, fb
 * Builds conserved state U[0..4] at ub(%rsp) and flux F[0..4] at fb(%rsp)
 * from the 7-double cell record at ptr. rr=density, uu=vx, pp=pressure (xmm regs).
 * Clobbers xmm7..xmm12. */
	.macro	CONS ptr, rr, uu, pp, ub, fb
	movsd	\rr, \ub(%rsp)			/* U0 = r */
	movapd	\rr, %xmm7
	mulsd	\uu, %xmm7			/* r*u */
	movsd	%xmm7, \ub+8(%rsp)		/* U1 = r*u */
	movsd	%xmm7, \fb(%rsp)		/* F0 = r*u */
	movsd	16(\ptr), %xmm8			/* vy */
	movsd	24(\ptr), %xmm9			/* vz */
	movapd	\rr, %xmm10
	mulsd	%xmm8, %xmm10
	movsd	%xmm10, \ub+16(%rsp)		/* U2 = r*vy */
	movapd	\rr, %xmm10
	mulsd	%xmm9, %xmm10
	movsd	%xmm10, \ub+24(%rsp)		/* U3 = r*vz */
	/* u2 = (u*u + vy*vy) + vz*vz */
	movapd	\uu, %xmm11
	mulsd	\uu, %xmm11
	movapd	%xmm8, %xmm12
	mulsd	%xmm8, %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm9, %xmm12
	mulsd	%xmm9, %xmm12
	addsd	%xmm12, %xmm11
	/* U4 = (0.5*r)*u2 + rhoe */
	movapd	\rr, %xmm12
	mulsd	.Lhalf(%rip), %xmm12
	mulsd	%xmm11, %xmm12
	addsd	48(\ptr), %xmm12
	movsd	%xmm12, \ub+32(%rsp)		/* U4 */
	/* F1 = F0*u + p */
	movapd	%xmm7, %xmm10
	mulsd	\uu, %xmm10
	addsd	\pp, %xmm10
	movsd	%xmm10, \fb+8(%rsp)
	/* F2 = F0*vy */
	movapd	%xmm7, %xmm10
	mulsd	%xmm8, %xmm10
	movsd	%xmm10, \fb+16(%rsp)
	/* F3 = F0*vz */
	movapd	%xmm7, %xmm10
	mulsd	%xmm9, %xmm10
	movsd	%xmm10, \fb+24(%rsp)
	/* F4 = (U4 + p)*u */
	movsd	\ub+32(%rsp), %xmm10
	addsd	\pp, %xmm10
	mulsd	\uu, %xmm10
	movsd	%xmm10, \fb+32(%rsp)
	.endm

spark_riemann:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* stack layout:
	 *   0 SL, 8 SR
	 *  24..56 UL[0..4], 64..96 UR[0..4]
	 * 104..136 FL[0..4], 144..176 FR[0..4]
	 * 184..216 US[0..4]
	 * 240 hybrid, 248 nL, 256 nR, 264 qs, 272 ps
	 * 280 S, 288 d, 296 n, 304 pU, 312 uU */
	subq	$320, %rsp

	/* args: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux */
	movq	%r8, 240(%rsp)
	movapd	%xmm0, %xmm15		/* tiny (never overwritten) */
	xorpd	%xmm14, %xmm14		/* 0.0 (never overwritten) */
	movq	%rdi, %r12		/* n */
	leaq	56(%rsi), %r13		/* R = qm + 7*(f+1) */
	movq	%rdx, %r14		/* L = qp + 7*f */
	movq	%rcx, %r15		/* shock + f */
	movq	%r9, %rbp		/* F = flux + 5*f */
	xorl	%ebx, %ebx		/* f = 0 */

.Lloop:
	cmpq	%r12, %rbx
	jg	.Ldone

	movsd	0(%r14), %xmm0		/* rL */
	movsd	8(%r14), %xmm1		/* uL */
	movsd	32(%r14), %xmm2		/* pL */
	movsd	0(%r13), %xmm3		/* rR */
	movsd	8(%r13), %xmm4		/* uR */
	movsd	32(%r13), %xmm5		/* pR */

	/* tiny test: (x < tiny && x > 0) for rL, pL, rR, pR */
	ucomisd	%xmm0, %xmm15		/* tiny vs rL */
	jbe	.Lt1
	ucomisd	%xmm14, %xmm0
	ja	.Lzero
.Lt1:
	ucomisd	%xmm2, %xmm15
	jbe	.Lt2
	ucomisd	%xmm14, %xmm2
	ja	.Lzero
.Lt2:
	ucomisd	%xmm3, %xmm15
	jbe	.Lt3
	ucomisd	%xmm14, %xmm3
	ja	.Lzero
.Lt3:
	ucomisd	%xmm5, %xmm15
	jbe	.Lt4
	ucomisd	%xmm14, %xmm5
	ja	.Lzero
.Lt4:

	/* cL = sqrt(gL*pL/rL) -> xmm6 ; cR = sqrt(gR*pR/rR) -> xmm7 */
	movsd	40(%r14), %xmm6
	mulsd	%xmm2, %xmm6
	divsd	%xmm0, %xmm6
	sqrtsd	%xmm6, %xmm6
	movsd	40(%r13), %xmm7
	mulsd	%xmm5, %xmm7
	divsd	%xmm3, %xmm7
	sqrtsd	%xmm7, %xmm7

	/* SL = (uL-cL < uR-cR) ? uL-cL : uR-cR */
	movapd	%xmm1, %xmm8
	subsd	%xmm6, %xmm8		/* uL-cL */
	movapd	%xmm4, %xmm9
	subsd	%xmm7, %xmm9		/* uR-cR */
	minsd	%xmm9, %xmm8		/* SL */
	movsd	%xmm8, 0(%rsp)

	/* SR = (uL+cL > uR+cR) ? uL+cL : uR+cR */
	movapd	%xmm1, %xmm10
	addsd	%xmm6, %xmm10		/* uL+cL */
	movapd	%xmm4, %xmm11
	addsd	%xmm7, %xmm11		/* uR+cR */
	maxsd	%xmm11, %xmm10		/* SR */
	movsd	%xmm10, 8(%rsp)

	/* conserved and flux states */
	CONS	%r14, %xmm0, %xmm1, %xmm2, 24, 104
	CONS	%r13, %xmm3, %xmm4, %xmm5, 64, 144

	/* hybrid shock branch */
	cmpq	$0, 240(%rsp)
	je	.Lnonhyb
	cmpq	$0, (%r15)
	jne	.Lhyb
	cmpq	$0, 8(%r15)
	je	.Lnonhyb
.Lhyb:
	movsd	0(%rsp), %xmm8		/* SL */
	ucomisd	%xmm14, %xmm8		/* SL > 0 ? */
	ja	.Lcopy_FL
	movsd	8(%rsp), %xmm9		/* SR */
	ucomisd	%xmm9, %xmm14		/* SR < 0 ? */
	ja	.Lcopy_FR

	/* HLL: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
	movsd	8(%rsp), %xmm12		/* SR */
	movsd	0(%rsp), %xmm13		/* SL */
	movapd	%xmm12, %xmm11
	mulsd	%xmm13, %xmm11		/* SR*SL */
	movapd	%xmm12, %xmm10
	subsd	%xmm13, %xmm10		/* SR-SL */
	xorl	%r10d, %r10d
.Lhll_loop:
	movsd	104(%rsp,%r10,1), %xmm0	/* FL[v] */
	mulsd	%xmm12, %xmm0		/* SR*FL */
	movsd	144(%rsp,%r10,1), %xmm1	/* FR[v] */
	mulsd	%xmm13, %xmm1		/* SL*FR */
	subsd	%xmm1, %xmm0
	movsd	64(%rsp,%r10,1), %xmm2	/* UR[v] */
	subsd	24(%rsp,%r10,1), %xmm2	/* UR-UL */
	mulsd	%xmm11, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm10, %xmm0
	movsd	%xmm0, (%rbp,%r10,1)
	addq	$8, %r10
	cmpq	$40, %r10
	jne	.Lhll_loop
	jmp	.Lnext

.Lnonhyb:
	movsd	0(%rsp), %xmm8		/* SL */
	ucomisd	%xmm14, %xmm8		/* SL >= 0 ? */
	jae	.Lcopy_FL

	/* nL = SL-uL ; nR = SR-uR */
	movapd	%xmm8, %xmm9
	subsd	%xmm1, %xmm9
	movsd	%xmm9, 248(%rsp)
	movsd	8(%rsp), %xmm10		/* SR */
	movapd	%xmm10, %xmm11
	subsd	%xmm4, %xmm11
	movsd	%xmm11, 256(%rsp)

	/* qs numerator: rR*uR*nR - rL*uL*nL + pL - pR */
	movapd	%xmm3, %xmm12
	mulsd	%xmm4, %xmm12
	mulsd	%xmm11, %xmm12
	movapd	%xmm0, %xmm13
	mulsd	%xmm1, %xmm13
	mulsd	%xmm9, %xmm13
	subsd	%xmm13, %xmm12
	addsd	%xmm2, %xmm12
	subsd	%xmm5, %xmm12
	/* qs denominator: rR*nR - rL*nL */
	movapd	%xmm3, %xmm13
	mulsd	%xmm11, %xmm13
	movapd	%xmm0, %xmm7
	mulsd	%xmm9, %xmm7
	subsd	%xmm7, %xmm13
	divsd	%xmm13, %xmm12		/* qs */
	movsd	%xmm12, 264(%rsp)

	/* ps = rL*nL*(qs-uL) + pL */
	movapd	%xmm0, %xmm7
	mulsd	%xmm9, %xmm7
	movapd	%xmm12, %xmm8
	subsd	%xmm1, %xmm8
	mulsd	%xmm8, %xmm7
	addsd	%xmm2, %xmm7
	movsd	%xmm7, 272(%rsp)

	ucomisd	%xmm14, %xmm12		/* qs >= 0 ? */
	jb	.Lqneg
	/* left star region */
	movsd	0(%rsp), %xmm8		/* S = SL */
	movsd	%xmm8, 280(%rsp)
	subsd	%xmm12, %xmm8		/* d = SL - qs */
	movsd	%xmm8, 288(%rsp)
	movsd	248(%rsp), %xmm9
	movsd	%xmm9, 296(%rsp)	/* n = nL */
	movsd	%xmm2, 304(%rsp)	/* pU = pL */
	movsd	%xmm1, 312(%rsp)	/* uU = uL */
	xorl	%r11d, %r11d		/* offset 0 -> UL/FL */
	jmp	.Lstar
.Lqneg:
	movsd	8(%rsp), %xmm8		/* SR */
	ucomisd	%xmm14, %xmm8		/* SR >= 0 ? */
	jb	.Lcopy_FR
	/* right star region */
	movsd	%xmm8, 280(%rsp)	/* S = SR */
	subsd	%xmm12, %xmm8		/* d = SR - qs */
	movsd	%xmm8, 288(%rsp)
	movsd	256(%rsp), %xmm9
	movsd	%xmm9, 296(%rsp)	/* n = nR */
	movsd	%xmm5, 304(%rsp)	/* pU = pR */
	movsd	%xmm4, 312(%rsp)	/* uU = uR */
	movl	$40, %r11d		/* offset 40 -> UR/FR */

.Lstar:
	movsd	264(%rsp), %xmm12	/* qs */
	movsd	296(%rsp), %xmm11	/* n */
	movsd	288(%rsp), %xmm10	/* d */
	/* US0 = U0*n/d ; US1 = US0*qs */
	movsd	24(%rsp,%r11,1), %xmm0
	mulsd	%xmm11, %xmm0
	divsd	%xmm10, %xmm0
	movsd	%xmm0, 184(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	%xmm12, %xmm1
	movsd	%xmm1, 192(%rsp)
	/* US2 = U2*n/d */
	movsd	40(%rsp,%r11,1), %xmm0
	mulsd	%xmm11, %xmm0
	divsd	%xmm10, %xmm0
	movsd	%xmm0, 200(%rsp)
	/* US3 = U3*n/d */
	movsd	48(%rsp,%r11,1), %xmm0
	mulsd	%xmm11, %xmm0
	divsd	%xmm10, %xmm0
	movsd	%xmm0, 208(%rsp)
	/* US4 = U4*n/d + (ps*qs - pU*uU)/d */
	movsd	56(%rsp,%r11,1), %xmm0
	mulsd	%xmm11, %xmm0
	divsd	%xmm10, %xmm0
	movsd	272(%rsp), %xmm1
	mulsd	%xmm12, %xmm1
	movsd	304(%rsp), %xmm2
	mulsd	312(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	divsd	%xmm10, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 216(%rsp)

	/* F[v] = FF[v] + S*(US[v]-U[v]) */
	movsd	280(%rsp), %xmm9	/* S */
	xorl	%r10d, %r10d
.Lfl_loop:
	movq	%r10, %rax
	addq	%r11, %rax
	movsd	184(%rsp,%r10,1), %xmm0	/* US[v] */
	subsd	24(%rsp,%rax,1), %xmm0	/* US-U */
	mulsd	%xmm9, %xmm0
	movsd	104(%rsp,%rax,1), %xmm1	/* FF[v] */
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%rbp,%r10,1)
	addq	$8, %r10
	cmpq	$40, %r10
	jne	.Lfl_loop
	jmp	.Lnext

/* ---- copy / zero outputs ---- */
.Lcopy_FL:
	xorl	%r10d, %r10d
.Lcpfl_loop:
	movsd	104(%rsp,%r10,1), %xmm0
	movsd	%xmm0, (%rbp,%r10,1)
	addq	$8, %r10
	cmpq	$40, %r10
	jne	.Lcpfl_loop
	jmp	.Lnext

.Lcopy_FR:
	xorl	%r10d, %r10d
.Lcpfr_loop:
	movsd	144(%rsp,%r10,1), %xmm0
	movsd	%xmm0, (%rbp,%r10,1)
	addq	$8, %r10
	cmpq	$40, %r10
	jne	.Lcpfr_loop
	jmp	.Lnext

.Lzero:
	xorpd	%xmm0, %xmm0
	xorl	%r10d, %r10d
.Lzero_loop:
	movsd	%xmm0, (%rbp,%r10,1)
	addq	$8, %r10
	cmpq	$40, %r10
	jne	.Lzero_loop
	jmp	.Lnext

.Lnext:
	addq	$56, %r14
	addq	$56, %r13
	addq	$40, %rbp
	addq	$8, %r15
	incq	%rbx
	jmp	.Lloop

.Ldone:
	addq	$320, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	spark_riemann, .-spark_riemann

	.section	.note.GNU-stack,"",@progbits
