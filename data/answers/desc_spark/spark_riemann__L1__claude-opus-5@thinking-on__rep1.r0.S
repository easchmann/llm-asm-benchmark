/* spark_riemann: HLLC / HLLE Riemann solver sweep, x86-64 SysV, SSE2 */

	.equ	RHOL, 0
	.equ	UL,   8
	.equ	VL,   16
	.equ	WL,   24
	.equ	PL,   32
	.equ	EL,   40
	.equ	RHOR, 48
	.equ	UR,   56
	.equ	VR,   64
	.equ	WR,   72
	.equ	PR,   80
	.equ	ER,   88
	.equ	FLB,  96		/* F_L[0..4]  */
	.equ	FRB,  136		/* F_R[0..4]  */
	.equ	ULB,  176		/* U_L[0..4]  */
	.equ	URB,  216		/* U_R[0..4]  */
	.equ	SLV,  256
	.equ	SRV,  264

	.section .rodata
	.align	8
.Lhalf:
	.double	0.5

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	/* rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$328, %rsp

	movapd	%xmm0, %xmm15		/* tiny */
	movq	%rdx, %r10		/* L ptr = qp + 56*f       */
	leaq	56(%rsi), %r11		/* R ptr = qm + 56*(f+1)   */
	leaq	1(%rdi), %rax		/* face count = n+1        */

/* ---------------------------------------------------------------- */
.Lface:
	movsd	(%r10),   %xmm0		/* rho_L */
	movsd	32(%r10), %xmm1		/* p_L   */
	movsd	(%r11),   %xmm2		/* rho_R */
	movsd	32(%r11), %xmm3		/* p_R   */

	/* bail out if any of the four is in (0, tiny) */
	xorpd	%xmm4, %xmm4
	comisd	%xmm4, %xmm0
	jbe	.Lchk1
	comisd	%xmm0, %xmm15
	ja	.Lzero
.Lchk1:
	comisd	%xmm4, %xmm2
	jbe	.Lchk2
	comisd	%xmm2, %xmm15
	ja	.Lzero
.Lchk2:
	comisd	%xmm4, %xmm1
	jbe	.Lchk3
	comisd	%xmm1, %xmm15
	ja	.Lzero
.Lchk3:
	comisd	%xmm4, %xmm3
	jbe	.Lchk4
	comisd	%xmm3, %xmm15
	ja	.Lzero
