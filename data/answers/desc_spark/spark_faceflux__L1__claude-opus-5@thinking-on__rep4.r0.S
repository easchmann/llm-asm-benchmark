/* spark_faceflux: WENO5-Z reconstruction + HLL/HLLC Riemann flux + artificial viscosity
 * x86-64 System V, AT&T syntax, SSE2/AVX only (no AVX-512, no FMA)
 * call-id: 262512
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---- stack slot layout (rbp relative) ---- */
	.equ	N_,     -48
	.equ	Q_,     -56
	.equ	SHK_,   -64
	.equ	HYB_,   -72
	.equ	FLX_,   -80
	.equ	TINY_,  -88
	.equ	SMD_,   -96
	.equ	SMP_,   -104
	.equ	CVS_,   -112
	.equ	FLATP_, -120
	.equ	FLATC_, -128
	.equ	CL_,    -136
	.equ	CR_,    -144
	.equ	SLV_,   -152
	.equ	SRV_,   -160
	.equ	FLXP_,  -176
	.equ	QS_,    -184
	.equ	PS_,    -192
	.equ	LST_,   -256		/* 7 doubles  */
	.equ	RST_,   -320		/* 7 doubles  */
	.equ	UL_,    -368		/* 5 doubles  */
	.equ	FLV_,   -408		/* 5 doubles  */
	.equ	UR_,    -448		/* 5 doubles  */
	.equ	FRV_,   -488		/* 5 doubles  */
	.equ	FFV_,   -528		/* 5 doubles  */
	.equ	CA_,    -568		/* 5 doubles  */
	.equ	CB_,    -608		/* 5 doubles  */

/* tiny-state test macro */
.macro	TCHK off
	vmovsd	\off(%rbp), %xmm2
	vcomisd	%xmm1, %xmm2
	jbe	7f
	vcomisd	%xmm0, %xmm2
	jb	.Lzero
7:
.endm

spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$648, %rsp

	mov	%rdi, N_(%rbp)
	mov	%rsi, Q_(%rbp)
	mov	%rdx, SHK_(%rbp)
	mov	%rcx, HYB_(%rbp)
	mov	%r8,  FLX_(%rbp)
	mov	%r8,  FLXP_(%rbp)
	vmovsd	%xmm0, TINY_(%rbp)
	vmovsd	%xmm1, SMD_(%rbp)
	vmovsd	%xmm2, SMP_(%rbp)
	vmovsd	%xmm3, CVS_(%rbp)

	/* flat[-1] : cell -1 is at q + 56*3 = q+168 */
	lea	168(%rsi), %rax
	call	.Lflat
	vmovsd	%xmm15, FLATP_(%rbp)

	/* r12 = pointer to cell f-3 = q + 56*(f+1), f = 0 */
	lea	56(%rsi), %r12
	xor	%r15, %r15

/* =========================== face loop =========================== */
.Lface:
	/* flat[f] ; cell f = r12 + 168 */
	lea	168(%r12), %rax
	call	.Lflat
	vmovsd	%xmm15, FLATC_(%rbp)

	/* L = right[f-1] : stencil s0 = cell f-3 = r12, flat[f-1] */
	vmovsd	FLATP_(%rbp), %xmm15
	xor	%rbx, %rbx
.LkA:
	lea	(%r12,%rbx,8), %rax
	call	.Lweno
	vmovsd	%xmm0, LST_(%rbp,%rbx,8)
	inc	%rbx
	cmp	$7, %rbx
	jb	.LkA

	/* R = left[f] : stencil s0 = cell f-2 = r12+56, flat[f] */
	vmovsd	FLATC_(%rbp), %xmm15
	xor	%rbx, %rbx
