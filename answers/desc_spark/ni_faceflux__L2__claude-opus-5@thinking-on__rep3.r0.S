/* ni_faceflux : x86-64 (SysV), AT&T syntax, SSE2/AVX/AVX2 only (no FMA, no AVX-512) */

	.set	QPPREV,	0		/* 7 doubles : Q+ of previous cell  */
	.set	QP,	64		/* 7 doubles : Q+ of current cell   */
	.set	QM,	128		/* 7 doubles : Q- of current cell   */
	.set	FLA,	192		/* 5 doubles F_L                    */
	.set	ULA,	232		/* 5 doubles U_L                    */
	.set	FRA,	272		/* 5 doubles F_R                    */
	.set	URA,	312		/* 5 doubles U_R                    */
	.set	USLA,	352		/* 5 doubles U*_L                   */
	.set	USRA,	392		/* 5 doubles U*_R                   */
	.set	FOUT,	432		/* 5 doubles Riemann flux           */
	.set	S_TINY,	472
	.set	S_SDEN,	480
	.set	S_SPRE,	488
	.set	S_CVIS,	496
	.set	S_FLAT,	504
	.set	S_WA,	512		/* 5 doubles W_A                    */
	.set	S_WB,	552		/* 5 doubles W_B                    */
	.set	S_SL,	592
	.set	S_SR,	600
	.set	S_QST,	608
	.set	S_PST,	616
	.set	S_CL,	624
	.set	S_CR,	632
	.set	S_NL,	640
	.set	S_NR,	648

/* ---------------------------------------------------------------- */
/* one side of the face : c, E, U, F                                */
/*   base = state array, Uarr/Farr = outputs, cslot = sound speed   */
/* ---------------------------------------------------------------- */
	.macro	SIDE base, Uarr, Farr, cslot
	vmovsd	\base+0(%rsp),%xmm0		/* rho   */
	vmovsd	\base+8(%rsp),%xmm1		/* u     */
	vmovsd	\base+16(%rsp),%xmm2		/* v     */
	vmovsd	\base+24(%rsp),%xmm3		/* w     */
	vmovsd	\base+32(%rsp),%xmm4		/* p     */
	vmovsd	\base+40(%rsp),%xmm5		/* gamma */
	vmovsd	\base+48(%rsp),%xmm6		/* eps   */
	vmulsd	%xmm4,%xmm5,%xmm7
	vdivsd	%xmm0,%xmm7,%xmm7
	vsqrtsd	%xmm7,%xmm7,%xmm7
	vmovsd	%xmm7,\cslot(%rsp)
	vmulsd	%xmm1,%xmm1,%xmm8
	vmulsd	%xmm2,%xmm2,%xmm9
	vaddsd	%xmm9,%xmm8,%xmm8
	vmulsd	%xmm3,%xmm3,%xmm9
	vaddsd	%xmm9,%xmm8,%xmm8
	vmulsd	%xmm0,%xmm8,%xmm8
	vmulsd	CHALF(%rip),%xmm8,%xmm8
	vaddsd	%xmm6,%xmm8,%xmm8		/* E */
	vmovsd	%xmm0,\Uarr+0(%rsp)
	vmulsd	%xmm0,%xmm1,%xmm9		/* rho*u */
	vmovsd	%xmm9,\Uarr+8(%rsp)
	vmulsd	%xmm0,%xmm2,%xmm10
	vmovsd	%xmm10,\Uarr+16(%rsp)
	vmulsd	%xmm0,%xmm3,%xmm10
	vmovsd	%xmm10,\Uarr+24(%rsp)
	vmovsd	%xmm8,\Uarr+32(%rsp)
	vmovsd	%xmm9,\Farr+0(%rsp)
	vmulsd	%xmm1,%xmm9,%xmm10
	vaddsd	%xmm4,%xmm10,%xmm10
	vmovsd	%xmm10,\Farr+8(%rsp)
	vmulsd	%xmm2,%xmm9,%xmm10
	vmovsd	%xmm10,\Farr+16(%rsp)
	vmulsd	%xmm3,%xmm9,%xmm10
	vmovsd	%xmm10,\Farr+24(%rsp)
	vaddsd	%xmm4,%xmm8,%xmm10
	vmulsd	%xmm1,%xmm10,%xmm10
	vmovsd	%xmm10,\Farr+32(%rsp)
	.endm

