/* ni_faceflux: WENO-Z reconstruction + HLL/HLLC Riemann flux + artificial viscosity
 * x86-64 System V, AVX/AVX2 (no AVX-512, no FMA), GNU as, AT&T syntax
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres, double cvisc,
 *                  double *flux)
 *   rdi=n  rsi=q  rdx=shock  rcx=hybrid
 *   xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
 *   r8=flux
 */

	.section .rodata
	.balign 32
c_one:		.quad 0x3FF0000000000000,0x3FF0000000000000,0x3FF0000000000000,0x3FF0000000000000
c_two:		.quad 0x4000000000000000,0x4000000000000000,0x4000000000000000,0x4000000000000000
c_three:	.quad 0x4008000000000000,0x4008000000000000,0x4008000000000000,0x4008000000000000
c_four:		.quad 0x4010000000000000,0x4010000000000000,0x4010000000000000,0x4010000000000000
c_five:		.quad 0x4014000000000000,0x4014000000000000,0x4014000000000000,0x4014000000000000
c_six:		.quad 0x4018000000000000,0x4018000000000000,0x4018000000000000,0x4018000000000000
c_seven:	.quad 0x401C000000000000,0x401C000000000000,0x401C000000000000,0x401C000000000000
c_eleven:	.quad 0x4026000000000000,0x4026000000000000,0x4026000000000000,0x4026000000000000
c_1312:		.quad 0x3FF1555555555555,0x3FF1555555555555,0x3FF1555555555555,0x3FF1555555555555
c_quarter:	.quad 0x3FD0000000000000,0x3FD0000000000000,0x3FD0000000000000,0x3FD0000000000000
c_half:		.quad 0x3FE0000000000000,0x3FE0000000000000,0x3FE0000000000000,0x3FE0000000000000
c_p1:		.quad 0x3FB999999999999A,0x3FB999999999999A,0x3FB999999999999A,0x3FB999999999999A
c_p6:		.quad 0x3FE3333333333333,0x3FE3333333333333,0x3FE3333333333333,0x3FE3333333333333
c_p3:		.quad 0x3FD3333333333333,0x3FD3333333333333,0x3FD3333333333333,0x3FD3333333333333
c_085:		.quad 0x3FEB333333333333,0x3FEB333333333333,0x3FEB333333333333,0x3FEB333333333333
c_010:		.quad 0x3FB999999999999A,0x3FB999999999999A,0x3FB999999999999A,0x3FB999999999999A
c_075:		.quad 0x3FE8000000000000,0x3FE8000000000000,0x3FE8000000000000,0x3FE8000000000000
c_050:		.quad 0x3FE0000000000000,0x3FE0000000000000,0x3FE0000000000000,0x3FE0000000000000
absmask:	.quad 0x7FFFFFFFFFFFFFFF,0x7FFFFFFFFFFFFFFF,0x7FFFFFFFFFFFFFFF,0x7FFFFFFFFFFFFFFF
c_1em36:	.double 1e-36, 1e-36, 1e-36, 1e-36
c_1em99:	.double 1e-99, 1e-99, 1e-99, 1e-99

/* ---------------- stack frame layout (offsets from %rsp) ---------------- */
	.set S_L,     0		/* left[c]  : rho,u,v,w,p,gamma,re,pad */
	.set S_R,     64	/* right[c] */
	.set S_PREV,  128	/* right[c-1] */
	.set S_UL,    192	/* U_L[5] */
	.set S_FL,    256	/* F_L[5] */
	.set S_UR,    320	/* U_R[5] */
	.set S_FR,    384	/* F_R[5] */
	.set S_F,     448	/* F[5]   */
	.set S_TINY,  512
	.set S_SDENS, 520
	.set S_SPRES, 528
	.set S_CVISC, 536
	.set S_SL,    544
	.set S_SR,    552
	.set S_HYB,   560

