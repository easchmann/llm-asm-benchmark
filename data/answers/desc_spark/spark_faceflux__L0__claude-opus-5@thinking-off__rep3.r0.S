/* spark_faceflux: x86-64 (AVX/AVX2, no AVX-512) implementation
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Integer args:  rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux(stack actually)
 * Actually: n=rdi, q=rsi, shock=rdx, hybrid=rcx, flux=8(%rsp) [first stack arg]
 * Double args:   xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---- stack frame layout (relative to %rbp) ----
 *  -8   : saved n
 *  -16  : q
 *  -24  : shock
 *  -32  : hybrid
 *  -40  : flux
 *  -48  : tiny
 *  -56  : smalldens
 *  -64  : smallpres
 *  -72  : cvisc
 *  -80  : loop counter c
 *  -144 : prevp[7]   (56 bytes, use 64)
 *  -208 : qm[7]
 *  -272 : qp[7]
 *  -336 : UL[5]  (40 -> 64)
 *  -400 : UR[5]
 *  -464 : FL[5]
 *  -528 : FR[5]
 *  -592 : US[5]
 *  -656 : scratch / saved values in riemann
 *  frame size 768
 */

#define OFF_N        -8
#define OFF_Q        -16
#define OFF_SHOCK    -24
#define OFF_HYBRID   -32
#define OFF_FLUX     -40
#define OFF_TINY     -48
#define OFF_SDENS    -56
#define OFF_SPRES    -64
#define OFF_CVISC    -72
#define OFF_C        -80
#define OFF_PREVP    -144
#define OFF_QM       -208
#define OFF_QP       -272
#define OFF_UL       -336
#define OFF_UR       -400
#define OFF_FL       -464
#define OFF_FR       -528
#define OFF_US       -592
#define OFF_S0       -600
#define OFF_S1       -608
#define OFF_S2       -616
#define OFF_S3       -624
#define OFF_S4       -632
#define OFF_F        -640
#define OFF_B1       -648
#define OFF_B2       -656
#define OFF_B3       -664
#define OFF_RI       -672
#define OFF_V        -680
#define OFF_HLL      -688
#define OFF_FOUT     -696
#define OFF_SL       -704
#define OFF_SR       -712
#define OFF_QS       -720
#define OFF_PS       -728
#define OFF_NL       -736
#define OFF_DL       -744
#define OFF_NR       -752
#define OFF_DR       -760
#define OFF_TMP0     -768
#define OFF_TMP1     -776
#define OFF_LPTR     -784
#define OFF_RPTR     -792

spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$896, %rsp

	movq	%rdi, OFF_N(%rbp)
	movq	%rsi, OFF_Q(%rbp)
	movq	%rdx, OFF_SHOCK(%rbp)
	movq	%rcx, OFF_HYBRID(%rbp)
	movq	16(%rbp), %rax		/* flux (first stack arg: 16(%rbp)) */
	movq	%rax, OFF_FLUX(%rbp)
	vmovsd	%xmm0, OFF_TINY(%rbp)
	vmovsd	%xmm1, OFF_SDENS(%rbp)
	vmovsd	%xmm2, OFF_SPRES(%rbp)
	vmovsd	%xmm3, OFF_CVISC(%rbp)

	/* zero prevp (not strictly needed; C has it as global zero-init,
	   but first use is at c==0 where prevp was set at c==-1) */
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, OFF_PREVP+0(%rbp)
	vmovsd	%xmm0, OFF_PREVP+8(%rbp)
	vmovsd	%xmm0, OFF_PREVP+16(%rbp)
	vmovsd	%xmm0, OFF_PREVP+24(%rbp)
	vmovsd	%xmm0, OFF_PREVP+32(%rbp)
	vmovsd	%xmm0, OFF_PREVP+40(%rbp)
	vmovsd	%xmm0, OFF_PREVP+48(%rbp)

	/* c = -1 */
	movq	$-1, OFF_C(%rbp)

.Lmain_loop:
	movq	OFF_C(%rbp), %rax
	cmpq	OFF_N(%rbp), %rax
	jg	.Lmain_done

/* =====================================================================
 * f = flattening(q, c)
 * ===================================================================*/
	/* base pointer for cell index i: q + 7*8*(i+4) = q + 56*i + 224 */
	movq	OFF_C(%rbp), %rax
	imulq	$56, %rax, %rax
	addq	OFF_Q(%rbp), %rax
	addq	$224, %rax
	movq	%rax, %rbx		/* rbx = &Q(c,0) */

	/* m = 1.0 */
	vmovsd	.LC_one(%rip), %xmm15	/* m */

	/* ii runs c-1, c, c+1 ; pointer p = rbx - 56 ... rbx + 56 */
	leaq	-56(%rbx), %r12
	movl	$3, %r13d

