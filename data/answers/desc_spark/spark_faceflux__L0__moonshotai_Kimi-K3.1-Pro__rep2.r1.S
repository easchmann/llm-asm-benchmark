	.equ	TINY,      0
	.equ	SMALLOD,   8
	.equ	SMALLPR,  16
	.equ	CVISC,    24
	.equ	HYBRID,   32
	.equ	FLAT,     40
	.equ	UPTMP,    48
	.equ	PREVP,    64
	.equ	QM,      128
	.equ	QP,      192
	.equ	FV,      256
	.equ	UL,      304
	.equ	UR,      352
	.equ	FL,      400
	.equ	FR,      448
	.equ	US,      496
	.equ	RL,      544
	.equ	RR,      552
	.equ	ULX,     560
	.equ	URX,     568
	.equ	PL,      576
	.equ	PR,      584
	.equ	CL,      592
	.equ	CR,      600
	.equ	SL,      608
	.equ	SR,      616
	.equ	QS,      624
	.equ	PS,      632
	.equ	SSTAR,   640
	.equ	NL,      648
	.equ	DL,      656
	.equ	NR,      664
	.equ	DR,      672
	.equ	AVISC,   680

	.text
	.p2align	4
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$768, %rsp

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* q */
	movq	%rdx, %r14		/* shock */
	movq	%r8,  %r15		/* flux */
	movq	%rcx, HYBRID(%rsp)
	movsd	%xmm0, TINY(%rsp)
	movsd	%xmm1, SMALLOD(%rsp)
	movsd	%xmm2, SMALLPR(%rsp)
	movsd	%xmm3, CVISC(%rsp)

	movq	$-1, %rbx		/* c = -1 */

.Lcell_loop:
	/* flattening(q,c): r10 = ii, r9 = c+1, xmm14 = m */
	movsd	.LC_one(%rip), %xmm14
	movq	%rbx, %r10
	decq	%r10
	leaq	1(%rbx), %r9

.Lflat_loop:
	movq	%r10, %rax
	imulq	$56, %rax, %rax
	leaq	224(%r13,%rax), %r11	/* base of cell ii */

	/* dp and dp2 */
	movsd	88(%r11), %xmm0
	subsd	-24(%r11), %xmm0
	movsd	144(%r11), %xmm1
	subsd	-80(%r11), %xmm1

	movapd	%xmm0, %xmm2		/* ad = abs(dp) */
	andpd	.LC_abs(%rip), %xmm2
	movapd	%xmm1, %xmm3		/* ad2 = abs(dp2) */
	andpd	.LC_abs(%rip), %xmm3

	/* beta = ad / max(ad2,1e-99), with the source's strict comparison */
	movsd	.LC_e99(%rip), %xmm4
	ucomisd	%xmm4, %xmm3
	jbe	.Lflat_den_ready
	movapd	%xmm3, %xmm4
.Lflat_den_ready:
	movapd	%xmm2, %xmm5
	divsd	%xmm4, %xmm5		/* beta */

	/* z = ad / (gamma * pressure) */
	movsd	40(%r11), %xmm6
	mulsd	32(%r11), %xmm6
	movapd	%xmm2, %xmm7
	divsd	%xmm6, %xmm7		/* z */

	/* f = (0.85-beta)/(0.85-0.75) */
	movsd	.LC_085(%rip), %xmm8
	subsd	%xmm5, %xmm8
	movsd	.LC_085(%rip), %xmm9
	subsd	.LC_075(%rip), %xmm9
	divsd	%xmm9, %xmm8

	/* f = min(f,1), then f = max(f,0) */
	movsd	.LC_one(%rip), %xmm5
	ucomisd	%xmm5, %xmm8
	jb	.Lflat_high_done
	movapd	%xmm5, %xmm8
.Lflat_high_done:
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm8
	ja	.Lflat_low_done
	movapd	%xmm9, %xmm8