/* ---------------- WENO reconstruction of 4 variables ---------------- */
/* %rcx = pointer to cell c (variable 0);  %ymm11 = flat (broadcast)    */
	.macro WENO OFF
	.set WS0, \OFF-112
	.set WS1, \OFF-56
	.set WS2, \OFF
	.set WS3, \OFF+56
	.set WS4, \OFF+112
	vmovupd	WS0(%rcx),%ymm0
	vmovupd	WS1(%rcx),%ymm1
	vmovupd	WS2(%rcx),%ymm2
	vmovupd	WS3(%rcx),%ymm3
	vmovupd	WS4(%rcx),%ymm4

	/* b1 */
	vmulpd	c_two(%rip),%ymm1,%ymm5
	vsubpd	%ymm5,%ymm0,%ymm6
	vaddpd	%ymm2,%ymm6,%ymm6
	vmulpd	%ymm6,%ymm6,%ymm6
	vmulpd	c_1312(%rip),%ymm6,%ymm6
	vmulpd	c_four(%rip),%ymm1,%ymm7
	vsubpd	%ymm7,%ymm0,%ymm7
	vmulpd	c_three(%rip),%ymm2,%ymm8
	vaddpd	%ymm8,%ymm7,%ymm7
	vmulpd	%ymm7,%ymm7,%ymm7
	vmulpd	c_quarter(%rip),%ymm7,%ymm7
	vaddpd	%ymm7,%ymm6,%ymm13
	/* b2 */
	vmulpd	c_two(%rip),%ymm2,%ymm5
	vsubpd	%ymm5,%ymm1,%ymm6
	vaddpd	%ymm3,%ymm6,%ymm6
	vmulpd	%ymm6,%ymm6,%ymm6
	vmulpd	c_1312(%rip),%ymm6,%ymm6
	vsubpd	%ymm3,%ymm1,%ymm7
	vmulpd	%ymm7,%ymm7,%ymm7
	vmulpd	c_quarter(%rip),%ymm7,%ymm7
	vaddpd	%ymm7,%ymm6,%ymm14
	/* b3 */
	vmulpd	c_two(%rip),%ymm3,%ymm5
	vsubpd	%ymm5,%ymm2,%ymm6
	vaddpd	%ymm4,%ymm6,%ymm6
	vmulpd	%ymm6,%ymm6,%ymm6
	vmulpd	c_1312(%rip),%ymm6,%ymm6
	vmulpd	c_three(%rip),%ymm2,%ymm7
	vmulpd	c_four(%rip),%ymm3,%ymm8
	vsubpd	%ymm8,%ymm7,%ymm7
	vaddpd	%ymm4,%ymm7,%ymm7
	vmulpd	%ymm7,%ymm7,%ymm7
	vmulpd	c_quarter(%rip),%ymm7,%ymm7
	vaddpd	%ymm7,%ymm6,%ymm15

	/* tau and c1,c2,c3 */
	vsubpd	%ymm15,%ymm13,%ymm9
	vandpd	absmask(%rip),%ymm9,%ymm9
	vaddpd	c_1em36(%rip),%ymm13,%ymm5
	vdivpd	%ymm5,%ymm9,%ymm5
	vaddpd	c_one(%rip),%ymm5,%ymm13
	vaddpd	c_1em36(%rip),%ymm14,%ymm6
	vdivpd	%ymm6,%ymm9,%ymm6
	vaddpd	c_one(%rip),%ymm6,%ymm14
	vaddpd	c_1em36(%rip),%ymm15,%ymm7
	vdivpd	%ymm7,%ymm9,%ymm7
	vaddpd	c_one(%rip),%ymm7,%ymm15

	/* right weights */
	vmulpd	c_p1(%rip),%ymm13,%ymm5
	vmulpd	c_p6(%rip),%ymm14,%ymm6
	vmulpd	c_p3(%rip),%ymm15,%ymm7
	vaddpd	%ymm6,%ymm5,%ymm8
	vaddpd	%ymm7,%ymm8,%ymm8
	vdivpd	%ymm8,%ymm5,%ymm5
	vdivpd	%ymm8,%ymm6,%ymm6
	vdivpd	%ymm8,%ymm7,%ymm7
	/* R1 */
	vmulpd	c_two(%rip),%ymm0,%ymm9
	vmulpd	c_seven(%rip),%ymm1,%ymm10
	vsubpd	%ymm10,%ymm9,%ymm9
	vmulpd	c_eleven(%rip),%ymm2,%ymm10
	vaddpd	%ymm10,%ymm9,%ymm9
	vdivpd	c_six(%rip),%ymm9,%ymm9
	vmulpd	%ymm5,%ymm9,%ymm12
	/* R2 */
	vmulpd	c_five(%rip),%ymm2,%ymm9
	vsubpd	%ymm1,%ymm9,%ymm9
	vmulpd	c_two(%rip),%ymm3,%ymm10
	vaddpd	%ymm10,%ymm9,%ymm9
	vdivpd	c_six(%rip),%ymm9,%ymm9
	vmulpd	%ymm6,%ymm9,%ymm9
	vaddpd	%ymm9,%ymm12,%ymm12
	/* R3 */
	vmulpd	c_two(%rip),%ymm2,%ymm9
	vmulpd	c_five(%rip),%ymm3,%ymm10
	vaddpd	%ymm10,%ymm9,%ymm9
	vsubpd	%ymm4,%ymm9,%ymm9
	vdivpd	c_six(%rip),%ymm9,%ymm9
	vmulpd	%ymm7,%ymm9,%ymm9
	vaddpd	%ymm9,%ymm12,%ymm12		/* r */

	/* left weights */
	vmulpd	c_p3(%rip),%ymm13,%ymm5
	vmulpd	c_p6(%rip),%ymm14,%ymm6
	vmulpd	c_p1(%rip),%ymm15,%ymm7
	vaddpd	%ymm6,%ymm5,%ymm8
	vaddpd	%ymm7,%ymm8,%ymm8
	vdivpd	%ymm8,%ymm5,%ymm5
	vdivpd	%ymm8,%ymm6,%ymm6
	vdivpd	%ymm8,%ymm7,%ymm7
	/* L1 */
	vmulpd	c_five(%rip),%ymm1,%ymm9
	vsubpd	%ymm0,%ymm9,%ymm9
	vmulpd	c_two(%rip),%ymm2,%ymm10
	vaddpd	%ymm10,%ymm9,%ymm9
	vdivpd	c_six(%rip),%ymm9,%ymm9
	vmulpd	%ymm5,%ymm9,%ymm13
	/* L2 */
	vmulpd	c_two(%rip),%ymm1,%ymm9
	vmulpd	c_five(%rip),%ymm2,%ymm10
	vaddpd	%ymm10,%ymm9,%ymm9
	vsubpd	%ymm3,%ymm9,%ymm9
	vdivpd	c_six(%rip),%ymm9,%ymm9
	vmulpd	%ymm6,%ymm9,%ymm9
	vaddpd	%ymm9,%ymm13,%ymm13
	/* L3 */
	vmulpd	c_eleven(%rip),%ymm2,%ymm9
	vmulpd	c_seven(%rip),%ymm3,%ymm10
	vsubpd	%ymm10,%ymm9,%ymm9
	vmulpd	c_two(%rip),%ymm4,%ymm10
	vaddpd	%ymm10,%ymm9,%ymm9
	vdivpd	c_six(%rip),%ymm9,%ymm9
	vmulpd	%ymm7,%ymm9,%ymm9
	vaddpd	%ymm9,%ymm13,%ymm13		/* l */

	/* flattening */
	vmovapd	c_one(%rip),%ymm14
	vsubpd	%ymm11,%ymm14,%ymm14		/* 1-flat */
	vmulpd	%ymm14,%ymm2,%ymm15		/* (1-flat)*s2 */
	vmulpd	%ymm11,%ymm13,%ymm13
	vaddpd	%ymm15,%ymm13,%ymm13
	vmulpd	%ymm11,%ymm12,%ymm12
	vaddpd	%ymm15,%ymm12,%ymm12

	/* monotonicity check */
	vsubpd	%ymm2,%ymm12,%ymm5
	vsubpd	%ymm13,%ymm2,%ymm6
	vmulpd	%ymm6,%ymm5,%ymm5
	vxorpd	%ymm7,%ymm7,%ymm7
	vcmppd	$2,%ymm7,%ymm5,%ymm5
	vblendvpd %ymm5,%ymm2,%ymm13,%ymm13
	vblendvpd %ymm5,%ymm2,%ymm12,%ymm12

	vmovupd	%ymm13,S_L+\OFF(%rsp)
	vmovupd	%ymm12,S_R+\OFF(%rsp)
	.endm