/* ---------------------------------------------------------------- */
/* HLLC star state and F = F_s + S_s (U*_s - U_s)                   */
/* ---------------------------------------------------------------- */
	.macro	STARSIDE base, Uarr, Farr, Nslot, Sslot, USarr
	vmovsd	S_QST(%rsp),%xmm14		/* q*  */
	vmovsd	\Sslot(%rsp),%xmm4		/* S   */
	vsubsd	%xmm14,%xmm4,%xmm5		/* D   */
	vmovsd	\base+0(%rsp),%xmm8		/* rho */
	vmovsd	\Nslot(%rsp),%xmm10		/* N   */
	vmulsd	%xmm10,%xmm8,%xmm9
	vdivsd	%xmm5,%xmm9,%xmm9		/* m = rho N / D */
	vmovsd	%xmm9,\USarr+0(%rsp)
	vmulsd	%xmm14,%xmm9,%xmm7
	vmovsd	%xmm7,\USarr+8(%rsp)
	vmovsd	\base+16(%rsp),%xmm7
	vmulsd	%xmm8,%xmm7,%xmm7
	vmulsd	%xmm10,%xmm7,%xmm7
	vdivsd	%xmm5,%xmm7,%xmm7
	vmovsd	%xmm7,\USarr+16(%rsp)
	vmovsd	\base+24(%rsp),%xmm7
	vmulsd	%xmm8,%xmm7,%xmm7
	vmulsd	%xmm10,%xmm7,%xmm7
	vdivsd	%xmm5,%xmm7,%xmm7
	vmovsd	%xmm7,\USarr+24(%rsp)
	vmovsd	\Uarr+32(%rsp),%xmm7		/* E */
	vmulsd	%xmm10,%xmm7,%xmm7
	vmovsd	S_PST(%rsp),%xmm11
	vmulsd	%xmm14,%xmm11,%xmm11
	vaddsd	%xmm11,%xmm7,%xmm7
	vmovsd	\base+32(%rsp),%xmm11
	vmulsd	\base+8(%rsp),%xmm11,%xmm11
	vsubsd	%xmm11,%xmm7,%xmm7
	vdivsd	%xmm5,%xmm7,%xmm7
	vmovsd	%xmm7,\USarr+32(%rsp)
	xor	%rax,%rax
1:
	vmovsd	\USarr(%rsp,%rax,8),%xmm0
	vsubsd	\Uarr(%rsp,%rax,8),%xmm0,%xmm0
	vmulsd	%xmm4,%xmm0,%xmm0
	vaddsd	\Farr(%rsp,%rax,8),%xmm0,%xmm0
	vmovsd	%xmm0,FOUT(%rsp,%rax,8)
	inc	%rax
	cmp	$5,%rax
	jb	1b
	.endm

/* ---------------------------------------------------------------- */
/* viscosity vector W of the cell pointed to by %r10                */
/* ---------------------------------------------------------------- */
	.macro	WVEC out
	vmovsd	0(%r10),%xmm2
	vmovsd	8(%r10),%xmm3
	vmovsd	16(%r10),%xmm4
	vmovsd	24(%r10),%xmm5
	vmovsd	48(%r10),%xmm6
	vmulsd	%xmm3,%xmm3,%xmm7
	vmulsd	%xmm4,%xmm4,%xmm8
	vaddsd	%xmm8,%xmm7,%xmm7
	vmulsd	%xmm5,%xmm5,%xmm8
	vaddsd	%xmm8,%xmm7,%xmm7
	vmulsd	%xmm2,%xmm7,%xmm7
	vmulsd	CHALF(%rip),%xmm7,%xmm7
	vaddsd	%xmm6,%xmm7,%xmm7
	vmovsd	%xmm2,\out+0(%rsp)
	vmulsd	%xmm2,%xmm3,%xmm3
	vmovsd	%xmm3,\out+8(%rsp)
	vmulsd	%xmm2,%xmm4,%xmm4
	vmovsd	%xmm4,\out+16(%rsp)
	vmulsd	%xmm2,%xmm5,%xmm5
	vmovsd	%xmm5,\out+24(%rsp)
	vmovsd	%xmm7,\out+32(%rsp)
	.endm

	.text
	.p2align 4
	.globl	ni_faceflux
	.type	ni_faceflux,@function