.Lflat_loop:
	/* dp  = Q(ii+1,PRES) - Q(ii-1,PRES)  : PRES offset = 4*8 = 32 */
	vmovsd	56+32(%r12), %xmm0
	vsubsd	-56+32(%r12), %xmm0, %xmm0	/* dp */
	/* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
	vmovsd	112+32(%r12), %xmm1
	vsubsd	-112+32(%r12), %xmm1, %xmm1	/* dp2 */

	/* ad = |dp|, ad2 = |dp2| */
	vandpd	.LC_absmask(%rip), %xmm0, %xmm0	/* ad */
	vandpd	.LC_absmask(%rip), %xmm1, %xmm1	/* ad2 */

	/* den = max(ad2, 1e-99) : ad2 > 1e-99 ? ad2 : 1e-99 */
	vmovsd	.LC_1em99(%rip), %xmm2
	vcmpsd	$0x1e, %xmm2, %xmm1, %xmm3	/* mask = ad2 > 1e-99 (ordered GT) */
	vblendvpd %xmm3, %xmm1, %xmm2, %xmm2	/* den */
	vdivsd	%xmm2, %xmm0, %xmm4		/* beta = ad/den */

	/* z = ad / (Q(ii,GAMC)*Q(ii,PRES)) ; GAMC offset=40, PRES=32 */
	vmovsd	40(%r12), %xmm5
	vmulsd	32(%r12), %xmm5, %xmm5
	vdivsd	%xmm5, %xmm0, %xmm5		/* z */

	/* f = (0.85 - beta)/(0.85-0.75) = (0.85-beta)*10 */
	vmovsd	.LC_p85(%rip), %xmm6
	vsubsd	%xmm4, %xmm6, %xmm6
	vmulsd	.LC_ten(%rip), %xmm6, %xmm6	/* f */
	/* f = min(f,1.0) : f < 1.0 ? f : 1.0 */
	vmovsd	.LC_one(%rip), %xmm7
	vcmpsd	$0x11, %xmm7, %xmm6, %xmm8	/* f < 1.0 (ordered LT) */
	vblendvpd %xmm8, %xmm6, %xmm7, %xmm6
	/* f = max(f,0.0) : f > 0.0 ? f : 0.0 */
	vxorpd	%xmm7, %xmm7, %xmm7
	vcmpsd	$0x1e, %xmm7, %xmm6, %xmm8	/* f > 0.0 */
	vblendvpd %xmm8, %xmm6, %xmm7, %xmm6

	/* if (Q(ii+1,VELX) < Q(ii-1,VELX)) ... else f = 1.0 ; VELX offset=8 */
	vmovsd	56+8(%r12), %xmm9
	vmovsd	-56+8(%r12), %xmm10
	vcmpsd	$0x11, %xmm10, %xmm9, %xmm11	/* ordered LT */
	vmovq	%xmm11, %rax
	testq	%rax, %rax
	jz	.Lflat_else

	/* fz = (0.75 - z)/(0.75-0.25) = (0.75-z)*2 */
	vmovsd	.LC_p75(%rip), %xmm12
	vsubsd	%xmm5, %xmm12, %xmm12
	vaddsd	%xmm12, %xmm12, %xmm12		/* fz = *2 */
	/* fz = min(fz,1.0) */
	vmovsd	.LC_one(%rip), %xmm7
	vcmpsd	$0x11, %xmm7, %xmm12, %xmm8
	vblendvpd %xmm8, %xmm12, %xmm7, %xmm12
	/* f = f > fz ? f : fz */
	vcmpsd	$0x1e, %xmm12, %xmm6, %xmm8
	vblendvpd %xmm8, %xmm6, %xmm12, %xmm6
	jmp	.Lflat_have_f

.Lflat_else:
	vmovsd	.LC_one(%rip), %xmm6

.Lflat_have_f:
	/* m = m < f ? m : f */
	vcmpsd	$0x11, %xmm6, %xmm15, %xmm8
	vblendvpd %xmm8, %xmm15, %xmm6, %xmm15

	addq	$56, %r12
	decl	%r13d
	jnz	.Lflat_loop

	vmovsd	%xmm15, OFF_F(%rbp)

/* =====================================================================
 * reconstruct(q, c, f, smalldens, smallpres, qm, qp)
 *   rbx = &Q(c,0)
 * ===================================================================*/
	xorl	%r13d, %r13d		/* v = 0 */