/* ---- conserved/flux vectors from a state in the frame ---- */
	.macro MKSTATE SRC, UB, FB
	vmovsd	\SRC+0(%rsp),%xmm0		/* rho */
	vmovsd	\SRC+8(%rsp),%xmm1		/* u   */
	vmovsd	\SRC+16(%rsp),%xmm2		/* v   */
	vmovsd	\SRC+24(%rsp),%xmm3		/* w   */
	vmovsd	\SRC+32(%rsp),%xmm4		/* p   */
	vmovsd	\SRC+48(%rsp),%xmm5		/* re  */
	vmovsd	%xmm0,\UB+0(%rsp)
	vmulsd	%xmm1,%xmm0,%xmm6
	vmovsd	%xmm6,\UB+8(%rsp)
	vmulsd	%xmm2,%xmm0,%xmm7
	vmovsd	%xmm7,\UB+16(%rsp)
	vmulsd	%xmm3,%xmm0,%xmm8
	vmovsd	%xmm8,\UB+24(%rsp)
	vmulsd	%xmm1,%xmm1,%xmm9
	vmulsd	%xmm2,%xmm2,%xmm10
	vaddsd	%xmm10,%xmm9,%xmm9
	vmulsd	%xmm3,%xmm3,%xmm10
	vaddsd	%xmm10,%xmm9,%xmm9
	vmulsd	c_half(%rip),%xmm0,%xmm10
	vmulsd	%xmm9,%xmm10,%xmm9
	vaddsd	%xmm5,%xmm9,%xmm9		/* E */
	vmovsd	%xmm9,\UB+32(%rsp)
	vmulsd	%xmm1,%xmm0,%xmm10
	vmovsd	%xmm10,\FB+0(%rsp)
	vmulsd	%xmm1,%xmm6,%xmm10
	vaddsd	%xmm4,%xmm10,%xmm10
	vmovsd	%xmm10,\FB+8(%rsp)
	vmulsd	%xmm1,%xmm7,%xmm10
	vmovsd	%xmm10,\FB+16(%rsp)
	vmulsd	%xmm1,%xmm8,%xmm10
	vmovsd	%xmm10,\FB+24(%rsp)
	vaddsd	%xmm4,%xmm9,%xmm10
	vmulsd	%xmm1,%xmm10,%xmm10
	vmovsd	%xmm10,\FB+32(%rsp)
	.endm

