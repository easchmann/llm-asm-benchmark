/* spark_faceflux.S -- x86-64 (System V, GNU as, AT&T syntax) */
	.file	"spark_faceflux.S"
	.text
	.p2align 4
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$536, %rsp

	movq	%rdi, %r14		/* n */
	movq	%rsi, %rbx		/* q */
	movq	%rdx, %rbp		/* shock */
	movq	%rcx, %r13		/* hybrid */
	movq	%r8,  %r12		/* flux */

	movsd	%xmm0, 0(%rsp)		/* tiny */
	movsd	%xmm1, 8(%rsp)		/* smalldens */
	movsd	%xmm2, 16(%rsp)		/* smallpres */
	movsd	%xmm3, 24(%rsp)		/* cvisc */

	movsd	.LC_085(%rip), %xmm0
	subsd	.LC_075(%rip), %xmm0
	movsd	%xmm0, 32(%rsp)		/* (0.85-0.75) */

	movsd	.LC_13(%rip), %xmm0
	divsd	.LC_12(%rip), %xmm0
	movsd	%xmm0, 56(%rsp)		/* 13/12 */

	leaq	168(%rbx), %r11		/* &q[7*(f-1+4)] : base of cell f-1 */
	xorq	%r15, %r15		/* f = 0 */

.Lface:

/* ===================== flattening coefficient ===================== */
	movq	%r11, %rdx
	leaq	40(%rsp), %rsi		/* flat[0], flat[1] */
	xorq	%r9, %r9
.Lflat_cell:
	movsd	.LC_one(%rip), %xmm10	/* m = 1 */
	movq	$-7, %rax		/* cell offset / 8: -7, 0, +7 */
.Lflat_j:
	/* d1 = |p[j+1] - p[j-1]| */
	movsd	88(%rdx,%rax,8), %xmm1
	vsubsd	-24(%rdx,%rax,8), %xmm1, %xmm1
	movsd	.LC_zero(%rip), %xmm15
	vsubsd	%xmm1, %xmm15, %xmm15
	vmaxsd	%xmm15, %xmm1, %xmm1
	/* d2 = |p[j+2] - p[j-2]| */
	movsd	144(%rdx,%rax,8), %xmm2
	vsubsd	-80(%rdx,%rax,8), %xmm2, %xmm2
	movsd	.LC_zero(%rip), %xmm15
	vsubsd	%xmm2, %xmm15, %xmm15
	vmaxsd	%xmm15, %xmm2, %xmm2
	/* beta = d1 / max(d2, 1e-99) */
	vmaxsd	.LC_1e99(%rip), %xmm2, %xmm3
	vdivsd	%xmm3, %xmm1, %xmm4
	/* z = d1 / (gamma[j] * p[j]) */
	movsd	40(%rdx,%rax,8), %xmm5
	vmulsd	32(%rdx,%rax,8), %xmm5, %xmm5
	vdivsd	%xmm5, %xmm1, %xmm6
	/* g = max(0, min(1, (0.85-beta)/(0.85-0.75))) */
	movsd	.LC_085(%rip), %xmm7
	vsubsd	%xmm4, %xmm7, %xmm7
	vdivsd	32(%rsp), %xmm7, %xmm7
	vminsd	.LC_one(%rip), %xmm7, %xmm7
	vmaxsd	.LC_zero(%rip), %xmm7, %xmm7
	/* if (u[j+1] < u[j-1]) */
	movsd	64(%rdx,%rax,8), %xmm8
	vcomisd	-48(%rdx,%rax,8), %xmm8
	jae	.Lflat_noinc
	movsd	.LC_075(%rip), %xmm9
	vsubsd	%xmm6, %xmm9, %xmm9	/* 0.75 - z */
	vaddsd	%xmm9, %xmm9, %xmm9	/* / (0.75-0.25) */
	vminsd	.LC_one(%rip), %xmm9, %xmm9
	vmaxsd	.LC_zero(%rip), %xmm9, %xmm9
	vmaxsd	%xmm9, %xmm7, %xmm7
	jmp	.Lflat_got
.Lflat_noinc:
	movsd	.LC_one(%rip), %xmm7	/* g = 1 */
.Lflat_got:
	vminsd	%xmm7, %xmm10, %xmm10
	addq	$7, %rax
	cmpq	$7, %rax
	jle	.Lflat_j

	movsd	%xmm10, (%rsi)
	addq	$56, %rdx
	addq	$8, %rsi
	addq	$1, %r9
	cmpq	$2, %r9
	jb	.Lflat_cell