.Lrec_loop:
	movq	%r13, %rax
	shlq	$3, %rax
	leaq	(%rbx,%rax), %r12	/* &Q(c,v) */

	vmovsd	-112(%r12), %xmm0	/* s0 = Q(c-2,v) */
	vmovsd	-56(%r12), %xmm1	/* s1 */
	vmovsd	(%r12), %xmm2		/* s2 */
	vmovsd	56(%r12), %xmm3		/* s3 */
	vmovsd	112(%r12), %xmm4	/* s4 */

	vmovsd	%xmm0, OFF_S0(%rbp)
	vmovsd	%xmm1, OFF_S1(%rbp)
	vmovsd	%xmm2, OFF_S2(%rbp)
	vmovsd	%xmm3, OFF_S3(%rbp)
	vmovsd	%xmm4, OFF_S4(%rbp)

	/* b1: t = s0 - 2*s1 + s2 ; u = s0 - 4*s1 + 3*s2 */
	vmovsd	.LC_two(%rip), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm6	/* 2*s1 */
	vsubsd	%xmm6, %xmm0, %xmm6	/* s0-2s1 */
	vaddsd	%xmm2, %xmm6, %xmm6	/* t */
	vmovsd	.LC_four(%rip), %xmm7
	vmulsd	%xmm1, %xmm7, %xmm8	/* 4*s1 */
	vsubsd	%xmm8, %xmm0, %xmm8
	vmovsd	.LC_three(%rip), %xmm9
	vmulsd	%xmm2, %xmm9, %xmm10
	vaddsd	%xmm10, %xmm8, %xmm8	/* u */
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC_13d12(%rip), %xmm6, %xmm6
	vmulsd	.LC_quarter(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm11	/* b1 */

	/* b2: t = s1 - 2*s2 + s3 ; u = s1 - s3 */
	vmovsd	.LC_two(%rip), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm6
	vsubsd	%xmm6, %xmm1, %xmm6
	vaddsd	%xmm3, %xmm6, %xmm6	/* t */
	vsubsd	%xmm3, %xmm1, %xmm8	/* u */
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC_13d12(%rip), %xmm6, %xmm6
	vmulsd	.LC_quarter(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm12	/* b2 */

	/* b3: t = s2 - 2*s3 + s4 ; u = 3*s2 - 4*s3 + s4 */
	vmovsd	.LC_two(%rip), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm6
	vsubsd	%xmm6, %xmm2, %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6	/* t */
	vmovsd	.LC_three(%rip), %xmm9
	vmulsd	%xmm2, %xmm9, %xmm8	/* 3*s2 */
	vmovsd	.LC_four(%rip), %xmm7
	vmulsd	%xmm3, %xmm7, %xmm10	/* 4*s3 */
	vsubsd	%xmm10, %xmm8, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8	/* u */
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC_13d12(%rip), %xmm6, %xmm6
	vmulsd	.LC_quarter(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm13	/* b3 */

	/* tau = |b1 - b3| */
	vsubsd	%xmm13, %xmm11, %xmm14
	vandpd	.LC_absmask(%rip), %xmm14, %xmm14	/* tau */

	/* b1 = 1 + tau/(b1+1e-36) etc. */
	vmovsd	.LC_1em36(%rip), %xmm5
	vmovsd	.LC_one(%rip), %xmm7

	vaddsd	%xmm5, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm14, %xmm11
	vaddsd	%xmm7, %xmm11, %xmm11		/* b1' */

	vaddsd	%xmm5, %xmm12, %xmm12
	vdivsd	%xmm12, %xmm14, %xmm12
	vaddsd	%xmm7, %xmm12, %xmm12		/* b2' */

	vaddsd	%xmm5, %xmm13, %xmm13
	vdivsd	%xmm13, %xmm14, %xmm13
	vaddsd	%xmm7, %xmm13, %xmm13		/* b3' */

	vmovsd	%xmm11, OFF_B1(%rbp)
	vmovsd	%xmm12, OFF_B2(%rbp)
	vmovsd	%xmm13, OFF_B3(%rbp)

	/* ---------- up ---------- */
	/* a1 = 0.1*b1 ; a2 = 0.6*b2 ; a3 = 0.3*b3 */
	vmulsd	.LC_p1(%rip), %xmm11, %xmm6	/* a1 */
	vmulsd	.LC_p6(%rip), %xmm12, %xmm8	/* a2 */
	vmulsd	.LC_p3(%rip), %xmm13, %xmm9	/* a3 */
	vaddsd	%xmm8, %xmm6, %xmm10
	vaddsd	%xmm9, %xmm10, %xmm10
	vmovsd	.LC_one(%rip), %xmm7
	vdivsd	%xmm10, %xmm7, %xmm10		/* inv */

	/* p1 = 2/6*s0 - 7/6*s1 + 11/6*s2 */
	vmulsd	.LC_2d6(%rip), %xmm0, %xmm5
	vmovsd	.LC_m7d6(%rip), %xmm7
	vmulsd	%xmm1, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	vmovsd	.LC_11d6(%rip), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5		/* p1 */
	/* p2 = -1/6*s1 + 5/6*s2 + 2/6*s3 */
	vmovsd	.LC_m1d6(%rip), %xmm7
	vmulsd	%xmm1, %xmm7, %xmm15
	vmovsd	.LC_5d6(%rip), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm15, %xmm15
	vmovsd	.LC_2d6(%rip), %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm15, %xmm15		/* p2 */
	/* p3 = 2/6*s2 + 5/6*s3 - 1/6*s4 */
	vmovsd	.LC_2d6(%rip), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm14
	vmovsd	.LC_5d6(%rip), %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm14, %xmm14
	vmovsd	.LC_m1d6(%rip), %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm14, %xmm14		/* p3 */

	/* up = inv*a1*p1 + inv*a2*p2 + inv*a3*p3 */
	vmulsd	%xmm10, %xmm6, %xmm7		/* inv*a1 */
	vmulsd	%xmm5, %xmm7, %xmm7
	vmulsd	%xmm10, %xmm8, %xmm5		/* inv*a2 */
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm7, %xmm7
	vmulsd	%xmm10, %xmm9, %xmm5		/* inv*a3 */
	vmulsd	%xmm14, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm7, %xmm7		/* up */

	/* up = f*up + (1-f)*s2 */
	vmovsd	OFF_F(%rbp), %xmm5
	vmulsd	%xmm5, %xmm7, %xmm7
	vmovsd	.LC_one(%rip), %xmm15
	vsubsd	%xmm5, %xmm15, %xmm15		/* 1-f */
	vmulsd	%xmm2, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm7, %xmm7		/* up */
	vmovsd	%xmm7, OFF_TMP0(%rbp)		/* save up */

	/* ---------- um ---------- */
	vmovsd	OFF_B1(%rbp), %xmm11
	vmovsd	OFF_B2(%rbp), %xmm12
	vmovsd	OFF_B3(%rbp), %xmm13
	vmulsd	.LC_p3(%rip), %xmm11, %xmm6	/* a1 = 0.3*b1 */
	vmulsd	.LC_p6(%rip), %xmm12, %xmm8	/* a2 = 0.6*b2 */
	vmulsd	.LC_p1(%rip), %xmm13, %xmm9	/* a3 = 0.1*b3 */
	vaddsd	%xmm8, %xmm6, %xmm10
	vaddsd	%xmm9, %xmm10, %xmm10
	vmovsd	.LC_one(%rip), %xmm7
	vdivsd	%xmm10, %xmm7, %xmm10		/* inv */

	/* m1 = -1/6*s0 + 5/6*s1 + 2/6*s2 */
	vmovsd	.LC_m1d6(%rip), %xmm7
	vmulsd	%xmm0, %xmm7, %xmm5
	vmovsd	.LC_5d6(%rip), %xmm7
	vmulsd	%xmm1, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	vmovsd	.LC_2d6(%rip), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5		/* m1 */
	/* m2 = 2/6*s1 + 5/6*s2 - 1/6*s3 */
	vmovsd	.LC_2d6(%rip), %xmm7
	vmulsd	%xmm1, %xmm7, %xmm15
	vmovsd	.LC_5d6(%rip), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm15, %xmm15
	vmovsd	.LC_m1d6(%rip), %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm15, %xmm15		/* m2 */
	/* m3 = 11/6*s2 - 7/6*s3 + 2/6*s4 */
	vmovsd	.LC_11d6(%rip), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm14
	vmovsd	.LC_m7d6(%rip), %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm14, %xmm14
	vmovsd	.LC_2d6(%rip), %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm14, %xmm14		/* m3 */

	vmulsd	%xmm10, %xmm6, %xmm7
	vmulsd	%xmm5, %xmm7, %xmm7
	vmulsd	%xmm10, %xmm8, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm7, %xmm7
	vmulsd	%xmm10, %xmm9, %xmm5
	vmulsd	%xmm14, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm7, %xmm7		/* um */

	vmovsd	OFF_F(%rbp), %xmm5
	vmulsd	%xmm5, %xmm7, %xmm7
	vmovsd	.LC_one(%rip), %xmm15
	vsubsd	%xmm5, %xmm15, %xmm15
	vmulsd	%xmm2, %xmm15, %xmm15
	vaddsd	%xmm15, %xmm7, %xmm7		/* um */

	/* if ((up - s2)*(s2 - um) <= 0) { up = s2; um = s2; } */
	vmovsd	OFF_TMP0(%rbp), %xmm6		/* up */
	vsubsd	%xmm2, %xmm6, %xmm8		/* up - s2 */
	vsubsd	%xmm7, %xmm2, %xmm9		/* s2 - um */
	vmulsd	%xmm9, %xmm8, %xmm8
	vxorpd	%xmm10, %xmm10, %xmm10
	/* cond = !(prod > 0) i.e. prod <= 0 or NaN -> use s2 */
	vcmpsd	$0x1e, %xmm10, %xmm8, %xmm11	/* prod > 0 (ordered) */
	vblendvpd %xmm11, %xmm6, %xmm2, %xmm6	/* up */
	vblendvpd %xmm11, %xmm7, %xmm2, %xmm7	/* um */

	/* store qp[v] = up ; qm[v] = um */
	movq	%r13, %rax
	shlq	$3, %rax
	leaq	OFF_QP(%rbp), %rcx
	vmovsd	%xmm6, (%rcx,%rax)
	leaq	OFF_QM(%rbp), %rcx
	vmovsd	%xmm7, (%rcx,%rax)

	incq	%r13
	cmpq	$7, %r13
	jl	.Lrec_loop

	/* clamp dens/pres */
	vmovsd	OFF_SDENS(%rbp), %xmm0
	vmovsd	OFF_SPRES(%rbp), %xmm1

	vmovsd	OFF_QP+0(%rbp), %xmm2
	vcmpsd	$0x11, %xmm0, %xmm2, %xmm3	/* qp[0] < smalldens */
	vblendvpd %xmm3, %xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, OFF_QP+0(%rbp)

	vmovsd	OFF_QP+32(%rbp), %xmm2
	vcmpsd	$0x11, %xmm1, %xmm2, %xmm3
	vblendvpd %xmm3, %xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, OFF_QP+32(%rbp)

	vmovsd	OFF_QM+0(%rbp), %xmm2
	vcmpsd	$0x11, %xmm0, %xmm2, %xmm3
	vblendvpd %xmm3, %xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, OFF_QM+0(%rbp)

	vmovsd	OFF_QM+32(%rbp), %xmm2
	vcmpsd	$0x11, %xmm1, %xmm2, %xmm3
	vblendvpd %xmm3, %xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, OFF_QM+32(%rbp)

/* =====================================================================
 * if (c >= 0) { riemann + artificial viscosity }
 * ===================================================================*/
	movq	OFF_C(%rbp), %rax
	testq	%rax, %rax
	js	.Lskip_face

	/* F = flux + 5*c */
	movq	OFF_C(%rbp), %rax
	imulq	$40, %rax, %rax
	addq	OFF_FLUX(%rbp), %rax
	movq	%rax, OFF_FOUT(%rbp)

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	xorl	%r14d, %r14d
	movq	OFF_HYBRID(%rbp), %rax
	testq	%rax, %rax
	jz	.Lhll_done
	movq	OFF_SHOCK(%rbp), %rcx
	movq	OFF_C(%rbp), %rax
	movq	(%rcx,%rax,8), %rdx
	testq	%rdx, %rdx
	jnz	.Lhll_set
	movq	8(%rcx,%rax,8), %rdx
	testq	%rdx, %rdx
	jz	.Lhll_done
.Lhll_set:
	movl	$1, %r14d
.Lhll_done:
	movq	%r14, OFF_HLL(%rbp)

	/* L = prevp, R = qm */
	leaq	OFF_PREVP(%rbp), %rax
	movq	%rax, OFF_LPTR(%rbp)
	leaq	OFF_QM(%rbp), %rax
	movq	%rax, OFF_RPTR(%rbp)

	call	.Lriemann

	/* --- artificial viscosity --- */
	/* a = &Q(c-1,0), b = &Q(c,0) ; rbx = &Q(c,0) */
	movq	%rbx, %r15		/* b */
	leaq	-56(%rbx), %r12		/* a */

	/* d = -(b[VELX] - a[VELX]) = a[VELX] - b[VELX] */
	vmovsd	8(%r12), %xmm0
	vsubsd	8(%r15), %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vcmpsd	$0x1e, %xmm1, %xmm0, %xmm2	/* d > 0 */
	vblendvpd %xmm2, %xmm0, %xmm1, %xmm0
	vmulsd	OFF_CVISC(%rbp), %xmm0, %xmm0	/* avisc */
	vmovsd	%xmm0, OFF_TMP0(%rbp)

	/* ea */
	vmovsd	8(%r12), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm2
	vmovsd	16(%r12), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	24(%r12), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmulsd	.LC_half(%rip), %xmm2, %xmm2
	vmulsd	0(%r12), %xmm2, %xmm2
	vaddsd	48(%r12), %xmm2, %xmm2		/* ea */
	vmovsd	%xmm2, OFF_TMP1(%rbp)

	/* eb */
	vmovsd	8(%r15), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm3
	vmovsd	16(%r15), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vmovsd	24(%r15), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vmulsd	.LC_half(%rip), %xmm3, %xmm3
	vmulsd	0(%r15), %xmm3, %xmm3
	vaddsd	48(%r15), %xmm3, %xmm3		/* eb */

	movq	OFF_FOUT(%rbp), %rcx
	vmovsd	OFF_TMP0(%rbp), %xmm0		/* avisc */

	/* F[0] += avisc*(a[DENS]-b[DENS]) */
	vmovsd	0(%r12), %xmm4
	vsubsd	0(%r15), %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	0(%rcx), %xmm4, %xmm4
	vmovsd	%xmm4, 0(%rcx)

	/* F[1] += avisc*(a[DENS]*a[VELX]-b[DENS]*b[VELX]) */
	vmovsd	0(%r12), %xmm4
	vmulsd	8(%r12), %xmm4, %xmm4
	vmovsd	0(%r15), %xmm5
	vmulsd	8(%r15), %xmm5, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	8(%rcx), %xmm4, %xmm4
	vmovsd	%xmm4, 8(%rcx)

	/* F[2] */
	vmovsd	0(%r12), %xmm4
	vmulsd	16(%r12), %xmm4, %xmm4
	vmovsd	0(%r15), %xmm5
	vmulsd	16(%r15), %xmm5, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	16(%rcx), %xmm4, %xmm4
	vmovsd	%xmm4, 16(%rcx)

	/* F[3] */
	vmovsd	0(%r12), %xmm4
	vmulsd	24(%r12), %xmm4, %xmm4
	vmovsd	0(%r15), %xmm5
	vmulsd	24(%r15), %xmm5, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	24(%rcx), %xmm4, %xmm4
	vmovsd	%xmm4, 24(%rcx)

	/* F[4] += avisc*(ea-eb) */
	vmovsd	OFF_TMP1(%rbp), %xmm4
	vsubsd	%xmm3, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	32(%rcx), %xmm4, %xmm4
	vmovsd	%xmm4, 32(%rcx)

.Lskip_face:
	/* prevp[v] = qp[v] */
	vmovsd	OFF_QP+0(%rbp), %xmm0
	vmovsd	%xmm0, OFF_PREVP+0(%rbp)
	vmovsd	OFF_QP+8(%rbp), %xmm0
	vmovsd	%xmm0, OFF_PREVP+8(%rbp)
	vmovsd	OFF_QP+16(%rbp), %xmm0
	vmovsd	%xmm0, OFF_PREVP+16(%rbp)
	vmovsd	OFF_QP+24(%rbp), %xmm0
	vmovsd	%xmm0, OFF_PREVP+24(%rbp)
	vmovsd	OFF_QP+32(%rbp), %xmm0
	vmovsd	%xmm0, OFF_PREVP+32(%rbp)
	vmovsd	OFF_QP+40(%rbp), %xmm0
	vmovsd	%xmm0, OFF_PREVP+40(%rbp)
	vmovsd	OFF_QP+48(%rbp), %xmm0
	vmovsd	%xmm0, OFF_PREVP+48(%rbp)

	incq	OFF_C(%rbp)
	jmp	.Lmain_loop

.Lmain_done:
	addq	$896, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* =====================================================================
 * local "riemann" (reached via call / ret, clobbers rax,rcx,rdx,rsi,rdi,
 * r8-r11, xmm*; preserves rbx, r12-r15 by not using them)
 *   inputs: OFF_LPTR, OFF_RPTR, OFF_HLL, OFF_TINY, OFF_FOUT
 * ===================================================================*/
.Lriemann:
	movq	OFF_LPTR(%rbp), %rsi	/* L */
	movq	OFF_RPTR(%rbp), %rdi	/* R */
	movq	OFF_FOUT(%rbp), %r8	/* F */

	vmovsd	0(%rsi), %xmm0		/* rL */
	vmovsd	8(%rsi), %xmm1		/* uL */
	vmovsd	32(%rsi), %xmm2		/* pL */
	vmovsd	0(%rdi), %xmm3		/* rR */
	vmovsd	8(%rdi), %xmm4		/* uR */
	vmovsd	32(%rdi), %xmm5		/* pR */

	/* degenerate check: (x < tiny && x > 0) for rL,rR,pL,pR */
	vmovsd	OFF_TINY(%rbp), %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7

	vcmpsd	$0x11, %xmm6, %xmm0, %xmm8	/* rL < tiny */
	vcmpsd	$0x1e, %xmm7, %xmm0, %xmm9	/* rL > 0 */
	vandpd	%xmm9, %xmm8, %xmm10

	vcmpsd	$0x11, %xmm6, %xmm3, %xmm8
	vcmpsd	$0x1e, %xmm7, %xmm3, %xmm9
	vandpd	%xmm9, %xmm8, %xmm8
	vorpd	%xmm8, %xmm10, %xmm10

	vcmpsd	$0x11, %xmm6, %xmm2, %xmm8
	vcmpsd	$0x1e, %xmm7, %xmm2, %xmm9
	vandpd	%xmm9, %xmm8, %xmm8
	vorpd	%xmm8, %xmm10, %xmm10

	vcmpsd	$0x11, %xmm6, %xmm5, %xmm8
	vcmpsd	$0x1e, %xmm7, %xmm5, %xmm9
	vandpd	%xmm9, %xmm8, %xmm8
	vorpd	%xmm8, %xmm10, %xmm10

	vmovq	%xmm10, %rax
	testq	%rax, %rax
	jz	.Lrm_ok
	/* zero the 5 outputs */
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r8)
	vmovsd	%xmm0, 8(%r8)
	vmovsd	%xmm0, 16(%r8)
	vmovsd	%xmm0, 24(%r8)
	vmovsd	%xmm0, 32(%r8)
	ret

.Lrm_ok:
	/* cL = sqrt(L[GAMC]*pL/rL) ; cR = sqrt(R[GAMC]*pR/rR) */
	vmovsd	40(%rsi), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vdivsd	%xmm0, %xmm6, %xmm6
	vsqrtsd	%xmm6, %xmm6, %xmm6		/* cL */
	vmovsd	40(%rdi), %xmm7
	vmulsd	%xmm5, %xmm7, %xmm7
	vdivsd	%xmm3, %xmm7, %xmm7
	vsqrtsd	%xmm7, %xmm7, %xmm7		/* cR */

	/* SL = min(uL-cL, uR-cR) with C ternary semantics:
	   (uL-cL < uR-cR) ? uL-cL : uR-cR */
	vsubsd	%xmm6, %xmm1, %xmm8		/* uL-cL */
	vsubsd	%xmm7, %xmm4, %xmm9		/* uR-cR */
	vcmpsd	$0x11, %xmm9, %xmm8, %xmm10
	vblendvpd %xmm10, %xmm8, %xmm9, %xmm10	/* SL */
	vmovsd	%xmm10, OFF_SL(%rbp)

	/* SR = (uL+cL > uR+cR) ? uL+cL : uR+cR */
	vaddsd	%xmm6, %xmm1, %xmm8
	vaddsd	%xmm7, %xmm4, %xmm9
	vcmpsd	$0x1e, %xmm9, %xmm8, %xmm11
	vblendvpd %xmm11, %xmm8, %xmm9, %xmm11	/* SR */
	vmovsd	%xmm11, OFF_SR(%rbp)

	/* UL */
	vmovsd	%xmm0, OFF_UL+0(%rbp)		/* rL */
	vmovsd	8(%rsi), %xmm12
	vmulsd	%xmm0, %xmm12, %xmm13
	vmovsd	%xmm13, OFF_UL+8(%rbp)
	vmovsd	16(%rsi), %xmm14
	vmulsd	%xmm0, %xmm14, %xmm13
	vmovsd	%xmm13, OFF_UL+16(%rbp)
	vmovsd	24(%rsi), %xmm15
	vmulsd	%xmm0, %xmm15, %xmm13
	vmovsd	%xmm13, OFF_UL+24(%rbp)
	/* u2L */
	vmulsd	%xmm12, %xmm12, %xmm13
	vmulsd	%xmm14, %xmm14, %xmm8
	vaddsd	%xmm8, %xmm13, %xmm13
	vmulsd	%xmm15, %xmm15, %xmm8
	vaddsd	%xmm8, %xmm13, %xmm13		/* u2L */
	vmulsd	.LC_half(%rip), %xmm0, %xmm8
	vmulsd	%xmm13, %xmm8, %xmm8
	vaddsd	48(%rsi), %xmm8, %xmm8		/* UL[4] */
	vmovsd	%xmm8, OFF_UL+32(%rbp)

	/* FL */
	vmulsd	%xmm1, %xmm0, %xmm9		/* FL0 = rL*uL */
	vmovsd	%xmm9, OFF_FL+0(%rbp)
	vmulsd	%xmm1, %xmm9, %xmm13
	vaddsd	%xmm2, %xmm13, %xmm13
	vmovsd	%xmm13, OFF_FL+8(%rbp)
	vmulsd	%xmm14, %xmm9, %xmm13
	vmovsd	%xmm13, OFF_FL+16(%rbp)
	vmulsd	%xmm15, %xmm9, %xmm13
	vmovsd	%xmm13, OFF_FL+24(%rbp)
	vaddsd	%xmm2, %xmm8, %xmm13
	vmulsd	%xmm1, %xmm13, %xmm13
	vmovsd	%xmm13, OFF_FL+32(%rbp)

	/* UR */
	vmovsd	%xmm3, OFF_UR+0(%rbp)
	vmovsd	8(%rdi), %xmm12
	vmulsd	%xmm3, %xmm12, %xmm13
	vmovsd	%xmm13, OFF_UR+8(%rbp)
	vmovsd	16(%rdi), %xmm14
	vmulsd	%xmm3, %xmm14, %xmm13
	vmovsd	%xmm13, OFF_UR+16(%rbp)
	vmovsd	24(%rdi), %xmm15
	vmulsd	%xmm3, %xmm15, %xmm13
	vmovsd	%xmm13, OFF_UR+24(%rbp)
	vmulsd	%xmm12, %xmm12, %xmm13
	vmulsd	%xmm14, %xmm14, %xmm8
	vaddsd	%xmm8, %xmm13, %xmm13
	vmulsd	%xmm15, %xmm15, %xmm8
	vaddsd	%xmm8, %xmm13, %xmm13		/* u2R */
	vmulsd	.LC_half(%rip), %xmm3, %xmm8
	vmulsd	%xmm13, %xmm8, %xmm8
	vaddsd	48(%rdi), %xmm8, %xmm8		/* UR[4] */
	vmovsd	%xmm8, OFF_UR+32(%rbp)

	/* FR */
	vmulsd	%xmm4, %xmm3, %xmm9		/* FR0 = rR*uR */
	vmovsd	%xmm9, OFF_FR+0(%rbp)
	vmulsd	%xmm4, %xmm9, %xmm13
	vaddsd	%xmm5, %xmm13, %xmm13
	vmovsd	%xmm13, OFF_FR+8(%rbp)
	vmulsd	%xmm14, %xmm9, %xmm13
	vmovsd	%xmm13, OFF_FR+16(%rbp)
	vmulsd	%xmm15, %xmm9, %xmm13
	vmovsd	%xmm13, OFF_FR+24(%rbp)
	vaddsd	%xmm5, %xmm8, %xmm13
	vmulsd	%xmm4, %xmm13, %xmm13
	vmovsd	%xmm13, OFF_FR+32(%rbp)

	/* ---- branch on hll ---- */
	movq	OFF_HLL(%rbp), %rax
	testq	%rax, %rax
	jz	.Lrm_hllc

	/* HLL */
	vmovsd	OFF_SL(%rbp), %xmm10
	vmovsd	OFF_SR(%rbp), %xmm11
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm10
	ja	.Lrm_copyFL		/* SL > 0 */
	vcomisd	%xmm7, %xmm11
	jb	.Lrm_copyFR		/* SR < 0 */

	/* F[v] = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL) */
	vsubsd	%xmm10, %xmm11, %xmm12		/* SR-SL */
	vmulsd	%xmm10, %xmm11, %xmm13		/* SR*SL */
	leaq	OFF_FL(%rbp), %rcx
	leaq	OFF_FR(%rbp), %rdx
	leaq	OFF_UL(%rbp), %rsi
	leaq	OFF_UR(%rbp), %rdi
	xorl	%eax, %eax
.Lrm_hll_loop:
	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0		/* SR*FL */
	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	%xmm10, %xmm1, %xmm1		/* SL*FR */
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rdi,%rax,8), %xmm1
	vsubsd	(%rsi,%rax,8), %xmm1, %xmm1	/* UR-UL */
	vmulsd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm12, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jl	.Lrm_hll_loop
	ret

.Lrm_copyFL:
	leaq	OFF_FL(%rbp), %rcx
	jmp	.Lrm_copy5
.Lrm_copyFR:
	leaq	OFF_FR(%rbp), %rcx
.Lrm_copy5:
	vmovsd	0(%rcx), %xmm0
	vmovsd	%xmm0, 0(%r8)
	vmovsd	8(%rcx), %xmm0
	vmovsd	%xmm0, 8(%r8)
	vmovsd	16(%rcx), %xmm0
	vmovsd	%xmm0, 16(%r8)
	vmovsd	24(%rcx), %xmm0
	vmovsd	%xmm0, 24(%r8)
	vmovsd	32(%rcx), %xmm0
	vmovsd	%xmm0, 32(%r8)
	ret

.Lrm_hllc:
	/* if (SL >= 0) -> FL */
	vmovsd	OFF_SL(%rbp), %xmm10
	vmovsd	OFF_SR(%rbp), %xmm11
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm10
	jae	.Lrm_copyFL_2

	/* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
	 *    / (rR*(SR-uR) - rL*(SL-uL)) */
	vsubsd	%xmm4, %xmm11, %xmm12		/* SR-uR */
	vsubsd	%xmm1, %xmm10, %xmm13		/* SL-uL */
	vmulsd	%xmm4, %xmm3, %xmm14		/* rR*uR */
	vmulsd	%xmm12, %xmm14, %xmm14		/* rR*uR*(SR-uR) */
	vmulsd	%xmm1, %xmm0, %xmm15		/* rL*uL */
	vmulsd	%xmm13, %xmm15, %xmm15
	vsubsd	%xmm15, %xmm14, %xmm14
	vaddsd	%xmm2, %xmm14, %xmm14
	vsubsd	%xmm5, %xmm14, %xmm14		/* numerator */
	vmulsd	%xmm12, %xmm3, %xmm15		/* rR*(SR-uR) */
	vmulsd	%xmm13, %xmm0, %xmm6		/* rL*(SL-uL) */
	vsubsd	%xmm6, %xmm15, %xmm15		/* denominator */
	vdivsd	%xmm15, %xmm14, %xmm14		/* qs */
	vmovsd	%xmm14, OFF_QS(%rbp)

	/* nL = SL-uL ; dL = SL-qs ; nR = SR-uR ; dR = SR-qs */
	vmovsd	%xmm13, OFF_NL(%rbp)
	vsubsd	%xmm14, %xmm10, %xmm6
	vmovsd	%xmm6, OFF_DL(%rbp)
	vmovsd	%xmm12, OFF_NR(%rbp)
	vsubsd	%xmm14, %xmm11, %xmm6
	vmovsd	%xmm6, OFF_DR(%rbp)

	/* ps = rL*nL*(qs-uL) + pL */
	vmulsd	%xmm13, %xmm0, %xmm6
	vsubsd	%xmm1, %xmm14, %xmm7
	vmulsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm2, %xmm6, %xmm6
	vmovsd	%xmm6, OFF_PS(%rbp)

	/* if (qs >= 0) left star state */
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm14
	jb	.Lrm_try_right

	/* S = SL ; U = UL ; FF = FL ; n = nL ; d = dL ; p = pL ; u = uL */
	vmovsd	OFF_SL(%rbp), %xmm9		/* S */
	leaq	OFF_UL(%rbp), %rsi
	leaq	OFF_FL(%rbp), %rdx
	vmovsd	OFF_NL(%rbp), %xmm10
	vmovsd	OFF_DL(%rbp), %xmm11
	vmovsd	%xmm2, %xmm2, %xmm12		/* pL */
	vmovsd	%xmm1, %xmm1, %xmm13		/* uL */
	jmp	.Lrm_star

.Lrm_try_right:
	vcomisd	%xmm7, %xmm11
	jb	.Lrm_copyFR_2
	vmovsd	OFF_SR(%rbp), %xmm9
	leaq	OFF_UR(%rbp), %rsi
	leaq	OFF_FR(%rbp), %rdx
	vmovsd	OFF_NR(%rbp), %xmm10
	vmovsd	OFF_DR(%rbp), %xmm11
	vmovsd	%xmm5, %xmm5, %xmm12		/* pR */
	vmovsd	%xmm4, %xmm4, %xmm13		/* uR */
	jmp	.Lrm_star

.Lrm_copyFL_2:
	leaq	OFF_FL(%rbp), %rcx
	jmp	.Lrm_copy5
.Lrm_copyFR_2:
	leaq	OFF_FR(%rbp), %rcx
	jmp	.Lrm_copy5

.Lrm_star:
	/* US[0] = U[0]*n/d */
	vdivsd	%xmm11, %xmm10, %xmm14		/* n/d */
	vmovsd	OFF_QS(%rbp), %xmm15		/* qs */

	vmovsd	0(%rsi), %xmm0
	vmulsd	%xmm10, %xmm0, %xmm0
	vdivsd	%xmm11, %xmm0, %xmm0		/* US0 = U0*n/d */
	vmovsd	%xmm0, OFF_US+0(%rbp)
	vmulsd	%xmm15, %xmm0, %xmm1
	vmovsd	%xmm1, OFF_US+8(%rbp)		/* US1 = US0*qs */
	vmovsd	16(%rsi), %xmm0
	vmulsd	%xmm10, %xmm0, %xmm0
	vdivsd	%xmm11, %xmm0, %xmm0
	vmovsd	%xmm0, OFF_US+16(%rbp)
	vmovsd	24(%rsi), %xmm0
	vmulsd	%xmm10, %xmm0, %xmm0
	vdivsd	%xmm11, %xmm0, %xmm0
	vmovsd	%xmm0, OFF_US+24(%rbp)
	/* US[4] = U[4]*n/d + (ps*qs - p*u)/d */
	vmovsd	32(%rsi), %xmm0
	vmulsd	%xmm10, %xmm0, %xmm0
	vdivsd	%xmm11, %xmm0, %xmm0
	vmovsd	OFF_PS(%rbp), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1		/* ps*qs */
	vmulsd	%xmm13, %xmm12, %xmm2		/* p*u */
	vsubsd	%xmm2, %xmm1, %xmm1
	vdivsd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, OFF_US+32(%rbp)

	/* F[v] = FF[v] + S*(US[v]-U[v]) */
	leaq	OFF_US(%rbp), %rdi
	xorl	%eax, %eax
.Lrm_star_loop:
	vmovsd	(%rdi,%rax,8), %xmm0
	vsubsd	(%rsi,%rax,8), %xmm0, %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jl	.Lrm_star_loop
	ret

	.size	spark_faceflux, .-spark_faceflux

/* ===================== constants ===================== */
	.section	.rodata
	.align	16
.LC_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LC_one:	.double 1.0
.LC_two:	.double 2.0
.LC_three:	.double 3.0
.LC_four:	.double 4.0
.LC_ten:	.double 10.0
.LC_half:	.double 0.5
.LC_quarter:	.double 0.25
.LC_13d12:	.double 1.0833333333333333333333333333333
.LC_p85:	.double 0.85
.LC_p75:	.double 0.75
.LC_p1:		.double 0.1
.LC_p3:		.double 0.3
.LC_p6:		.double 0.6
.LC_1em99:	.double 1e-99
.LC_1em36:	.double 1e-36
.LC_2d6:	.double 0.33333333333333333333333333333333
.LC_m7d6:	.double -1.1666666666666666666666666666667
.LC_11d6:	.double 1.8333333333333333333333333333333
.LC_m1d6:	.double -0.16666666666666666666666666666667
.LC_5d6:	.double 0.83333333333333333333333333333333

	.section	.note.GNU-stack,"",@progbits