.Lchk4:

	/* sound speeds */
	movsd	40(%r10), %xmm5		/* gamma_L */
	mulsd	%xmm1, %xmm5
	divsd	%xmm0, %xmm5
	sqrtsd	%xmm5, %xmm5		/* c_L */
	movsd	40(%r11), %xmm6		/* gamma_R */
	mulsd	%xmm3, %xmm6
	divsd	%xmm2, %xmm6
	sqrtsd	%xmm6, %xmm6		/* c_R */

	movsd	8(%r10), %xmm7		/* u_L */
	movsd	8(%r11), %xmm8		/* u_R */

	movapd	%xmm7, %xmm9
	subsd	%xmm5, %xmm9		/* u_L - c_L */
	movapd	%xmm8, %xmm10
	subsd	%xmm6, %xmm10		/* u_R - c_R */
	minsd	%xmm10, %xmm9		/* SL */

	addsd	%xmm7, %xmm5		/* u_L + c_L */
	addsd	%xmm8, %xmm6		/* u_R + c_R */
	maxsd	%xmm6, %xmm5		/* SR */

	movsd	%xmm9, SLV(%rsp)
	movsd	%xmm5, SRV(%rsp)

	/* ---------------- left state, U_L, F_L ---------------- */
	movsd	16(%r10), %xmm10	/* v_L */
	movsd	24(%r10), %xmm11	/* w_L */
	movsd	%xmm0, RHOL(%rsp)
	movsd	%xmm7, UL(%rsp)
	movsd	%xmm10, VL(%rsp)
	movsd	%xmm11, WL(%rsp)
	movsd	%xmm1, PL(%rsp)

	movapd	%xmm7, %xmm12
	mulsd	%xmm7, %xmm12
	movapd	%xmm10, %xmm13
	mulsd	%xmm10, %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm11, %xmm13
	mulsd	%xmm11, %xmm13
	addsd	%xmm13, %xmm12		/* u^2+v^2+w^2 */
	mulsd	%xmm0, %xmm12
	mulsd	.Lhalf(%rip), %xmm12
	addsd	48(%r10), %xmm12	/* E_L */
	movsd	%xmm12, EL(%rsp)

	movsd	%xmm0, ULB(%rsp)
	movapd	%xmm0, %xmm13
	mulsd	%xmm7, %xmm13		/* rho_L*u_L */
	movsd	%xmm13, ULB+8(%rsp)
	movapd	%xmm0, %xmm14
	mulsd	%xmm10, %xmm14
	movsd	%xmm14, ULB+16(%rsp)
	movapd	%xmm0, %xmm14
	mulsd	%xmm11, %xmm14
	movsd	%xmm14, ULB+24(%rsp)
	movsd	%xmm12, ULB+32(%rsp)

	movsd	%xmm13, FLB(%rsp)
	movapd	%xmm13, %xmm14
	mulsd	%xmm7, %xmm14
	addsd	%xmm1, %xmm14
	movsd	%xmm14, FLB+8(%rsp)
	movapd	%xmm13, %xmm14
	mulsd	%xmm10, %xmm14
	movsd	%xmm14, FLB+16(%rsp)
	movapd	%xmm13, %xmm14
	mulsd	%xmm11, %xmm14
	movsd	%xmm14, FLB+24(%rsp)
	movapd	%xmm12, %xmm14
	addsd	%xmm1, %xmm14
	mulsd	%xmm7, %xmm14
	movsd	%xmm14, FLB+32(%rsp)

	/* ---------------- right state, U_R, F_R --------------- */
	movsd	16(%r11), %xmm10	/* v_R */
	movsd	24(%r11), %xmm11	/* w_R */
	movsd	%xmm2, RHOR(%rsp)
	movsd	%xmm8, UR(%rsp)
	movsd	%xmm10, VR(%rsp)
	movsd	%xmm11, WR(%rsp)
	movsd	%xmm3, PR(%rsp)

	movapd	%xmm8, %xmm12
	mulsd	%xmm8, %xmm12
	movapd	%xmm10, %xmm13
	mulsd	%xmm10, %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm11, %xmm13
	mulsd	%xmm11, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm2, %xmm12
	mulsd	.Lhalf(%rip), %xmm12
	addsd	48(%r11), %xmm12	/* E_R */
	movsd	%xmm12, ER(%rsp)

	movsd	%xmm2, URB(%rsp)
	movapd	%xmm2, %xmm13
	mulsd	%xmm8, %xmm13		/* rho_R*u_R */
	movsd	%xmm13, URB+8(%rsp)
	movapd	%xmm2, %xmm14
	mulsd	%xmm10, %xmm14
	movsd	%xmm14, URB+16(%rsp)
	movapd	%xmm2, %xmm14
	mulsd	%xmm11, %xmm14
	movsd	%xmm14, URB+24(%rsp)
	movsd	%xmm12, URB+32(%rsp)

	movsd	%xmm13, FRB(%rsp)
	movapd	%xmm13, %xmm14
	mulsd	%xmm8, %xmm14
	addsd	%xmm3, %xmm14
	movsd	%xmm14, FRB+8(%rsp)
	movapd	%xmm13, %xmm14
	mulsd	%xmm10, %xmm14
	movsd	%xmm14, FRB+16(%rsp)
	movapd	%xmm13, %xmm14
	mulsd	%xmm11, %xmm14
	movsd	%xmm14, FRB+24(%rsp)
	movapd	%xmm12, %xmm14
	addsd	%xmm3, %xmm14
	mulsd	%xmm8, %xmm14
	movsd	%xmm14, FRB+32(%rsp)

	/* ---------------- solver selection ------------------- */
	testq	%r8, %r8
	jz	.Lhllc
	movq	(%rcx), %rbx
	orq	8(%rcx), %rbx
	jz	.Lhllc

/* ===================== HLLE ===================== */
	movsd	SLV(%rsp), %xmm9
	movsd	SRV(%rsp), %xmm5
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm9
	ja	.LcopyFL		/* SL > 0 */
	comisd	%xmm5, %xmm0
	ja	.LcopyFR		/* SR < 0 */

	movapd	%xmm5, %xmm11
	mulsd	%xmm9, %xmm11		/* SR*SL  */
	movapd	%xmm5, %xmm12
	subsd	%xmm9, %xmm12		/* SR-SL  */
	xorq	%rbx, %rbx
