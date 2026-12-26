/* spark_faceflux: x86-64 GNU as (AT&T), System V ABI, Linux.
 *
 * Per-face computation: flattening, WENO-style reconstruction (7 vars),
 * HLLC Riemann solve (optional HLL hybrid where shock flag set), and
 * artificial viscosity. Faces f = 0..n are processed one at a time; the
 * stencil values needed for each face are recomputed, so no O(n) scratch
 * memory is required.
 *
 * Frame: fixed-size local area on the stack (see .set table below).
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---------------- frame layout (byte offsets from %rsp) ---------------- */
	.set	FLUXP,      0
	.set	CVISC,      8
	.set	TINY,      16
	.set	SMALLDENS, 24
	.set	SMALLPRES, 32
	.set	HF,        40
	.set	FA,        48
	.set	FB,        56
	.set	FT0,       64
	.set	FT1,       72
	.set	FT2,       80
	.set	FT3,       88
	.set	PL,        96	/* Q+ of cell A : 7 doubles */
	.set	MR,       160	/* Q- of cell B : 7 doubles */
	.set	B1,       288
	.set	B2,       296
	.set	B3,       304
	.set	TAU,      312
	.set	W1,       320
	.set	W2,       328
	.set	W3,       336
	.set	P1,       344
	.set	P2,       352
	.set	P3,       360
	.set	M1,       368
	.set	M2,       376
	.set	M3,       384
	.set	QP,       392
	.set	QM,       400
	.set	RPOUT,    408
	.set	RMOUT,    416
	.set	CL,       424
	.set	CR,       432
	.set	SL,       440
	.set	SR,       448
	.set	EL,       456
	.set	ER,       464
	.set	NLs,      472
	.set	NRs,      480
	.set	QS,       488
	.set	PS,       496
	.set	DLs,      504
	.set	DRs,      512
	.set	FLV,      520	/* 5 doubles */
	.set	FRV,      560	/* 5 doubles */
	.set	ULV,      600	/* 5 doubles */
	.set	URV,      640	/* 5 doubles */
	.set	USLV,     680	/* 5 doubles */
	.set	USRV,     720	/* 5 doubles */
	.set	FRF,      760	/* 5 doubles: F^R */
	.set	VWA,      800	/* 5 doubles */
	.set	VWB,      840	/* 5 doubles */
	.set	FRAME,    888

/* ---------------- macros ---------------- */

/* f~_j for the cell whose record starts at (%r9); result -> OUT(%rsp) */
	.macro	FTILDE OUT
	movsd	88(%r9), %xmm0		/* p_{j+1} */
	subsd	-24(%r9), %xmm0		/* - p_{j-1} */
	andpd	ABSMASK(%rip), %xmm0	/* dp = |p_{j+1}-p_{j-1}| */
	movapd	%xmm0, %xmm2		/* keep dp */
	movsd	144(%r9), %xmm1		/* p_{j+2} */
	subsd	-80(%r9), %xmm1		/* - p_{j-2} */
	andpd	ABSMASK(%rip), %xmm1
	maxsd	ETA(%rip), %xmm1
	divsd	%xmm1, %xmm0		/* b = dp / max(eta, |...|) */
	movsd	C085(%rip), %xmm3
	subsd	%xmm0, %xmm3		/* 0.85 - b */
	divsd	CDENA(%rip), %xmm3
	minsd	ONE(%rip), %xmm3
	maxsd	ZERO(%rip), %xmm3	/* a_j */
	movsd	40(%r9), %xmm4		/* gamma_j */
	mulsd	32(%r9), %xmm4		/* gamma_j p_j */
	movapd	%xmm2, %xmm5
	divsd	%xmm4, %xmm5		/* Z_j */
	movsd	C075(%rip), %xmm6
	subsd	%xmm5, %xmm6		/* 0.75 - Z */
	divsd	CDENF(%rip), %xmm6
	minsd	ONE(%rip), %xmm6
	maxsd	%xmm6, %xmm3		/* max(a_j, min(1,(0.75-Z)/0.5)) */
	movsd	64(%r9), %xmm7		/* u_{j+1} */
	comisd	-48(%r9), %xmm7		/* u_{j+1} ? u_{j-1} */
	jae	.Lft1\@
	movsd	%xmm3, \OUT(%rsp)
	jmp	.Lft2\@