.Lflat_low_done:

	/* Compression test using x-velocity on either side of ii. */
	movsd	64(%r11), %xmm9
	ucomisd	-48(%r11), %xmm9
	jae	.Lflat_expansion

	/* fz = min((0.75-z)/(0.75-0.25),1) */
	movsd	.LC_075(%rip), %xmm10
	subsd	%xmm7, %xmm10
	divsd	.LC_half(%rip), %xmm10
	movsd	.LC_one(%rip), %xmm11
	ucomisd	%xmm11, %xmm10
	jb	.Lflat_fz_done
	movapd	%xmm11, %xmm10
.Lflat_fz_done:
	/* f = max(f,fz) */
	ucomisd	%xmm10, %xmm8
	ja	.Lflat_have_f
	movapd	%xmm10, %xmm8
	jmp	.Lflat_have_f

.Lflat_expansion:
	movsd	.LC_one(%rip), %xmm8

.Lflat_have_f:
	/* m = min(m,f) */
	ucomisd	%xmm8, %xmm14
	jb	.Lflat_keep_m
	movapd	%xmm8, %xmm14
.Lflat_keep_m:
	incq	%r10
	cmpq	%r9, %r10
	jle	.Lflat_loop

	movsd	%xmm14, FLAT(%rsp)

	/* reconstruct(q,c,flattening,...) */
	movq	%rbx, %rax
	imulq	$56, %rax, %rax
	leaq	224(%r13,%rax), %r11	/* base of cell c */
	xorl	%r10d, %r10d		/* v = 0 */