.LkB:
	lea	56(%r12,%rbx,8), %rax
	call	.Lweno
	vmovsd	%xmm1, RST_(%rbp,%rbx,8)
	inc	%rbx
	cmp	$7, %rbx
	jb	.LkB

	/* clamp rho and p */
	vmovsd	LST_(%rbp), %xmm0
	vmaxsd	SMD_(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, LST_(%rbp)
	vmovsd	LST_+32(%rbp), %xmm0
	vmaxsd	SMP_(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, LST_+32(%rbp)
	vmovsd	RST_(%rbp), %xmm0
	vmaxsd	SMD_(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, RST_(%rbp)
	vmovsd	RST_+32(%rbp), %xmm0
	vmaxsd	SMP_(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, RST_+32(%rbp)

	/* tiny test */
	vmovsd	TINY_(%rbp), %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	TCHK	LST_
	TCHK	LST_+32
	TCHK	RST_
	TCHK	RST_+32

	/* conserved + flux vectors, sound speeds */
	lea	LST_(%rbp), %rax
	lea	UL_(%rbp), %r13
	lea	FLV_(%rbp), %r14
	call	.Lstate
	vmovsd	%xmm0, CL_(%rbp)
	lea	RST_(%rbp), %rax
	lea	UR_(%rbp), %r13
	lea	FRV_(%rbp), %r14
	call	.Lstate
	vmovsd	%xmm0, CR_(%rbp)

	/* SL = min(uL-cL,uR-cR) ; SR = max(uL+cL,uR+cR) */
	vmovsd	LST_+8(%rbp), %xmm2		/* uL */
	vmovsd	RST_+8(%rbp), %xmm3		/* uR */
	vmovsd	CL_(%rbp), %xmm4		/* cL */
	vmovsd	CR_(%rbp), %xmm5		/* cR */
	vsubsd	%xmm4, %xmm2, %xmm6
	vsubsd	%xmm5, %xmm3, %xmm7
	vminsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, SLV_(%rbp)
	vaddsd	%xmm4, %xmm2, %xmm6
	vaddsd	%xmm5, %xmm3, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, SRV_(%rbp)

	/* hybrid / shock test */
	cmpq	$0, HYB_(%rbp)
	je	.Lhllc
	mov	SHK_(%rbp), %rax
	mov	(%rax,%r15,8), %rcx		/* shock of cell f-1 */
	or	8(%rax,%r15,8), %rcx		/* shock of cell f   */
	jz	.Lhllc

/* ------------------------------ HLL ------------------------------ */
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	SLV_(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	ja	.LcpFL
	vmovsd	SRV_(%rbp), %xmm2
	vcomisd	%xmm0, %xmm2
	jb	.LcpFR
	vmovsd	SLV_(%rbp), %xmm1
	vmovsd	SRV_(%rbp), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm3		/* SR*SL   */
	vsubsd	%xmm1, %xmm2, %xmm4		/* SR-SL   */
	xor	%rbx, %rbx
.Lhllloop:
	vmovsd	FLV_(%rbp,%rbx,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	FRV_(%rbp,%rbx,8), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	UR_(%rbp,%rbx,8), %xmm7
	vsubsd	UL_(%rbp,%rbx,8), %xmm7, %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	vdivsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, FFV_(%rbp,%rbx,8)
	inc	%rbx
	cmp	$5, %rbx
	jb	.Lhllloop
	jmp	.Lvisc

/* ------------------------------ HLLC ----------------------------- */
.Lhllc:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	SLV_(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	jae	.LcpFL

	vmovsd	RST_(%rbp), %xmm2		/* rhoR */
	vmovsd	RST_+8(%rbp), %xmm3		/* uR   */
	vmovsd	SRV_(%rbp), %xmm4		/* SR   */
	vsubsd	%xmm3, %xmm4, %xmm5		/* SR-uR */
	vmovsd	LST_(%rbp), %xmm6		/* rhoL */
	vmovsd	LST_+8(%rbp), %xmm7		/* uL   */
	vsubsd	%xmm7, %xmm1, %xmm8		/* SL-uL */

	vmulsd	%xmm3, %xmm2, %xmm9		/* rhoR*uR */
	vmulsd	%xmm5, %xmm9, %xmm9
	vmulsd	%xmm7, %xmm6, %xmm10		/* rhoL*uL */
	vmulsd	%xmm8, %xmm10, %xmm10
	vsubsd	%xmm10, %xmm9, %xmm9
	vaddsd	LST_+32(%rbp), %xmm9, %xmm9
	vsubsd	RST_+32(%rbp), %xmm9, %xmm9	/* numerator */
	vmulsd	%xmm5, %xmm2, %xmm11
	vmulsd	%xmm8, %xmm6, %xmm12		/* rhoL*(SL-uL) */
	vsubsd	%xmm12, %xmm11, %xmm11		/* denominator */
	vdivsd	%xmm11, %xmm9, %xmm13		/* qs */
	vsubsd	%xmm7, %xmm13, %xmm14		/* qs-uL */
	vmulsd	%xmm14, %xmm12, %xmm14
	vaddsd	LST_+32(%rbp), %xmm14, %xmm14	/* ps */
	vmovsd	%xmm13, QS_(%rbp)
	vmovsd	%xmm14, PS_(%rbp)

	vxorpd	%xmm0, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm13
	jae	.LhL
	vmovsd	SRV_(%rbp), %xmm4
	vcomisd	%xmm0, %xmm4
	jae	.LhR
	jmp	.LcpFR

.LhL:
	lea	LST_(%rbp), %rsi
	lea	UL_(%rbp), %rdi
	lea	FLV_(%rbp), %rdx
	vmovsd	SLV_(%rbp), %xmm15
	jmp	.Lhc
.LhR:
	lea	RST_(%rbp), %rsi
	lea	UR_(%rbp), %rdi
	lea	FRV_(%rbp), %rdx
	vmovsd	SRV_(%rbp), %xmm15
.Lhc:
	vmovsd	QS_(%rbp), %xmm13		/* qs */
	vsubsd	%xmm13, %xmm15, %xmm1		/* d = S - qs */
	vmovsd	0(%rsi), %xmm2			/* rho */
	vmovsd	8(%rsi), %xmm3			/* u   */
	vsubsd	%xmm3, %xmm15, %xmm4		/* S-u */
	vmulsd	%xmm4, %xmm2, %xmm5
	vdivsd	%xmm1, %xmm5, %xmm5		/* Us0 */
	vmulsd	%xmm13, %xmm5, %xmm6		/* Us1 */
	vmovsd	16(%rsi), %xmm7
	vmulsd	%xmm7, %xmm2, %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vdivsd	%xmm1, %xmm7, %xmm7		/* Us2 */
	vmovsd	24(%rsi), %xmm8
	vmulsd	%xmm8, %xmm2, %xmm8
	vmulsd	%xmm4, %xmm8, %xmm8
	vdivsd	%xmm1, %xmm8, %xmm8		/* Us3 */
	vmovsd	32(%rdi), %xmm9			/* E */
	vmulsd	%xmm4, %xmm9, %xmm9
	vdivsd	%xmm1, %xmm9, %xmm9
	vmovsd	PS_(%rbp), %xmm10
	vmulsd	%xmm13, %xmm10, %xmm10		/* ps*qs */
	vmovsd	32(%rsi), %xmm11		/* p */
	vmulsd	%xmm3, %xmm11, %xmm11		/* p*u */
	vsubsd	%xmm11, %xmm10, %xmm10
	vdivsd	%xmm1, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9		/* Us4 */

	vsubsd	0(%rdi), %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	0(%rdx), %xmm5, %xmm5
	vmovsd	%xmm5, FFV_+0(%rbp)
	vsubsd	8(%rdi), %xmm6, %xmm6
	vmulsd	%xmm15, %xmm6, %xmm6
	vaddsd	8(%rdx), %xmm6, %xmm6
	vmovsd	%xmm6, FFV_+8(%rbp)
	vsubsd	16(%rdi), %xmm7, %xmm7
	vmulsd	%xmm15, %xmm7, %xmm7
	vaddsd	16(%rdx), %xmm7, %xmm7
	vmovsd	%xmm7, FFV_+16(%rbp)
	vsubsd	24(%rdi), %xmm8, %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8
	vaddsd	24(%rdx), %xmm8, %xmm8
	vmovsd	%xmm8, FFV_+24(%rbp)
	vsubsd	32(%rdi), %xmm9, %xmm9
	vmulsd	%xmm15, %xmm9, %xmm9
	vaddsd	32(%rdx), %xmm9, %xmm9
	vmovsd	%xmm9, FFV_+32(%rbp)
	jmp	.Lvisc

.LcpFL:
	vmovsd	FLV_+0(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+0(%rbp)
	vmovsd	FLV_+8(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+8(%rbp)
	vmovsd	FLV_+16(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+16(%rbp)
	vmovsd	FLV_+24(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+24(%rbp)
	vmovsd	FLV_+32(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+32(%rbp)
	jmp	.Lvisc

.LcpFR:
	vmovsd	FRV_+0(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+0(%rbp)
	vmovsd	FRV_+8(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+8(%rbp)
	vmovsd	FRV_+16(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+16(%rbp)
	vmovsd	FRV_+24(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+24(%rbp)
	vmovsd	FRV_+32(%rbp), %xmm0
	vmovsd	%xmm0, FFV_+32(%rbp)
	jmp	.Lvisc

.Lzero:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, FFV_+0(%rbp)
	vmovsd	%xmm0, FFV_+8(%rbp)
	vmovsd	%xmm0, FFV_+16(%rbp)
	vmovsd	%xmm0, FFV_+24(%rbp)
	vmovsd	%xmm0, FFV_+32(%rbp)

/* --------------------- artificial viscosity --------------------- */
.Lvisc:
	lea	112(%r12), %rax			/* cell f-1 */
	lea	CA_(%rbp), %r13
	call	.Lcons
	lea	168(%r12), %rax			/* cell f   */
	lea	CB_(%rbp), %r13
	call	.Lcons

	vmovsd	176(%r12), %xmm0		/* u of cell f   */
	vsubsd	120(%r12), %xmm0, %xmm0		/* uB - uA */
	vxorpd	%xmm1, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm1, %xmm0		/* -(uB-uA) */
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	CVS_(%rbp), %xmm0, %xmm0	/* nu */

	mov	FLXP_(%rbp), %rdi
	xor	%rbx, %rbx
.Lvloop:
	vmovsd	CA_(%rbp,%rbx,8), %xmm2
	vsubsd	CB_(%rbp,%rbx,8), %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	FFV_(%rbp,%rbx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rbx,8)
	inc	%rbx
	cmp	$5, %rbx
	jb	.Lvloop

	/* next face */
	vmovsd	FLATC_(%rbp), %xmm0
	vmovsd	%xmm0, FLATP_(%rbp)
	add	$56, %r12
	addq	$40, FLXP_(%rbp)
	inc	%r15
	mov	N_(%rbp), %rax
	cmp	%rax, %r15
	jle	.Lface

	add	$648, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

/* ================================================================
 * .Lflat : flattening coefficient of the cell whose base is in rax
 *          result in xmm15 ; clobbers xmm0-xmm10, r10, r11
 * ================================================================ */
.Lflat:
	vmovsd	.Lone(%rip), %xmm15
	lea	-56(%rax), %r11			/* j = c-1 */
	mov	$3, %r10
.Lflat1:
	vmovsd	88(%r11), %xmm0			/* p[j+1] */
	vsubsd	-24(%r11), %xmm0, %xmm0		/* - p[j-1] */
	vandpd	.Labsm(%rip), %xmm0, %xmm0	/* d1 */
	vmovsd	144(%r11), %xmm1		/* p[j+2] */
	vsubsd	-80(%r11), %xmm1, %xmm1		/* - p[j-2] */
	vandpd	.Labsm(%rip), %xmm1, %xmm1	/* d2 */
	vmaxsd	.Le99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* beta */
	vmovsd	40(%r11), %xmm3			/* gamma[j] */
	vmulsd	32(%r11), %xmm3, %xmm3		/* *p[j] */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.Lc85(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm5		/* 0.85-beta */
	vsubsd	.Lc75(%rip), %xmm4, %xmm6	/* 0.85-0.75 */
	vdivsd	%xmm6, %xmm5, %xmm5
	vminsd	.Lone(%rip), %xmm5, %xmm5
	vxorpd	%xmm7, %xmm7, %xmm7
	vmaxsd	%xmm7, %xmm5, %xmm5		/* g */
	vmovsd	64(%r11), %xmm8			/* u[j+1] */
	vcomisd	-48(%r11), %xmm8		/* vs u[j-1] */
	jae	.Lflat2
	vmovsd	.Lc75(%rip), %xmm4
	vsubsd	%xmm3, %xmm4, %xmm9		/* 0.75-z */
	vsubsd	.Lc25(%rip), %xmm4, %xmm10	/* 0.75-0.25 */
	vdivsd	%xmm10, %xmm9, %xmm9
	vminsd	.Lone(%rip), %xmm9, %xmm9
	vmaxsd	%xmm9, %xmm5, %xmm5
	vminsd	%xmm5, %xmm15, %xmm15
.Lflat2:
	add	$56, %r11
	dec	%r10
	jnz	.Lflat1
	ret

/* ================================================================
 * .Lweno : WENO-Z reconstruction
 *   in : rax = &s0 (stride 56 bytes), xmm15 = flat
 *   out: xmm0 = right value, xmm1 = left value
 *   clobbers xmm0-xmm14
 * ================================================================ */
.Lweno:
	vmovsd	0(%rax), %xmm2			/* s0 */
	vmovsd	56(%rax), %xmm3			/* s1 */
	vmovsd	112(%rax), %xmm4		/* s2 */
	vmovsd	168(%rax), %xmm5		/* s3 */
	vmovsd	224(%rax), %xmm6		/* s4 */

	/* b1 */
	vmulsd	.Ltwo(%rip), %xmm3, %xmm7
	vsubsd	%xmm7, %xmm2, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.Lc1312(%rip), %xmm7, %xmm7
	vmulsd	.Lfour(%rip), %xmm3, %xmm8
	vsubsd	%xmm8, %xmm2, %xmm8
	vmulsd	.Lthree(%rip), %xmm4, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.Lquart(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm10
	/* b2 */
	vmulsd	.Ltwo(%rip), %xmm4, %xmm7
	vsubsd	%xmm7, %xmm3, %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.Lc1312(%rip), %xmm7, %xmm7
	vsubsd	%xmm5, %xmm3, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.Lquart(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm11
	/* b3 */
	vmulsd	.Ltwo(%rip), %xmm5, %xmm7
	vsubsd	%xmm7, %xmm4, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.Lc1312(%rip), %xmm7, %xmm7
	vmulsd	.Lthree(%rip), %xmm4, %xmm8
	vmulsd	.Lfour(%rip), %xmm5, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm6, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.Lquart(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm12

	/* tau = |b1-b3| */
	vsubsd	%xmm12, %xmm10, %xmm7
	vandpd	.Labsm(%rip), %xmm7, %xmm7
	/* c1,c2,c3 */
	vaddsd	.Le36(%rip), %xmm10, %xmm8
	vdivsd	%xmm8, %xmm7, %xmm8
	vaddsd	.Lone(%rip), %xmm8, %xmm10
	vaddsd	.Le36(%rip), %xmm11, %xmm8
	vdivsd	%xmm8, %xmm7, %xmm8
	vaddsd	.Lone(%rip), %xmm8, %xmm11
	vaddsd	.Le36(%rip), %xmm12, %xmm8
	vdivsd	%xmm8, %xmm7, %xmm8
	vaddsd	.Lone(%rip), %xmm8, %xmm12

	/* ---- right value ---- */
	vmulsd	.Ld01(%rip), %xmm10, %xmm7
	vmulsd	.Ld06(%rip), %xmm11, %xmm8
	vmulsd	.Ld03(%rip), %xmm12, %xmm9
	vaddsd	%xmm8, %xmm7, %xmm13
	vaddsd	%xmm9, %xmm13, %xmm13
	vdivsd	%xmm13, %xmm7, %xmm7
	vdivsd	%xmm13, %xmm8, %xmm8
	vdivsd	%xmm13, %xmm9, %xmm9

	vmulsd	.Ltwo(%rip), %xmm2, %xmm14
	vmulsd	.Lseven(%rip), %xmm3, %xmm0
	vsubsd	%xmm0, %xmm14, %xmm14
	vmulsd	.Lelev(%rip), %xmm4, %xmm0
	vaddsd	%xmm0, %xmm14, %xmm14
	vdivsd	.Lsix(%rip), %xmm14, %xmm14
	vmulsd	%xmm7, %xmm14, %xmm13

	vmulsd	.Lfive(%rip), %xmm4, %xmm14
	vsubsd	%xmm3, %xmm14, %xmm14
	vmulsd	.Ltwo(%rip), %xmm5, %xmm0
	vaddsd	%xmm0, %xmm14, %xmm14
	vdivsd	.Lsix(%rip), %xmm14, %xmm14
	vmulsd	%xmm8, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm13, %xmm13

	vmulsd	.Ltwo(%rip), %xmm4, %xmm14
	vmulsd	.Lfive(%rip), %xmm5, %xmm0
	vaddsd	%xmm0, %xmm14, %xmm14
	vsubsd	%xmm6, %xmm14, %xmm14
	vdivsd	.Lsix(%rip), %xmm14, %xmm14
	vmulsd	%xmm9, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm13, %xmm13		/* r */

	/* ---- left value ---- */
	vmulsd	.Ld03(%rip), %xmm10, %xmm7
	vmulsd	.Ld06(%rip), %xmm11, %xmm8
	vmulsd	.Ld01(%rip), %xmm12, %xmm9
	vaddsd	%xmm8, %xmm7, %xmm14
	vaddsd	%xmm9, %xmm14, %xmm14
	vdivsd	%xmm14, %xmm7, %xmm7
	vdivsd	%xmm14, %xmm8, %xmm8
	vdivsd	%xmm14, %xmm9, %xmm9

	vmulsd	.Lfive(%rip), %xmm3, %xmm0
	vsubsd	%xmm2, %xmm0, %xmm0
	vmulsd	.Ltwo(%rip), %xmm4, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	.Lsix(%rip), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm10

	vmulsd	.Ltwo(%rip), %xmm3, %xmm0
	vmulsd	.Lfive(%rip), %xmm4, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vsubsd	%xmm5, %xmm0, %xmm0
	vdivsd	.Lsix(%rip), %xmm0, %xmm0
	vmulsd	%xmm8, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm10, %xmm10

	vmulsd	.Lelev(%rip), %xmm4, %xmm0
	vmulsd	.Lseven(%rip), %xmm5, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmulsd	.Ltwo(%rip), %xmm6, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	.Lsix(%rip), %xmm0, %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm10, %xmm10		/* l */

	/* flattening */
	vmovsd	.Lone(%rip), %xmm0
	vsubsd	%xmm15, %xmm0, %xmm0		/* 1-flat */
	vmulsd	%xmm4, %xmm0, %xmm1		/* (1-flat)*s2 */
	vmulsd	%xmm15, %xmm13, %xmm13
	vaddsd	%xmm1, %xmm13, %xmm13
	vmulsd	%xmm15, %xmm10, %xmm10
	vaddsd	%xmm1, %xmm10, %xmm10

	/* monotonicity clip */
	vsubsd	%xmm4, %xmm13, %xmm0
	vsubsd	%xmm10, %xmm4, %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vxorpd	%xmm9, %xmm9, %xmm9
	vcomisd	%xmm9, %xmm0
	ja	.Lwok
	vmovapd	%xmm4, %xmm13
	vmovapd	%xmm4, %xmm10
.Lwok:
	vmovapd	%xmm13, %xmm0
	vmovapd	%xmm10, %xmm1
	ret

/* ================================================================
 * .Lstate : from state at rax build U at r13, F at r14,
 *           return sound speed in xmm0
 * ================================================================ */
.Lstate:
	vmovsd	0(%rax), %xmm1			/* rho */
	vmovsd	8(%rax), %xmm2			/* u   */
	vmovsd	16(%rax), %xmm3			/* v   */
	vmovsd	24(%rax), %xmm4			/* w   */
	vmovsd	32(%rax), %xmm5			/* p   */
	vmovsd	40(%rax), %xmm6			/* g   */
	vmovsd	48(%rax), %xmm7			/* re  */
	vmulsd	%xmm5, %xmm6, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0		/* c */
	vmulsd	%xmm2, %xmm2, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm4, %xmm4, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	.Lhalf(%rip), %xmm1, %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm7, %xmm9, %xmm9		/* E */
	vmovsd	%xmm1, 0(%r13)
	vmulsd	%xmm2, %xmm1, %xmm10		/* rho*u */
	vmovsd	%xmm10, 8(%r13)
	vmulsd	%xmm3, %xmm1, %xmm11
	vmovsd	%xmm11, 16(%r13)
	vmulsd	%xmm4, %xmm1, %xmm12
	vmovsd	%xmm12, 24(%r13)
	vmovsd	%xmm9, 32(%r13)
	vmovsd	%xmm10, 0(%r14)
	vmulsd	%xmm2, %xmm10, %xmm13
	vaddsd	%xmm5, %xmm13, %xmm13
	vmovsd	%xmm13, 8(%r14)
	vmulsd	%xmm3, %xmm10, %xmm13
	vmovsd	%xmm13, 16(%r14)
	vmulsd	%xmm4, %xmm10, %xmm13
	vmovsd	%xmm13, 24(%r14)
	vaddsd	%xmm5, %xmm9, %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vmovsd	%xmm13, 32(%r14)
	ret

/* ================================================================
 * .Lcons : conserved vector of cell at rax -> 5 doubles at r13
 * ================================================================ */
.Lcons:
	vmovsd	0(%rax), %xmm1
	vmovsd	8(%rax), %xmm2
	vmovsd	16(%rax), %xmm3
	vmovsd	24(%rax), %xmm4
	vmovsd	48(%rax), %xmm7
	vmovsd	%xmm1, 0(%r13)
	vmulsd	%xmm2, %xmm1, %xmm5
	vmovsd	%xmm5, 8(%r13)
	vmulsd	%xmm3, %xmm1, %xmm5
	vmovsd	%xmm5, 16(%r13)
	vmulsd	%xmm4, %xmm1, %xmm5
	vmovsd	%xmm5, 24(%r13)
	vmulsd	%xmm2, %xmm2, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm4, %xmm4, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	.Lhalf(%rip), %xmm1, %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm7, %xmm9, %xmm9
	vmovsd	%xmm9, 32(%r13)
	ret

	.size	spark_faceflux, .-spark_faceflux

/* ============================ constants ========================== */
	.section	.rodata
	.align	16
.Labsm:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.Lone:	.quad	0x3ff0000000000000	/* 1.0  */
.Lhalf:	.quad	0x3fe0000000000000	/* 0.5  */
.Ltwo:	.quad	0x4000000000000000	/* 2.0  */
.Lthree:.quad	0x4008000000000000	/* 3.0  */
.Lfour:	.quad	0x4010000000000000	/* 4.0  */
.Lfive:	.quad	0x4014000000000000	/* 5.0  */
.Lsix:	.quad	0x4018000000000000	/* 6.0  */
.Lseven:.quad	0x401c000000000000	/* 7.0  */
.Lelev:	.quad	0x4026000000000000	/* 11.0 */
.Lquart:.quad	0x3fd0000000000000	/* 0.25 */
.Lc1312:.quad	0x3ff1555555555555	/* 13/12 */
.Ld01:	.quad	0x3fb999999999999a	/* 0.1  */
.Ld06:	.quad	0x3fe3333333333333	/* 0.6  */
.Ld03:	.quad	0x3fd3333333333333	/* 0.3  */
.Lc85:	.quad	0x3feb333333333333	/* 0.85 */
.Lc75:	.quad	0x3fe8000000000000	/* 0.75 */
.Lc25:	.quad	0x3fd0000000000000	/* 0.25 */
.Le36:	.double	1e-36
.Le99:	.double	1e-99
	.section	.note.GNU-stack,"",@progbits