.Lhlle_loop:
	movsd	FLB(%rsp,%rbx,8), %xmm0
	mulsd	%xmm5, %xmm0		/* SR*F_L */
	movsd	FRB(%rsp,%rbx,8), %xmm1
	mulsd	%xmm9, %xmm1		/* SL*F_R */
	subsd	%xmm1, %xmm0
	movsd	URB(%rsp,%rbx,8), %xmm2
	subsd	ULB(%rsp,%rbx,8), %xmm2
	mulsd	%xmm11, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, (%r9,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jb	.Lhlle_loop
	jmp	.Lnext

/* ===================== HLLC ===================== */
.Lhllc:
	movsd	SLV(%rsp), %xmm9
	movsd	SRV(%rsp), %xmm5
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm9
	jae	.LcopyFL		/* SL >= 0 */

	movapd	%xmm5, %xmm1
	subsd	UR(%rsp), %xmm1		/* a = SR - u_R */
	movapd	%xmm9, %xmm2
	subsd	UL(%rsp), %xmm2		/* b = SL - u_L */
	movsd	RHOR(%rsp), %xmm3
	mulsd	%xmm1, %xmm3		/* rho_R*a */
	movsd	RHOL(%rsp), %xmm4
	mulsd	%xmm2, %xmm4		/* rho_L*b */
	movapd	%xmm3, %xmm6
	subsd	%xmm4, %xmm6		/* den */
	movapd	%xmm3, %xmm7
	mulsd	UR(%rsp), %xmm7
	movapd	%xmm4, %xmm8
	mulsd	UL(%rsp), %xmm8
	subsd	%xmm8, %xmm7
	addsd	PL(%rsp), %xmm7
	subsd	PR(%rsp), %xmm7
	divsd	%xmm6, %xmm7		/* qs */

	movapd	%xmm7, %xmm10
	subsd	UL(%rsp), %xmm10
	mulsd	%xmm4, %xmm10
	addsd	PL(%rsp), %xmm10	/* ps */

	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm7
	jae	.Lhllc_left		/* qs >= 0 */
	comisd	%xmm0, %xmm5
	jae	.Lhllc_right		/* SR >= 0 */
	jmp	.LcopyFR

.Lhllc_left:
	leaq	RHOL(%rsp), %r13
	leaq	ULB(%rsp),  %r14
	leaq	FLB(%rsp),  %r15
	movapd	%xmm9, %xmm11		/* S = SL */
	jmp	.Lhllc_star
.Lhllc_right:
	leaq	RHOR(%rsp), %r13
	leaq	URB(%rsp),  %r14
	leaq	FRB(%rsp),  %r15
	movapd	%xmm5, %xmm11		/* S = SR */

.Lhllc_star:
	movapd	%xmm11, %xmm12
	subsd	%xmm7, %xmm12		/* d = S - qs  */
	movsd	8(%r13), %xmm13		/* u_K         */
	movapd	%xmm11, %xmm14
	subsd	%xmm13, %xmm14		/* a = S - u_K */
	movsd	(%r13), %xmm0		/* rho_K       */

	/* component 0 */
	movapd	%xmm0, %xmm1
	mulsd	%xmm14, %xmm1
	divsd	%xmm12, %xmm1		/* Us0 */
	movapd	%xmm1, %xmm2
	subsd	(%r14), %xmm2
	mulsd	%xmm11, %xmm2
	addsd	(%r15), %xmm2
	movsd	%xmm2, (%r9)

	/* component 1 */
	movapd	%xmm1, %xmm2
	mulsd	%xmm7, %xmm2		/* Us1 = Us0*qs */
	subsd	8(%r14), %xmm2
	mulsd	%xmm11, %xmm2
	addsd	8(%r15), %xmm2
	movsd	%xmm2, 8(%r9)

	/* component 2 */
	movapd	%xmm0, %xmm2
	mulsd	16(%r13), %xmm2
	mulsd	%xmm14, %xmm2
	divsd	%xmm12, %xmm2
	subsd	16(%r14), %xmm2
	mulsd	%xmm11, %xmm2
	addsd	16(%r15), %xmm2
	movsd	%xmm2, 16(%r9)

	/* component 3 */
	movapd	%xmm0, %xmm2
	mulsd	24(%r13), %xmm2
	mulsd	%xmm14, %xmm2
	divsd	%xmm12, %xmm2
	subsd	24(%r14), %xmm2
	mulsd	%xmm11, %xmm2
	addsd	24(%r15), %xmm2
	movsd	%xmm2, 24(%r9)

	/* component 4 */
	movsd	40(%r13), %xmm2		/* E_K */
	mulsd	%xmm14, %xmm2
	divsd	%xmm12, %xmm2
	movapd	%xmm10, %xmm3
	mulsd	%xmm7, %xmm3		/* ps*qs    */
	movsd	32(%r13), %xmm4
	mulsd	%xmm13, %xmm4		/* p_K*u_K  */
	subsd	%xmm4, %xmm3
	divsd	%xmm12, %xmm3
	addsd	%xmm3, %xmm2		/* Us4 */
	subsd	32(%r14), %xmm2
	mulsd	%xmm11, %xmm2
	addsd	32(%r15), %xmm2
	movsd	%xmm2, 32(%r9)
	jmp	.Lnext

/* ---------------- plain copies / zero ---------------- */
.LcopyFL:
	movupd	FLB(%rsp), %xmm0
	movupd	%xmm0, (%r9)
	movupd	FLB+16(%rsp), %xmm0
	movupd	%xmm0, 16(%r9)
	movsd	FLB+32(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

.LcopyFR:
	movupd	FRB(%rsp), %xmm0
	movupd	%xmm0, (%r9)
	movupd	FRB+16(%rsp), %xmm0
	movupd	%xmm0, 16(%r9)
	movsd	FRB+32(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

.Lzero:
	xorpd	%xmm0, %xmm0
	movupd	%xmm0, (%r9)
	movupd	%xmm0, 16(%r9)
	movsd	%xmm0, 32(%r9)

.Lnext:
	addq	$56, %r10
	addq	$56, %r11
	addq	$8,  %rcx
	addq	$40, %r9
	decq	%rax
	jnz	.Lface

	addq	$328, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