/* ----------------------------- code ----------------------------- */
	.text
	.globl ni_faceflux
	.type ni_faceflux,@function
ni_faceflux:
	push	%rbp
	mov	%rsp,%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$768,%rsp
	and	$-32,%rsp

	mov	%rdi,%r12			/* n     */
	mov	%rsi,%r13			/* q     */
	mov	%rdx,%r15			/* shock */
	mov	%r8,%r14			/* flux  */
	mov	%rcx,S_HYB(%rsp)
	vmovsd	%xmm0,S_TINY(%rsp)
	vmovsd	%xmm1,S_SDENS(%rsp)
	vmovsd	%xmm2,S_SPRES(%rsp)
	vmovsd	%xmm3,S_CVISC(%rsp)

	mov	$-1,%rbx			/* c = -1 */

.Lcell:
	lea	3(%rbx),%rax
	imul	$56,%rax,%rax
	add	%r13,%rax
	mov	%rax,%rcx			/* rcx -> cell c */

	/* ---------------- flattening coefficient ---------------- */
	vmovsd	88(%rcx),%xmm0			/* p[c+1] */
	vsubsd	-24(%rcx),%xmm0,%xmm0		/* p[c-1] */
	vandpd	absmask(%rip),%xmm0,%xmm0	/* d1 */
	vmovsd	144(%rcx),%xmm1			/* p[c+2] */
	vsubsd	-80(%rcx),%xmm1,%xmm1		/* p[c-2] */
	vandpd	absmask(%rip),%xmm1,%xmm1	/* d2 */
	vmaxsd	c_1em99(%rip),%xmm1,%xmm1
	vdivsd	%xmm1,%xmm0,%xmm2		/* b */
	vmovsd	40(%rcx),%xmm3
	vmulsd	32(%rcx),%xmm3,%xmm3
	vdivsd	%xmm3,%xmm0,%xmm3		/* z */
	vmovsd	c_085(%rip),%xmm4
	vsubsd	%xmm2,%xmm4,%xmm4
	vdivsd	c_010(%rip),%xmm4,%xmm4
	vminsd	c_one(%rip),%xmm4,%xmm4
	vxorpd	%xmm5,%xmm5,%xmm5
	vmaxsd	%xmm5,%xmm4,%xmm4		/* a */
	vmovsd	c_one(%rip),%xmm6		/* g = 1 */
	vmovsd	64(%rcx),%xmm7			/* u[c+1] */
	vcomisd	8(%rcx),%xmm7			/* vs u[c] */
	jae	.Lnog
	vmovsd	c_075(%rip),%xmm6
	vsubsd	%xmm3,%xmm6,%xmm6
	vdivsd	c_050(%rip),%xmm6,%xmm6
	vminsd	c_one(%rip),%xmm6,%xmm6
	vmaxsd	%xmm4,%xmm6,%xmm6