ni_faceflux:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbp
	mov	%rsp,%rbp
	sub	$768,%rsp
	and	$-32,%rsp

	mov	%rdi,%r12			/* n      */
	mov	%rdx,%r14			/* shock  */
	mov	%rcx,%r15			/* hybrid */
	vmovsd	%xmm0,S_TINY(%rsp)
	vmovsd	%xmm1,S_SDEN(%rsp)
	vmovsd	%xmm2,S_SPRE(%rsp)
	vmovsd	%xmm3,S_CVIS(%rsp)
	lea	112(%rsi),%r13			/* &q[cell -1]  */
	mov	$-1,%rbx			/* C = -1       */

/* ================================================================ */
.Lcell:
/* ------------------------- flattening -------------------------- */
	vmovsd	88(%r13),%xmm0			/* p_{C+1} */
	vsubsd	-24(%r13),%xmm0,%xmm0		/* p_{C-1} */
	vandpd	ABSM(%rip),%xmm0,%xmm0		/* dp      */
	vmovsd	144(%r13),%xmm1			/* p_{C+2} */
	vsubsd	-80(%r13),%xmm1,%xmm1		/* p_{C-2} */
	vandpd	ABSM(%rip),%xmm1,%xmm1
	vmaxsd	ETA(%rip),%xmm1,%xmm1
	vdivsd	%xmm1,%xmm0,%xmm2		/* b */
	vmovsd	40(%r13),%xmm3			/* gamma */
	vmulsd	32(%r13),%xmm3,%xmm3
	vdivsd	%xmm3,%xmm0,%xmm3		/* Z */
	vmovsd	C085(%rip),%xmm4
	vsubsd	%xmm2,%xmm4,%xmm4
	vdivsd	D010(%rip),%xmm4,%xmm4
	vminsd	CONE(%rip),%xmm4,%xmm4
	vxorpd	%xmm5,%xmm5,%xmm5
	vmaxsd	%xmm5,%xmm4,%xmm4		/* a */
	vmovsd	C075(%rip),%xmm6
	vsubsd	%xmm3,%xmm6,%xmm6
	vdivsd	CHALF(%rip),%xmm6,%xmm6
	vminsd	CONE(%rip),%xmm6,%xmm6
	vmaxsd	%xmm4,%xmm6,%xmm6
	vmovsd	64(%r13),%xmm7			/* u_{C+1} */
	vcomisd	8(%r13),%xmm7			/* vs u_C  */
	jb	.Lflt
	vmovsd	CONE(%rip),%xmm6
.Lflt:
	vmovsd	%xmm6,S_FLAT(%rsp)

/* ----------------------- reconstruction ------------------------ */
	xor	%r9,%r9