.Lrecon_values:
	movsd	-112(%r11,%r10,8), %xmm0	/* s0 */
	movsd	-56(%r11,%r10,8), %xmm1		/* s1 */
	movsd	0(%r11,%r10,8), %xmm2		/* s2 */
	movsd	56(%r11,%r10,8), %xmm3		/* s3 */
	movsd	112(%r11,%r10,8), %xmm4		/* s4 */

	/* b1: t=s0-2*s1+s2, u=s0-4*s1+3*s2 */
	movapd	%xmm0, %xmm9
	movapd	%xmm1, %xmm11
	addsd	%xmm11, %xmm11
	subsd	%xmm11, %xmm9
	addsd	%xmm2, %xmm9

	movapd	%xmm0, %xmm10
	movapd	%xmm1, %xmm11
	mulsd	.LC_four(%rip), %xmm11
	subsd	%xmm11, %xmm10
	movapd	%xmm2, %xmm11
	mulsd	.LC_three(%rip), %xmm11
	addsd	%xmm11, %xmm10

	mulsd	%xmm9, %xmm9
	mulsd	.LC_13_12(%rip), %xmm9
	mulsd	%xmm10, %xmm10
	mulsd	.LC_quarter(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm9, %xmm5		/* b1 */

	/* b2: t=s1-2*s2+s3, u=s1-s3 */
	movapd	%xmm1, %xmm9
	movapd	%xmm2, %xmm11
	addsd	%xmm11, %xmm11
	subsd	%xmm11, %xmm9
	addsd	%xmm3, %xmm9
	movapd	%xmm1, %xmm10
	subsd	%xmm3, %xmm10

	mulsd	%xmm9, %xmm9
	mulsd	.LC_13_12(%rip), %xmm9
	mulsd	%xmm10, %xmm10
	mulsd	.LC_quarter(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm9, %xmm6		/* b2 */

	/* b3: t=s2-2*s3+s4, u=3*s2-4*s3+s4 */
	movapd	%xmm2, %xmm9
	movapd	%xmm3, %xmm11
	addsd	%xmm11, %xmm11
	subsd	%xmm11, %xmm9
	addsd	%xmm4, %xmm9

	movapd	%xmm2, %xmm10
	mulsd	.LC_three(%rip), %xmm10
	movapd	%xmm3, %xmm11
	mulsd	.LC_four(%rip), %xmm11
	subsd	%xmm11, %xmm10
	addsd	%xmm4, %xmm10

	mulsd	%xmm9, %xmm9
	mulsd	.LC_13_12(%rip), %xmm9
	mulsd	%xmm10, %xmm10
	mulsd	.LC_quarter(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm9, %xmm7		/* b3 */

	/* tau = abs(b1-b3) */
	movapd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	andpd	.LC_abs(%rip), %xmm8

	/* bV = 1 + tau/(bV+1e-36) */
	movapd	%xmm5, %xmm9
	addsd	.LC_e36(%rip), %xmm9
	movapd	%xmm8, %xmm10
	divsd	%xmm9, %xmm10
	addsd	.LC_one(%rip), %xmm10
	movapd	%xmm10, %xmm5

	movapd	%xmm6, %xmm9
	addsd	.LC_e36(%rip), %xmm9
	movapd	%xmm8, %xmm10
	divsd	%xmm9, %xmm10
	addsd	.LC_one(%rip), %xmm10
	movapd	%xmm10, %xmm6

	movapd	%xmm7, %xmm9
	addsd	.LC_e36(%rip), %xmm9
	movapd	%xmm8, %xmm10
	divsd	%xmm9, %xmm10
	addsd	.LC_one(%rip), %xmm10
	movapd	%xmm10, %xmm7

	/* Upwind-plus weights: 0.1,0.6,0.3. */
	movapd	%xmm5, %xmm12
	mulsd	.LC_p1(%rip), %xmm12
	movapd	%xmm6, %xmm13
	mulsd	.LC_p6(%rip), %xmm13
	movapd	%xmm7, %xmm14
	mulsd	.LC_p3(%rip), %xmm14

	movapd	%xmm12, %xmm15
	addsd	%xmm13, %xmm15
	addsd	%xmm14, %xmm15
	movsd	.LC_one(%rip), %xmm9
	divsd	%xmm15, %xmm9
	mulsd	%xmm9, %xmm12		/* inv*a1 */
	mulsd	%xmm9, %xmm13		/* inv*a2 */
	mulsd	%xmm9, %xmm14		/* inv*a3 */

	/* First polynomial: 2/6*s0 - 7/6*s1 + 11/6*s2. */
	movapd	%xmm0, %xmm8
	mulsd	.LC_2_6(%rip), %xmm8
	movapd	%xmm1, %xmm9
	mulsd	.LC_m7_6(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	.LC_11_6(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm12, %xmm8

	/* Second: -1/6*s1 + 5/6*s2 + 2/6*s3. */
	movapd	%xmm1, %xmm9
	mulsd	.LC_m1_6(%rip), %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LC_5_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LC_2_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm13, %xmm9
	addsd	%xmm9, %xmm8

	/* Third: 2/6*s2 + 5/6*s3 - 1/6*s4. */
	movapd	%xmm2, %xmm9
	mulsd	.LC_2_6(%rip), %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LC_5_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm4, %xmm10
	mulsd	.LC_m1_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm14, %xmm9
	addsd	%xmm9, %xmm8

	/* up = f*up + (1-f)*s2 */
	movsd	FLAT(%rsp), %xmm9
	mulsd	%xmm9, %xmm8
	movsd	.LC_one(%rip), %xmm11
	subsd	%xmm9, %xmm11
	mulsd	%xmm2, %xmm11
	addsd	%xmm11, %xmm8
	movsd	%xmm8, UPTMP(%rsp)

	/* Upwind-minus weights: 0.3,0.6,0.1. */
	movapd	%xmm5, %xmm12
	mulsd	.LC_p3(%rip), %xmm12
	movapd	%xmm6, %xmm13
	mulsd	.LC_p6(%rip), %xmm13
	movapd	%xmm7, %xmm14
	mulsd	.LC_p1(%rip), %xmm14

	movapd	%xmm12, %xmm15
	addsd	%xmm13, %xmm15
	addsd	%xmm14, %xmm15
	movsd	.LC_one(%rip), %xmm9
	divsd	%xmm15, %xmm9
	mulsd	%xmm9, %xmm12
	mulsd	%xmm9, %xmm13
	mulsd	%xmm9, %xmm14

	/* First: -1/6*s0 + 5/6*s1 + 2/6*s2. */
	movapd	%xmm0, %xmm8
	mulsd	.LC_m1_6(%rip), %xmm8
	movapd	%xmm1, %xmm9
	mulsd	.LC_5_6(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	.LC_2_6(%rip), %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%xmm12, %xmm8

	/* Second: 2/6*s1 + 5/6*s2 - 1/6*s3. */
	movapd	%xmm1, %xmm9
	mulsd	.LC_2_6(%rip), %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LC_5_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LC_m1_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm13, %xmm9
	addsd	%xmm9, %xmm8

	/* Third: 11/6*s2 - 7/6*s3 + 2/6*s4. */
	movapd	%xmm2, %xmm9
	mulsd	.LC_11_6(%rip), %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LC_m7_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm4, %xmm10
	mulsd	.LC_2_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm14, %xmm9
	addsd	%xmm9, %xmm8

	/* um = f*um + (1-f)*s2 */
	movsd	FLAT(%rsp), %xmm9
	mulsd	%xmm9, %xmm8
	movsd	.LC_one(%rip), %xmm11
	subsd	%xmm9, %xmm11
	mulsd	%xmm2, %xmm11
	addsd	%xmm11, %xmm8

	/* Monotonicity limiter.  xmm9=up, xmm8=um. */
	movsd	UPTMP(%rsp), %xmm9
	movapd	%xmm9, %xmm10
	subsd	%xmm2, %xmm10
	movapd	%xmm2, %xmm11
	subsd	%xmm8, %xmm11
	mulsd	%xmm11, %xmm10
	xorpd	%xmm12, %xmm12
	ucomisd	%xmm12, %xmm10
	ja	.Lrecon_keep_pair
	jp	.Lrecon_keep_pair
	movapd	%xmm2, %xmm9
	movapd	%xmm2, %xmm8

.Lrecon_keep_pair:
	movsd	%xmm9, QP(%rsp,%r10,8)
	movsd	%xmm8, QM(%rsp,%r10,8)
	incq	%r10
	cmpq	$7, %r10
	jne	.Lrecon_values

	/* Density and pressure floors. */
	movsd	QP(%rsp), %xmm0
	ucomisd	SMALLOD(%rsp), %xmm0
	jae	.Lclamp_qp_density_done
	movsd	SMALLOD(%rsp), %xmm0
	movsd	%xmm0, QP(%rsp)
.Lclamp_qp_density_done:

	movsd	QP+32(%rsp), %xmm0
	ucomisd	SMALLPR(%rsp), %xmm0
	jae	.Lclamp_qp_pressure_done
	movsd	SMALLPR(%rsp), %xmm0
	movsd	%xmm0, QP+32(%rsp)
.Lclamp_qp_pressure_done:

	movsd	QM(%rsp), %xmm0
	ucomisd	SMALLOD(%rsp), %xmm0
	jae	.Lclamp_qm_density_done
	movsd	SMALLOD(%rsp), %xmm0
	movsd	%xmm0, QM(%rsp)
.Lclamp_qm_density_done:

	movsd	QM+32(%rsp), %xmm0
	ucomisd	SMALLPR(%rsp), %xmm0
	jae	.Lclamp_qm_pressure_done
	movsd	SMALLPR(%rsp), %xmm0
	movsd	%xmm0, QM+32(%rsp)
.Lclamp_qm_pressure_done:

	testq	%rbx, %rbx
	js	.Lcopy_prev

	/* riemann(prevp,qm,...): load states used by the tiny test. */
	movsd	PREVP(%rsp), %xmm0
	movsd	%xmm0, RL(%rsp)
	ucomisd	TINY(%rsp), %xmm0
	jae	.Ltiny_rl_done
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_rl_done
	jmp	.Lriemann_zero
.Ltiny_rl_done:

	movsd	QM(%rsp), %xmm0
	movsd	%xmm0, RR(%rsp)
	ucomisd	TINY(%rsp), %xmm0
	jae	.Ltiny_rr_done
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_rr_done
	jmp	.Lriemann_zero
.Ltiny_rr_done:

	movsd	PREVP+32(%rsp), %xmm0
	movsd	%xmm0, PL(%rsp)
	ucomisd	TINY(%rsp), %xmm0
	jae	.Ltiny_pl_done
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_pl_done
	jmp	.Lriemann_zero
.Ltiny_pl_done:

	movsd	QM+32(%rsp), %xmm0
	movsd	%xmm0, PR(%rsp)
	ucomisd	TINY(%rsp), %xmm0
	jae	.Ltiny_pr_done
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_pr_done
	jmp	.Lriemann_zero
.Ltiny_pr_done:

	movsd	PREVP+8(%rsp), %xmm0
	movsd	%xmm0, ULX(%rsp)
	movsd	QM+8(%rsp), %xmm0
	movsd	%xmm0, URX(%rsp)

	/* Sound speeds. */
	movsd	PREVP+40(%rsp), %xmm0
	mulsd	PL(%rsp), %xmm0
	divsd	RL(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, CL(%rsp)

	movsd	QM+40(%rsp), %xmm0
	mulsd	PR(%rsp), %xmm0
	divsd	RR(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, CR(%rsp)

	/* SL = min(uL-cL,uR-cR). */
	movsd	ULX(%rsp), %xmm0
	subsd	CL(%rsp), %xmm0
	movsd	URX(%rsp), %xmm1
	subsd	CR(%rsp), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lsl_ready
	movapd	%xmm1, %xmm0
.Lsl_ready:
	movsd	%xmm0, SL(%rsp)

	/* SR = max(uL+cL,uR+cR). */
	movsd	ULX(%rsp), %xmm0
	addsd	CL(%rsp), %xmm0
	movsd	URX(%rsp), %xmm1
	addsd	CR(%rsp), %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lsr_ready
	movapd	%xmm1, %xmm0
.Lsr_ready:
	movsd	%xmm0, SR(%rsp)

	/* Left conserved state. */
	movsd	RL(%rsp), %xmm0
	movsd	%xmm0, UL(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	PREVP+8(%rsp), %xmm1
	movsd	%xmm1, UL+8(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	PREVP+16(%rsp), %xmm1
	movsd	%xmm1, UL+16(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	PREVP+24(%rsp), %xmm1
	movsd	%xmm1, UL+24(%rsp)

	movsd	PREVP+8(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	PREVP+16(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	PREVP+24(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	.LC_half(%rip), %xmm0
	mulsd	%xmm1, %xmm0
	addsd	PREVP+48(%rsp), %xmm0
	movsd	%xmm0, UL+32(%rsp)

	/* Right conserved state. */
	movsd	RR(%rsp), %xmm0
	movsd	%xmm0, UR(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	QM+8(%rsp), %xmm1
	movsd	%xmm1, UR+8(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	QM+16(%rsp), %xmm1
	movsd	%xmm1, UR+16(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	QM+24(%rsp), %xmm1
	movsd	%xmm1, UR+24(%rsp)

	movsd	QM+8(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	QM+16(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	QM+24(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	.LC_half(%rip), %xmm0
	mulsd	%xmm1, %xmm0
	addsd	QM+48(%rsp), %xmm0
	movsd	%xmm0, UR+32(%rsp)

	/* Left physical flux. */
	movsd	RL(%rsp), %xmm0
	mulsd	ULX(%rsp), %xmm0
	movsd	%xmm0, FL(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	ULX(%rsp), %xmm1
	addsd	PL(%rsp), %xmm1
	movsd	%xmm1, FL+8(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	PREVP+16(%rsp), %xmm1
	movsd	%xmm1, FL+16(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	PREVP+24(%rsp), %xmm1
	movsd	%xmm1, FL+24(%rsp)
	movsd	UL+32(%rsp), %xmm1
	addsd	PL(%rsp), %xmm1
	mulsd	ULX(%rsp), %xmm1
	movsd	%xmm1, FL+32(%rsp)

	/* Right physical flux. */
	movsd	RR(%rsp), %xmm0
	mulsd	URX(%rsp), %xmm0
	movsd	%xmm0, FR(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	URX(%rsp), %xmm1
	addsd	PR(%rsp), %xmm1
	movsd	%xmm1, FR+8(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	QM+16(%rsp), %xmm1
	movsd	%xmm1, FR+16(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	QM+24(%rsp), %xmm1
	movsd	%xmm1, FR+24(%rsp)
	movsd	UR+32(%rsp), %xmm1
	addsd	PR(%rsp), %xmm1
	mulsd	URX(%rsp), %xmm1
	movsd	%xmm1, FR+32(%rsp)

	/* Select HLL only in hybrid mode next to a marked shock. */
	cmpq	$0, HYBRID(%rsp)
	je	.Lhllc_begin
	cmpq	$0, (%r14,%rbx,8)
	jne	.Lhll_begin
	cmpq	$0, 8(%r14,%rbx,8)
	jne	.Lhll_begin
	jmp	.Lhllc_begin

.Lhll_begin:
	movsd	SL(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_fl

	movsd	SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_fr

	/* HLL centered flux. */
	movsd	SR(%rsp), %xmm0
	movsd	SL(%rsp), %xmm1
	movapd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2		/* SR-SL */
	movapd	%xmm0, %xmm3
	mulsd	%xmm1, %xmm3		/* SR*SL */
	xorl	%r10d, %r10d

.Lhll_formula_loop:
	movsd	FL(%rsp,%r10,8), %xmm4
	mulsd	%xmm0, %xmm4
	movsd	FR(%rsp,%r10,8), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	%xmm5, %xmm4
	movsd	UR(%rsp,%r10,8), %xmm5
	subsd	UL(%rsp,%r10,8), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4
	divsd	%xmm2, %xmm4
	movsd	%xmm4, FV(%rsp,%r10,8)
	incq	%r10
	cmpq	$5, %r10
	jne	.Lhll_formula_loop
	jmp	.Lviscosity

.Lhllc_begin:
	movsd	SL(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_fl

	/* Star-region contact speed qs. */
	movsd	RR(%rsp), %xmm0
	mulsd	URX(%rsp), %xmm0
	movsd	SR(%rsp), %xmm1
	subsd	URX(%rsp), %xmm1	/* SR-uR */
	mulsd	%xmm1, %xmm0

	movsd	RL(%rsp), %xmm2
	mulsd	ULX(%rsp), %xmm2
	movsd	SL(%rsp), %xmm3
	subsd	ULX(%rsp), %xmm3	/* SL-uL */
	mulsd	%xmm3, %xmm2

	subsd	%xmm2, %xmm0
	addsd	PL(%rsp), %xmm0
	subsd	PR(%rsp), %xmm0

	movsd	RR(%rsp), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	RL(%rsp), %xmm5
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm4
	divsd	%xmm4, %xmm0
	movsd	%xmm0, QS(%rsp)

	movsd	%xmm3, NL(%rsp)
	movsd	%xmm1, NR(%rsp)

	movsd	SL(%rsp), %xmm1
	subsd	QS(%rsp), %xmm1
	movsd	%xmm1, DL(%rsp)
	movsd	SR(%rsp), %xmm1
	subsd	QS(%rsp), %xmm1
	movsd	%xmm1, DR(%rsp)

	/* ps = rL*nL*(qs-uL)+pL */
	movsd	RL(%rsp), %xmm0
	mulsd	NL(%rsp), %xmm0
	movsd	QS(%rsp), %xmm1
	subsd	ULX(%rsp), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	PL(%rsp), %xmm0
	movsd	%xmm0, PS(%rsp)

	movsd	QS(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lstar_left

	movsd	SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lstar_right
	jmp	.Lcopy_fr

.Lstar_left:
	leaq	UL(%rsp), %r8		/* U */
	leaq	FL(%rsp), %r9		/* FF */
	movsd	SL(%rsp), %xmm0
	movsd	%xmm0, SSTAR(%rsp)

	movsd	UL(%rsp), %xmm0
	mulsd	NL(%rsp), %xmm0
	divsd	DL(%rsp), %xmm0
	movsd	%xmm0, US(%rsp)
	movsd	QS(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, US+8(%rsp)

	movsd	UL+16(%rsp), %xmm0
	mulsd	NL(%rsp), %xmm0
	divsd	DL(%rsp), %xmm0
	movsd	%xmm0, US+16(%rsp)

	movsd	UL+24(%rsp), %xmm0
	mulsd	NL(%rsp), %xmm0
	divsd	DL(%rsp), %xmm0
	movsd	%xmm0, US+24(%rsp)

	movsd	UL+32(%rsp), %xmm0
	mulsd	NL(%rsp), %xmm0
	divsd	DL(%rsp), %xmm0
	movsd	PS(%rsp), %xmm1
	mulsd	QS(%rsp), %xmm1
	movsd	PL(%rsp), %xmm2
	mulsd	ULX(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	divsd	DL(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, US+32(%rsp)
	jmp	.Lstar_flux

.Lstar_right:
	leaq	UR(%rsp), %r8
	leaq	FR(%rsp), %r9
	movsd	SR(%rsp), %xmm0
	movsd	%xmm0, SSTAR(%rsp)

	movsd	UR(%rsp), %xmm0
	mulsd	NR(%rsp), %xmm0
	divsd	DR(%rsp), %xmm0
	movsd	%xmm0, US(%rsp)
	movsd	QS(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, US+8(%rsp)

	movsd	UR+16(%rsp), %xmm0
	mulsd	NR(%rsp), %xmm0
	divsd	DR(%rsp), %xmm0
	movsd	%xmm0, US+16(%rsp)

	movsd	UR+24(%rsp), %xmm0
	mulsd	NR(%rsp), %xmm0
	divsd	DR(%rsp), %xmm0
	movsd	%xmm0, US+24(%rsp)

	movsd	UR+32(%rsp), %xmm0
	mulsd	NR(%rsp), %xmm0
	divsd	DR(%rsp), %xmm0
	movsd	PS(%rsp), %xmm1
	mulsd	QS(%rsp), %xmm1
	movsd	PR(%rsp), %xmm2
	mulsd	URX(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	divsd	DR(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, US+32(%rsp)

.Lstar_flux:
	/* F[v] = FF[v] + S*(US[v]-U[v]) */
	movsd	SSTAR(%rsp), %xmm0
	xorl	%r10d, %r10d
.Lstar_flux_loop:
	movsd	US(%rsp,%r10,8), %xmm1
	subsd	(%r8,%r10,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r9,%r10,8), %xmm1
	movsd	%xmm1, FV(%rsp,%r10,8)
	incq	%r10
	cmpq	$5, %r10
	jne	.Lstar_flux_loop
	jmp	.Lviscosity

.Lriemann_zero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, FV(%rsp)
	movsd	%xmm0, FV+8(%rsp)
	movsd	%xmm0, FV+16(%rsp)
	movsd	%xmm0, FV+24(%rsp)
	movsd	%xmm0, FV+32(%rsp)
	jmp	.Lviscosity

.Lcopy_fl:
	leaq	FL(%rsp), %r8
	jmp	.Lcopy_flux
.Lcopy_fr:
	leaq	FR(%rsp), %r8
.Lcopy_flux:
	xorl	%r10d, %r10d
.Lcopy_flux_loop:
	movsd	(%r8,%r10,8), %xmm0
	movsd	%xmm0, FV(%rsp,%r10,8)
	incq	%r10
	cmpq	$5, %r10
	jne	.Lcopy_flux_loop

.Lviscosity:
	/* r11 points at the seven values of original cell c (b). */
	movq	%rbx, %rax
	imulq	$56, %rax, %rax
	leaq	224(%r13,%rax), %r11

	/* d = a[VX]-b[VX], avisc = cvisc*max(d,0). */
	movsd	-48(%r11), %xmm0
	subsd	8(%r11), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lvisc_positive
	xorpd	%xmm0, %xmm0
.Lvisc_positive:
	mulsd	CVISC(%rsp), %xmm0
	movsd	%xmm0, AVISC(%rsp)

	/* Mass. */
	movsd	-56(%r11), %xmm0
	subsd	0(%r11), %xmm0
	mulsd	AVISC(%rsp), %xmm0
	addsd	FV(%rsp), %xmm0
	movsd	%xmm0, FV(%rsp)

	/* X momentum. */
	movsd	-56(%r11), %xmm0
	mulsd	-48(%r11), %xmm0
	movsd	0(%r11), %xmm1
	mulsd	8(%r11), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	AVISC(%rsp), %xmm0
	addsd	FV+8(%rsp), %xmm0
	movsd	%xmm0, FV+8(%rsp)

	/* Y momentum. */
	movsd	-56(%r11), %xmm0
	mulsd	-40(%r11), %xmm0
	movsd	0(%r11), %xmm1
	mulsd	16(%r11), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	AVISC(%rsp), %xmm0
	addsd	FV+16(%rsp), %xmm0
	movsd	%xmm0, FV+16(%rsp)

	/* Z momentum. */
	movsd	-56(%r11), %xmm0
	mulsd	-32(%r11), %xmm0
	movsd	0(%r11), %xmm1
	mulsd	24(%r11), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	AVISC(%rsp), %xmm0
	addsd	FV+24(%rsp), %xmm0
	movsd	%xmm0, FV+24(%rsp)

	/* ea: kinetic energy plus internal energy per unit volume. */
	movsd	-48(%r11), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	-40(%r11), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	-32(%r11), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	-56(%r11), %xmm3
	mulsd	.LC_half(%rip), %xmm3
	mulsd	%xmm0, %xmm3
	addsd	-8(%r11), %xmm3

	/* eb. */
	movsd	8(%r11), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%r11), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%r11), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	0(%r11), %xmm4
	mulsd	.LC_half(%rip), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	48(%r11), %xmm4

	subsd	%xmm4, %xmm3
	mulsd	AVISC(%rsp), %xmm3
	addsd	FV+32(%rsp), %xmm3
	movsd	%xmm3, FV+32(%rsp)

	/* Store face c: flux + 5*c. */
	movq	%rbx, %rax
	imulq	$40, %rax, %rax
	leaq	(%r15,%rax), %rdi
	movsd	FV(%rsp), %xmm0
	movsd	%xmm0, 0(%rdi)
	movsd	FV+8(%rsp), %xmm0
	movsd	%xmm0, 8(%rdi)
	movsd	FV+16(%rsp), %xmm0
	movsd	%xmm0, 16(%rdi)
	movsd	FV+24(%rsp), %xmm0
	movsd	%xmm0, 24(%rdi)
	movsd	FV+32(%rsp), %xmm0
	movsd	%xmm0, 32(%rdi)

.Lcopy_prev:
	/* prevp = qp for the next face. */
	xorl	%r10d, %r10d
.Lcopy_prev_loop:
	movsd	QP(%rsp,%r10,8), %xmm0
	movsd	%xmm0, PREVP(%rsp,%r10,8)
	incq	%r10
	cmpq	$7, %r10
	jne	.Lcopy_prev_loop

	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lcell_loop

	addq	$768, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section	.rodata
	.p2align	4
.LC_abs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_one:
	.double	1.0
.LC_e99:
	.double	1e-99
.LC_085:
	.double	0.85
.LC_075:
	.double	0.75
.LC_half:
	.double	0.5
.LC_e36:
	.double	1e-36
.LC_four:
	.double	4.0
.LC_three:
	.double	3.0
.LC_13_12:
	.double	1.0833333333333333333333333333333333
.LC_quarter:
	.double	0.25
.LC_p1:
	.double	0.1
.LC_p6:
	.double	0.6
.LC_p3:
	.double	0.3
.LC_2_6:
	.double	0.3333333333333333333333333333333333
.LC_m7_6:
	.double	-1.1666666666666666666666666666666667
.LC_11_6:
	.double	1.8333333333333333333333333333333333
.LC_m1_6:
	.double	-0.1666666666666666666666666666666667
.LC_5_6:
	.double	0.8333333333333333333333333333333333

	.section	.note.GNU-stack,"",@progbits
