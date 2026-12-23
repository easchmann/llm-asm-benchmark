/* spark_riemann: HLL/HLLC Riemann solver sweep, x86-64 SysV, SSE2 */

	.section .rodata
	.align 8
.LC_half:
	.double 0.5

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

/* arguments:
 *   %rdi = n
 *   %rsi = qm
 *   %rdx = qp
 *   %rcx = shock
 *   %r8  = hybrid
 *   %xmm0 = tiny
 *   %r9  = flux
 *
 * stack frame (160 bytes):
 *   0(%rsp)   UL[0..4]
 *   40(%rsp)  UR[0..4]
 *   80(%rsp)  FL[0..4]
 *   120(%rsp) FR[0..4]
 *
 * persistent registers inside the loop:
 *   %r10 = remaining iteration count
 *   %r11 = L = qp + 7*f
 *   %rbx = R = qm + 7*(f+1)
 *   %r12 = F = flux + 5*f
 *   %r13 = shock + f
 *   %r8  = hybrid
 *   %xmm15 = tiny, %xmm14 = SL, %xmm13 = SR
 */

spark_riemann:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$160, %rsp

	movapd	%xmm0, %xmm15		/* tiny */
	leaq	1(%rdi), %r10		/* n+1 faces */
	movq	%rdx, %r11		/* L = qp */
	leaq	56(%rsi), %rbx		/* R = qm + 7 doubles */
	movq	%r9, %r12		/* F = flux */
	movq	%rcx, %r13		/* shock */

.Lloop:
/* ---------------- tiny / vacuum guard ---------------- */
	movsd	(%r11), %xmm0		/* rL */
	comisd	%xmm15, %xmm0
	jae	1f
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lzero
1:
	movsd	(%rbx), %xmm0		/* rR */
	comisd	%xmm15, %xmm0
	jae	1f
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lzero
1:
	movsd	32(%r11), %xmm0		/* pL */
	comisd	%xmm15, %xmm0
	jae	1f
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lzero
1:
	movsd	32(%rbx), %xmm0		/* pR */
	comisd	%xmm15, %xmm0
	jae	1f
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lzero
1:

/* ---------------- sound speeds and signal speeds ---------------- */
	movsd	40(%r11), %xmm0		/* gamcL */
	mulsd	32(%r11), %xmm0		/* * pL */
	divsd	(%r11), %xmm0		/* / rL */
	sqrtsd	%xmm0, %xmm0		/* cL */
	movsd	40(%rbx), %xmm1
	mulsd	32(%rbx), %xmm1
	divsd	(%rbx), %xmm1
	sqrtsd	%xmm1, %xmm1		/* cR */

	movsd	8(%r11), %xmm2		/* uL */
	movsd	8(%rbx), %xmm3		/* uR */
	movapd	%xmm2, %xmm4
	subsd	%xmm0, %xmm4		/* uL - cL */
	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5		/* uR - cR */
	minsd	%xmm5, %xmm4
	movapd	%xmm4, %xmm14		/* SL */
	addsd	%xmm0, %xmm2		/* uL + cL */
	addsd	%xmm1, %xmm3		/* uR + cR */
	maxsd	%xmm3, %xmm2
	movapd	%xmm2, %xmm13		/* SR */

/* ---------------- left conserved state and flux ---------------- */
	movsd	(%r11), %xmm0		/* rL  */
	movsd	8(%r11), %xmm1		/* vxL */
	movsd	16(%r11), %xmm2		/* vyL */
	movsd	24(%r11), %xmm3		/* vzL */
	movsd	32(%r11), %xmm4		/* pL  */

	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5		/* u2L */

	movsd	%xmm0, 0(%rsp)		/* UL[0] */
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 8(%rsp)		/* UL[1] */
	movapd	%xmm0, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, 16(%rsp)		/* UL[2] */
	movapd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, 24(%rsp)		/* UL[3] */
	movsd	.LC_half(%rip), %xmm6
	mulsd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm6
	addsd	48(%r11), %xmm6		/* UL[4] */
	movsd	%xmm6, 32(%rsp)

	movapd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5		/* FL[0] = rL*uL */
	movsd	%xmm5, 80(%rsp)
	movapd	%xmm5, %xmm7
	mulsd	%xmm1, %xmm7
	addsd	%xmm4, %xmm7
	movsd	%xmm7, 88(%rsp)		/* FL[1] */
	movapd	%xmm5, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 96(%rsp)		/* FL[2] */
	movapd	%xmm5, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 104(%rsp)	/* FL[3] */
	addsd	%xmm4, %xmm6		/* UL[4] + pL */
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 112(%rsp)	/* FL[4] */