.Lhalf:
	lea	(%r13,%r9,1),%r10
	vmovupd	-112(%r10),%ymm0		/* a = q_{-2} */
	vmovupd	-56(%r10),%ymm1			/* b = q_{-1} */
	vmovupd	(%r10),%ymm2			/* c = q_0    */
	vmovupd	56(%r10),%ymm3			/* d = q_{+1} */
	vmovupd	112(%r10),%ymm4			/* e = q_{+2} */

	/* beta1 */
	vaddpd	%ymm1,%ymm1,%ymm5
	vsubpd	%ymm5,%ymm0,%ymm5
	vaddpd	%ymm2,%ymm5,%ymm5
	vmulpd	%ymm5,%ymm5,%ymm5
	vmulpd	C13_12(%rip),%ymm5,%ymm5
	vmulpd	C4(%rip),%ymm1,%ymm6
	vsubpd	%ymm6,%ymm0,%ymm6
	vmulpd	C3(%rip),%ymm2,%ymm7
	vaddpd	%ymm7,%ymm6,%ymm6
	vmulpd	%ymm6,%ymm6,%ymm6
	vmulpd	C1_4(%rip),%ymm6,%ymm6
	vaddpd	%ymm6,%ymm5,%ymm13
	/* beta2 */
	vaddpd	%ymm2,%ymm2,%ymm5
	vsubpd	%ymm5,%ymm1,%ymm5
	vaddpd	%ymm3,%ymm5,%ymm5
	vmulpd	%ymm5,%ymm5,%ymm5
	vmulpd	C13_12(%rip),%ymm5,%ymm5
	vsubpd	%ymm3,%ymm1,%ymm6
	vmulpd	%ymm6,%ymm6,%ymm6
	vmulpd	C1_4(%rip),%ymm6,%ymm6
	vaddpd	%ymm6,%ymm5,%ymm14
	/* beta3 */
	vaddpd	%ymm3,%ymm3,%ymm5
	vsubpd	%ymm5,%ymm2,%ymm5
	vaddpd	%ymm4,%ymm5,%ymm5
	vmulpd	%ymm5,%ymm5,%ymm5
	vmulpd	C13_12(%rip),%ymm5,%ymm5
	vmulpd	C3(%rip),%ymm2,%ymm6
	vmulpd	C4(%rip),%ymm3,%ymm7
	vsubpd	%ymm7,%ymm6,%ymm6
	vaddpd	%ymm4,%ymm6,%ymm6
	vmulpd	%ymm6,%ymm6,%ymm6
	vmulpd	C1_4(%rip),%ymm6,%ymm6
	vaddpd	%ymm6,%ymm5,%ymm15

	/* tau5 */
	vsubpd	%ymm15,%ymm13,%ymm12
	vandpd	ABSM(%rip),%ymm12,%ymm12
	/* r_k = 1 + tau5/(beta_k+1e-36) */
	vaddpd	EPS36(%rip),%ymm13,%ymm5
	vdivpd	%ymm5,%ymm12,%ymm13
	vaddpd	CONE(%rip),%ymm13,%ymm13
	vaddpd	EPS36(%rip),%ymm14,%ymm5
	vdivpd	%ymm5,%ymm12,%ymm14
	vaddpd	CONE(%rip),%ymm14,%ymm14
	vaddpd	EPS36(%rip),%ymm15,%ymm5
	vdivpd	%ymm5,%ymm12,%ymm15
	vaddpd	CONE(%rip),%ymm15,%ymm15

	/* P1,P2,P3 */
	vmulpd	C1_3(%rip),%ymm0,%ymm5
	vmulpd	C7_6(%rip),%ymm1,%ymm6
	vsubpd	%ymm6,%ymm5,%ymm5
	vmulpd	C11_6(%rip),%ymm2,%ymm6
	vaddpd	%ymm6,%ymm5,%ymm5
	vmulpd	C5_6(%rip),%ymm2,%ymm6
	vmulpd	C1_6(%rip),%ymm1,%ymm7
	vsubpd	%ymm7,%ymm6,%ymm6
	vmulpd	C1_3(%rip),%ymm3,%ymm7
	vaddpd	%ymm7,%ymm6,%ymm6
	vmulpd	C1_3(%rip),%ymm2,%ymm7
	vmulpd	C5_6(%rip),%ymm3,%ymm8
	vaddpd	%ymm8,%ymm7,%ymm7
	vmulpd	C1_6(%rip),%ymm4,%ymm8
	vsubpd	%ymm8,%ymm7,%ymm7
	/* q+ raw */
	vmulpd	C0_1(%rip),%ymm13,%ymm8
	vmulpd	C0_6(%rip),%ymm14,%ymm9
	vmulpd	C0_3(%rip),%ymm15,%ymm10
	vmulpd	%ymm8,%ymm5,%ymm5
	vmulpd	%ymm9,%ymm6,%ymm6
	vmulpd	%ymm10,%ymm7,%ymm7
	vaddpd	%ymm6,%ymm5,%ymm5
	vaddpd	%ymm7,%ymm5,%ymm5
	vaddpd	%ymm9,%ymm8,%ymm8
	vaddpd	%ymm10,%ymm8,%ymm8
	vdivpd	%ymm8,%ymm5,%ymm11

	/* M1,M2,M3 */
	vmulpd	C5_6(%rip),%ymm1,%ymm5
	vmulpd	C1_6(%rip),%ymm0,%ymm6
	vsubpd	%ymm6,%ymm5,%ymm5
	vmulpd	C1_3(%rip),%ymm2,%ymm6
	vaddpd	%ymm6,%ymm5,%ymm5
	vmulpd	C1_3(%rip),%ymm1,%ymm6
	vmulpd	C5_6(%rip),%ymm2,%ymm7
	vaddpd	%ymm7,%ymm6,%ymm6
	vmulpd	C1_6(%rip),%ymm3,%ymm7
	vsubpd	%ymm7,%ymm6,%ymm6
	vmulpd	C11_6(%rip),%ymm2,%ymm7
	vmulpd	C7_6(%rip),%ymm3,%ymm8
	vsubpd	%ymm8,%ymm7,%ymm7
	vmulpd	C1_3(%rip),%ymm4,%ymm8
	vaddpd	%ymm8,%ymm7,%ymm7
	/* q- raw */
	vmulpd	C0_3(%rip),%ymm13,%ymm8
	vmulpd	C0_6(%rip),%ymm14,%ymm9
	vmulpd	C0_1(%rip),%ymm15,%ymm10
	vmulpd	%ymm8,%ymm5,%ymm5
	vmulpd	%ymm9,%ymm6,%ymm6
	vmulpd	%ymm10,%ymm7,%ymm7
	vaddpd	%ymm6,%ymm5,%ymm5
	vaddpd	%ymm7,%ymm5,%ymm5
	vaddpd	%ymm9,%ymm8,%ymm8
	vaddpd	%ymm10,%ymm8,%ymm8
	vdivpd	%ymm8,%ymm5,%ymm12

	/* flattening blend */
	vbroadcastsd S_FLAT(%rsp),%ymm13
	vmovapd	CONE(%rip),%ymm14
	vsubpd	%ymm13,%ymm14,%ymm14
	vmulpd	%ymm14,%ymm2,%ymm14		/* (1-f)*q0 */
	vmulpd	%ymm13,%ymm11,%ymm11
	vaddpd	%ymm14,%ymm11,%ymm11		/* q+ */
	vmulpd	%ymm13,%ymm12,%ymm12
	vaddpd	%ymm14,%ymm12,%ymm12		/* q- */

	/* monotonicity check */
	vsubpd	%ymm2,%ymm11,%ymm5
	vsubpd	%ymm12,%ymm2,%ymm6
	vmulpd	%ymm6,%ymm5,%ymm5
	vxorpd	%ymm6,%ymm6,%ymm6
	vcmppd	$1,%ymm5,%ymm6,%ymm7		/* 0 < product */
	vblendvpd %ymm7,%ymm11,%ymm2,%ymm11
	vblendvpd %ymm7,%ymm12,%ymm2,%ymm12
	vmovupd	%ymm11,QP(%rsp,%r9,1)
	vmovupd	%ymm12,QM(%rsp,%r9,1)

	cmp	$0,%r9
	jne	.Lhalfdone
	mov	$24,%r9
	jmp	.Lhalf
