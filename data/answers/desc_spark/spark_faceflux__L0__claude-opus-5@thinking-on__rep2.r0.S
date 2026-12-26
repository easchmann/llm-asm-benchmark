/* spark_faceflux: WENO reconstruction + HLL/HLLC Riemann solver, x86-64 (AVX, no FMA) */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/*
 * Stack layout (offsets from %rbp, all negative):
 *   -104 .. -56    prevp[0..6]
 *   -160 .. -112   qm[0..6]
 *   -216 .. -168   qp[0..6]
 *   -256 .. -224   UL[0..4]
 *   -296 .. -264   UR[0..4]
 *   -336 .. -304   FL[0..4]
 *   -376 .. -344   FR[0..4]
 *   -416 .. -384   US[0..4]
 *   -424           13.0/12.0
 *   -432           2.0/6.0
 *   -440          -7.0/6.0
 *   -448           11.0/6.0
 *   -456          -1.0/6.0
 *   -464           5.0/6.0
 *   -472           0.85-0.75
 *   -480           tiny
 *   -488           smalldens
 *   -496           smallpres
 *   -504           cvisc
 *   -512           hybrid
 *
 * Persistent registers: rbx = q+224 (cell 0 base), r12 = c, r13 = n,
 *                       r14 = flux, r15 = shock
 */

spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$536, %rsp

	movq	%rdi, %r13			/* n */
	leaq	224(%rsi), %rbx			/* &Q(0,0) */
	movq	%rdx, %r15			/* shock */
	movq	%rcx, -512(%rbp)		/* hybrid */
	movq	%r8, %r14			/* flux */
	vmovsd	%xmm0, -480(%rbp)		/* tiny */
	vmovsd	%xmm1, -488(%rbp)		/* smalldens */
	vmovsd	%xmm2, -496(%rbp)		/* smallpres */
	vmovsd	%xmm3, -504(%rbp)		/* cvisc */

	/* exact compile-time-equivalent constants */
	vmovsd	.LC13(%rip), %xmm4
	vdivsd	.LC12(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, -424(%rbp)
	vmovsd	.LCtwo(%rip), %xmm4
	vdivsd	.LC6(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, -432(%rbp)
	vmovsd	.LC7(%rip), %xmm4
	vdivsd	.LC6(%rip), %xmm4, %xmm4
	vxorpd	.LCsign(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, -440(%rbp)
	vmovsd	.LC11(%rip), %xmm4
	vdivsd	.LC6(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, -448(%rbp)
	vmovsd	.LCone(%rip), %xmm4
	vdivsd	.LC6(%rip), %xmm4, %xmm4
	vxorpd	.LCsign(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, -456(%rbp)
	vmovsd	.LC5(%rip), %xmm4
	vdivsd	.LC6(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, -464(%rbp)
	vmovsd	.LC085(%rip), %xmm4
	vsubsd	.LC075(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, -472(%rbp)

	movq	$-1, %r12
.Lmain:
	call	.Lflatten
	call	.Lreconstruct

	testq	%r12, %r12
	js	.Lcopy

	/* ---- riemann(prevp, qm, hll, tiny, flux+5c) ---- */
	leaq	-104(%rbp), %r8			/* L = prevp */
	leaq	-160(%rbp), %r9			/* R = qm    */
	xorl	%r11d, %r11d
	cmpq	$0, -512(%rbp)
	je	.Lnohll
	cmpq	$0, (%r15,%r12,8)		/* shock[c] */
	jne	.Lsethll
	cmpq	$0, 8(%r15,%r12,8)		/* shock[c+1] */
	je	.Lnohll
.Lsethll:
	movl	$1, %r11d
.Lnohll:
	leaq	(%r12,%r12,4), %rax
	leaq	(%r14,%rax,8), %rcx		/* F = flux + 5*c */
	call	.Lriemann

	/* ---- artificial viscosity ---- */
	imulq	$56, %r12, %r9
	addq	%rbx, %r9			/* b = &Q(c,0) */
	leaq	-56(%r9), %r8			/* a = &Q(c-1,0) */

	vmovsd	8(%r8), %xmm0
	vsubsd	8(%r9), %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	-504(%rbp), %xmm0, %xmm0	/* avisc */

	/* ea */
	vmovsd	8(%r8), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm4
	vmovsd	16(%r8), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	24(%r8), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	(%r8), %xmm2
	vmulsd	.LChalf(%rip), %xmm2, %xmm2
	vmulsd	%xmm4, %xmm2, %xmm2
	vaddsd	48(%r8), %xmm2, %xmm4		/* ea */
	/* eb */
	vmovsd	8(%r9), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm5
	vmovsd	16(%r9), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	vmovsd	24(%r9), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	vmovsd	(%r9), %xmm2
	vmulsd	.LChalf(%rip), %xmm2, %xmm2
	vmulsd	%xmm5, %xmm2, %xmm2
	vaddsd	48(%r9), %xmm2, %xmm5		/* eb */

	/* F[0] */
	vmovsd	(%r8), %xmm2
	vsubsd	(%r9), %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rcx), %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)
	/* F[1] */
	vmovsd	(%r8), %xmm2
	vmulsd	8(%r8), %xmm2, %xmm2
	vmovsd	(%r9), %xmm3
	vmulsd	8(%r9), %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	8(%rcx), %xmm2, %xmm2
	vmovsd	%xmm2, 8(%rcx)
	/* F[2] */
	vmovsd	(%r8), %xmm2
	vmulsd	16(%r8), %xmm2, %xmm2
	vmovsd	(%r9), %xmm3
	vmulsd	16(%r9), %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	16(%rcx), %xmm2, %xmm2
	vmovsd	%xmm2, 16(%rcx)
	/* F[3] */
	vmovsd	(%r8), %xmm2
	vmulsd	24(%r8), %xmm2, %xmm2
	vmovsd	(%r9), %xmm3
	vmulsd	24(%r9), %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	24(%rcx), %xmm2, %xmm2
	vmovsd	%xmm2, 24(%rcx)
	/* F[4] */
	vsubsd	%xmm5, %xmm4, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	32(%rcx), %xmm2, %xmm2
	vmovsd	%xmm2, 32(%rcx)

.Lcopy:
	/* prevp[0..6] = qp[0..6] */
	vmovupd	-216(%rbp), %xmm0
	vmovupd	%xmm0, -104(%rbp)
	vmovupd	-200(%rbp), %xmm0
	vmovupd	%xmm0, -88(%rbp)
	vmovupd	-184(%rbp), %xmm0
	vmovupd	%xmm0, -72(%rbp)
	vmovsd	-168(%rbp), %xmm0
	vmovsd	%xmm0, -56(%rbp)

	incq	%r12
	cmpq	%r13, %r12
	jle	.Lmain

	addq	$536, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* ===================== flattening =====================
 * in : rbx = cell base, r12 = i    out: xmm0 = m
 * clobbers rax, r9, r11, xmm0-xmm7
 */
.Lflatten:
	vmovsd	.LCone(%rip), %xmm7		/* m = 1.0 */
	leaq	-1(%r12), %rax			/* ii */
	leaq	2(%r12), %r11			/* limit */
.Lflat_loop:
	imulq	$56, %rax, %r9
	addq	%rbx, %r9
	vmovsd	88(%r9), %xmm0			/* Q(ii+1,PRES) */
	vsubsd	-24(%r9), %xmm0, %xmm0		/* dp */
	vandpd	.LCabs(%rip), %xmm0, %xmm0	/* ad */
	vmovsd	144(%r9), %xmm1			/* Q(ii+2,PRES) */
	vsubsd	-80(%r9), %xmm1, %xmm1		/* dp2 */
	vandpd	.LCabs(%rip), %xmm1, %xmm1	/* ad2 */
	vmaxsd	.LCeps99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* beta */
	vmovsd	40(%r9), %xmm3			/* gamc */
	vmulsd	32(%r9), %xmm3, %xmm3		/* gamc*pres */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.LC085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	-472(%rbp), %xmm4, %xmm4	/* f */
	vminsd	.LCone(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4
	vmovsd	64(%r9), %xmm6			/* Q(ii+1,VELX) */
	vcomisd	-48(%r9), %xmm6			/* vs Q(ii-1,VELX) */
	jae	.Lflat_else
	vmovsd	.LC075(%rip), %xmm5
	vsubsd	%xmm3, %xmm5, %xmm5		/* 0.75 - z */
	vmulsd	.LCtwo(%rip), %xmm5, %xmm5	/* / (0.75-0.25) */
	vminsd	.LCone(%rip), %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4
	jmp	.Lflat_min
.Lflat_else:
	vmovsd	.LCone(%rip), %xmm4
.Lflat_min:
	vminsd	%xmm4, %xmm7, %xmm7
	incq	%rax
	cmpq	%r11, %rax
	jl	.Lflat_loop
	vmovapd	%xmm7, %xmm0
	ret

/* ===================== reconstruct =====================
 * in : rbx, r12 = i, xmm0 = f ; writes qm/qp
 * clobbers r9, r10, xmm0-xmm15
 */
.Lreconstruct:
	vmovapd	%xmm0, %xmm6			/* f */
	vmovsd	.LCone(%rip), %xmm7
	vsubsd	%xmm6, %xmm7, %xmm7		/* 1.0 - f */
	imulq	$56, %r12, %r9
	addq	%rbx, %r9
	xorl	%r10d, %r10d
.Lrec_loop:
	vmovsd	-112(%r9,%r10,8), %xmm8		/* s0 */
	vmovsd	-56(%r9,%r10,8), %xmm9		/* s1 */
	vmovsd	(%r9,%r10,8), %xmm10		/* s2 */
	vmovsd	56(%r9,%r10,8), %xmm11		/* s3 */
	vmovsd	112(%r9,%r10,8), %xmm12		/* s4 */

	/* b1 */
	vmulsd	.LCtwo(%rip), %xmm9, %xmm0
	vsubsd	%xmm0, %xmm8, %xmm0
	vaddsd	%xmm10, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	-424(%rbp), %xmm0, %xmm0
	vmulsd	.LCfour(%rip), %xmm9, %xmm1
	vsubsd	%xmm1, %xmm8, %xmm1
	vmulsd	.LCthree(%rip), %xmm10, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LCquarter(%rip), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm13
	/* b2 */
	vmulsd	.LCtwo(%rip), %xmm10, %xmm0
	vsubsd	%xmm0, %xmm9, %xmm0
	vaddsd	%xmm11, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	-424(%rbp), %xmm0, %xmm0
	vsubsd	%xmm11, %xmm9, %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LCquarter(%rip), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm14
	/* b3 */
	vmulsd	.LCtwo(%rip), %xmm11, %xmm0
	vsubsd	%xmm0, %xmm10, %xmm0
	vaddsd	%xmm12, %xmm0, %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vmulsd	-424(%rbp), %xmm0, %xmm0
	vmulsd	.LCthree(%rip), %xmm10, %xmm1
	vmulsd	.LCfour(%rip), %xmm11, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm12, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LCquarter(%rip), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm15
	/* tau and weights */
	vsubsd	%xmm15, %xmm13, %xmm0
	vandpd	.LCabs(%rip), %xmm0, %xmm0
	vaddsd	.LCeps(%rip), %xmm13, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm1
	vaddsd	.LCone(%rip), %xmm1, %xmm13
	vaddsd	.LCeps(%rip), %xmm14, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm1
	vaddsd	.LCone(%rip), %xmm1, %xmm14
	vaddsd	.LCeps(%rip), %xmm15, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm1
	vaddsd	.LCone(%rip), %xmm1, %xmm15

	/* ---- up ---- */
	vmulsd	.LC01(%rip), %xmm13, %xmm3
	vmulsd	.LC06(%rip), %xmm14, %xmm4
	vmulsd	.LC03(%rip), %xmm15, %xmm5
	vaddsd	%xmm4, %xmm3, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	.LCone(%rip), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1		/* inv */
	vmulsd	-432(%rbp), %xmm8, %xmm0
	vmulsd	-440(%rbp), %xmm9, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	-448(%rbp), %xmm10, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm1, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	-456(%rbp), %xmm9, %xmm0
	vmulsd	-464(%rbp), %xmm10, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	-432(%rbp), %xmm11, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm1, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	-432(%rbp), %xmm10, %xmm0
	vmulsd	-464(%rbp), %xmm11, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	-456(%rbp), %xmm12, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm1, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vmulsd	%xmm7, %xmm10, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, -216(%rbp,%r10,8)	/* up */

	/* ---- um ---- */
	vmulsd	.LC03(%rip), %xmm13, %xmm3
	vmulsd	.LC06(%rip), %xmm14, %xmm4
	vmulsd	.LC01(%rip), %xmm15, %xmm5
	vaddsd	%xmm4, %xmm3, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	.LCone(%rip), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmulsd	-456(%rbp), %xmm8, %xmm0
	vmulsd	-464(%rbp), %xmm9, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	-432(%rbp), %xmm10, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm1, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	-432(%rbp), %xmm9, %xmm0
	vmulsd	-464(%rbp), %xmm10, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	-456(%rbp), %xmm11, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm1, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	-448(%rbp), %xmm10, %xmm0
	vmulsd	-440(%rbp), %xmm11, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	-432(%rbp), %xmm12, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm1, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vmulsd	%xmm7, %xmm10, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2		/* um */

	/* monotonicity */
	vmovsd	-216(%rbp,%r10,8), %xmm0	/* up */
	vsubsd	%xmm10, %xmm0, %xmm1
	vsubsd	%xmm2, %xmm10, %xmm3
	vmulsd	%xmm3, %xmm1, %xmm1
	vxorpd	%xmm4, %xmm4, %xmm4
	vcomisd	%xmm4, %xmm1
	ja	.Lrec_keep
	vmovapd	%xmm10, %xmm0
	vmovapd	%xmm10, %xmm2
.Lrec_keep:
	vmovsd	%xmm0, -216(%rbp,%r10,8)
	vmovsd	%xmm2, -160(%rbp,%r10,8)
	incq	%r10
	cmpq	$7, %r10
	jl	.Lrec_loop

	/* floors */
	vmovsd	-216(%rbp), %xmm0
	vmaxsd	-488(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, -216(%rbp)
	vmovsd	-184(%rbp), %xmm0
	vmaxsd	-496(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, -184(%rbp)
	vmovsd	-160(%rbp), %xmm0
	vmaxsd	-488(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, -160(%rbp)
	vmovsd	-128(%rbp), %xmm0
	vmaxsd	-496(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, -128(%rbp)
	ret

/* ===================== riemann =====================
 * in : r8 = L, r9 = R, r11d = hll, rcx = F
 * clobbers rax, rdx, rsi, rdi, xmm0-xmm15 ; rcx preserved
 */
.Lriemann:
	vmovsd	-480(%rbp), %xmm7		/* tiny */
	vxorpd	%xmm8, %xmm8, %xmm8
	vmovsd	(%r8), %xmm2
	vcomisd	%xmm7, %xmm2
	jae	.Lrm_c2
	vcomisd	%xmm8, %xmm2
	ja	.Lrm_zero
.Lrm_c2:
	vmovsd	(%r9), %xmm2
	vcomisd	%xmm7, %xmm2
	jae	.Lrm_c3
	vcomisd	%xmm8, %xmm2
	ja	.Lrm_zero
.Lrm_c3:
	vmovsd	32(%r8), %xmm2
	vcomisd	%xmm7, %xmm2
	jae	.Lrm_c4
	vcomisd	%xmm8, %xmm2
	ja	.Lrm_zero
.Lrm_c4:
	vmovsd	32(%r9), %xmm2
	vcomisd	%xmm7, %xmm2
	jae	.Lrm_go
	vcomisd	%xmm8, %xmm2
	jbe	.Lrm_go
.Lrm_zero:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx)
	vmovsd	%xmm0, 8(%rcx)
	vmovsd	%xmm0, 16(%rcx)
	vmovsd	%xmm0, 24(%rcx)
	vmovsd	%xmm0, 32(%rcx)
	ret

.Lrm_go:
	/* sound speeds, SL, SR */
	vmovsd	40(%r8), %xmm2
	vmulsd	32(%r8), %xmm2, %xmm2
	vdivsd	(%r8), %xmm2, %xmm2
	vsqrtsd	%xmm2, %xmm2, %xmm2		/* cL */
	vmovsd	40(%r9), %xmm3
	vmulsd	32(%r9), %xmm3, %xmm3
	vdivsd	(%r9), %xmm3, %xmm3
	vsqrtsd	%xmm3, %xmm3, %xmm3		/* cR */
	vmovsd	8(%r8), %xmm4			/* uL */
	vmovsd	8(%r9), %xmm5			/* uR */
	vsubsd	%xmm2, %xmm4, %xmm6
	vsubsd	%xmm3, %xmm5, %xmm7
	vminsd	%xmm7, %xmm6, %xmm0		/* SL */
	vaddsd	%xmm2, %xmm4, %xmm6
	vaddsd	%xmm3, %xmm5, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm1		/* SR */

	/* UL, FL */
	vmovsd	(%r8), %xmm2
	vmovsd	8(%r8), %xmm3
	vmovsd	16(%r8), %xmm4
	vmovsd	24(%r8), %xmm5
	vmovsd	%xmm2, -256(%rbp)
	vmulsd	%xmm3, %xmm2, %xmm6
	vmovsd	%xmm6, -248(%rbp)
	vmulsd	%xmm4, %xmm2, %xmm7
	vmovsd	%xmm7, -240(%rbp)
	vmulsd	%xmm5, %xmm2, %xmm7
	vmovsd	%xmm7, -232(%rbp)
	vmulsd	%xmm3, %xmm3, %xmm7
	vmulsd	%xmm4, %xmm4, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7
	vmulsd	%xmm5, %xmm5, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7
	vmovsd	.LChalf(%rip), %xmm9
	vmulsd	%xmm2, %xmm9, %xmm9
	vmulsd	%xmm7, %xmm9, %xmm9
	vaddsd	48(%r8), %xmm9, %xmm9		/* UL[4] */
	vmovsd	%xmm9, -224(%rbp)
	vmovsd	%xmm6, -336(%rbp)		/* FL[0] */
	vmulsd	%xmm3, %xmm6, %xmm7
	vaddsd	32(%r8), %xmm7, %xmm7
	vmovsd	%xmm7, -328(%rbp)
	vmulsd	%xmm4, %xmm6, %xmm7
	vmovsd	%xmm7, -320(%rbp)
	vmulsd	%xmm5, %xmm6, %xmm7
	vmovsd	%xmm7, -312(%rbp)
	vaddsd	32(%r8), %xmm9, %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vmovsd	%xmm7, -304(%rbp)		/* FL[4] */

	/* UR, FR */
	vmovsd	(%r9), %xmm2
	vmovsd	8(%r9), %xmm3
	vmovsd	16(%r9), %xmm4
	vmovsd	24(%r9), %xmm5
	vmovsd	%xmm2, -296(%rbp)
	vmulsd	%xmm3, %xmm2, %xmm6
	vmovsd	%xmm6, -288(%rbp)
	vmulsd	%xmm4, %xmm2, %xmm7
	vmovsd	%xmm7, -280(%rbp)
	vmulsd	%xmm5, %xmm2, %xmm7
	vmovsd	%xmm7, -272(%rbp)
	vmulsd	%xmm3, %xmm3, %xmm7
	vmulsd	%xmm4, %xmm4, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7
	vmulsd	%xmm5, %xmm5, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7
	vmovsd	.LChalf(%rip), %xmm9
	vmulsd	%xmm2, %xmm9, %xmm9
	vmulsd	%xmm7, %xmm9, %xmm9
	vaddsd	48(%r9), %xmm9, %xmm9		/* UR[4] */
	vmovsd	%xmm9, -264(%rbp)
	vmovsd	%xmm6, -376(%rbp)		/* FR[0] */
	vmulsd	%xmm3, %xmm6, %xmm7
	vaddsd	32(%r9), %xmm7, %xmm7
	vmovsd	%xmm7, -368(%rbp)
	vmulsd	%xmm4, %xmm6, %xmm7
	vmovsd	%xmm7, -360(%rbp)
	vmulsd	%xmm5, %xmm6, %xmm7
	vmovsd	%xmm7, -352(%rbp)
	vaddsd	32(%r9), %xmm9, %xmm7
	vmulsd	%xmm3, %xmm7, %xmm7
	vmovsd	%xmm7, -344(%rbp)		/* FR[4] */

	testl	%r11d, %r11d
	je	.Lrm_hllc

	/* ---------------- HLL ---------------- */
	vxorpd	%xmm8, %xmm8, %xmm8
	vcomisd	%xmm8, %xmm0
	ja	.Lrm_copyFL
	vcomisd	%xmm8, %xmm1
	jb	.Lrm_copyFR
	vsubsd	%xmm0, %xmm1, %xmm9		/* SR-SL */
	vmulsd	%xmm0, %xmm1, %xmm10		/* SR*SL */
	xorl	%edx, %edx
.Lrm_hloop:
	vmovsd	-336(%rbp,%rdx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	-376(%rbp,%rdx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmovsd	-296(%rbp,%rdx,8), %xmm3
	vsubsd	-256(%rbp,%rdx,8), %xmm3, %xmm3
	vmulsd	%xmm10, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vdivsd	%xmm9, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rdx,8)
	incq	%rdx
	cmpq	$5, %rdx
	jl	.Lrm_hloop
	ret

.Lrm_copyFL:
	xorl	%edx, %edx
.Lrm_cfl:
	vmovsd	-336(%rbp,%rdx,8), %xmm2
	vmovsd	%xmm2, (%rcx,%rdx,8)
	incq	%rdx
	cmpq	$5, %rdx
	jl	.Lrm_cfl
	ret

.Lrm_copyFR:
	xorl	%edx, %edx
.Lrm_cfr:
	vmovsd	-376(%rbp,%rdx,8), %xmm2
	vmovsd	%xmm2, (%rcx,%rdx,8)
	incq	%rdx
	cmpq	$5, %rdx
	jl	.Lrm_cfr
	ret

	/* ---------------- HLLC ---------------- */
.Lrm_hllc:
	vxorpd	%xmm8, %xmm8, %xmm8
	vcomisd	%xmm8, %xmm0
	jae	.Lrm_copyFL			/* SL >= 0 */
	vmovsd	(%r9), %xmm2			/* rR */
	vmovsd	8(%r9), %xmm3			/* uR */
	vmovsd	(%r8), %xmm4			/* rL */
	vmovsd	8(%r8), %xmm5			/* uL */
	vsubsd	%xmm3, %xmm1, %xmm6		/* nR = SR-uR */
	vsubsd	%xmm5, %xmm0, %xmm7		/* nL = SL-uL */
	vmulsd	%xmm3, %xmm2, %xmm9
	vmulsd	%xmm6, %xmm9, %xmm9
	vmulsd	%xmm5, %xmm4, %xmm10
	vmulsd	%xmm7, %xmm10, %xmm10
	vsubsd	%xmm10, %xmm9, %xmm9
	vaddsd	32(%r8), %xmm9, %xmm9
	vsubsd	32(%r9), %xmm9, %xmm9		/* numerator */
	vmulsd	%xmm6, %xmm2, %xmm10
	vmulsd	%xmm7, %xmm4, %xmm11
	vsubsd	%xmm11, %xmm10, %xmm10		/* denominator */
	vdivsd	%xmm10, %xmm9, %xmm12		/* qs */
	vmulsd	%xmm7, %xmm4, %xmm11		/* rL*nL */
	vsubsd	%xmm5, %xmm12, %xmm13
	vmulsd	%xmm13, %xmm11, %xmm11
	vaddsd	32(%r8), %xmm11, %xmm11		/* ps */
	vcomisd	%xmm8, %xmm12
	jb	.Lrm_qsneg

	/* left star state */
	vsubsd	%xmm12, %xmm0, %xmm13		/* dL */
	vmovsd	-256(%rbp), %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vdivsd	%xmm13, %xmm2, %xmm2
	vmovsd	%xmm2, -416(%rbp)
	vmulsd	%xmm12, %xmm2, %xmm3
	vmovsd	%xmm3, -408(%rbp)
	vmovsd	-240(%rbp), %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vdivsd	%xmm13, %xmm2, %xmm2
	vmovsd	%xmm2, -400(%rbp)
	vmovsd	-232(%rbp), %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vdivsd	%xmm13, %xmm2, %xmm2
	vmovsd	%xmm2, -392(%rbp)
	vmovsd	-224(%rbp), %xmm2
	vmulsd	%xmm7, %xmm2, %xmm2
	vdivsd	%xmm13, %xmm2, %xmm2
	vmulsd	%xmm12, %xmm11, %xmm3		/* ps*qs */
	vmovsd	32(%r8), %xmm4
	vmulsd	%xmm5, %xmm4, %xmm4		/* pL*uL */
	vsubsd	%xmm4, %xmm3, %xmm3
	vdivsd	%xmm13, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, -384(%rbp)
	leaq	-256(%rbp), %rsi
	leaq	-336(%rbp), %rdi
	jmp	.Lrm_fin

.Lrm_qsneg:
	vcomisd	%xmm8, %xmm1
	jb	.Lrm_copyFR			/* SR < 0 */
	vsubsd	%xmm12, %xmm1, %xmm13		/* dR */
	vmovsd	-296(%rbp), %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vdivsd	%xmm13, %xmm2, %xmm2
	vmovsd	%xmm2, -416(%rbp)
	vmulsd	%xmm12, %xmm2, %xmm4
	vmovsd	%xmm4, -408(%rbp)
	vmovsd	-280(%rbp), %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vdivsd	%xmm13, %xmm2, %xmm2
	vmovsd	%xmm2, -400(%rbp)
	vmovsd	-272(%rbp), %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vdivsd	%xmm13, %xmm2, %xmm2
	vmovsd	%xmm2, -392(%rbp)
	vmovsd	-264(%rbp), %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vdivsd	%xmm13, %xmm2, %xmm2
	vmulsd	%xmm12, %xmm11, %xmm4		/* ps*qs */
	vmovsd	32(%r9), %xmm9
	vmulsd	%xmm3, %xmm9, %xmm9		/* pR*uR */
	vsubsd	%xmm9, %xmm4, %xmm4
	vdivsd	%xmm13, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, -384(%rbp)
	leaq	-296(%rbp), %rsi
	leaq	-376(%rbp), %rdi
	vmovapd	%xmm1, %xmm0			/* S = SR */

.Lrm_fin:
	xorl	%edx, %edx
.Lrm_finloop:
	vmovsd	-416(%rbp,%rdx,8), %xmm2
	vsubsd	(%rsi,%rdx,8), %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdi,%rdx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rdx,8)
	incq	%rdx
	cmpq	$5, %rdx
	jl	.Lrm_finloop
	ret

	.size	spark_faceflux, .-spark_faceflux

	.section	.rodata
	.align	16
.LCabs:		.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.align	16
.LCsign:	.quad	0x8000000000000000, 0x0000000000000000
	.align	8
.LCone:		.quad	0x3ff0000000000000	/* 1.0  */
.LCtwo:		.quad	0x4000000000000000	/* 2.0  */
.LCthree:	.quad	0x4008000000000000	/* 3.0  */
.LCfour:	.quad	0x4010000000000000	/* 4.0  */
.LChalf:	.quad	0x3fe0000000000000	/* 0.5  */
.LCquarter:	.quad	0x3fd0000000000000	/* 0.25 */
.LC085:		.quad	0x3feb333333333333	/* 0.85 */
.LC075:		.quad	0x3fe8000000000000	/* 0.75 */
.LC01:		.quad	0x3fb999999999999a	/* 0.1  */
.LC06:		.quad	0x3fe3333333333333	/* 0.6  */
.LC03:		.quad	0x3fd3333333333333	/* 0.3  */
.LC5:		.quad	0x4014000000000000	/* 5.0  */
.LC6:		.quad	0x4018000000000000	/* 6.0  */
.LC7:		.quad	0x401c000000000000	/* 7.0  */
.LC11:		.quad	0x4026000000000000	/* 11.0 */
.LC12:		.quad	0x4028000000000000	/* 12.0 */
.LC13:		.quad	0x402a000000000000	/* 13.0 */
.LCeps:		.quad	0x38754484932d2e72	/* 1e-36 */
.LCeps99:	.double	1e-99
	.section	.note.GNU-stack,"",@progbits