/* ---------------- right conserved state and flux ---------------- */
	movsd	(%rbx), %xmm0		/* rR  */
	movsd	8(%rbx), %xmm1		/* vxR */
	movsd	16(%rbx), %xmm2		/* vyR */
	movsd	24(%rbx), %xmm3		/* vzR */
	movsd	32(%rbx), %xmm4		/* pR  */

	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5		/* u2R */

	movsd	%xmm0, 40(%rsp)		/* UR[0] */
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 48(%rsp)		/* UR[1] */
	movapd	%xmm0, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, 56(%rsp)		/* UR[2] */
	movapd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, 64(%rsp)		/* UR[3] */
	movsd	.LC_half(%rip), %xmm6
	mulsd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm6
	addsd	48(%rbx), %xmm6		/* UR[4] */
	movsd	%xmm6, 72(%rsp)

	movapd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5		/* FR[0] = rR*uR */
	movsd	%xmm5, 120(%rsp)
	movapd	%xmm5, %xmm7
	mulsd	%xmm1, %xmm7
	addsd	%xmm4, %xmm7
	movsd	%xmm7, 128(%rsp)	/* FR[1] */
	movapd	%xmm5, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 136(%rsp)	/* FR[2] */
	movapd	%xmm5, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 144(%rsp)	/* FR[3] */
	addsd	%xmm4, %xmm6		/* UR[4] + pR */
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 152(%rsp)	/* FR[4] */

/* ---------------- hybrid (HLL) branch ---------------- */
	testq	%r8, %r8
	je	.Lnohyb
	cmpq	$0, (%r13)
	jne	.Lhyb
	cmpq	$0, 8(%r13)
	je	.Lnohyb
.Lhyb:
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm14		/* SL > 0 ? */
	ja	.Lcopy_FL
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm13		/* SR < 0 ? */
	jb	.Lcopy_FR

	movapd	%xmm13, %xmm11
	mulsd	%xmm14, %xmm11		/* SR*SL */
	movapd	%xmm13, %xmm10
	subsd	%xmm14, %xmm10		/* SR-SL */
	xorl	%eax, %eax
