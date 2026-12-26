/* ni_flattening: flattening coefficient for a 1-D hydro sweep
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *     rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -2 .. n+1, Q(i,v) = q[7*(i+2)+v]
 *           -> byte address of cell i, field v  =  q + 56*(i+2) + 8*v
 *   DENS 0, VELX 8, VELY 16, VELZ 24, PRES 32, GAMC 40, RHOE 48
 *
 * Main loop processes 4 cells per iteration with AVX/AVX2 (256 bit),
 * a scalar epilogue handles the remaining 0..3 cells.  All ternaries are
 * mapped onto min/max with the C operand order so that even the NaN /
 * signed-zero behaviour matches the reference code.
 */

	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	testq	%rdi, %rdi
	jle	.Lret

	leaq	112(%rsi), %rax		/* %rax = &Q(0,DENS)  = q + 56*2 */
	movq	%rdi, %rcx		/* remaining cell count         */

	/* ---- constants ---- */
	vmovapd	.LCabs(%rip), %ymm15		/* |x| mask           */
	vbroadcastsd .LC1e99(%rip), %ymm13	/* 1e-99              */
	vbroadcastsd .LC085(%rip), %ymm12	/* 0.85               */
	vbroadcastsd .LC010(%rip), %ymm11	/* 0.10               */
	vbroadcastsd .LC075(%rip), %ymm10	/* 0.75               */
	vbroadcastsd .LC2(%rip),  %ymm9		/* 2.0  (== /0.50)    */
	vbroadcastsd .LC1(%rip),  %ymm14	/* 1.0                */
	vxorpd	%xmm8, %xmm8, %xmm8		/* 0.0                */
	vmovupd	.LCnum(%rip), %xmm6		/* [0.85, 0.75]       */
	vmovupd	.LCden(%rip), %xmm7		/* [0.10, 0.50]       */

	cmpq	$4, %rcx
	jb	.Ltail

/* ===================== 4 cells per iteration ===================== */
	.p2align 4
.Lloop4:
	/* S0 = [P(i-2),P(i-1),P(i),P(i+1)] */
	vmovsd	-80(%rax), %xmm0
	vmovhpd	-24(%rax), %xmm0, %xmm0
	vmovsd	32(%rax), %xmm1
	vmovhpd	88(%rax), %xmm1, %xmm1
	vinsertf128 $1, %xmm1, %ymm0, %ymm0

	/* S1 = [P(i+2),P(i+3),P(i+4),P(i+5)] */
	vmovsd	144(%rax), %xmm1
	vmovhpd	200(%rax), %xmm1, %xmm1
	vmovsd	256(%rax), %xmm2
	vmovhpd	312(%rax), %xmm2, %xmm2
	vinsertf128 $1, %xmm2, %ymm1, %ymm1

	/* T = pres = [P(i) .. P(i+3)] */
	vperm2f128 $0x21, %ymm1, %ymm0, %ymm2
	/* pB = [P(i-1) .. P(i+2)] */
	vshufpd	$0x5, %ymm2, %ymm0, %ymm3
	/* pA = [P(i+1) .. P(i+4)] */
	vshufpd	$0x5, %ymm1, %ymm2, %ymm4

	/* dp = |pA - pB| */
	vsubpd	%ymm3, %ymm4, %ymm4
	vandpd	%ymm15, %ymm4, %ymm4
	/* dp2 = |S1 - S0| ; d2m = dp2 > 1e-99 ? dp2 : 1e-99 */
	vsubpd	%ymm0, %ymm1, %ymm1
	vandpd	%ymm15, %ymm1, %ymm1
	vmaxpd	%ymm13, %ymm1, %ymm1

	/* gamc(i..i+3) */
	vmovsd	40(%rax), %xmm0
	vmovhpd	96(%rax), %xmm0, %xmm0
	vmovsd	152(%rax), %xmm5
	vmovhpd	208(%rax), %xmm5, %xmm5
	vinsertf128 $1, %xmm5, %ymm0, %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0		/* gamc * pres */

	vdivpd	%ymm1, %ymm4, %ymm2		/* b = dp / d2m        */
	vdivpd	%ymm0, %ymm4, %ymm3		/* z = dp / (gamc*p)   */

	vsubpd	%ymm2, %ymm12, %ymm2		/* 0.85 - b            */
	vdivpd	%ymm11, %ymm2, %ymm2		/* a = (0.85-b)/0.10   */
	vsubpd	%ymm3, %ymm10, %ymm3		/* 0.75 - z            */
	vmulpd	%ymm9, %ymm3, %ymm3		/* fz = (0.75-z)/0.50  */

	vminpd	%ymm14, %ymm2, %ymm2		/* a < 1 ? a : 1       */
	vmaxpd	%ymm8, %ymm2, %ymm2		/* a > 0 ? a : 0       */
	vminpd	%ymm14, %ymm3, %ymm3		/* fz < 1 ? fz : 1     */
	vmaxpd	%ymm3, %ymm2, %ymm2		/* cand = a > fz ? a : fz */

	/* velx(i..i+3) and velx(i+1..i+4) */
	vmovsd	8(%rax), %xmm0
	vmovhpd	64(%rax), %xmm0, %xmm0
	vmovsd	120(%rax), %xmm5
	vmovhpd	176(%rax), %xmm5, %xmm5
	vinsertf128 $1, %xmm5, %ymm0, %ymm0
	vmovsd	64(%rax), %xmm1
	vmovhpd	120(%rax), %xmm1, %xmm1
	vmovsd	176(%rax), %xmm5
	vmovhpd	232(%rax), %xmm5, %xmm5
	vinsertf128 $1, %xmm5, %ymm1, %ymm1

	vcmpltpd %ymm0, %ymm1, %ymm1		/* velx(i+1) < velx(i) */
	vblendvpd %ymm1, %ymm2, %ymm14, %ymm2	/* mask ? cand : 1.0   */
	vmovupd	%ymm2, (%rdx)

	addq	$224, %rax			/* 4 cells * 56 bytes  */
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lloop4