.Lhalfdone:

/* --------------------------- face ------------------------------ */
	test	%rbx,%rbx
	js	.Lnext

	lea	(%rbx,%rbx,4),%rax
	lea	(%r8,%rax,8),%r11		/* &flux[5*C] */

	vmovsd	S_SDEN(%rsp),%xmm0
	vmovsd	S_SPRE(%rsp),%xmm1
	vmovsd	QPPREV+0(%rsp),%xmm2
	vmaxsd	%xmm0,%xmm2,%xmm2
	vmovsd	%xmm2,QPPREV+0(%rsp)
	vmovsd	QPPREV+32(%rsp),%xmm3
	vmaxsd	%xmm1,%xmm3,%xmm3
	vmovsd	%xmm3,QPPREV+32(%rsp)
	vmovsd	QM+0(%rsp),%xmm4
	vmaxsd	%xmm0,%xmm4,%xmm4
	vmovsd	%xmm4,QM+0(%rsp)
	vmovsd	QM+32(%rsp),%xmm5
	vmaxsd	%xmm1,%xmm5,%xmm5
	vmovsd	%xmm5,QM+32(%rsp)

	vmovsd	S_TINY(%rsp),%xmm6
	vcomisd	%xmm2,%xmm6
	ja	.Lzero
	vcomisd	%xmm3,%xmm6
	ja	.Lzero
	vcomisd	%xmm4,%xmm6
	ja	.Lzero
	vcomisd	%xmm5,%xmm6
	ja	.Lzero

	SIDE	QPPREV, ULA, FLA, S_CL
	SIDE	QM, URA, FRA, S_CR

	vmovsd	QPPREV+8(%rsp),%xmm0		/* u_L */
	vmovsd	S_CL(%rsp),%xmm1
	vmovsd	QM+8(%rsp),%xmm2		/* u_R */
	vmovsd	S_CR(%rsp),%xmm3
	vsubsd	%xmm1,%xmm0,%xmm4
	vsubsd	%xmm3,%xmm2,%xmm5
	vminsd	%xmm5,%xmm4,%xmm4		/* S_L */
	vaddsd	%xmm1,%xmm0,%xmm6
	vaddsd	%xmm3,%xmm2,%xmm7
	vmaxsd	%xmm7,%xmm6,%xmm6		/* S_R */
	vmovsd	%xmm4,S_SL(%rsp)
	vmovsd	%xmm6,S_SR(%rsp)

	test	%r15,%r15
	jz	.Lhllc
	mov	(%r14,%rbx,8),%rax
	or	8(%r14,%rbx,8),%rax
	jnz	.Lhll