.Lnog:
	vminsd	c_one(%rip),%xmm6,%xmm6
	vbroadcastsd %xmm6,%ymm11

	/* ---------------- face states ---------------- */
	WENO	0
	WENO	24

	/* floors */
	vmovsd	S_SDENS(%rsp),%xmm0
	vmaxsd	S_L+0(%rsp),%xmm0,%xmm1
	vmovsd	%xmm1,S_L+0(%rsp)
	vmaxsd	S_R+0(%rsp),%xmm0,%xmm1
	vmovsd	%xmm1,S_R+0(%rsp)
	vmovsd	S_SPRES(%rsp),%xmm0
	vmaxsd	S_L+32(%rsp),%xmm0,%xmm1
	vmovsd	%xmm1,S_L+32(%rsp)
	vmaxsd	S_R+32(%rsp),%xmm0,%xmm1
	vmovsd	%xmm1,S_R+32(%rsp)

	/* ---------------- flux through face c (if c >= 0) ---------------- */
	test	%rbx,%rbx
	js	.Lnoface

	vmovsd	S_PREV+0(%rsp),%xmm0
	vminsd	S_L+0(%rsp),%xmm0,%xmm0
	vminsd	S_PREV+32(%rsp),%xmm0,%xmm0
	vminsd	S_L+32(%rsp),%xmm0,%xmm0
	vcomisd	S_TINY(%rsp),%xmm0
	jb	.Lzeroflux

	/* sound speeds and wave speeds */
	vmovsd	S_PREV+40(%rsp),%xmm0
	vmulsd	S_PREV+32(%rsp),%xmm0,%xmm0
	vdivsd	S_PREV+0(%rsp),%xmm0,%xmm0
	vsqrtsd	%xmm0,%xmm0,%xmm0		/* cL */
	vmovsd	S_L+40(%rsp),%xmm1
	vmulsd	S_L+32(%rsp),%xmm1,%xmm1
	vdivsd	S_L+0(%rsp),%xmm1,%xmm1
	vsqrtsd	%xmm1,%xmm1,%xmm1		/* cR */
	vmovsd	S_PREV+8(%rsp),%xmm2		/* uL */
	vmovsd	S_L+8(%rsp),%xmm3		/* uR */
	vsubsd	%xmm0,%xmm2,%xmm4
	vsubsd	%xmm1,%xmm3,%xmm5
	vminsd	%xmm5,%xmm4,%xmm4
	vmovsd	%xmm4,S_SL(%rsp)
	vaddsd	%xmm0,%xmm2,%xmm4
	vaddsd	%xmm1,%xmm3,%xmm5
	vmaxsd	%xmm5,%xmm4,%xmm4
	vmovsd	%xmm4,S_SR(%rsp)

	MKSTATE	S_PREV, S_UL, S_FL
	MKSTATE	S_L,    S_UR, S_FR

	cmpq	$0,S_HYB(%rsp)
	je	.Lnonhyb
	cmpq	$0,(%r15,%rbx,8)
	jne	.Lhyb
	cmpq	$0,8(%r15,%rbx,8)
	jne	.Lhyb