.Lhll:
	movsd	80(%rsp,%rax), %xmm0	/* FL[v] */
	mulsd	%xmm13, %xmm0		/* SR*FL[v] */
	movsd	120(%rsp,%rax), %xmm1	/* FR[v] */
	mulsd	%xmm14, %xmm1		/* SL*FR[v] */
	subsd	%xmm1, %xmm0
	movsd	40(%rsp,%rax), %xmm2	/* UR[v] */
	subsd	0(%rsp,%rax), %xmm2	/* - UL[v] */
	mulsd	%xmm11, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm10, %xmm0
	movsd	%xmm0, (%r12,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lhll
	jmp	.Lcont

/* ---------------- HLLC branch ---------------- */
.Lnohyb:
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm14		/* SL >= 0 ? */
	jae	.Lcopy_FL

	/* qs */
	movsd	8(%rbx), %xmm1		/* uR */
	movapd	%xmm13, %xmm9
	subsd	%xmm1, %xmm9		/* nR = SR - uR */
	movsd	8(%r11), %xmm4		/* uL */
	movapd	%xmm14, %xmm10
	subsd	%xmm4, %xmm10		/* nL = SL - uL */
	movsd	(%rbx), %xmm0		/* rR */
	movsd	(%r11), %xmm3		/* rL */
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	mulsd	%xmm9, %xmm6		/* rR*uR*nR */
	movapd	%xmm3, %xmm7
	mulsd	%xmm4, %xmm7
	mulsd	%xmm10, %xmm7		/* rL*uL*nL */
	subsd	%xmm7, %xmm6
	addsd	32(%r11), %xmm6		/* + pL */
	subsd	32(%rbx), %xmm6		/* - pR */
	mulsd	%xmm9, %xmm0		/* rR*nR */
	mulsd	%xmm10, %xmm3		/* rL*nL */
	movapd	%xmm3, %xmm8		/* keep rL*nL */
	subsd	%xmm3, %xmm0		/* denominator */
	divsd	%xmm0, %xmm6
	movapd	%xmm6, %xmm11		/* qs */

	/* ps = rL*nL*(qs-uL) + pL */
	movapd	%xmm11, %xmm2
	subsd	%xmm4, %xmm2
	mulsd	%xmm2, %xmm8
	addsd	32(%r11), %xmm8		/* ps */

	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm11		/* qs >= 0 ? */
	jae	.LstarL
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm13		/* SR >= 0 ? */
	jae	.LstarR
	jmp	.Lcopy_FR

.LstarL:
	movapd	%xmm14, %xmm5		/* S = SL */
	movapd	%xmm10, %xmm6		/* n = nL */
	movapd	%xmm14, %xmm7
	subsd	%xmm11, %xmm7		/* d = SL - qs */
	movsd	32(%r11), %xmm0		/* pL */
	movsd	8(%r11), %xmm1		/* uL */
	leaq	0(%rsp), %r14		/* U  = UL */
	leaq	80(%rsp), %r15		/* FF = FL */
	jmp	.Lstarcom
.LstarR:
	movapd	%xmm13, %xmm5		/* S = SR */
	movapd	%xmm9, %xmm6		/* n = nR */
	movapd	%xmm13, %xmm7
	subsd	%xmm11, %xmm7		/* d = SR - qs */
	movsd	32(%rbx), %xmm0		/* pR */
	movsd	8(%rbx), %xmm1		/* uR */
	leaq	40(%rsp), %r14		/* U  = UR */
	leaq	120(%rsp), %r15		/* FF = FR */
.Lstarcom:
	/* extra = (ps*qs - p*u)/d */
	movapd	%xmm8, %xmm2
	mulsd	%xmm11, %xmm2
	mulsd	%xmm1, %xmm0
	subsd	%xmm0, %xmm2
	divsd	%xmm7, %xmm2		/* extra */

	movsd	0(%r14), %xmm3
	mulsd	%xmm6, %xmm3
	divsd	%xmm7, %xmm3		/* US[0] */
	movapd	%xmm3, %xmm4
	mulsd	%xmm11, %xmm4		/* US[1] */
	movsd	16(%r14), %xmm0
	mulsd	%xmm6, %xmm0
	divsd	%xmm7, %xmm0		/* US[2] */
	movsd	24(%r14), %xmm1
	mulsd	%xmm6, %xmm1
	divsd	%xmm7, %xmm1		/* US[3] */
	movsd	32(%r14), %xmm12
	mulsd	%xmm6, %xmm12
	divsd	%xmm7, %xmm12
	addsd	%xmm2, %xmm12		/* US[4] */

	subsd	0(%r14), %xmm3
	mulsd	%xmm5, %xmm3
	addsd	0(%r15), %xmm3
	movsd	%xmm3, 0(%r12)

	subsd	8(%r14), %xmm4
	mulsd	%xmm5, %xmm4
	addsd	8(%r15), %xmm4
	movsd	%xmm4, 8(%r12)

	subsd	16(%r14), %xmm0
	mulsd	%xmm5, %xmm0
	addsd	16(%r15), %xmm0
	movsd	%xmm0, 16(%r12)

	subsd	24(%r14), %xmm1
	mulsd	%xmm5, %xmm1
	addsd	24(%r15), %xmm1
	movsd	%xmm1, 24(%r12)

	subsd	32(%r14), %xmm12
	mulsd	%xmm5, %xmm12
	addsd	32(%r15), %xmm12
	movsd	%xmm12, 32(%r12)
	jmp	.Lcont

/* ---------------- simple stores ---------------- */
.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r12)
	movsd	%xmm0, 8(%r12)
	movsd	%xmm0, 16(%r12)
	movsd	%xmm0, 24(%r12)
	movsd	%xmm0, 32(%r12)
	jmp	.Lcont

.Lcopy_FL:
	movsd	80(%rsp), %xmm0
	movsd	%xmm0, 0(%r12)
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 8(%r12)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 16(%r12)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 24(%r12)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%r12)
	jmp	.Lcont

.Lcopy_FR:
	movsd	120(%rsp), %xmm0
	movsd	%xmm0, 0(%r12)
	movsd	128(%rsp), %xmm0
	movsd	%xmm0, 8(%r12)
	movsd	136(%rsp), %xmm0
	movsd	%xmm0, 16(%r12)
	movsd	144(%rsp), %xmm0
	movsd	%xmm0, 24(%r12)
	movsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%r12)

.Lcont:
	addq	$56, %r11
	addq	$56, %rbx
	addq	$40, %r12
	addq	$8, %r13
	decq	%r10
	jne	.Lloop

	addq	$160, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