.Lhllc:
	vmovsd	QPPREV+0(%rsp),%xmm8		/* rho_L */
	vmovsd	QM+0(%rsp),%xmm9		/* rho_R */
	vsubsd	%xmm0,%xmm4,%xmm10		/* N_L */
	vsubsd	%xmm2,%xmm6,%xmm11		/* N_R */
	vmovsd	%xmm10,S_NL(%rsp)
	vmovsd	%xmm11,S_NR(%rsp)
	vmulsd	%xmm9,%xmm11,%xmm12		/* rho_R N_R */
	vmulsd	%xmm8,%xmm10,%xmm13		/* rho_L N_L */
	vmulsd	%xmm2,%xmm12,%xmm14
	vmulsd	%xmm0,%xmm13,%xmm15
	vsubsd	%xmm15,%xmm14,%xmm14
	vmovsd	QPPREV+32(%rsp),%xmm1		/* p_L */
	vaddsd	%xmm1,%xmm14,%xmm14
	vsubsd	QM+32(%rsp),%xmm14,%xmm14
	vsubsd	%xmm13,%xmm12,%xmm15
	vdivsd	%xmm15,%xmm14,%xmm14		/* q* */
	vmovsd	%xmm14,S_QST(%rsp)
	vsubsd	%xmm0,%xmm14,%xmm15
	vmulsd	%xmm13,%xmm15,%xmm15
	vaddsd	%xmm1,%xmm15,%xmm15		/* p* */
	vmovsd	%xmm15,S_PST(%rsp)

	vxorpd	%xmm3,%xmm3,%xmm3
	vcomisd	%xmm3,%xmm4
	jae	.Lcpl
	vcomisd	%xmm3,%xmm14
	jae	.Lstl
	vcomisd	%xmm3,%xmm6
	jae	.Lstr
	jmp	.Lcpr

.Lhll:
	vmovsd	S_SL(%rsp),%xmm4
	vmovsd	S_SR(%rsp),%xmm6
	vxorpd	%xmm3,%xmm3,%xmm3
	vcomisd	%xmm3,%xmm4
	ja	.Lcpl
	vcomisd	%xmm3,%xmm6
	jb	.Lcpr
	vmulsd	%xmm4,%xmm6,%xmm7		/* S_R S_L */
	vsubsd	%xmm4,%xmm6,%xmm8		/* S_R-S_L */
	xor	%rax,%rax
.Lhlll:
	vmovsd	FLA(%rsp,%rax,8),%xmm9
	vmulsd	%xmm6,%xmm9,%xmm9
	vmovsd	FRA(%rsp,%rax,8),%xmm10
	vmulsd	%xmm4,%xmm10,%xmm10
	vsubsd	%xmm10,%xmm9,%xmm9
	vmovsd	URA(%rsp,%rax,8),%xmm10
	vsubsd	ULA(%rsp,%rax,8),%xmm10,%xmm10
	vmulsd	%xmm7,%xmm10,%xmm10
	vaddsd	%xmm10,%xmm9,%xmm9
	vdivsd	%xmm8,%xmm9,%xmm9
	vmovsd	%xmm9,FOUT(%rsp,%rax,8)
	inc	%rax
	cmp	$5,%rax
	jb	.Lhlll
	jmp	.Lvisc

.Lcpl:
	vmovupd	FLA(%rsp),%ymm0
	vmovupd	%ymm0,FOUT(%rsp)
	vmovsd	FLA+32(%rsp),%xmm1
	vmovsd	%xmm1,FOUT+32(%rsp)
	jmp	.Lvisc
.Lcpr:
	vmovupd	FRA(%rsp),%ymm0
	vmovupd	%ymm0,FOUT(%rsp)
	vmovsd	FRA+32(%rsp),%xmm1
	vmovsd	%xmm1,FOUT+32(%rsp)
	jmp	.Lvisc
.Lstl:
	STARSIDE QPPREV, ULA, FLA, S_NL, S_SL, USLA
	jmp	.Lvisc