.Lnonhyb:
	vxorpd	%xmm7,%xmm7,%xmm7
	vmovsd	S_SL(%rsp),%xmm8
	vcomisd	%xmm7,%xmm8
	jae	.LcopyFL			/* SL >= 0 */
	vmovsd	S_SR(%rsp),%xmm9
	vcomisd	%xmm7,%xmm9
	jb	.LcopyFR			/* SR <  0 */
	jmp	.Lhllc

.Lhyb:
	vxorpd	%xmm7,%xmm7,%xmm7
	vmovsd	S_SL(%rsp),%xmm8
	vcomisd	%xmm7,%xmm8
	ja	.LcopyFL			/* SL > 0 */
	vmovsd	S_SR(%rsp),%xmm9
	vcomisd	%xmm7,%xmm9
	jb	.LcopyFR			/* SR < 0 */
	/* HLL */
	vmovsd	S_SR(%rsp),%xmm8
	vmovsd	S_SL(%rsp),%xmm9
	vmulsd	%xmm9,%xmm8,%xmm10		/* SR*SL */
	vsubsd	%xmm9,%xmm8,%xmm11		/* SR-SL */
	xor	%eax,%eax
.Lhllloop:
	vmovsd	S_FL(%rsp,%rax),%xmm0
	vmulsd	%xmm8,%xmm0,%xmm0
	vmovsd	S_FR(%rsp,%rax),%xmm1
	vmulsd	%xmm9,%xmm1,%xmm1
	vsubsd	%xmm1,%xmm0,%xmm0
	vmovsd	S_UR(%rsp,%rax),%xmm2
	vsubsd	S_UL(%rsp,%rax),%xmm2,%xmm2
	vmulsd	%xmm10,%xmm2,%xmm2
	vaddsd	%xmm2,%xmm0,%xmm0
	vdivsd	%xmm11,%xmm0,%xmm0
	vmovsd	%xmm0,S_F(%rsp,%rax)
	add	$8,%rax
	cmp	$40,%rax
	jne	.Lhllloop
	jmp	.Lvisc

.Lhllc:
	vmovsd	S_PREV+0(%rsp),%xmm0		/* rhoL */
	vmovsd	S_SL(%rsp),%xmm1
	vsubsd	S_PREV+8(%rsp),%xmm1,%xmm2
	vmulsd	%xmm0,%xmm2,%xmm2		/* lm */
	vmovsd	S_L+0(%rsp),%xmm3		/* rhoR */
	vmovsd	S_SR(%rsp),%xmm4
	vsubsd	S_L+8(%rsp),%xmm4,%xmm5
	vmulsd	%xmm3,%xmm5,%xmm5		/* rm */
	vmovsd	S_L+8(%rsp),%xmm6
	vmulsd	%xmm5,%xmm6,%xmm6		/* rm*uR */
	vmovsd	S_PREV+8(%rsp),%xmm7
	vmulsd	%xmm2,%xmm7,%xmm7		/* lm*uL */
	vsubsd	%xmm7,%xmm6,%xmm6
	vaddsd	S_PREV+32(%rsp),%xmm6,%xmm6
	vsubsd	S_L+32(%rsp),%xmm6,%xmm6
	vsubsd	%xmm2,%xmm5,%xmm8		/* rm-lm */
	vdivsd	%xmm8,%xmm6,%xmm6		/* qs */
	vsubsd	S_PREV+8(%rsp),%xmm6,%xmm9
	vmulsd	%xmm2,%xmm9,%xmm9
	vaddsd	S_PREV+32(%rsp),%xmm9,%xmm9	/* ps */

	vxorpd	%xmm10,%xmm10,%xmm10
	vcomisd	%xmm10,%xmm6
	lea	S_PREV(%rsp),%r9
	lea	S_UL(%rsp),%r10
	lea	S_FL(%rsp),%r11
	vmovsd	S_SL(%rsp),%xmm11
	jae	.Lhavek
	lea	S_L(%rsp),%r9
	lea	S_UR(%rsp),%r10
	lea	S_FR(%rsp),%r11
	vmovsd	S_SR(%rsp),%xmm11
