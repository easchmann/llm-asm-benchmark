/* ni_faceflux: x86-64 System V, SSE2/AVX (no AVX-512, no FMA, no calls) */

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

/* ---------------- stack slot offsets relative to %rbp ---------------- */
	.equ S_N,      -64
	.equ S_Q,      -72
	.equ S_SHOCK,  -80
	.equ S_HYB,    -88
	.equ S_FLUX,   -96
	.equ S_TINY,   -104
	.equ S_SDENS,  -112
	.equ S_SPRES,  -120
	.equ S_CVISC,  -128
	.equ S_FLAT,   -136
	.equ S_P1,     -144
	.equ S_P2,     -152
	.equ S_P3,     -160
	.equ S_M1,     -168
	.equ S_M2,     -176
	.equ S_M3,     -184
	.equ S_B1,     -192
	.equ S_B2,     -200
	.equ S_B3,     -208
	.equ S_T1,     -216
	.equ S_T2,     -224
	.equ S_T3,     -232
	.equ S_PREV,   -312		/* 7 doubles */
	.equ S_CPLUS,  -376		/* 7 doubles */
	.equ S_CMINUS, -440		/* 7 doubles */
	.equ S_VL,     -504		/* 7 doubles */
	.equ S_VR,     -568		/* 7 doubles */
	.equ S_SL,     -624
	.equ S_SR,     -632
	.equ S_QSTAR,  -640
	.equ S_PSTAR,  -648
	.equ S_EL,     -656
	.equ S_ER,     -664
	.equ S_NL,     -672
	.equ S_NR,     -680
	.equ S_FLB,    -728		/* 5 doubles */
	.equ S_FRB,    -776		/* 5 doubles */
	.equ S_ULB,    -824		/* 5 doubles */
	.equ S_URB,    -872		/* 5 doubles */
	.equ S_OUTB,   -920		/* 5 doubles */
	.equ S_NU,     -936

	.equ CA, -56			/* cell offset of A = f-1 */
	.equ CB, 0			/* cell offset of B = f   */

/* ---------------- macros ---------------- */

/* zero-flux test on one quantity: if (0 < x < tiny) -> .Lzeroflux
   expects xmm14 = 0.0, xmm15 = tiny */
	.macro ZCHK off
	vmovsd	\off(%rbp), %xmm0
	vcomisd	%xmm14, %xmm0
	jbe	9f
	vcomisd	%xmm15, %xmm0
	jb	.Lzeroflux
9:
	.endm

/* build conservative state U, physical flux F and energy E from a face state V */
	.macro MKSTATE V, F, U, ES
	vmovsd	\V+0(%rbp), %xmm0		/* rho */
	vmovsd	\V+8(%rbp), %xmm1		/* u   */
	vmulsd	%xmm1, %xmm1, %xmm2
	vmovsd	\V+16(%rbp), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	\V+24(%rbp), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2		/* |u|^2 */
	vmulsd	.LChalf(%rip), %xmm0, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	\V+48(%rbp), %xmm3, %xmm3	/* E */
	vmovsd	%xmm3, \ES(%rbp)
	vmulsd	%xmm1, %xmm0, %xmm4		/* m = rho*u */
	vmovsd	%xmm4, \F+0(%rbp)
	vmulsd	%xmm1, %xmm4, %xmm5
	vaddsd	\V+32(%rbp), %xmm5, %xmm5
	vmovsd	%xmm5, \F+8(%rbp)
	vmovsd	\V+16(%rbp), %xmm6
	vmulsd	%xmm6, %xmm4, %xmm5
	vmovsd	%xmm5, \F+16(%rbp)
	vmovsd	\V+24(%rbp), %xmm7
	vmulsd	%xmm7, %xmm4, %xmm5
	vmovsd	%xmm5, \F+24(%rbp)
	vaddsd	\V+32(%rbp), %xmm3, %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5
	vmovsd	%xmm5, \F+32(%rbp)
	vmovsd	%xmm0, \U+0(%rbp)
	vmovsd	%xmm4, \U+8(%rbp)
	vmulsd	%xmm6, %xmm0, %xmm5
	vmovsd	%xmm5, \U+16(%rbp)
	vmulsd	%xmm7, %xmm0, %xmm5
	vmovsd	%xmm5, \U+24(%rbp)
	vmovsd	%xmm3, \U+32(%rbp)
	.endm