.Lstr:
	STARSIDE QM, URA, FRA, S_NR, S_SR, USRA
	jmp	.Lvisc
.Lzero:
	vxorpd	%xmm0,%xmm0,%xmm0
	vmovupd	%ymm0,FOUT(%rsp)
	vmovsd	%xmm0,FOUT+32(%rsp)

/* ----------------------- artificial viscosity ------------------ */
.Lvisc:
	lea	-56(%r13),%r10
	WVEC	S_WA
	mov	%r13,%r10
	WVEC	S_WB
	vmovsd	-48(%r13),%xmm0			/* u_A */
	vsubsd	8(%r13),%xmm0,%xmm0
	vxorpd	%xmm1,%xmm1,%xmm1
	vmaxsd	%xmm1,%xmm0,%xmm0
	vmulsd	S_CVIS(%rsp),%xmm0,%xmm0	/* nu */
	xor	%rax,%rax
.Lvl:
	vmovsd	S_WA(%rsp,%rax,8),%xmm1
	vsubsd	S_WB(%rsp,%rax,8),%xmm1,%xmm1
	vmulsd	%xmm0,%xmm1,%xmm1
	vaddsd	FOUT(%rsp,%rax,8),%xmm1,%xmm1
	vmovsd	%xmm1,(%r11,%rax,8)
	inc	%rax
	cmp	$5,%rax
	jb	.Lvl

/* -------------------------- next cell -------------------------- */
.Lnext:
	vmovupd	QP(%rsp),%ymm0
	vmovupd	%ymm0,QPPREV(%rsp)
	vmovupd	QP+24(%rsp),%ymm0
	vmovupd	%ymm0,QPPREV+24(%rsp)
	add	$56,%r13
	inc	%rbx
	cmp	%r12,%rbx
	jle	.Lcell

	vzeroupper
	mov	%rbp,%rsp
	pop	%rbp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	ni_faceflux,.-ni_faceflux

/* ---------------------------------------------------------------- */
	.section .rodata
	.p2align 5
CONE:	.double 1.0, 1.0, 1.0, 1.0
	.p2align 5
CHALF:	.double 0.5, 0.5, 0.5, 0.5
	.p2align 5
C3:	.double 3.0, 3.0, 3.0, 3.0
	.p2align 5
C4:	.double 4.0, 4.0, 4.0, 4.0
	.p2align 5
C1_3:	.double 0.333333333333333333333, 0.333333333333333333333, 0.333333333333333333333, 0.333333333333333333333
	.p2align 5
C1_6:	.double 0.166666666666666666667, 0.166666666666666666667, 0.166666666666666666667, 0.166666666666666666667
	.p2align 5
C5_6:	.double 0.833333333333333333333, 0.833333333333333333333, 0.833333333333333333333, 0.833333333333333333333
	.p2align 5
C7_6:	.double 1.166666666666666666667, 1.166666666666666666667, 1.166666666666666666667, 1.166666666666666666667
	.p2align 5
C11_6:	.double 1.833333333333333333333, 1.833333333333333333333, 1.833333333333333333333, 1.833333333333333333333
	.p2align 5
C13_12:	.double 1.083333333333333333333, 1.083333333333333333333, 1.083333333333333333333, 1.083333333333333333333
	.p2align 5
C1_4:	.double 0.25, 0.25, 0.25, 0.25
	.p2align 5
C0_1:	.double 0.1, 0.1, 0.1, 0.1
	.p2align 5
C0_3:	.double 0.3, 0.3, 0.3, 0.3
	.p2align 5
C0_6:	.double 0.6, 0.6, 0.6, 0.6
	.p2align 5
EPS36:	.double 1e-36, 1e-36, 1e-36, 1e-36
	.p2align 5
ETA:	.double 1e-99, 1e-99, 1e-99, 1e-99
	.p2align 5
C085:	.double 0.85, 0.85, 0.85, 0.85
	.p2align 5
C075:	.double 0.75, 0.75, 0.75, 0.75
	.p2align 5
D010:	.double 0.09999999999999997779553950749686919152736663818359375
	.double 0.09999999999999997779553950749686919152736663818359375
	.double 0.09999999999999997779553950749686919152736663818359375
	.double 0.09999999999999997779553950749686919152736663818359375
	.p2align 5
ABSM:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
	.section .note.GNU-stack,"",@progbits