/* ========================= scalar tail ========================== */
.Ltail:
	testq	%rcx, %rcx
	je	.Lout
	.p2align 4
.Lloop1:
	vmovsd	88(%rax), %xmm0
	vsubsd	-24(%rax), %xmm0, %xmm0		/* P(i+1)-P(i-1) */
	vandpd	%xmm15, %xmm0, %xmm0		/* dp            */
	vmovsd	144(%rax), %xmm1
	vsubsd	-80(%rax), %xmm1, %xmm1		/* P(i+2)-P(i-2) */
	vandpd	%xmm15, %xmm1, %xmm1		/* dp2           */
	vmaxsd	%xmm13, %xmm1, %xmm1		/* d2m           */
	vmovsd	40(%rax), %xmm2
	vmulsd	32(%rax), %xmm2, %xmm2		/* gamc*pres     */
	vunpcklpd %xmm2, %xmm1, %xmm1		/* [d2m, gamc*p] */
	vmovddup %xmm0, %xmm0			/* [dp, dp]      */
	vdivpd	%xmm1, %xmm0, %xmm0		/* [b, z]        */
	vsubpd	%xmm0, %xmm6, %xmm0		/* [0.85-b, 0.75-z] */
	vdivpd	%xmm7, %xmm0, %xmm0		/* [a_raw, fz_raw]  */
	vminpd	%xmm14, %xmm0, %xmm0		/* min(.,1) both    */
	vmaxpd	%xmm8, %xmm0, %xmm0		/* max(.,0) both    */
	vunpckhpd %xmm0, %xmm0, %xmm1		/* fz -> low lane   */
	vmaxsd	%xmm1, %xmm0, %xmm0		/* cand = max(a,fz) */
	vmovsd	64(%rax), %xmm3
	vcmpltsd 8(%rax), %xmm3, %xmm3		/* velx(i+1)<velx(i) */
	vblendvpd %xmm3, %xmm0, %xmm14, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$56, %rax
	addq	$8, %rdx
	decq	%rcx
	jne	.Lloop1

.Lout:
	vzeroupper
.Lret:
	ret
	.size	ni_flattening, .-ni_flattening

	.section .rodata
	.p2align 5
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 4
.LCnum:
	.double	0.85
	.double	0.75
.LCden:
	.double	0.10
	.double	0.50
.LC1e99:
	.double	1e-99
.LC085:
	.double	0.85
.LC010:
	.double	0.10
.LC075:
	.double	0.75
.LC2:
	.double	2.0
.LC1:
	.double	1.0

	.section .note.GNU-stack,"",@progbits