.Lhavek:
	vmovsd	8(%r9),%xmm12			/* uK */
	vsubsd	%xmm12,%xmm11,%xmm13		/* nk */
	vsubsd	%xmm6,%xmm11,%xmm14		/* dk */
	vmovsd	0(%r9),%xmm15			/* rhoK */
	vmulsd	%xmm13,%xmm15,%xmm15
	vdivsd	%xmm14,%xmm15,%xmm15		/* Us0 */
	/* comp 0 */
	vsubsd	0(%r10),%xmm15,%xmm0
	vmulsd	%xmm11,%xmm0,%xmm0
	vaddsd	0(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,S_F+0(%rsp)
	/* comp 1 */
	vmulsd	%xmm6,%xmm15,%xmm0
	vsubsd	8(%r10),%xmm0,%xmm0
	vmulsd	%xmm11,%xmm0,%xmm0
	vaddsd	8(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,S_F+8(%rsp)
	/* comp 2 */
	vmovsd	16(%r10),%xmm0
	vmulsd	%xmm13,%xmm0,%xmm0
	vdivsd	%xmm14,%xmm0,%xmm0
	vsubsd	16(%r10),%xmm0,%xmm0
	vmulsd	%xmm11,%xmm0,%xmm0
	vaddsd	16(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,S_F+16(%rsp)
	/* comp 3 */
	vmovsd	24(%r10),%xmm0
	vmulsd	%xmm13,%xmm0,%xmm0
	vdivsd	%xmm14,%xmm0,%xmm0
	vsubsd	24(%r10),%xmm0,%xmm0
	vmulsd	%xmm11,%xmm0,%xmm0
	vaddsd	24(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,S_F+24(%rsp)
	/* comp 4 */
	vmovsd	32(%r10),%xmm0
	vmulsd	%xmm13,%xmm0,%xmm0
	vmulsd	%xmm6,%xmm9,%xmm1
	vaddsd	%xmm1,%xmm0,%xmm0
	vmovsd	32(%r9),%xmm1
	vmulsd	%xmm12,%xmm1,%xmm1
	vsubsd	%xmm1,%xmm0,%xmm0
	vdivsd	%xmm14,%xmm0,%xmm0
	vsubsd	32(%r10),%xmm0,%xmm0
	vmulsd	%xmm11,%xmm0,%xmm0
	vaddsd	32(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,S_F+32(%rsp)
	jmp	.Lvisc

.LcopyFL:
	vmovupd	S_FL(%rsp),%ymm0
	vmovupd	%ymm0,S_F(%rsp)
	vmovsd	S_FL+32(%rsp),%xmm0
	vmovsd	%xmm0,S_F+32(%rsp)
	jmp	.Lvisc

.LcopyFR:
	vmovupd	S_FR(%rsp),%ymm0
	vmovupd	%ymm0,S_F(%rsp)
	vmovsd	S_FR+32(%rsp),%xmm0
	vmovsd	%xmm0,S_F+32(%rsp)
	jmp	.Lvisc

.Lzeroflux:
	vxorpd	%ymm0,%ymm0,%ymm0
	vmovupd	%ymm0,S_F(%rsp)
	vmovsd	%xmm0,S_F+32(%rsp)

	/* ---------------- artificial viscosity ---------------- */
.Lvisc:
	vmovsd	S_CVISC(%rsp),%xmm0
	vxorpd	%xmm1,%xmm1,%xmm1
	vucomisd %xmm1,%xmm0
	je	.Lstore
	vmovsd	-48(%rcx),%xmm2			/* uA */
	vmovsd	8(%rcx),%xmm3			/* uB */
	vsubsd	%xmm3,%xmm2,%xmm4
	vmaxsd	%xmm1,%xmm4,%xmm4
	vmulsd	%xmm4,%xmm0,%xmm4		/* nu */
	vmovsd	-56(%rcx),%xmm5			/* rhoA */
	vmovsd	0(%rcx),%xmm6			/* rhoB */
	/* comp 0 */
	vsubsd	%xmm6,%xmm5,%xmm7
	vmulsd	%xmm4,%xmm7,%xmm7
	vaddsd	S_F+0(%rsp),%xmm7,%xmm7
	vmovsd	%xmm7,S_F+0(%rsp)
	/* comp 1 */
	vmulsd	%xmm2,%xmm5,%xmm7
	vmulsd	%xmm3,%xmm6,%xmm8
	vsubsd	%xmm8,%xmm7,%xmm7
	vmulsd	%xmm4,%xmm7,%xmm7
	vaddsd	S_F+8(%rsp),%xmm7,%xmm7
	vmovsd	%xmm7,S_F+8(%rsp)
	/* comp 2 */
	vmovsd	-40(%rcx),%xmm9
	vmovsd	16(%rcx),%xmm10
	vmulsd	%xmm9,%xmm5,%xmm7
	vmulsd	%xmm10,%xmm6,%xmm8
	vsubsd	%xmm8,%xmm7,%xmm7
	vmulsd	%xmm4,%xmm7,%xmm7
	vaddsd	S_F+16(%rsp),%xmm7,%xmm7
	vmovsd	%xmm7,S_F+16(%rsp)
	/* comp 3 */
	vmovsd	-32(%rcx),%xmm11
	vmovsd	24(%rcx),%xmm12
	vmulsd	%xmm11,%xmm5,%xmm7
	vmulsd	%xmm12,%xmm6,%xmm8
	vsubsd	%xmm8,%xmm7,%xmm7
	vmulsd	%xmm4,%xmm7,%xmm7
	vaddsd	S_F+24(%rsp),%xmm7,%xmm7
	vmovsd	%xmm7,S_F+24(%rsp)
	/* comp 4 */
	vmulsd	%xmm2,%xmm2,%xmm13
	vmulsd	%xmm9,%xmm9,%xmm14
	vaddsd	%xmm14,%xmm13,%xmm13
	vmulsd	%xmm11,%xmm11,%xmm14
	vaddsd	%xmm14,%xmm13,%xmm13
	vmulsd	c_half(%rip),%xmm5,%xmm14
	vmulsd	%xmm13,%xmm14,%xmm14
	vaddsd	-8(%rcx),%xmm14,%xmm14		/* EA */
	vmulsd	%xmm3,%xmm3,%xmm13
	vmulsd	%xmm10,%xmm10,%xmm15
	vaddsd	%xmm15,%xmm13,%xmm13
	vmulsd	%xmm12,%xmm12,%xmm15
	vaddsd	%xmm15,%xmm13,%xmm13
	vmulsd	c_half(%rip),%xmm6,%xmm15
	vmulsd	%xmm13,%xmm15,%xmm15
	vaddsd	48(%rcx),%xmm15,%xmm15		/* EB */
	vsubsd	%xmm15,%xmm14,%xmm7
	vmulsd	%xmm4,%xmm7,%xmm7
	vaddsd	S_F+32(%rsp),%xmm7,%xmm7
	vmovsd	%xmm7,S_F+32(%rsp)

.Lstore:
	imul	$40,%rbx,%rax
	add	%r14,%rax
	vmovupd	S_F(%rsp),%ymm0
	vmovupd	%ymm0,(%rax)
	vmovsd	S_F+32(%rsp),%xmm0
	vmovsd	%xmm0,32(%rax)

.Lnoface:
	/* right[c] -> prev */
	vmovupd	S_R+0(%rsp),%ymm0
	vmovupd	S_R+32(%rsp),%ymm1
	vmovupd	%ymm0,S_PREV+0(%rsp)
	vmovupd	%ymm1,S_PREV+32(%rsp)

	inc	%rbx
	cmp	%r12,%rbx
	jle	.Lcell

	vzeroupper
	lea	-40(%rbp),%rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size ni_faceflux,.-ni_faceflux
	.section .note.GNU-stack,"",@progbits