/* ===================== WENO5 face states ========================= */
	xorq	%r8, %r8		/* ci: 0 -> cell f-1, 1 -> cell f */
.Lci_loop:
	movq	%r11, %rdx
	imulq	$56, %r8, %rax
	addq	%rax, %rdx		/* base of cell c */

	leaq	64(%rsp), %rsi		/* right state buffer */
	leaq	224(%rsp), %rax
	testq	%r8, %r8
	cmovne	%rax, %rsi		/* ci=1 -> scratch */

	leaq	280(%rsp), %rdi		/* left state buffer */
	leaq	120(%rsp), %rax
	testq	%r8, %r8
	cmovne	%rax, %rdi

	movsd	40(%rsp,%r8,8), %xmm13	/* flat[c] */
	xorq	%r9, %r9		/* k = 0 .. 6 */
.Lkloop:
	movsd	-112(%rdx), %xmm0	/* s0 */
	movsd	-56(%rdx),  %xmm1	/* s1 */
	movsd	0(%rdx),    %xmm2	/* s2 */
	movsd	56(%rdx),   %xmm3	/* s3 */
	movsd	112(%rdx),  %xmm4	/* s4 */

	/* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
	movsd	%xmm1, %xmm8
	vaddsd	%xmm8, %xmm8, %xmm8
	vsubsd	%xmm8, %xmm0, %xmm8
	vaddsd	%xmm2, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm5
	vmulsd	56(%rsp), %xmm5, %xmm5
	vmulsd	.LC_four(%rip), %xmm1, %xmm8
	vsubsd	%xmm8, %xmm0, %xmm8
	vmulsd	.LC_three(%rip), %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC_quarter(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm5, %xmm5

	/* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
	movsd	%xmm2, %xmm8
	vaddsd	%xmm8, %xmm8, %xmm8
	vsubsd	%xmm8, %xmm1, %xmm8
	vaddsd	%xmm3, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm6
	vmulsd	56(%rsp), %xmm6, %xmm6
	vsubsd	%xmm3, %xmm1, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC_quarter(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6

	/* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
	movsd	%xmm3, %xmm8
	vaddsd	%xmm8, %xmm8, %xmm8
	vsubsd	%xmm8, %xmm2, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm7
	vmulsd	56(%rsp), %xmm7, %xmm7
	vmulsd	.LC_three(%rip), %xmm2, %xmm8
	vmulsd	.LC_four(%rip), %xmm3, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC_quarter(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7

	/* tau = |b1-b3| */
	vsubsd	%xmm7, %xmm5, %xmm8
	movsd	.LC_zero(%rip), %xmm9
	vsubsd	%xmm8, %xmm9, %xmm9
	vmaxsd	%xmm9, %xmm8, %xmm8

	/* ck = 1 + tau/(bk+1e-36) */
	vaddsd	.LC_eps36(%rip), %xmm5, %xmm5
	vdivsd	%xmm5, %xmm8, %xmm5
	vaddsd	.LC_one(%rip), %xmm5, %xmm5
	vaddsd	.LC_eps36(%rip), %xmm6, %xmm6
	vdivsd	%xmm6, %xmm8, %xmm6
	vaddsd	.LC_one(%rip), %xmm6, %xmm6
	vaddsd	.LC_eps36(%rip), %xmm7, %xmm7
	vdivsd	%xmm7, %xmm8, %xmm7
	vaddsd	.LC_one(%rip), %xmm7, %xmm7

	/* ------- right state, d = (0.1,0.6,0.3) ------- */
	vmulsd	.LC_p01(%rip), %xmm5, %xmm9
	vmulsd	.LC_p06(%rip), %xmm6, %xmm10
	vmulsd	.LC_p03(%rip), %xmm7, %xmm11
	movsd	%xmm9, %xmm12
	vaddsd	%xmm10, %xmm12, %xmm12
	vaddsd	%xmm11, %xmm12, %xmm12
	vdivsd	%xmm12, %xmm9,  %xmm9
	vdivsd	%xmm12, %xmm10, %xmm10
	vdivsd	%xmm12, %xmm11, %xmm11

	vaddsd	%xmm0, %xmm0, %xmm8			/* 2*s0 */
	vmulsd	.LC_seven(%rip), %xmm1, %xmm14
	vsubsd	%xmm14, %xmm8, %xmm8
	vmulsd	.LC_eleven(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm8, %xmm8
	vmulsd	%xmm9, %xmm8, %xmm8
	vdivsd	.LC_six(%rip), %xmm8, %xmm8
	movsd	%xmm8, %xmm14

	vmulsd	.LC_five(%rip), %xmm2, %xmm15		/* -s1+5s2+2s3 */
	vaddsd	%xmm3, %xmm3, %xmm8
	vaddsd	%xmm8, %xmm15, %xmm15
	vsubsd	%xmm1, %xmm15, %xmm15
	vmulsd	%xmm10, %xmm15, %xmm15
	vdivsd	.LC_six(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm14, %xmm14

	vaddsd	%xmm2, %xmm2, %xmm15			/* 2s2+5s3-s4 */
	vmulsd	.LC_five(%rip), %xmm3, %xmm8
	vaddsd	%xmm8, %xmm15, %xmm15
	vsubsd	%xmm4, %xmm15, %xmm15
	vmulsd	%xmm11, %xmm15, %xmm15
	vdivsd	.LC_six(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm14, %xmm14

	movsd	.LC_one(%rip), %xmm15
	vsubsd	%xmm13, %xmm15, %xmm15
	vmulsd	%xmm2, %xmm15, %xmm15
	vmulsd	%xmm13, %xmm14, %xmm14
	vaddsd	%xmm15, %xmm14, %xmm14
	movsd	%xmm14, (%rsi)

	/* ------- left state, d = (0.3,0.6,0.1) ------- */
	vmulsd	.LC_p03(%rip), %xmm5, %xmm9
	vmulsd	.LC_p06(%rip), %xmm6, %xmm10
	vmulsd	.LC_p01(%rip), %xmm7, %xmm11
	movsd	%xmm9, %xmm12
	vaddsd	%xmm10, %xmm12, %xmm12
	vaddsd	%xmm11, %xmm12, %xmm12
	vdivsd	%xmm12, %xmm9,  %xmm9
	vdivsd	%xmm12, %xmm10, %xmm10
	vdivsd	%xmm12, %xmm11, %xmm11

	vmulsd	.LC_five(%rip), %xmm1, %xmm8		/* -s0+5s1+2s2 */
	vaddsd	%xmm2, %xmm2, %xmm15
	vaddsd	%xmm15, %xmm8, %xmm8
	vsubsd	%xmm0, %xmm8, %xmm8
	vmulsd	%xmm9, %xmm8, %xmm8
	vdivsd	.LC_six(%rip), %xmm8, %xmm8
	movsd	%xmm8, %xmm14

	vaddsd	%xmm1, %xmm1, %xmm8			/* 2s1+5s2-s3 */
	vmulsd	.LC_five(%rip), %xmm2, %xmm15
	vaddsd	%xmm15, %xmm8, %xmm8
	vsubsd	%xmm3, %xmm8, %xmm8
	vmulsd	%xmm10, %xmm8, %xmm8
	vdivsd	.LC_six(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm14, %xmm14

	vmulsd	.LC_eleven(%rip), %xmm2, %xmm8		/* 11s2-7s3+2s4 */
	vmulsd	.LC_seven(%rip), %xmm3, %xmm15
	vsubsd	%xmm15, %xmm8, %xmm8
	vaddsd	%xmm4, %xmm4, %xmm15
	vaddsd	%xmm15, %xmm8, %xmm8
	vmulsd	%xmm11, %xmm8, %xmm8
	vdivsd	.LC_six(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm14, %xmm14

	movsd	.LC_one(%rip), %xmm15
	vsubsd	%xmm13, %xmm15, %xmm15
	vmulsd	%xmm2, %xmm15, %xmm15
	vmulsd	%xmm13, %xmm14, %xmm14
	vaddsd	%xmm15, %xmm14, %xmm14
	movsd	%xmm14, (%rdi)

	/* limiter: if ((r-s2)*(s2-l) <= 0) r = l = s2 */
	movsd	(%rsi), %xmm8
	vsubsd	%xmm2, %xmm8, %xmm8
	movsd	(%rdi), %xmm9
	movsd	%xmm2, %xmm10
	vsubsd	%xmm9, %xmm10, %xmm10
	vmulsd	%xmm10, %xmm8, %xmm8
	vcomisd	.LC_zero(%rip), %xmm8
	ja	.Lno_lim
	movsd	%xmm2, (%rsi)
	movsd	%xmm2, (%rdi)
.Lno_lim:
	addq	$8, %rdx
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$1, %r9
	cmpq	$7, %r9
	jb	.Lkloop

	addq	$1, %r8
	cmpq	$2, %r8
	jb	.Lci_loop

/* clamp rho and p of the face states */
	movsd	64(%rsp), %xmm0
	vmaxsd	8(%rsp), %xmm0, %xmm0
	movsd	%xmm0, 64(%rsp)
	movsd	96(%rsp), %xmm0
	vmaxsd	16(%rsp), %xmm0, %xmm0
	movsd	%xmm0, 96(%rsp)
	movsd	120(%rsp), %xmm0
	vmaxsd	8(%rsp), %xmm0, %xmm0
	movsd	%xmm0, 120(%rsp)
	movsd	152(%rsp), %xmm0
	vmaxsd	16(%rsp), %xmm0, %xmm0
	movsd	%xmm0, 152(%rsp)

/* -------------------- tiny check -------------------------------- */
	movsd	64(%rsp), %xmm0
	vcomisd	.LC_zero(%rip), %xmm0
	jbe	.Lchk1
	vcomisd	0(%rsp), %xmm0
	jb	.Lzero_flux
.Lchk1:
	movsd	96(%rsp), %xmm0
	vcomisd	.LC_zero(%rip), %xmm0
	jbe	.Lchk2
	vcomisd	0(%rsp), %xmm0
	jb	.Lzero_flux
.Lchk2:
	movsd	120(%rsp), %xmm0
	vcomisd	.LC_zero(%rip), %xmm0
	jbe	.Lchk3
	vcomisd	0(%rsp), %xmm0
	jb	.Lzero_flux
.Lchk3:
	movsd	152(%rsp), %xmm0
	vcomisd	.LC_zero(%rip), %xmm0
	jbe	.Lchk4
	vcomisd	0(%rsp), %xmm0
	jb	.Lzero_flux
.Lchk4:

/* ---------------- Riemann: SL, SR ------------------------------- */
	movsd	104(%rsp), %xmm0
	vmulsd	96(%rsp), %xmm0, %xmm0
	vdivsd	64(%rsp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0		/* cL */

	movsd	160(%rsp), %xmm1
	vmulsd	152(%rsp), %xmm1, %xmm1
	vdivsd	120(%rsp), %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1		/* cR */

	movsd	72(%rsp), %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	movsd	128(%rsp), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vminsd	%xmm3, %xmm2, %xmm4		/* SL */
	movsd	%xmm4, 216(%rsp)

	movsd	72(%rsp), %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	movsd	128(%rsp), %xmm3
	vaddsd	%xmm1, %xmm3, %xmm3
	vmaxsd	%xmm3, %xmm2, %xmm5		/* SR */
	movsd	%xmm5, 224(%rsp)

/* ---------------- U_L, F_L ------------------------------------- */
	movsd	64(%rsp), %xmm0
	movsd	%xmm0, 336(%rsp)
	movsd	72(%rsp), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm2
	movsd	%xmm2, 344(%rsp)
	movsd	80(%rsp), %xmm3
	vmulsd	%xmm3, %xmm0, %xmm4
	movsd	%xmm4, 352(%rsp)
	movsd	88(%rsp), %xmm5
	vmulsd	%xmm5, %xmm0, %xmm6
	movsd	%xmm6, 360(%rsp)
	vmulsd	%xmm1, %xmm1, %xmm7
	vmulsd	%xmm3, %xmm3, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm5, %xmm5, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	.LC_half(%rip), %xmm0, %xmm8
	vmulsd	%xmm7, %xmm8, %xmm8
	vaddsd	112(%rsp), %xmm8, %xmm8
	movsd	%xmm8, 368(%rsp)

	movsd	%xmm2, 376(%rsp)
	vmulsd	%xmm1, %xmm2, %xmm9
	vaddsd	96(%rsp), %xmm9, %xmm9
	movsd	%xmm9, 384(%rsp)
	vmulsd	%xmm3, %xmm2, %xmm10
	movsd	%xmm10, 392(%rsp)
	vmulsd	%xmm5, %xmm2, %xmm11
	movsd	%xmm11, 400(%rsp)
	vaddsd	96(%rsp), %xmm8, %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12
	movsd	%xmm12, 408(%rsp)

/* ---------------- U_R, F_R ------------------------------------- */
	movsd	120(%rsp), %xmm0
	movsd	%xmm0, 416(%rsp)
	movsd	128(%rsp), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm2
	movsd	%xmm2, 424(%rsp)
	movsd	136(%rsp), %xmm3
	vmulsd	%xmm3, %xmm0, %xmm4
	movsd	%xmm4, 432(%rsp)
	movsd	144(%rsp), %xmm5
	vmulsd	%xmm5, %xmm0, %xmm6
	movsd	%xmm6, 440(%rsp)
	vmulsd	%xmm1, %xmm1, %xmm7
	vmulsd	%xmm3, %xmm3, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm5, %xmm5, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	.LC_half(%rip), %xmm0, %xmm8
	vmulsd	%xmm7, %xmm8, %xmm8
	vaddsd	168(%rsp), %xmm8, %xmm8
	movsd	%xmm8, 448(%rsp)

	movsd	%xmm2, 456(%rsp)
	vmulsd	%xmm1, %xmm2, %xmm9
	vaddsd	152(%rsp), %xmm9, %xmm9
	movsd	%xmm9, 464(%rsp)
	vmulsd	%xmm3, %xmm2, %xmm10
	movsd	%xmm10, 472(%rsp)
	vmulsd	%xmm5, %xmm2, %xmm11
	movsd	%xmm11, 480(%rsp)
	vaddsd	152(%rsp), %xmm8, %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12
	movsd	%xmm12, 488(%rsp)

/* ---------------- branching ------------------------------------ */
	testq	%r13, %r13
	jz	.Lnohyb
	movq	0(%rbp,%r15,8), %rax		/* shock of cell f-1 */
	orq	8(%rbp,%r15,8), %rax		/* shock of cell f */
	jz	.Lnohyb

	/* hybrid with a shock: HLL */
	movsd	216(%rsp), %xmm4		/* SL */
	vcomisd	.LC_zero(%rip), %xmm4
	ja	.LsetFL
	movsd	224(%rsp), %xmm5		/* SR */
	vcomisd	.LC_zero(%rip), %xmm5
	jb	.LsetFR

	movsd	224(%rsp), %xmm0		/* SR */
	movsd	216(%rsp), %xmm1		/* SL */
	vsubsd	%xmm1, %xmm0, %xmm2		/* SR-SL */
	vmulsd	%xmm0, %xmm1, %xmm7		/* SR*SL */
	xorq	%rax, %rax
.Lhll_loop:
	movsd	376(%rsp,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3		/* SR*FL */
	movsd	456(%rsp,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4		/* SL*FR */
	vsubsd	%xmm4, %xmm3, %xmm3
	movsd	416(%rsp,%rax,8), %xmm4
	vsubsd	336(%rsp,%rax,8), %xmm4, %xmm4	/* UR-UL */
	vmulsd	%xmm7, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3
	movsd	%xmm3, 176(%rsp,%rax,8)
	addq	$1, %rax
	cmpq	$5, %rax
	jb	.Lhll_loop
	jmp	.Lvisc

.Lnohyb:
	movsd	216(%rsp), %xmm4		/* SL */
	vcomisd	.LC_zero(%rip), %xmm4
	jae	.LsetFL				/* SL >= 0 -> F = F_L */

	/* ------- quasi-star state ---------------- */
.Lstar:
	movsd	224(%rsp), %xmm0		/* SR */
	vsubsd	128(%rsp), %xmm0, %xmm0		/* SR-uR */
	movsd	120(%rsp), %xmm1
	vmulsd	128(%rsp), %xmm1, %xmm1		/* rhoR*uR */
	vmulsd	%xmm0, %xmm1, %xmm1
	movsd	216(%rsp), %xmm2		/* SL */
	vsubsd	72(%rsp), %xmm2, %xmm2		/* SL-uL */
	movsd	64(%rsp), %xmm3
	vmulsd	72(%rsp), %xmm3, %xmm3		/* rhoL*uL */
	vmulsd	%xmm2, %xmm3, %xmm3
	vsubsd	%xmm3, %xmm1, %xmm1
	vaddsd	96(%rsp), %xmm1, %xmm1
	vsubsd	152(%rsp), %xmm1, %xmm1		/* numerator */

	movsd	120(%rsp), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	movsd	64(%rsp), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4		/* denominator */
	vdivsd	%xmm4, %xmm1, %xmm6		/* qs */
	movsd	%xmm6, 240(%rsp)

	movsd	64(%rsp), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vsubsd	72(%rsp), %xmm6, %xmm8		/* qs-uL */
	vmulsd	%xmm8, %xmm7, %xmm7
	vaddsd	96(%rsp), %xmm7, %xmm7		/* ps */
	movsd	%xmm7, 248(%rsp)

	movsd	240(%rsp), %xmm6
	vcomisd	.LC_zero(%rip), %xmm6
	jae	.LuseL
	movsd	224(%rsp), %xmm5
	vcomisd	.LC_zero(%rip), %xmm5
	jae	.LuseR
	jmp	.LsetFR

.LuseL:
	leaq	64(%rsp), %r8			/* state K = L */
	leaq	336(%rsp), %r10			/* U_K */
	leaq	376(%rsp), %r9			/* F_K */
	movsd	216(%rsp), %xmm12		/* S = SL */
	jmp	.Lus_common
.LuseR:
	leaq	120(%rsp), %r8			/* state K = R */
	leaq	416(%rsp), %r10			/* U_K */
	leaq	456(%rsp), %r9			/* F_K */
	movsd	224(%rsp), %xmm12		/* S = SR */

.Lus_common:
	movsd	%xmm12, %xmm0
	vsubsd	8(%r8), %xmm0, %xmm0		/* S - uK */
	movsd	%xmm0, %xmm14
	movsd	0(%r8), %xmm1			/* rhoK */
	vmulsd	%xmm14, %xmm1, %xmm1
	movsd	240(%rsp), %xmm6		/* qs */
	vsubsd	%xmm6, %xmm12, %xmm15		/* d = S-qs */
	vdivsd	%xmm15, %xmm1, %xmm1		/* fact = rhoK*(S-uK)/d */

	movsd	%xmm1, %xmm2			/* Us0 */
	vmulsd	%xmm6, %xmm2, %xmm3		/* Us1 = fact*qs */
	vmulsd	16(%r8), %xmm1, %xmm4		/* Us2 = fact*vK */
	vmulsd	24(%r8), %xmm1, %xmm5		/* Us3 = fact*wK */

	movsd	32(%r10), %xmm8			/* E_K */
	vmulsd	%xmm14, %xmm8, %xmm8
	vdivsd	%xmm15, %xmm8, %xmm8		/* E_K*(S-uK)/d */
	movsd	248(%rsp), %xmm9		/* ps */
	vmulsd	%xmm6, %xmm9, %xmm9		/* ps*qs */
	movsd	32(%r8), %xmm10			/* pK */
	vmulsd	8(%r8), %xmm10, %xmm10		/* pK*uK */
	vsubsd	%xmm10, %xmm9, %xmm9
	vdivsd	%xmm15, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8		/* Us4 */

	movsd	%xmm2, 256(%rsp)
	movsd	%xmm3, 264(%rsp)
	movsd	%xmm4, 272(%rsp)
	movsd	%xmm5, 280(%rsp)
	movsd	%xmm8, 288(%rsp)

	xorq	%rax, %rax
.Lus_loop:
	movsd	256(%rsp,%rax,8), %xmm0
	vsubsd	(%r10,%rax,8), %xmm0, %xmm0	/* Us - U_K */
	vmulsd	%xmm12, %xmm0, %xmm0		/* S*(Us-U_K) */
	vaddsd	(%r9,%rax,8), %xmm0, %xmm0
	movsd	%xmm0, 176(%rsp,%rax,8)
	addq	$1, %rax
	cmpq	$5, %rax
	jb	.Lus_loop
	jmp	.Lvisc

.LsetFL:
	movsd	376(%rsp), %xmm0
	movsd	%xmm0, 176(%rsp)
	movsd	384(%rsp), %xmm0
	movsd	%xmm0, 184(%rsp)
	movsd	392(%rsp), %xmm0
	movsd	%xmm0, 192(%rsp)
	movsd	400(%rsp), %xmm0
	movsd	%xmm0, 200(%rsp)
	movsd	408(%rsp), %xmm0
	movsd	%xmm0, 208(%rsp)
	jmp	.Lvisc

.LsetFR:
	movsd	456(%rsp), %xmm0
	movsd	%xmm0, 176(%rsp)
	movsd	464(%rsp), %xmm0
	movsd	%xmm0, 184(%rsp)
	movsd	472(%rsp), %xmm0
	movsd	%xmm0, 192(%rsp)
	movsd	480(%rsp), %xmm0
	movsd	%xmm0, 200(%rsp)
	movsd	488(%rsp), %xmm0
	movsd	%xmm0, 208(%rsp)
	jmp	.Lvisc

.Lzero_flux:
	movsd	.LC_zero(%rip), %xmm0
	movsd	%xmm0, 176(%rsp)
	movsd	%xmm0, 184(%rsp)
	movsd	%xmm0, 192(%rsp)
	movsd	%xmm0, 200(%rsp)
	movsd	%xmm0, 208(%rsp)

/* ---------------- artificial viscosity -------------------------- */
.Lvisc:
	movq	%r11, %rax			/* base of cell f-1 (A) */
	movsd	8(%rax), %xmm0			/* uA */
	vsubsd	64(%rax), %xmm0, %xmm0		/* uA - uB */
	vmaxsd	.LC_zero(%rip), %xmm0, %xmm0	/* max(-(uB-uA),0) */
	vmulsd	24(%rsp), %xmm0, %xmm0		/* nu */

	/* mass */
	movsd	0(%rax), %xmm1
	vsubsd	56(%rax), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	movsd	176(%rsp), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	movsd	%xmm2, 176(%rsp)

	/* x-momentum */
	movsd	0(%rax), %xmm1
	vmulsd	8(%rax), %xmm1, %xmm1
	movsd	56(%rax), %xmm2
	vmulsd	64(%rax), %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	movsd	184(%rsp), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	movsd	%xmm2, 184(%rsp)

	/* y-momentum */
	movsd	0(%rax), %xmm1
	vmulsd	16(%rax), %xmm1, %xmm1
	movsd	56(%rax), %xmm2
	vmulsd	72(%rax), %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	movsd	192(%rsp), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	movsd	%xmm2, 192(%rsp)

	/* z-momentum */
	movsd	0(%rax), %xmm1
	vmulsd	24(%rax), %xmm1, %xmm1
	movsd	56(%rax), %xmm2
	vmulsd	80(%rax), %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	movsd	200(%rsp), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	movsd	%xmm2, 200(%rsp)

	/* energy: CA4 = rhoA*0.5*(u^2+v^2+w^2) + reA */
	movsd	8(%rax), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	movsd	16(%rax), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	24(%rax), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	0(%rax), %xmm2
	vmulsd	.LC_half(%rip), %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	48(%rax), %xmm2, %xmm2		/* CA4 */

	/* CB4 = rhoB*0.5*(u^2+v^2+w^2) + reB */
	movsd	64(%rax), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	movsd	72(%rax), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	movsd	80(%rax), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	movsd	56(%rax), %xmm4
	vmulsd	.LC_half(%rip), %xmm4, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	104(%rax), %xmm4, %xmm4		/* CB4 */

	vsubsd	%xmm4, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	movsd	208(%rsp), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	movsd	%xmm3, 208(%rsp)

/* ------------------- store the face flux ------------------------ */
	leaq	(%r15,%r15,4), %rax
	leaq	(%r12,%rax,8), %rdx
	movsd	176(%rsp), %xmm0
	movsd	%xmm0, 0(%rdx)
	movsd	184(%rsp), %xmm0
	movsd	%xmm0, 8(%rdx)
	movsd	192(%rsp), %xmm0
	movsd	%xmm0, 16(%rdx)
	movsd	200(%rsp), %xmm0
	movsd	%xmm0, 24(%rdx)
	movsd	208(%rsp), %xmm0
	movsd	%xmm0, 32(%rdx)

	addq	$1, %r15
	addq	$56, %r11
	cmpq	%r14, %r15
	jle	.Lface

	addq	$536, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section .rodata
	.align 8
.LC_zero:	.double	0.0
.LC_one:	.double	1.0
.LC_085:	.double	0.85
.LC_075:	.double	0.75
.LC_1e99:	.double	1e-99
.LC_13:		.double	13.0
.LC_12:		.double	12.0
.LC_eps36:	.double	1e-36
.LC_quarter:	.double	0.25
.LC_half:	.double	0.5
.LC_three:	.double	3.0
.LC_four:	.double	4.0
.LC_five:	.double	5.0
.LC_six:	.double	6.0
.LC_seven:	.double	7.0
.LC_eleven:	.double	11.0
.LC_p01:	.double	0.1
.LC_p03:	.double	0.3
.LC_p06:	.double	0.6
