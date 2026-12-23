/* spark_faceflux: WENO5 reconstruction + HLL/HLLC Riemann flux + artificial viscosity
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 *  rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *  xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *
 * Stack frame (offsets from %rsp after prologue, size 712):
 *     0 : curL[7]        (left  state of current cell)
 *    64 : curR[7]        (right state of current cell)
 *   128 : prevR[7]       (right state of previous cell)
 *   192 : tiny
 *   200 : smalldens
 *   208 : smallpres
 *   216 : cvisc
 *   224 : flat[c]
 *   232 : (0.85-0.75)
 *   240 : F[5]
 *   288 : UL[5]
 *   336 : UR[5]
 *   384 : FL[5]
 *   432 : FR[5]
 *   480 : (unused)   488 : (unused)
 *   496 : (unused)   504 : ps
 *   512 : cL          520 : cR
 *   528 : Us[5]
 *   672 : 13/12 broadcast (4 doubles)
 */

	.text

/* ---- small-value check: if (x>0 && x<tiny) -> zero flux ---- */
	.macro CHK off
	vmovsd	\off(%rsp), %xmm0
	vcomisd	%xmm14, %xmm0
	jbe	9f
	vcomisd	%xmm15, %xmm0
	jb	.Lzeroflux
9:
	.endm

/* ---- conserved vars / physical flux / sound speed of one side ---- */
	.macro RSTATE base, ub, fb, cs
	vmovsd	\base+0(%rsp), %xmm0		/* rho   */
	vmovsd	\base+8(%rsp), %xmm1		/* u     */
	vmovsd	\base+16(%rsp), %xmm2		/* v     */
	vmovsd	\base+24(%rsp), %xmm3		/* w     */
	vmovsd	\base+32(%rsp), %xmm4		/* p     */
	vmovsd	\base+40(%rsp), %xmm5		/* gamma */
	vmovsd	\base+48(%rsp), %xmm6		/* re    */
	vmulsd	%xmm4, %xmm5, %xmm7
	vdivsd	%xmm0, %xmm7, %xmm7
	vsqrtsd	%xmm7, %xmm7, %xmm7
	vmovsd	%xmm7, \cs(%rsp)
	vmulsd	%xmm1, %xmm1, %xmm8
	vmulsd	%xmm2, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8		/* u^2+v^2+w^2 */
	vmulsd	.LChalf(%rip), %xmm0, %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm6, %xmm9, %xmm9		/* E */
	vmovsd	%xmm0, \ub+0(%rsp)
	vmulsd	%xmm1, %xmm0, %xmm10		/* rho*u */
	vmovsd	%xmm10, \ub+8(%rsp)
	vmulsd	%xmm2, %xmm0, %xmm11
	vmovsd	%xmm11, \ub+16(%rsp)
	vmulsd	%xmm3, %xmm0, %xmm12
	vmovsd	%xmm12, \ub+24(%rsp)
	vmovsd	%xmm9, \ub+32(%rsp)
	vmovsd	%xmm10, \fb+0(%rsp)
	vmulsd	%xmm1, %xmm10, %xmm13
	vaddsd	%xmm4, %xmm13, %xmm13
	vmovsd	%xmm13, \fb+8(%rsp)
	vmulsd	%xmm2, %xmm10, %xmm13
	vmovsd	%xmm13, \fb+16(%rsp)
	vmulsd	%xmm3, %xmm10, %xmm13
	vmovsd	%xmm13, \fb+24(%rsp)
	vaddsd	%xmm4, %xmm9, %xmm13
	vmulsd	%xmm1, %xmm13, %xmm13
	vmovsd	%xmm13, \fb+32(%rsp)
	.endm