.Lft1\@:
	movsd	ONE(%rip), %xmm3
	movsd	%xmm3, \OUT(%rsp)
.Lft2\@:
	.endm

/* Reconstruction for one variable.  R = address of q_{-2} for this
 * variable; cells are 56 bytes apart.  FS = slot holding f_C.
 * Results: Q+ -> RPOUT(%rsp), Q- -> RMOUT(%rsp).  */
	.macro	RECON R, FS
	/* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
	movsd	56(\R), %xmm1
	movapd	%xmm1, %xmm2
	addsd	%xmm1, %xmm2		/* 2b */
	movsd	0(\R), %xmm0
	subsd	%xmm2, %xmm0		/* a-2b */
	addsd	112(\R), %xmm0		/* a-2b+c */
	mulsd	%xmm0, %xmm0
	mulsd	K1312(%rip), %xmm0
	movapd	%xmm1, %xmm2
	mulsd	FOUR(%rip), %xmm2	/* 4b */
	movsd	0(\R), %xmm3
	subsd	%xmm2, %xmm3		/* a-4b */
	movsd	112(\R), %xmm4
	mulsd	THREE(%rip), %xmm4	/* 3c */
	addsd	%xmm4, %xmm3		/* a-4b+3c */
	mulsd	%xmm3, %xmm3
	mulsd	K025(%rip), %xmm3
	addsd	%xmm3, %xmm0
	movsd	%xmm0, B1(%rsp)

	/* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
	movsd	112(\R), %xmm1
	movapd	%xmm1, %xmm2
	addsd	%xmm1, %xmm2		/* 2c */
	movsd	56(\R), %xmm0
	subsd	%xmm2, %xmm0		/* b-2c */
	addsd	168(\R), %xmm0		/* b-2c+d */
	mulsd	%xmm0, %xmm0
	mulsd	K1312(%rip), %xmm0
	movsd	56(\R), %xmm3
	subsd	168(\R), %xmm3		/* b-d */
	mulsd	%xmm3, %xmm3
	mulsd	K025(%rip), %xmm3
	addsd	%xmm3, %xmm0
	movsd	%xmm0, B2(%rsp)

	/* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
	movsd	168(\R), %xmm1
	movapd	%xmm1, %xmm2
	addsd	%xmm1, %xmm2		/* 2d */
	movsd	112(\R), %xmm0
	subsd	%xmm2, %xmm0		/* c-2d */
	addsd	224(\R), %xmm0		/* c-2d+e */
	mulsd	%xmm0, %xmm0
	mulsd	K1312(%rip), %xmm0
	movsd	112(\R), %xmm3
	mulsd	THREE(%rip), %xmm3	/* 3c */
	movapd	%xmm1, %xmm2
	mulsd	FOUR(%rip), %xmm2	/* 4d */
	subsd	%xmm2, %xmm3		/* 3c-4d */
	addsd	224(\R), %xmm3		/* 3c-4d+e */
	mulsd	%xmm3, %xmm3
	mulsd	K025(%rip), %xmm3
	addsd	%xmm3, %xmm0
	movsd	%xmm0, B3(%rsp)

	/* tau5 = |beta1 - beta3| */
	movsd	B1(%rsp), %xmm0
	subsd	B3(%rsp), %xmm0
	andpd	ABSMASK(%rip), %xmm0
	movsd	%xmm0, TAU(%rsp)

	/* w_k = 1 + tau5/(beta_k + 1e-36) */
	movsd	TAU(%rsp), %xmm1
	movsd	B1(%rsp), %xmm0
	addsd	E36(%rip), %xmm0
	divsd	%xmm0, %xmm1
	addsd	ONE(%rip), %xmm1
	movsd	%xmm1, W1(%rsp)
	movsd	TAU(%rsp), %xmm1
	movsd	B2(%rsp), %xmm0
	addsd	E36(%rip), %xmm0
	divsd	%xmm0, %xmm1
	addsd	ONE(%rip), %xmm1
	movsd	%xmm1, W2(%rsp)
	movsd	TAU(%rsp), %xmm1
	movsd	B3(%rsp), %xmm0
	addsd	E36(%rip), %xmm0
	divsd	%xmm0, %xmm1
	addsd	ONE(%rip), %xmm1
	movsd	%xmm1, W3(%rsp)

	/* P1 = a/3 - 7b/6 + 11c/6 */
	movsd	0(\R), %xmm0
	divsd	THREE(%rip), %xmm0
	movsd	56(\R), %xmm1
	mulsd	SEVEN(%rip), %xmm1
	divsd	SIX(%rip), %xmm1
	movsd	112(\R), %xmm2
	mulsd	ELEVEN(%rip), %xmm2
	divsd	SIX(%rip), %xmm2
	subsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	movsd	%xmm0, P1(%rsp)
	/* P2 = -b/6 + 5c/6 + d/3 */
	movsd	112(\R), %xmm0
	mulsd	FIVE(%rip), %xmm0
	divsd	SIX(%rip), %xmm0
	movsd	168(\R), %xmm1
	divsd	THREE(%rip), %xmm1
	movsd	56(\R), %xmm2
	divsd	SIX(%rip), %xmm2
	subsd	%xmm2, %xmm0
	addsd	%xmm1, %xmm0
	movsd	%xmm0, P2(%rsp)
	/* P3 = c/3 + 5d/6 - e/6 */
	movsd	112(\R), %xmm0
	divsd	THREE(%rip), %xmm0
	movsd	168(\R), %xmm1
	mulsd	FIVE(%rip), %xmm1
	divsd	SIX(%rip), %xmm1
	movsd	224(\R), %xmm2
	divsd	SIX(%rip), %xmm2
	addsd	%xmm1, %xmm0
	subsd	%xmm2, %xmm0
	movsd	%xmm0, P3(%rsp)
	/* M1 = -a/6 + 5b/6 + c/3 */
	movsd	56(\R), %xmm0
	mulsd	FIVE(%rip), %xmm0
	divsd	SIX(%rip), %xmm0
	movsd	112(\R), %xmm1
	divsd	THREE(%rip), %xmm1
	movsd	0(\R), %xmm2
	divsd	SIX(%rip), %xmm2
	addsd	%xmm1, %xmm0
	subsd	%xmm2, %xmm0
	movsd	%xmm0, M1(%rsp)
	/* M2 = b/3 + 5c/6 - d/6 */
	movsd	56(\R), %xmm0
	divsd	THREE(%rip), %xmm0
	movsd	112(\R), %xmm1
	mulsd	FIVE(%rip), %xmm1
	divsd	SIX(%rip), %xmm1
	movsd	168(\R), %xmm2
	divsd	SIX(%rip), %xmm2
	addsd	%xmm1, %xmm0
	subsd	%xmm2, %xmm0
	movsd	%xmm0, M2(%rsp)
	/* M3 = 11c/6 - 7d/6 + e/3 */
	movsd	112(\R), %xmm0
	mulsd	ELEVEN(%rip), %xmm0
	divsd	SIX(%rip), %xmm0
	movsd	168(\R), %xmm1
	mulsd	SEVEN(%rip), %xmm1
	divsd	SIX(%rip), %xmm1
	movsd	224(\R), %xmm2
	divsd	THREE(%rip), %xmm2
	subsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	movsd	%xmm0, M3(%rsp)

	/* q+ = sum omega+_k P_k,  omega+_k = alpha+_k / sum alpha+ */
	movsd	W1(%rsp), %xmm0
	mulsd	G1P(%rip), %xmm0
	movsd	W2(%rsp), %xmm1
	mulsd	G2(%rip), %xmm1
	movsd	W3(%rsp), %xmm2
	mulsd	G3P(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	movapd	%xmm1, %xmm5
	divsd	%xmm3, %xmm5
	movapd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	mulsd	P1(%rsp), %xmm4
	mulsd	P2(%rsp), %xmm5
	mulsd	P3(%rsp), %xmm6
	addsd	%xmm5, %xmm4
	addsd	%xmm6, %xmm4
	movsd	%xmm4, QP(%rsp)

	/* q- = sum omega-_k M_k,  omega-_k = alpha-_k / sum alpha- */
	movsd	W1(%rsp), %xmm0
	mulsd	G1M(%rip), %xmm0
	movsd	W2(%rsp), %xmm1
	mulsd	G2(%rip), %xmm1
	movsd	W3(%rsp), %xmm2
	mulsd	G3M(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	movapd	%xmm1, %xmm5
	divsd	%xmm3, %xmm5
	movapd	%xmm2, %xmm6
	divsd	%xmm3, %xmm6
	mulsd	M1(%rsp), %xmm4
	mulsd	M2(%rsp), %xmm5
	mulsd	M3(%rsp), %xmm6
	addsd	%xmm5, %xmm4
	addsd	%xmm6, %xmm4
	movsd	%xmm4, QM(%rsp)

	/* blend with f_C and q_0 */
	movsd	\FS(%rsp), %xmm0	/* f */
	mulsd	QP(%rsp), %xmm0
	movsd	ONE(%rip), %xmm1
	subsd	\FS(%rsp), %xmm1	/* 1-f */
	movsd	112(\R), %xmm2		/* q_0 */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0		/* Q+ */
	movsd	\FS(%rsp), %xmm3
	mulsd	QM(%rsp), %xmm3
	movsd	ONE(%rip), %xmm1
	subsd	\FS(%rsp), %xmm1
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm3		/* Q- */

	/* if (Q+ - q0)(q0 - Q-) <= 0 : both = q0 */
	movapd	%xmm0, %xmm4
	subsd	%xmm2, %xmm4
	movapd	%xmm2, %xmm5
	subsd	%xmm3, %xmm5
	mulsd	%xmm5, %xmm4
	comisd	ZERO(%rip), %xmm4
	ja	.Lrk\@
	movapd	%xmm2, %xmm0
	movapd	%xmm2, %xmm3
.Lrk\@:
	movsd	%xmm0, RPOUT(%rsp)
	movsd	%xmm3, RMOUT(%rsp)
	.endm

/* zero-test on a slot: if 0 < x < tiny jump to .Lzero */
	.macro	ZCHK S
	movsd	(\S)(%rsp), %xmm0
	comisd	ZERO(%rip), %xmm0
	jbe	.Lzc\@
	movsd	TINY(%rsp), %xmm1
	comisd	%xmm0, %xmm1		/* tiny > x ? */
	ja	.Lzero
.Lzc\@:
	.endm

/* ENERGY: OUT = 0.5*rho*|u|^2 + eps, state at slot S */
	.macro	ENERGY S, OUT
	movsd	(\S+8)(%rsp), %xmm0
	mulsd	(\S+8)(%rsp), %xmm0
	movsd	(\S+16)(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	(\S+24)(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	(\S+0)(%rsp), %xmm0
	mulsd	HALF(%rip), %xmm0
	addsd	(\S+48)(%rsp), %xmm0
	movsd	%xmm0, \OUT(%rsp)
	.endm

/* STATEVEC: physical flux FV, conserved vector UV from state S, energy slot EV */
	.macro	STATEVEC S, FV, UV, EV
	movsd	(\S+0)(%rsp), %xmm0	/* rho */
	movsd	(\S+8)(%rsp), %xmm1	/* u */
	mulsd	%xmm0, %xmm1		/* rho u */
	movsd	%xmm0, (\UV+0)(%rsp)
	movsd	%xmm1, (\UV+8)(%rsp)
	movsd	%xmm1, (\FV+0)(%rsp)
	movapd	%xmm1, %xmm2
	mulsd	(\S+8)(%rsp), %xmm2
	addsd	(\S+32)(%rsp), %xmm2	/* rho u^2 + p */
	movsd	%xmm2, (\FV+8)(%rsp)
	movsd	(\S+16)(%rsp), %xmm3	/* v */
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (\UV+16)(%rsp)
	movapd	%xmm1, %xmm2
	mulsd	(\S+16)(%rsp), %xmm2	/* rho u v */
	movsd	%xmm2, (\FV+16)(%rsp)
	movsd	(\S+24)(%rsp), %xmm3	/* w */
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (\UV+24)(%rsp)
	movapd	%xmm1, %xmm2
	mulsd	(\S+24)(%rsp), %xmm2	/* rho u w */
	movsd	%xmm2, (\FV+24)(%rsp)
	movsd	\EV(%rsp), %xmm3	/* E */
	movsd	%xmm3, (\UV+32)(%rsp)
	addsd	(\S+32)(%rsp), %xmm3	/* E + p */
	mulsd	(\S+8)(%rsp), %xmm3
	movsd	%xmm3, (\FV+32)(%rsp)
	.endm

/* USTAR: U*_s vector. S state, E energy slot, N = S_s-u_s slot, D = S_s-q* slot */
	.macro	USTAR S, E, N, D, US
	movsd	(\S+0)(%rsp), %xmm0
	mulsd	\N(%rsp), %xmm0
	divsd	\D(%rsp), %xmm0		/* m = rho N / D */
	movsd	%xmm0, (\US+0)(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	QS(%rsp), %xmm1
	movsd	%xmm1, (\US+8)(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	(\S+16)(%rsp), %xmm1
	movsd	%xmm1, (\US+16)(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	(\S+24)(%rsp), %xmm1
	movsd	%xmm1, (\US+24)(%rsp)
	movsd	\E(%rsp), %xmm1
	mulsd	\N(%rsp), %xmm1		/* E N */
	movsd	PS(%rsp), %xmm2
	mulsd	QS(%rsp), %xmm2		/* p* q* */
	addsd	%xmm2, %xmm1
	movsd	(\S+32)(%rsp), %xmm2
	mulsd	(\S+8)(%rsp), %xmm2	/* p u */
	subsd	%xmm2, %xmm1
	divsd	\D(%rsp), %xmm1
	movsd	%xmm1, (\US+32)(%rsp)
	.endm

/* copy 5-vector SRCV -> DSTV */
	.macro	COPYV SRCV, DSTV
	xor	%ebp, %ebp
.Lcv\@:
	movsd	\SRCV(%rsp,%rbp,8), %xmm0
	movsd	%xmm0, \DSTV(%rsp,%rbp,8)
	inc	%rbp
	cmp	$5, %rbp
	jb	.Lcv\@
	.endm

/* FRF = BASEV + SS*(XV - YV) */
	.macro	COMBV BASEV, XV, YV, SS
	xor	%ebp, %ebp
.Lcb\@:
	movsd	\XV(%rsp,%rbp,8), %xmm0
	subsd	\YV(%rsp,%rbp,8), %xmm0
	mulsd	\SS(%rsp), %xmm0
	addsd	\BASEV(%rsp,%rbp,8), %xmm0
	movsd	%xmm0, FRF(%rsp,%rbp,8)
	inc	%rbp
	cmp	$5, %rbp
	jb	.Lcb\@
	.endm

/* viscosity helper: conserved vector W of cell at offset O from %r11 -> OUTV */
	.macro	VISCW O, OUTV
	movsd	(\O+0)(%r11), %xmm0	/* rho */
	movsd	(\O+8)(%r11), %xmm1	/* u */
	movsd	(\O+16)(%r11), %xmm2	/* v */
	movsd	(\O+24)(%r11), %xmm3	/* w */
	movsd	(\O+48)(%r11), %xmm4	/* eps */
	movsd	%xmm0, (\OUTV+0)(%rsp)
	movapd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, (\OUTV+8)(%rsp)
	movapd	%xmm0, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, (\OUTV+16)(%rsp)
	movapd	%xmm0, %xmm5
	mulsd	%xmm3, %xmm5
	movsd	%xmm5, (\OUTV+24)(%rsp)
	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5		/* |u|^2 */
	mulsd	%xmm0, %xmm5
	mulsd	HALF(%rip), %xmm5
	addsd	%xmm4, %xmm5		/* E^v */
	movsd	%xmm5, (\OUTV+32)(%rsp)
	.endm

/* ---------------- entry ---------------- */
spark_faceflux:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$FRAME, %rsp

	mov	%r8, FLUXP(%rsp)
	movsd	%xmm0, TINY(%rsp)
	movsd	%xmm1, SMALLDENS(%rsp)
	movsd	%xmm2, SMALLPRES(%rsp)
	movsd	%xmm3, CVISC(%rsp)
	mov	%rdi, %r13		/* n */
	mov	%rsi, %r14		/* q */
	mov	%rdx, %r15		/* shock */
	mov	%rcx, %rbx		/* hybrid */
	xor	%r12d, %r12d		/* f = 0 */

/* ---------------- loop over faces f = 0..n ---------------- */
.Lface:
	mov	%r12, %rax
	imul	$56, %rax, %rax
	lea	224(%r14,%rax), %r11	/* record of cell f */

	/* f~ for j = f-2, f-1, f, f+1 */
	lea	-112(%r11), %r9
	FTILDE	FT0
	lea	-56(%r11), %r9
	FTILDE	FT1
	mov	%r11, %r9
	FTILDE	FT2
	lea	56(%r11), %r9
	FTILDE	FT3

	/* f_A = min(f~_{f-2}, f~_{f-1}, f~_f) ; f_B = min(f~_{f-1}, f~_f, f~_{f+1}) */
	movsd	FT0(%rsp), %xmm0
	minsd	FT1(%rsp), %xmm0
	minsd	FT2(%rsp), %xmm0
	movsd	%xmm0, FA(%rsp)
	movsd	FT1(%rsp), %xmm0
	minsd	FT2(%rsp), %xmm0
	minsd	FT3(%rsp), %xmm0
	movsd	%xmm0, FB(%rsp)

	/* H = shock_A != 0 || shock_B != 0  (shock[f], shock[f+1]) */
	mov	(%r15,%r12,8), %rax
	or	8(%r15,%r12,8), %rax
	mov	%rax, HF(%rsp)

	/* reconstruction: PL[v] = Q+ of cell A = f-1 ; MR[v] = Q- of cell B = f */
	xor	%ebp, %ebp
.Lvl:
	lea	-168(%r11), %r10	/* q_{-2} of cell A (= cell f-3) */
	lea	(%r10,%rbp,8), %r10
	RECON	%r10, FA
	movsd	RPOUT(%rsp), %xmm0
	movsd	%xmm0, PL(%rsp,%rbp,8)

	lea	-112(%r11), %r10	/* q_{-2} of cell B (= cell f-2) */
	lea	(%r10,%rbp,8), %r10
	RECON	%r10, FB
	movsd	RMOUT(%rsp), %xmm0
	movsd	%xmm0, MR(%rsp,%rbp,8)

	inc	%rbp
	cmp	$7, %rbp
	jb	.Lvl

	/* floors: rho, p */
	movsd	(PL+0)(%rsp), %xmm0
	maxsd	SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, (PL+0)(%rsp)
	movsd	(PL+32)(%rsp), %xmm0
	maxsd	SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, (PL+32)(%rsp)
	movsd	(MR+0)(%rsp), %xmm0
	maxsd	SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, (MR+0)(%rsp)
	movsd	(MR+32)(%rsp), %xmm0
	maxsd	SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, (MR+32)(%rsp)

	/* zero-flux test */
	ZCHK	PL+0
	ZCHK	PL+32
	ZCHK	MR+0
	ZCHK	MR+32

	/* ---- HLLC Riemann solve ---- */
	/* sound speeds */
	movsd	(PL+40)(%rsp), %xmm0
	mulsd	(PL+32)(%rsp), %xmm0
	divsd	(PL+0)(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, CL(%rsp)
	movsd	(MR+40)(%rsp), %xmm0
	mulsd	(MR+32)(%rsp), %xmm0
	divsd	(MR+0)(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, CR(%rsp)

	/* S_L = min(uL-cL, uR-cR) */
	movsd	(PL+8)(%rsp), %xmm0
	subsd	CL(%rsp), %xmm0
	movsd	(MR+8)(%rsp), %xmm1
	subsd	CR(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, SL(%rsp)
	/* S_R = max(uL+cL, uR+cR) */
	movsd	(PL+8)(%rsp), %xmm0
	addsd	CL(%rsp), %xmm0
	movsd	(MR+8)(%rsp), %xmm1
	addsd	CR(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, SR(%rsp)

	/* total energies and state fluxes / conserved vectors */
	ENERGY	PL, EL
	ENERGY	MR, ER
	STATEVEC	PL, FLV, ULV, EL
	STATEVEC	MR, FRV, URV, ER

	/* N_L = S_L-uL, N_R = S_R-uR */
	movsd	SL(%rsp), %xmm0
	subsd	(PL+8)(%rsp), %xmm0
	movsd	%xmm0, NLs(%rsp)
	movsd	SR(%rsp), %xmm0
	subsd	(MR+8)(%rsp), %xmm0
	movsd	%xmm0, NRs(%rsp)

	/* q* = (rR uR NR - rL uL NL + pL - pR) / (rR NR - rL NL) */
	movsd	(URV+8)(%rsp), %xmm0
	mulsd	NRs(%rsp), %xmm0
	movsd	(ULV+8)(%rsp), %xmm1
	mulsd	NLs(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	addsd	(PL+32)(%rsp), %xmm0
	subsd	(MR+32)(%rsp), %xmm0
	movsd	(MR+0)(%rsp), %xmm2
	mulsd	NRs(%rsp), %xmm2
	movsd	(PL+0)(%rsp), %xmm3
	mulsd	NLs(%rsp), %xmm3
	subsd	%xmm3, %xmm2
	divsd	%xmm2, %xmm0
	movsd	%xmm0, QS(%rsp)

	/* p* = rL NL (q* - uL) + pL */
	movsd	(PL+0)(%rsp), %xmm3
	mulsd	NLs(%rsp), %xmm3
	movsd	QS(%rsp), %xmm0
	subsd	(PL+8)(%rsp), %xmm0
	mulsd	%xmm3, %xmm0
	addsd	(PL+32)(%rsp), %xmm0
	movsd	%xmm0, PS(%rsp)

	/* D_L = S_L - q*, D_R = S_R - q* */
	movsd	SL(%rsp), %xmm0
	subsd	QS(%rsp), %xmm0
	movsd	%xmm0, DLs(%rsp)
	movsd	SR(%rsp), %xmm0
	subsd	QS(%rsp), %xmm0
	movsd	%xmm0, DRs(%rsp)

	/* U*_L, U*_R */
	USTAR	PL, EL, NLs, DLs, USLV
	USTAR	MR, ER, NRs, DRs, USRV

	/* standard HLLC selection -> FRF */
	movsd	SL(%rsp), %xmm0
	comisd	ZERO(%rip), %xmm0
	jae	.Lsl_ge0
	movsd	QS(%rsp), %xmm0
	comisd	ZERO(%rip), %xmm0
	jae	.Lqs_ge0
	movsd	SR(%rsp), %xmm0
	comisd	ZERO(%rip), %xmm0
	jae	.Lsr_ge0
	COPYV	FRV, FRF
	jmp	.Lstd_done
.Lsl_ge0:
	COPYV	FLV, FRF
	jmp	.Lstd_done
.Lqs_ge0:
	COMBV	FLV, USLV, ULV, SL
	jmp	.Lstd_done
.Lsr_ge0:
	COMBV	FRV, USRV, URV, SR
.Lstd_done:

	/* hybrid override when H is set */
	test	%rbx, %rbx
	jz	.Lnohyb
	cmpq	$0, HF(%rsp)
	je	.Lnohyb
	movsd	SL(%rsp), %xmm0
	comisd	ZERO(%rip), %xmm0
	ja	.Lhy_fl			/* S_L > 0 */
	movsd	SR(%rsp), %xmm0
	comisd	ZERO(%rip), %xmm0
	jb	.Lhy_fr			/* S_L <= 0 and S_R < 0 */
	/* HLL flux */
	movsd	SR(%rsp), %xmm6
	mulsd	SL(%rsp), %xmm6		/* SR*SL */
	movsd	SR(%rsp), %xmm7
	subsd	SL(%rsp), %xmm7		/* SR-SL */
	xor	%ebp, %ebp
.Lhll:
	movsd	SR(%rsp), %xmm0
	mulsd	FLV(%rsp,%rbp,8), %xmm0
	movsd	SL(%rsp), %xmm1
	mulsd	FRV(%rsp,%rbp,8), %xmm1
	subsd	%xmm1, %xmm0
	movsd	URV(%rsp,%rbp,8), %xmm2
	subsd	ULV(%rsp,%rbp,8), %xmm2
	mulsd	%xmm6, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, FRF(%rsp,%rbp,8)
	inc	%rbp
	cmp	$5, %rbp
	jb	.Lhll
	jmp	.Lnohyb
.Lhy_fl:
	COPYV	FLV, FRF
	jmp	.Lnohyb
.Lhy_fr:
	COPYV	FRV, FRF
.Lnohyb:
	jmp	.Lvisc

/* zero Riemann flux */
.Lzero:
	xorpd	%xmm0, %xmm0
	xor	%ebp, %ebp
.Lzl:
	movsd	%xmm0, FRF(%rsp,%rbp,8)
	inc	%rbp
	cmp	$5, %rbp
	jb	.Lzl

/* ---- artificial viscosity and store ---- */
.Lvisc:
	VISCW	-56, VWA		/* cell A = f-1 */
	VISCW	0, VWB			/* cell B = f   */
	xor	%ebp, %ebp
.Ldw:
	movsd	VWA(%rsp,%rbp,8), %xmm1
	subsd	VWB(%rsp,%rbp,8), %xmm1
	movsd	%xmm1, VWA(%rsp,%rbp,8)	/* W_A - W_B */
	inc	%rbp
	cmp	$5, %rbp
	jb	.Ldw

	/* nu = cvisc * max(uA - uB, 0) */
	movsd	-48(%r11), %xmm0
	subsd	8(%r11), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	CVISC(%rsp), %xmm0

	/* destination = flux + 5*f */
	mov	%r12, %rax
	imul	$40, %rax, %rax
	mov	FLUXP(%rsp), %rdi
	add	%rax, %rdi

	xor	%ebp, %ebp
.Lvst:
	movsd	VWA(%rsp,%rbp,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	FRF(%rsp,%rbp,8), %xmm1
	movsd	%xmm1, (%rdi,%rbp,8)
	inc	%rbp
	cmp	$5, %rbp
	jb	.Lvst

	inc	%r12
	cmp	%r13, %r12
	jle	.Lface

/* ---------------- epilogue ---------------- */
	add	$FRAME, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

/* ---------------- constants ---------------- */
	.section .rodata
	.p2align 4
ABSMASK:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 3
ONE:	.double	1.0
ZERO:	.double	0.0
HALF:	.double	0.5
THREE:	.double	3.0
FOUR:	.double	4.0
FIVE:	.double	5.0
SIX:	.double	6.0
SEVEN:	.double	7.0
ELEVEN:	.double	11.0
K1312:	.double	1.0833333333333333
K025:	.double	0.25
E36:	.double	1e-36
ETA:	.double	1e-99
C085:	.double	0.85
C075:	.double	0.75
CDENA:	.double	0.09999999999999998	/* 0.85 - 0.75 */
CDENF:	.double	0.5			/* 0.75 - 0.25 */
G1P:	.double	0.1
G2:	.double	0.6
G3P:	.double	0.3
G1M:	.double	0.3
G3M:	.double	0.1

	.section .note.GNU-stack,"",@progbits