/* out = F + S*(U* - U) for one side */
	.macro STARFLUX V, F, U, ES, SSLOT, NSLOT
	vmovsd	\SSLOT(%rbp), %xmm14		/* S */
	vsubsd	S_QSTAR(%rbp), %xmm14, %xmm15	/* D = S - q* */
	vmovsd	\V+0(%rbp), %xmm13
	vmulsd	\NSLOT(%rbp), %xmm13, %xmm13	/* rho*N */
	vdivsd	%xmm15, %xmm13, %xmm12		/* k = rho*N/D */
	/* component 0 */
	vsubsd	\U+0(%rbp), %xmm12, %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	\F+0(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_OUTB+0(%rbp)
	/* component 1 */
	vmulsd	S_QSTAR(%rbp), %xmm12, %xmm0
	vsubsd	\U+8(%rbp), %xmm0, %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	\F+8(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_OUTB+8(%rbp)
	/* component 2 */
	vmovsd	\V+0(%rbp), %xmm0
	vmulsd	\V+16(%rbp), %xmm0, %xmm0
	vmulsd	\NSLOT(%rbp), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vsubsd	\U+16(%rbp), %xmm0, %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	\F+16(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_OUTB+16(%rbp)
	/* component 3 */
	vmovsd	\V+0(%rbp), %xmm0
	vmulsd	\V+24(%rbp), %xmm0, %xmm0
	vmulsd	\NSLOT(%rbp), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vsubsd	\U+24(%rbp), %xmm0, %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	\F+24(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_OUTB+24(%rbp)
	/* component 4 */
	vmovsd	\ES(%rbp), %xmm0
	vmulsd	\NSLOT(%rbp), %xmm0, %xmm0
	vmovsd	S_PSTAR(%rbp), %xmm1
	vmulsd	S_QSTAR(%rbp), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	\V+32(%rbp), %xmm1
	vmulsd	\V+8(%rbp), %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vsubsd	\U+32(%rbp), %xmm0, %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	\F+32(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_OUTB+32(%rbp)
	.endm

/* W vector of an unreconstructed cell at offset coff from %rbx */
	.macro WVEC coff, dst
	vmovsd	\coff+0(%rbx), %xmm2
	vmovsd	\coff+8(%rbx), %xmm3
	vmovsd	\coff+16(%rbx), %xmm4
	vmovsd	\coff+24(%rbx), %xmm5
	vmulsd	%xmm3, %xmm3, %xmm6
	vmulsd	%xmm4, %xmm4, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm5, %xmm5, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	.LChalf(%rip), %xmm2, %xmm7
	vmulsd	%xmm6, %xmm7, %xmm7
	vaddsd	\coff+48(%rbx), %xmm7, %xmm7
	vmovsd	%xmm2, \dst+0(%rbp)
	vmulsd	%xmm3, %xmm2, %xmm6
	vmovsd	%xmm6, \dst+8(%rbp)
	vmulsd	%xmm4, %xmm2, %xmm6
	vmovsd	%xmm6, \dst+16(%rbp)
	vmulsd	%xmm5, %xmm2, %xmm6
	vmovsd	%xmm6, \dst+24(%rbp)
	vmovsd	%xmm7, \dst+32(%rbp)
	.endm

/* ---------------- function ---------------- */
ni_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$1216, %rsp

	mov	%rdi, S_N(%rbp)
	mov	%rsi, S_Q(%rbp)
	mov	%rdx, S_SHOCK(%rbp)
	mov	%rcx, S_HYB(%rbp)
	mov	%r8,  S_FLUX(%rbp)
	vmovsd	%xmm0, S_TINY(%rbp)
	vmovsd	%xmm1, S_SDENS(%rbp)
	vmovsd	%xmm2, S_SPRES(%rbp)
	vmovsd	%xmm3, S_CVISC(%rbp)

	mov	$-1, %r12			/* C = -1 */
	mov	%rsi, %rbx
	add	$112, %rbx			/* &q[cell -1] */

/* ================= loop over cells C = -1 .. n ================= */
.Lcellloop:

/* ---- flattening coefficient f_C ---- */
	vmovsd	88(%rbx), %xmm0			/* p[C+1] */
	vsubsd	-24(%rbx), %xmm0, %xmm0		/* - p[C-1] */
	vandpd	.LCabs(%rip), %xmm0, %xmm0	/* dp */
	vmovsd	144(%rbx), %xmm1		/* p[C+2] */
	vsubsd	-80(%rbx), %xmm1, %xmm1		/* - p[C-2] */
	vandpd	.LCabs(%rip), %xmm1, %xmm1
	vmaxsd	.LCeta(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* b */
	vmovsd	40(%rbx), %xmm3			/* gamma */
	vmulsd	32(%rbx), %xmm3, %xmm3		/* gamma*p */
	vdivsd	%xmm3, %xmm0, %xmm3		/* Z */
	vmovsd	.LC085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	.LCden1(%rip), %xmm4, %xmm4
	vminsd	.LCone(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4		/* a */
	vmovsd	.LCone(%rip), %xmm6		/* default f = 1 */
	vmovsd	64(%rbx), %xmm7			/* u[C+1] */
	vmovsd	8(%rbx), %xmm8			/* u[C]   */
	vcomisd	%xmm8, %xmm7
	jnb	.Lnoflat
	vmovsd	.LC075(%rip), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vdivsd	.LChalf(%rip), %xmm6, %xmm6
	vminsd	.LCone(%rip), %xmm6, %xmm6
	vmaxsd	%xmm4, %xmm6, %xmm6
.Lnoflat:
	vmovsd	%xmm6, S_FLAT(%rbp)

/* ---- reconstruction of the 7 variables ---- */
	xor	%r13, %r13
.Lvarloop:
	vmovsd	-112(%rbx,%r13,1), %xmm8	/* q_{-2} */
	vmovsd	-56(%rbx,%r13,1), %xmm9		/* q_{-1} */
	vmovsd	(%rbx,%r13,1), %xmm10		/* q_0 */
	vmovsd	56(%rbx,%r13,1), %xmm11		/* q_{+1} */
	vmovsd	112(%rbx,%r13,1), %xmm12	/* q_{+2} */

	/* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
	vmulsd	.LCc13(%rip), %xmm8, %xmm0
	vmulsd	.LCc76(%rip), %xmm9, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmulsd	.LCc116(%rip), %xmm10, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, S_P1(%rbp)
	/* P2 = -1/6 qm1 + 5/6 q0 + 1/3 q1 */
	vmulsd	.LCc56(%rip), %xmm10, %xmm0
	vmulsd	.LCc16(%rip), %xmm9, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmulsd	.LCc13(%rip), %xmm11, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, S_P2(%rbp)
	/* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
	vmulsd	.LCc13(%rip), %xmm10, %xmm0
	vmulsd	.LCc56(%rip), %xmm11, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	.LCc16(%rip), %xmm12, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, S_P3(%rbp)
	/* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
	vmulsd	.LCc56(%rip), %xmm9, %xmm0
	vmulsd	.LCc16(%rip), %xmm8, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmulsd	.LCc13(%rip), %xmm10, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, S_M1(%rbp)
	/* M2 = 1/3 qm1 + 5/6 q0 - 1/6 q1 */
	vmulsd	.LCc13(%rip), %xmm9, %xmm0
	vmulsd	.LCc56(%rip), %xmm10, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	.LCc16(%rip), %xmm11, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, S_M2(%rbp)
	/* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
	vmulsd	.LCc116(%rip), %xmm10, %xmm0
	vmulsd	.LCc76(%rip), %xmm11, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmulsd	.LCc13(%rip), %xmm12, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, S_M3(%rbp)

	/* beta1 */
	vaddsd	%xmm9, %xmm9, %xmm0
	vsubsd	%xmm0, %xmm8, %xmm0
	vaddsd	%xmm10, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LCc1312(%rip), %xmm0, %xmm0
	vmulsd	.LCfour(%rip), %xmm9, %xmm1
	vsubsd	%xmm1, %xmm8, %xmm1
	vmulsd	.LCthree(%rip), %xmm10, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LCquarter(%rip), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, S_B1(%rbp)
	/* beta2 */
	vaddsd	%xmm10, %xmm10, %xmm0
	vsubsd	%xmm0, %xmm9, %xmm0
	vaddsd	%xmm11, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LCc1312(%rip), %xmm0, %xmm0
	vsubsd	%xmm11, %xmm9, %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LCquarter(%rip), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, S_B2(%rbp)
	/* beta3 */
	vaddsd	%xmm11, %xmm11, %xmm0
	vsubsd	%xmm0, %xmm10, %xmm0
	vaddsd	%xmm12, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	.LCc1312(%rip), %xmm0, %xmm0
	vmulsd	.LCthree(%rip), %xmm10, %xmm1
	vmulsd	.LCfour(%rip), %xmm11, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm12, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LCquarter(%rip), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, S_B3(%rbp)
	/* tau5 = |beta1 - beta3| */
	vmovsd	S_B1(%rbp), %xmm13
	vsubsd	%xmm0, %xmm13, %xmm13
	vandpd	.LCabs(%rip), %xmm13, %xmm13

	/* t_k = 1 + tau5/(beta_k + 1e-36) */
	vmovsd	S_B1(%rbp), %xmm0
	vaddsd	.LCeps36(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm13, %xmm0
	vaddsd	.LCone(%rip), %xmm0, %xmm0
	vmovsd	%xmm0, S_T1(%rbp)
	vmovsd	S_B2(%rbp), %xmm0
	vaddsd	.LCeps36(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm13, %xmm0
	vaddsd	.LCone(%rip), %xmm0, %xmm0
	vmovsd	%xmm0, S_T2(%rbp)
	vmovsd	S_B3(%rbp), %xmm0
	vaddsd	.LCeps36(%rip), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm13, %xmm0
	vaddsd	.LCone(%rip), %xmm0, %xmm0
	vmovsd	%xmm0, S_T3(%rbp)

	/* q+ */
	vmovsd	S_T1(%rbp), %xmm0
	vmulsd	.LCg01(%rip), %xmm0, %xmm0
	vmovsd	S_T2(%rbp), %xmm1
	vmulsd	.LCg06(%rip), %xmm1, %xmm1
	vmovsd	S_T3(%rbp), %xmm2
	vmulsd	.LCg03(%rip), %xmm2, %xmm2
	vaddsd	%xmm1, %xmm0, %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm0
	vdivsd	%xmm3, %xmm1, %xmm1
	vdivsd	%xmm3, %xmm2, %xmm2
	vmulsd	S_P1(%rbp), %xmm0, %xmm0
	vmulsd	S_P2(%rbp), %xmm1, %xmm1
	vmulsd	S_P3(%rbp), %xmm2, %xmm2
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	S_FLAT(%rbp), %xmm4
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	.LCone(%rip), %xmm5
	vsubsd	%xmm4, %xmm5, %xmm5
	vmulsd	%xmm10, %xmm5, %xmm6		/* (1-f)*q0 */
	vaddsd	%xmm6, %xmm0, %xmm0		/* q+ */

	/* q- */
	vmovsd	S_T1(%rbp), %xmm1
	vmulsd	.LCg03(%rip), %xmm1, %xmm1
	vmovsd	S_T2(%rbp), %xmm2
	vmulsd	.LCg06(%rip), %xmm2, %xmm2
	vmovsd	S_T3(%rbp), %xmm3
	vmulsd	.LCg01(%rip), %xmm3, %xmm3
	vaddsd	%xmm2, %xmm1, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vdivsd	%xmm7, %xmm1, %xmm1
	vdivsd	%xmm7, %xmm2, %xmm2
	vdivsd	%xmm7, %xmm3, %xmm3
	vmulsd	S_M1(%rbp), %xmm1, %xmm1
	vmulsd	S_M2(%rbp), %xmm2, %xmm2
	vmulsd	S_M3(%rbp), %xmm3, %xmm3
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm3, %xmm1, %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm6, %xmm1, %xmm14		/* q- */

	/* monotonicity check */
	vsubsd	%xmm10, %xmm0, %xmm2
	vsubsd	%xmm14, %xmm10, %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	vcomisd	%xmm3, %xmm2
	ja	1f
	vmovapd	%xmm10, %xmm0
	vmovapd	%xmm10, %xmm14
1:
	vmovsd	%xmm0, S_CPLUS(%rbp,%r13,1)
	vmovsd	%xmm14, S_CMINUS(%rbp,%r13,1)
	add	$8, %r13
	cmp	$56, %r13
	jne	.Lvarloop

/* ---- face f = C (only for C >= 0) ---- */
	test	%r12, %r12
	js	.Lnoface

	/* V_L = clamp(prev q+) */
	vmovsd	S_PREV+0(%rbp), %xmm0
	vmaxsd	S_SDENS(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_VL+0(%rbp)
	vmovupd	S_PREV+8(%rbp), %xmm0
	vmovupd	%xmm0, S_VL+8(%rbp)
	vmovsd	S_PREV+24(%rbp), %xmm0
	vmovsd	%xmm0, S_VL+24(%rbp)
	vmovsd	S_PREV+32(%rbp), %xmm0
	vmaxsd	S_SPRES(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_VL+32(%rbp)
	vmovupd	S_PREV+40(%rbp), %xmm0
	vmovupd	%xmm0, S_VL+40(%rbp)
	/* V_R = clamp(current q-) */
	vmovsd	S_CMINUS+0(%rbp), %xmm0
	vmaxsd	S_SDENS(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_VR+0(%rbp)
	vmovupd	S_CMINUS+8(%rbp), %xmm0
	vmovupd	%xmm0, S_VR+8(%rbp)
	vmovsd	S_CMINUS+24(%rbp), %xmm0
	vmovsd	%xmm0, S_VR+24(%rbp)
	vmovsd	S_CMINUS+32(%rbp), %xmm0
	vmaxsd	S_SPRES(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_VR+32(%rbp)
	vmovupd	S_CMINUS+40(%rbp), %xmm0
	vmovupd	%xmm0, S_VR+40(%rbp)

	/* degenerate state test */
	vmovsd	S_TINY(%rbp), %xmm15
	vxorpd	%xmm14, %xmm14, %xmm14
	ZCHK	S_VL+0
	ZCHK	S_VL+32
	ZCHK	S_VR+0
	ZCHK	S_VR+32

	MKSTATE	S_VL, S_FLB, S_ULB, S_EL
	MKSTATE	S_VR, S_FRB, S_URB, S_ER

	/* wave speeds */
	vmovsd	S_VL+40(%rbp), %xmm0
	vmulsd	S_VL+32(%rbp), %xmm0, %xmm0
	vdivsd	S_VL+0(%rbp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0		/* cL */
	vmovsd	S_VR+40(%rbp), %xmm1
	vmulsd	S_VR+32(%rbp), %xmm1, %xmm1
	vdivsd	S_VR+0(%rbp), %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1		/* cR */
	vmovsd	S_VL+8(%rbp), %xmm2
	vmovsd	S_VR+8(%rbp), %xmm3
	vsubsd	%xmm0, %xmm2, %xmm4
	vsubsd	%xmm1, %xmm3, %xmm5
	vminsd	%xmm5, %xmm4, %xmm6
	vmovsd	%xmm6, S_SL(%rbp)
	vaddsd	%xmm0, %xmm2, %xmm4
	vaddsd	%xmm1, %xmm3, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm6
	vmovsd	%xmm6, S_SR(%rbp)

	/* hybrid + shock ? */
	mov	S_HYB(%rbp), %rax
	test	%rax, %rax
	je	.Lnormalrs
	mov	S_SHOCK(%rbp), %rax
	mov	(%rax,%r12,8), %rcx
	or	8(%rax,%r12,8), %rcx
	jne	.Lhybridrs

.Lnormalrs:
	vxorpd	%xmm1, %xmm1, %xmm1
	vmovsd	S_SL(%rbp), %xmm0
	vcomisd	%xmm1, %xmm0
	jae	.Loutfl				/* S_L >= 0 */
	/* contact speed */
	vmovsd	S_SL(%rbp), %xmm0
	vsubsd	S_VL+8(%rbp), %xmm0, %xmm0	/* N_L */
	vmovsd	%xmm0, S_NL(%rbp)
	vmovsd	S_SR(%rbp), %xmm1
	vsubsd	S_VR+8(%rbp), %xmm1, %xmm1	/* N_R */
	vmovsd	%xmm1, S_NR(%rbp)
	vmovsd	S_VR+0(%rbp), %xmm2
	vmulsd	S_VR+8(%rbp), %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	S_VL+0(%rbp), %xmm3
	vmulsd	S_VL+8(%rbp), %xmm3, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vaddsd	S_VL+32(%rbp), %xmm2, %xmm2
	vsubsd	S_VR+32(%rbp), %xmm2, %xmm2	/* numerator */
	vmovsd	S_VR+0(%rbp), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	S_VL+0(%rbp), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5		/* rhoL*NL */
	vsubsd	%xmm5, %xmm4, %xmm4
	vdivsd	%xmm4, %xmm2, %xmm2		/* q* */
	vmovsd	%xmm2, S_QSTAR(%rbp)
	vsubsd	S_VL+8(%rbp), %xmm2, %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	S_VL+32(%rbp), %xmm6, %xmm6	/* p* */
	vmovsd	%xmm6, S_PSTAR(%rbp)
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm2
	jb	1f
	STARFLUX S_VL, S_FLB, S_ULB, S_EL, S_SL, S_NL
	jmp	.Lvisc
1:
	vmovsd	S_SR(%rbp), %xmm0
	vcomisd	%xmm7, %xmm0
	jb	.Loutfr
	STARFLUX S_VR, S_FRB, S_URB, S_ER, S_SR, S_NR
	jmp	.Lvisc

.Lhybridrs:
	vxorpd	%xmm1, %xmm1, %xmm1
	vmovsd	S_SL(%rbp), %xmm2
	vcomisd	%xmm1, %xmm2
	ja	.Loutfl
	vmovsd	S_SR(%rbp), %xmm3
	vcomisd	%xmm1, %xmm3
	jb	.Loutfr
	vmulsd	%xmm2, %xmm3, %xmm4		/* SR*SL */
	vsubsd	%xmm2, %xmm3, %xmm5		/* SR-SL */
	xor	%rax, %rax
1:
	vmovsd	S_FLB(%rbp,%rax,1), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vmovsd	S_FRB(%rbp,%rax,1), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm6
	vmovsd	S_URB(%rbp,%rax,1), %xmm7
	vsubsd	S_ULB(%rbp,%rax,1), %xmm7, %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vdivsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, S_OUTB(%rbp,%rax,1)
	add	$8, %rax
	cmp	$40, %rax
	jne	1b
	jmp	.Lvisc

.Loutfl:
	xor	%rax, %rax
1:
	vmovsd	S_FLB(%rbp,%rax,1), %xmm0
	vmovsd	%xmm0, S_OUTB(%rbp,%rax,1)
	add	$8, %rax
	cmp	$40, %rax
	jne	1b
	jmp	.Lvisc

.Loutfr:
	xor	%rax, %rax
1:
	vmovsd	S_FRB(%rbp,%rax,1), %xmm0
	vmovsd	%xmm0, S_OUTB(%rbp,%rax,1)
	add	$8, %rax
	cmp	$40, %rax
	jne	1b
	jmp	.Lvisc

.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%rax, %rax
1:
	vmovsd	%xmm0, S_OUTB(%rbp,%rax,1)
	add	$8, %rax
	cmp	$40, %rax
	jne	1b

/* ---- artificial viscosity and store ---- */
.Lvisc:
	vmovsd	-48(%rbx), %xmm0		/* u of cell C-1 */
	vsubsd	8(%rbx), %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	S_CVISC(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, S_NU(%rbp)
	WVEC	CA, S_ULB
	WVEC	CB, S_URB
	mov	S_FLUX(%rbp), %r14
	mov	%r12, %rcx
	imul	$40, %rcx, %rcx
	add	%rcx, %r14
	vmovsd	S_NU(%rbp), %xmm0
	xor	%rcx, %rcx
1:
	vmovsd	S_ULB(%rbp,%rcx,1), %xmm1
	vsubsd	S_URB(%rbp,%rcx,1), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	S_OUTB(%rbp,%rcx,1), %xmm1, %xmm1
	vmovsd	%xmm1, (%r14,%rcx,1)
	add	$8, %rcx
	cmp	$40, %rcx
	jne	1b

/* ---- shift q+ into the "previous cell" buffer, advance ---- */
.Lnoface:
	vmovupd	S_CPLUS+0(%rbp), %xmm0
	vmovupd	%xmm0, S_PREV+0(%rbp)
	vmovupd	S_CPLUS+16(%rbp), %xmm0
	vmovupd	%xmm0, S_PREV+16(%rbp)
	vmovupd	S_CPLUS+32(%rbp), %xmm0
	vmovupd	%xmm0, S_PREV+32(%rbp)
	vmovsd	S_CPLUS+48(%rbp), %xmm0
	vmovsd	%xmm0, S_PREV+48(%rbp)

	add	$56, %rbx
	inc	%r12
	mov	S_N(%rbp), %rax
	cmp	%rax, %r12
	jle	.Lcellloop

	lea	-40(%rbp), %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

/* ---------------- constants ---------------- */
	.section .rodata
	.align	16
.LCabs:		.quad	0x7fffffffffffffff
		.quad	0x7fffffffffffffff
	.align	8
.LCone:		.quad	0x3ff0000000000000	/* 1.0  */
.LChalf:	.quad	0x3fe0000000000000	/* 0.5  */
.LCquarter:	.quad	0x3fd0000000000000	/* 0.25 */
.LCthree:	.quad	0x4008000000000000	/* 3.0  */
.LCfour:	.quad	0x4010000000000000	/* 4.0  */
.LC085:		.quad	0x3feb333333333333	/* 0.85 */
.LC075:		.quad	0x3fe8000000000000	/* 0.75 */
.LCden1:	.quad	0x3fb9999999999998	/* 0.85 - 0.75 */
.LCc13:		.quad	0x3fd5555555555555	/* 1/3   */
.LCc16:		.quad	0x3fc5555555555555	/* 1/6   */
.LCc56:		.quad	0x3feaaaaaaaaaaaab	/* 5/6   */
.LCc76:		.quad	0x3ff2aaaaaaaaaaab	/* 7/6   */
.LCc116:	.quad	0x3ffd555555555555	/* 11/6  */
.LCc1312:	.quad	0x3ff1555555555555	/* 13/12 */
.LCg01:		.quad	0x3fb999999999999a	/* 0.1 */
.LCg06:		.quad	0x3fe3333333333333	/* 0.6 */
.LCg03:		.quad	0x3fd3333333333333	/* 0.3 */
.LCeps36:	.double	1e-36
.LCeta:		.double	1e-99
	.section .note.GNU-stack,"",@progbits