/* ---- WENO5 reconstruction of 4 variables at a time ----
 *  o0..o4 : byte offsets (relative to %r10) of s0..s4
 *  sr, sl : stack offsets where the right / left states are stored
 */
	.macro WENO o0, o1, o2, o3, o4, sr, sl
	vmovupd	\o0(%r10), %ymm0
	vmovupd	\o1(%r10), %ymm1
	vmovupd	\o2(%r10), %ymm2
	vmovupd	\o3(%r10), %ymm3
	vmovupd	\o4(%r10), %ymm4
	/* b1 */
	vaddpd	%ymm1, %ymm1, %ymm8
	vsubpd	%ymm8, %ymm0, %ymm8
	vaddpd	%ymm2, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	672(%rsp), %ymm8, %ymm8
	vmulpd	.LC4v(%rip), %ymm1, %ymm9
	vsubpd	%ymm9, %ymm0, %ymm9
	vmulpd	.LC3v(%rip), %ymm2, %ymm10
	vaddpd	%ymm10, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	.LCqtr(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm5
	/* b2 */
	vaddpd	%ymm2, %ymm2, %ymm8
	vsubpd	%ymm8, %ymm1, %ymm8
	vaddpd	%ymm3, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	672(%rsp), %ymm8, %ymm8
	vsubpd	%ymm3, %ymm1, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	.LCqtr(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm6
	/* b3 */
	vaddpd	%ymm3, %ymm3, %ymm8
	vsubpd	%ymm8, %ymm2, %ymm8
	vaddpd	%ymm4, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	672(%rsp), %ymm8, %ymm8
	vmulpd	.LC3v(%rip), %ymm2, %ymm9
	vmulpd	.LC4v(%rip), %ymm3, %ymm10
	vsubpd	%ymm10, %ymm9, %ymm9
	vaddpd	%ymm4, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	.LCqtr(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm7
	/* tau, c1, c2, c3 */
	vsubpd	%ymm7, %ymm5, %ymm8
	vandpd	.LCabs(%rip), %ymm8, %ymm8
	vaddpd	.LCeps(%rip), %ymm5, %ymm9
	vdivpd	%ymm9, %ymm8, %ymm9
	vaddpd	.LCone(%rip), %ymm9, %ymm5
	vaddpd	.LCeps(%rip), %ymm6, %ymm9
	vdivpd	%ymm9, %ymm8, %ymm9
	vaddpd	.LCone(%rip), %ymm9, %ymm6
	vaddpd	.LCeps(%rip), %ymm7, %ymm9
	vdivpd	%ymm9, %ymm8, %ymm9
	vaddpd	.LCone(%rip), %ymm9, %ymm7
	/* right state */
	vmulpd	.LCd01(%rip), %ymm5, %ymm8
	vmulpd	.LCd06(%rip), %ymm6, %ymm9
	vmulpd	.LCd03(%rip), %ymm7, %ymm10
	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11
	vdivpd	%ymm11, %ymm8, %ymm8
	vdivpd	%ymm11, %ymm9, %ymm9
	vdivpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm0, %ymm0, %ymm11
	vmulpd	.LC7v(%rip), %ymm1, %ymm12
	vsubpd	%ymm12, %ymm11, %ymm11
	vmulpd	.LC11v(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm8, %ymm11, %ymm11
	vdivpd	.LC6v(%rip), %ymm11, %ymm14
	vmulpd	.LC5v(%rip), %ymm2, %ymm11
	vsubpd	%ymm1, %ymm11, %ymm11
	vaddpd	%ymm3, %ymm3, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm9, %ymm11, %ymm11
	vdivpd	.LC6v(%rip), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm14, %ymm14
	vaddpd	%ymm2, %ymm2, %ymm11
	vmulpd	.LC5v(%rip), %ymm3, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vsubpd	%ymm4, %ymm11, %ymm11
	vmulpd	%ymm10, %ymm11, %ymm11
	vdivpd	.LC6v(%rip), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm14, %ymm14
	/* left state */
	vmulpd	.LCd03(%rip), %ymm5, %ymm8
	vmulpd	.LCd06(%rip), %ymm6, %ymm9
	vmulpd	.LCd01(%rip), %ymm7, %ymm10
	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11
	vdivpd	%ymm11, %ymm8, %ymm8
	vdivpd	%ymm11, %ymm9, %ymm9
	vdivpd	%ymm11, %ymm10, %ymm10
	vmulpd	.LC5v(%rip), %ymm1, %ymm11
	vsubpd	%ymm0, %ymm11, %ymm11
	vaddpd	%ymm2, %ymm2, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm8, %ymm11, %ymm11
	vdivpd	.LC6v(%rip), %ymm11, %ymm15
	vaddpd	%ymm1, %ymm1, %ymm11
	vmulpd	.LC5v(%rip), %ymm2, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vsubpd	%ymm3, %ymm11, %ymm11
	vmulpd	%ymm9, %ymm11, %ymm11
	vdivpd	.LC6v(%rip), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm15, %ymm15
	vmulpd	.LC11v(%rip), %ymm2, %ymm11
	vmulpd	.LC7v(%rip), %ymm3, %ymm12
	vsubpd	%ymm12, %ymm11, %ymm11
	vaddpd	%ymm4, %ymm4, %ymm12
	vaddpd	%ymm12, %ymm11, %ymm11
	vmulpd	%ymm10, %ymm11, %ymm11
	vdivpd	.LC6v(%rip), %ymm11, %ymm11
	vaddpd	%ymm11, %ymm15, %ymm15
	/* flattening */
	vbroadcastsd 224(%rsp), %ymm13
	vmovapd	.LCone(%rip), %ymm11
	vsubpd	%ymm13, %ymm11, %ymm12
	vmulpd	%ymm2, %ymm12, %ymm12
	vmulpd	%ymm13, %ymm14, %ymm14
	vaddpd	%ymm12, %ymm14, %ymm14
	vmulpd	%ymm13, %ymm15, %ymm15
	vaddpd	%ymm12, %ymm15, %ymm15
	/* monotonicity */
	vsubpd	%ymm2, %ymm14, %ymm8
	vsubpd	%ymm15, %ymm2, %ymm9
	vmulpd	%ymm9, %ymm8, %ymm8
	vxorpd	%ymm10, %ymm10, %ymm10
	vcmppd	$2, %ymm10, %ymm8, %ymm8
	vblendvpd %ymm8, %ymm2, %ymm14, %ymm14
	vblendvpd %ymm8, %ymm2, %ymm15, %ymm15
	vmovupd	%ymm14, \sr(%rsp)
	vmovupd	%ymm15, \sl(%rsp)
	.endm

	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$712, %rsp

	vmovsd	%xmm0, 192(%rsp)		/* tiny      */
	vmovsd	%xmm1, 200(%rsp)		/* smalldens */
	vmovsd	%xmm2, 208(%rsp)		/* smallpres */
	vmovsd	%xmm3, 216(%rsp)		/* cvisc     */

	vmovsd	.LC085(%rip), %xmm4
	vsubsd	.LC075(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, 232(%rsp)		/* 0.85-0.75 */

	vmovsd	.LC13(%rip), %xmm4
	vdivsd	.LC12(%rip), %xmm4, %xmm4
	vbroadcastsd %xmm4, %ymm4
	vmovupd	%ymm4, 672(%rsp)		/* 13/12 */

	mov	$-1, %r9			/* c = -1 */
	lea	168(%rsi), %r10			/* &q[cell c] */

/* ================= cell loop: c = -1 .. n ================= */
.Lcell:
	/* ---------- flattening coefficient ---------- */
	vmovsd	.LCone(%rip), %xmm7		/* m = 1 */
	lea	-56(%r10), %r11			/* j = c-1 */
	mov	$3, %eax
.Lflat:
	vmovsd	88(%r11), %xmm0			/* p[j+1] */
	vsubsd	-24(%r11), %xmm0, %xmm0		/* -p[j-1] */
	vandpd	.LCabs(%rip), %xmm0, %xmm0	/* d1 */
	vmovsd	144(%r11), %xmm1		/* p[j+2] */
	vsubsd	-80(%r11), %xmm1, %xmm1		/* -p[j-2] */
	vandpd	.LCabs(%rip), %xmm1, %xmm1	/* d2 */
	vmaxsd	.LCtiny99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* beta */
	vmovsd	40(%r11), %xmm3			/* gamma[j] */
	vmulsd	32(%r11), %xmm3, %xmm3		/* *p[j] */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.LC085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	232(%rsp), %xmm4, %xmm4
	vminsd	.LCone(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4		/* g */
	vmovsd	64(%r11), %xmm6			/* u[j+1] */
	vmovsd	-48(%r11), %xmm8		/* u[j-1] */
	vcomisd	%xmm8, %xmm6
	jnb	.Lflatelse
	vmovsd	.LC075(%rip), %xmm5
	vsubsd	%xmm3, %xmm5, %xmm5
	vdivsd	.LChalf(%rip), %xmm5, %xmm5
	vminsd	.LCone(%rip), %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4
	jmp	.Lflathave
.Lflatelse:
	vmovsd	.LCone(%rip), %xmm4
.Lflathave:
	vminsd	%xmm4, %xmm7, %xmm7
	add	$56, %r11
	dec	%eax
	jnz	.Lflat
	vmovsd	%xmm7, 224(%rsp)

	/* ---------- face states of this cell ---------- */
	WENO	-112, -56, 0, 56, 112, 64, 0
	WENO	-88, -32, 24, 80, 136, 88, 24

	vmovsd	200(%rsp), %xmm0		/* smalldens */
	vmovsd	0(%rsp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 0(%rsp)
	vmovsd	64(%rsp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 64(%rsp)
	vmovsd	208(%rsp), %xmm0		/* smallpres */
	vmovsd	32(%rsp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 32(%rsp)
	vmovsd	96(%rsp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 96(%rsp)

	test	%r9, %r9
	js	.Lnoflux

/* ================= Riemann flux for face f = c ================= */
	lea	(%r9,%r9,4), %rax
	lea	(%r8,%rax,8), %rbx		/* &flux[5*f] */

	vxorpd	%xmm14, %xmm14, %xmm14
	vmovsd	192(%rsp), %xmm15
	CHK	128				/* rho_L */
	CHK	160				/* p_L   */
	CHK	0				/* rho_R */
	CHK	32				/* p_R   */

	RSTATE	128, 288, 384, 512		/* left  side */
	RSTATE	0, 336, 432, 520		/* right side */

	vxorpd	%xmm14, %xmm14, %xmm14
	vmovsd	136(%rsp), %xmm0
	vsubsd	512(%rsp), %xmm0, %xmm0
	vmovsd	8(%rsp), %xmm1
	vsubsd	520(%rsp), %xmm1, %xmm1
	vminsd	%xmm1, %xmm0, %xmm2		/* SL */
	vmovsd	136(%rsp), %xmm0
	vaddsd	512(%rsp), %xmm0, %xmm0
	vmovsd	8(%rsp), %xmm1
	vaddsd	520(%rsp), %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm3		/* SR */

	test	%rcx, %rcx
	jz	.Lgod
	mov	(%rdx,%r9,8), %rax		/* shock of cell f-1 */
	or	8(%rdx,%r9,8), %rax		/* shock of cell f   */
	jz	.Lgod

	/* ---- HLL ---- */
	vcomisd	%xmm14, %xmm2
	ja	.LcpFL
	vcomisd	%xmm14, %xmm3
	jb	.LcpFR
	vsubsd	%xmm2, %xmm3, %xmm4		/* SR-SL */
	vmulsd	%xmm2, %xmm3, %xmm5		/* SR*SL */
	xor	%rax, %rax
.Lhlll:
	vmovsd	384(%rsp,%rax,8), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vmovsd	432(%rsp,%rax,8), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm6
	vmovsd	336(%rsp,%rax,8), %xmm7
	vsubsd	288(%rsp,%rax,8), %xmm7, %xmm7
	vmulsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vdivsd	%xmm4, %xmm6, %xmm6
	vmovsd	%xmm6, 240(%rsp,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jb	.Lhlll
	jmp	.Lvisc

.LcpFL:
	vmovupd	384(%rsp), %ymm0
	vmovupd	%ymm0, 240(%rsp)
	vmovsd	416(%rsp), %xmm1
	vmovsd	%xmm1, 272(%rsp)
	jmp	.Lvisc
.LcpFR:
	vmovupd	432(%rsp), %ymm0
	vmovupd	%ymm0, 240(%rsp)
	vmovsd	464(%rsp), %xmm1
	vmovsd	%xmm1, 272(%rsp)
	jmp	.Lvisc

	/* ---- HLLC ---- */
.Lgod:
	vcomisd	%xmm14, %xmm2
	jae	.LcpFL
	vsubsd	8(%rsp), %xmm3, %xmm8		/* SR-u_R */
	vsubsd	136(%rsp), %xmm2, %xmm9		/* SL-u_L */
	vmovsd	0(%rsp), %xmm6
	vmulsd	8(%rsp), %xmm6, %xmm6
	vmulsd	%xmm8, %xmm6, %xmm6
	vmovsd	128(%rsp), %xmm7
	vmulsd	136(%rsp), %xmm7, %xmm7
	vmulsd	%xmm9, %xmm7, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm6
	vaddsd	160(%rsp), %xmm6, %xmm6
	vsubsd	32(%rsp), %xmm6, %xmm6
	vmovsd	0(%rsp), %xmm10
	vmulsd	%xmm8, %xmm10, %xmm10
	vmovsd	128(%rsp), %xmm11
	vmulsd	%xmm9, %xmm11, %xmm11
	vsubsd	%xmm11, %xmm10, %xmm10
	vdivsd	%xmm10, %xmm6, %xmm6		/* qs */
	vmovsd	128(%rsp), %xmm7
	vmulsd	%xmm9, %xmm7, %xmm7
	vsubsd	136(%rsp), %xmm6, %xmm12
	vmulsd	%xmm12, %xmm7, %xmm7
	vaddsd	160(%rsp), %xmm7, %xmm7
	vmovsd	%xmm7, 504(%rsp)		/* ps */
	vcomisd	%xmm14, %xmm6
	jae	.LuseL
	vcomisd	%xmm14, %xmm3
	jae	.LuseR
	jmp	.LcpFR
.LuseL:
	mov	$128, %r11
	mov	$288, %r12
	mov	$384, %r13
	vmovapd	%xmm2, %xmm13
	jmp	.Lhllc
.LuseR:
	xor	%r11, %r11
	mov	$336, %r12
	mov	$432, %r13
	vmovapd	%xmm3, %xmm13
.Lhllc:
	lea	(%rsp,%r12,1), %r14
	lea	(%rsp,%r13,1), %r15
	vsubsd	%xmm6, %xmm13, %xmm4		/* d = S-qs */
	vmovsd	(%rsp,%r11,1), %xmm8		/* rho_K */
	vsubsd	8(%rsp,%r11,1), %xmm13, %xmm9	/* S-u_K */
	vmulsd	%xmm9, %xmm8, %xmm10
	vdivsd	%xmm4, %xmm10, %xmm10
	vmovsd	%xmm10, 528(%rsp)
	vmulsd	%xmm6, %xmm10, %xmm11
	vmovsd	%xmm11, 536(%rsp)
	vmovsd	(%rsp,%r11,1), %xmm11
	vmulsd	16(%rsp,%r11,1), %xmm11, %xmm11
	vmulsd	%xmm9, %xmm11, %xmm11
	vdivsd	%xmm4, %xmm11, %xmm11
	vmovsd	%xmm11, 544(%rsp)
	vmovsd	(%rsp,%r11,1), %xmm11
	vmulsd	24(%rsp,%r11,1), %xmm11, %xmm11
	vmulsd	%xmm9, %xmm11, %xmm11
	vdivsd	%xmm4, %xmm11, %xmm11
	vmovsd	%xmm11, 552(%rsp)
	vmovsd	32(%r14), %xmm11		/* E_K */
	vmulsd	%xmm9, %xmm11, %xmm11
	vdivsd	%xmm4, %xmm11, %xmm11
	vmovsd	504(%rsp), %xmm12
	vmulsd	%xmm6, %xmm12, %xmm12		/* ps*qs */
	vmovsd	32(%rsp,%r11,1), %xmm15
	vmulsd	8(%rsp,%r11,1), %xmm15, %xmm15	/* p_K*u_K */
	vsubsd	%xmm15, %xmm12, %xmm12
	vdivsd	%xmm4, %xmm12, %xmm12
	vaddsd	%xmm12, %xmm11, %xmm11
	vmovsd	%xmm11, 560(%rsp)
	xor	%rax, %rax
.Lhllcl:
	vmovsd	528(%rsp,%rax,8), %xmm8
	vsubsd	(%r14,%rax,8), %xmm8, %xmm8
	vmulsd	%xmm13, %xmm8, %xmm8
	vaddsd	(%r15,%rax,8), %xmm8, %xmm8
	vmovsd	%xmm8, 240(%rsp,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jb	.Lhllcl
	jmp	.Lvisc

.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovupd	%ymm0, 240(%rsp)
	vmovsd	%xmm0, 272(%rsp)

/* ================= artificial viscosity + store ================= */
.Lvisc:
	vmovsd	8(%r10), %xmm0			/* u_B */
	vsubsd	-48(%r10), %xmm0, %xmm0		/* u_B-u_A */
	vxorpd	%xmm1, %xmm1, %xmm1
	vsubsd	%xmm0, %xmm1, %xmm0
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	216(%rsp), %xmm0, %xmm0		/* nu */

	vmovsd	-56(%r10), %xmm2
	vsubsd	(%r10), %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	240(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx)

	vmovsd	-56(%r10), %xmm2
	vmulsd	-48(%r10), %xmm2, %xmm2
	vmovsd	(%r10), %xmm3
	vmulsd	8(%r10), %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	248(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, 8(%rbx)

	vmovsd	-56(%r10), %xmm2
	vmulsd	-40(%r10), %xmm2, %xmm2
	vmovsd	(%r10), %xmm3
	vmulsd	16(%r10), %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	256(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, 16(%rbx)

	vmovsd	-56(%r10), %xmm2
	vmulsd	-32(%r10), %xmm2, %xmm2
	vmovsd	(%r10), %xmm3
	vmulsd	24(%r10), %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	264(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, 24(%rbx)

	/* energy component */
	vmovsd	-48(%r10), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vmovsd	-40(%r10), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	-32(%r10), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	-56(%r10), %xmm3
	vmulsd	.LChalf(%rip), %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	-8(%r10), %xmm3, %xmm3		/* C_A[4] */
	vmovsd	8(%r10), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vmovsd	16(%r10), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	24(%r10), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r10), %xmm5
	vmulsd	.LChalf(%rip), %xmm5, %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	48(%r10), %xmm5, %xmm5		/* C_B[4] */
	vsubsd	%xmm5, %xmm3, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	272(%rsp), %xmm3, %xmm3
	vmovsd	%xmm3, 32(%rbx)

.Lnoflux:
	/* prevR <- curR */
	vmovupd	64(%rsp), %ymm0
	vmovupd	88(%rsp), %ymm1
	vmovupd	%ymm0, 128(%rsp)
	vmovupd	%ymm1, 152(%rsp)

	inc	%r9
	add	$56, %r10
	cmp	%rdi, %r9
	jle	.Lcell

	vzeroupper
	add	$712, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section .rodata
	.align	32
.LCone:
	.double	1.0, 1.0, 1.0, 1.0
.LCabs:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.LCqtr:
	.double	0.25, 0.25, 0.25, 0.25
.LC3v:
	.double	3.0, 3.0, 3.0, 3.0
.LC4v:
	.double	4.0, 4.0, 4.0, 4.0
.LC5v:
	.double	5.0, 5.0, 5.0, 5.0
.LC6v:
	.double	6.0, 6.0, 6.0, 6.0
.LC7v:
	.double	7.0, 7.0, 7.0, 7.0
.LC11v:
	.double	11.0, 11.0, 11.0, 11.0
.LCeps:
	.double	1e-36, 1e-36, 1e-36, 1e-36
.LCd01:
	.double	0.1, 0.1, 0.1, 0.1
.LCd06:
	.double	0.6, 0.6, 0.6, 0.6
.LCd03:
	.double	0.3, 0.3, 0.3, 0.3
.LChalf:
	.double	0.5
.LC085:
	.double	0.85
.LC075:
	.double	0.75
.LCtiny99:
	.double	1e-99
.LC13:
	.double	13.0
.LC12:
	.double	12.0
	.section	.note.GNU-stack,"",@progbits
