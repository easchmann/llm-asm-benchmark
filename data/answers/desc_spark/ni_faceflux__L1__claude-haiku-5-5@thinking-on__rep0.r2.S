	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

/*
 * Stack frame (offsets from %rsp after the prologue)
 *    0 tiny, 8 smalldens, 16 smallpres, 24 cvisc
 *   32 left base, 40 right base
 *   64..103  flux F (output of steps 3/4); also b/c scratch in step 2
 *  104,112   sound speeds cL, cR
 *  120,128   SL, SR; weights and denominators (120..183) in step 2
 *  136..175  U_L (136), 176..215 U_R (176)
 *  216..255  F_L (216), 256..295 F_R (256)
 *  296 qs, 304 ps
 *  320..     flat[n+2], then left[7(n+2)], then right[7(n+2)]
 */

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* q */
	movq	%rdx, %r14		/* shock */
	movq	%rcx, %r15		/* hybrid */
	movq	%r8, %rbx		/* flux */

	/* workspace: 320 + 120*(n+2) bytes, plus slack for alignment */
	leaq	2(%r12), %rax
	imulq	$120, %rax, %rax
	addq	$336, %rax
	subq	%rax, %rsp
	andq	$-16, %rsp

	movsd	%xmm0, 0(%rsp)		/* tiny */
	movsd	%xmm1, 8(%rsp)		/* smalldens */
	movsd	%xmm2, 16(%rsp)		/* smallpres */
	movsd	%xmm3, 24(%rsp)		/* cvisc */

	leaq	320(%rsp), %rax		/* flat base */
	leaq	2(%r12), %rcx		/* n+2 */
	leaq	(%rax,%rcx,8), %rdx	/* left base = flat + 8(n+2) */
	movq	%rdx, 32(%rsp)
	imulq	$56, %rcx, %rsi
	addq	%rdx, %rsi		/* right base = left + 56(n+2) */
	movq	%rsi, 40(%rsp)

	/* ---------------- Step 1: flattening ---------------- */
	xorl	%r10d, %r10d		/* idx = c+1 */
.Lflat:
	leaq	2(%r10), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %rsi	/* primitive cell c */

	movsd	88(%rsi), %xmm0		/* p[c+1] */
	subsd	-24(%rsi), %xmm0	/* p[c+1]-p[c-1] */
	xorpd	%xmm1, %xmm1
	subsd	%xmm0, %xmm1
	maxsd	%xmm1, %xmm0		/* d1 = |.| */

	movsd	144(%rsi), %xmm2	/* p[c+2] */
	subsd	-80(%rsi), %xmm2	/* p[c+2]-p[c-2] */
	xorpd	%xmm3, %xmm3
	subsd	%xmm2, %xmm3
	maxsd	%xmm3, %xmm2		/* d2 = |.| */
	maxsd	.Lc_tiny1(%rip), %xmm2

	movapd	%xmm0, %xmm3
	divsd	%xmm2, %xmm3		/* b */

	movsd	40(%rsi), %xmm4		/* gamma[c] */
	mulsd	32(%rsi), %xmm4		/* gamma*p */
	movapd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5		/* z */

	movsd	.Lc_085(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	.Lc_010(%rip), %xmm6
	minsd	.Lc_one(%rip), %xmm6
	xorpd	%xmm7, %xmm7
	maxsd	%xmm7, %xmm6		/* a */

	movsd	64(%rsi), %xmm9		/* u[c+1] */
	ucomisd	8(%rsi), %xmm9		/* compare with u[c] */
	jae	.Lflat_one
	movsd	.Lc_075(%rip), %xmm10
	subsd	%xmm5, %xmm10
	divsd	.Lc_050(%rip), %xmm10
	minsd	.Lc_one(%rip), %xmm10
	maxsd	%xmm6, %xmm10		/* g */
	jmp	.Lflat_store
.Lflat_one:
	movsd	.Lc_one(%rip), %xmm10
.Lflat_store:
	minsd	.Lc_one(%rip), %xmm10
	movsd	%xmm10, 320(%rsp,%r10,8)
	incq	%r10
	leaq	2(%r12), %rax
	cmpq	%rax, %r10
	jl	.Lflat

	/* ---------------- Step 2: face states ---------------- */
	xorl	%r10d, %r10d		/* idx = c+1 */
.Lrc:
	xorl	%r11d, %r11d		/* k */
.Lrk:
	imulq	$56, %r10, %rax
	leaq	(%r13,%rax), %rsi
	leaq	(%rsi,%r11,8), %rsi	/* s0 of cell c-2, variable k */

	movsd	0(%rsi), %xmm0		/* s0 */
	movsd	56(%rsi), %xmm1		/* s1 */
	movsd	112(%rsi), %xmm2	/* s2 */
	movsd	168(%rsi), %xmm3	/* s3 */
	movsd	224(%rsi), %xmm4	/* s4 */

	/* b1 -> xmm5 */
	movapd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6		/* 2s1 */
	subsd	%xmm6, %xmm5		/* s0-2s1 */
	addsd	%xmm2, %xmm5		/* D1 = s0-2s1+s2 */
	mulsd	%xmm5, %xmm5
	mulsd	.Lc_13_12(%rip), %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.Lc_4(%rip), %xmm6	/* 4s1 */
	movapd	%xmm0, %xmm7
	subsd	%xmm6, %xmm7		/* s0-4s1 */
	movapd	%xmm2, %xmm6
	mulsd	.Lc_3(%rip), %xmm6	/* 3s2 */
	addsd	%xmm6, %xmm7		/* E1 = s0-4s1+3s2 */
	mulsd	%xmm7, %xmm7
	mulsd	.Lc_qtr(%rip), %xmm7
	addsd	%xmm7, %xmm5		/* b1 */

	/* b2 -> xmm6 */
	movapd	%xmm1, %xmm6
	movapd	%xmm2, %xmm7
	addsd	%xmm7, %xmm7		/* 2s2 */
	subsd	%xmm7, %xmm6		/* s1-2s2 */
	addsd	%xmm3, %xmm6		/* D2 = s1-2s2+s3 */
	mulsd	%xmm6, %xmm6
	mulsd	.Lc_13_12(%rip), %xmm6
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7		/* E2 = s1-s3 */
	mulsd	%xmm7, %xmm7
	mulsd	.Lc_qtr(%rip), %xmm7
	addsd	%xmm7, %xmm6		/* b2 */

	/* b3 -> xmm7 */
	movapd	%xmm2, %xmm7
	movapd	%xmm3, %xmm8
	addsd	%xmm8, %xmm8		/* 2s3 */
	subsd	%xmm8, %xmm7		/* s2-2s3 */
	addsd	%xmm4, %xmm7		/* D3 = s2-2s3+s4 */
	mulsd	%xmm7, %xmm7
	mulsd	.Lc_13_12(%rip), %xmm7
	movapd	%xmm2, %xmm8
	mulsd	.Lc_3(%rip), %xmm8	/* 3s2 */
	movapd	%xmm3, %xmm9
	mulsd	.Lc_4(%rip), %xmm9	/* 4s3 */
	subsd	%xmm9, %xmm8
	addsd	%xmm4, %xmm8		/* E3 = 3s2-4s3+s4 */
	mulsd	%xmm8, %xmm8
	mulsd	.Lc_qtr(%rip), %xmm8
	addsd	%xmm8, %xmm7		/* b3 */

	/* tau = |b1-b3| -> xmm8 */
	movapd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	xorpd	%xmm9, %xmm9
	subsd	%xmm8, %xmm9
	maxsd	%xmm9, %xmm8

	/* c1 -> xmm10, c2 -> xmm11, c3 -> xmm12 */
	movapd	%xmm5, %xmm9
	addsd	.Lc_tiny2(%rip), %xmm9
	movapd	%xmm8, %xmm10
	divsd	%xmm9, %xmm10
	addsd	.Lc_one(%rip), %xmm10

	movapd	%xmm6, %xmm9
	addsd	.Lc_tiny2(%rip), %xmm9
	movapd	%xmm8, %xmm11
	divsd	%xmm9, %xmm11
	addsd	.Lc_one(%rip), %xmm11

	movapd	%xmm7, %xmm9
	addsd	.Lc_tiny2(%rip), %xmm9
	movapd	%xmm8, %xmm12
	divsd	%xmm9, %xmm12
	addsd	.Lc_one(%rip), %xmm12

	/* right weights (0.1,0.6,0.3)*c at 120,128,136; left (0.3,0.6,0.1)*c at 144,152,160 */
	movapd	%xmm10, %xmm13
	mulsd	.Lc_01(%rip), %xmm13
	movsd	%xmm13, 120(%rsp)
	movapd	%xmm11, %xmm13
	mulsd	.Lc_06(%rip), %xmm13
	movsd	%xmm13, 128(%rsp)
	movapd	%xmm12, %xmm13
	mulsd	.Lc_03(%rip), %xmm13
	movsd	%xmm13, 136(%rsp)
	movapd	%xmm10, %xmm13
	mulsd	.Lc_03(%rip), %xmm13
	movsd	%xmm13, 144(%rsp)
	movapd	%xmm11, %xmm13
	mulsd	.Lc_06(%rip), %xmm13
	movsd	%xmm13, 152(%rsp)
	movapd	%xmm12, %xmm13
	mulsd	.Lc_01(%rip), %xmm13
	movsd	%xmm13, 160(%rsp)
	/* 6*sum(wr) at 168, 6*sum(wl) at 176 */
	movsd	120(%rsp), %xmm13
	addsd	128(%rsp), %xmm13
	addsd	136(%rsp), %xmm13
	mulsd	.Lc_6(%rip), %xmm13
	movsd	%xmm13, 168(%rsp)
	movsd	144(%rsp), %xmm13
	addsd	152(%rsp), %xmm13
	addsd	160(%rsp), %xmm13
	mulsd	.Lc_6(%rip), %xmm13
	movsd	%xmm13, 176(%rsp)

	/* P1 = 2s0-7s1+11s2 -> xmm5 */
	movapd	%xmm0, %xmm5
	addsd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.Lc_7(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.Lc_11(%rip), %xmm6
	addsd	%xmm6, %xmm5
	/* P2 = -s1+5s2+2s3 -> xmm6 */
	movapd	%xmm2, %xmm6
	mulsd	.Lc_5(%rip), %xmm6
	movapd	%xmm3, %xmm7
	addsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	subsd	%xmm1, %xmm6
	/* P3 = 2s2+5s3-s4 -> xmm7 */
	movapd	%xmm2, %xmm7
	addsd	%xmm7, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	.Lc_5(%rip), %xmm8
	addsd	%xmm8, %xmm7
	subsd	%xmm4, %xmm7
	/* r_raw = (wr1*P1 + wr2*P2 + wr3*P3)/(6 sum wr) -> xmm8 */
	movsd	120(%rsp), %xmm8
	mulsd	%xmm5, %xmm8
	movsd	128(%rsp), %xmm9
	mulsd	%xmm6, %xmm9
	addsd	%xmm9, %xmm8
	movsd	136(%rsp), %xmm9
	mulsd	%xmm7, %xmm9
	addsd	%xmm9, %xmm8
	divsd	168(%rsp), %xmm8

	/* Q1 = -s0+5s1+2s2 -> xmm5 */
	movapd	%xmm1, %xmm5
	mulsd	.Lc_5(%rip), %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm0, %xmm5
	/* Q2 = 2s1+5s2-s3 -> xmm6 */
	movapd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	.Lc_5(%rip), %xmm7
	addsd	%xmm7, %xmm6
	subsd	%xmm3, %xmm6
	/* Q3 = 11s2-7s3+2s4 -> xmm7 */
	movapd	%xmm2, %xmm7
	mulsd	.Lc_11(%rip), %xmm7
	movapd	%xmm3, %xmm9
	mulsd	.Lc_7(%rip), %xmm9
	subsd	%xmm9, %xmm7
	movapd	%xmm4, %xmm9
	addsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm7
	/* l_raw = (wl1*Q1 + wl2*Q2 + wl3*Q3)/(6 sum wl) -> xmm9 */
	movsd	144(%rsp), %xmm9
	mulsd	%xmm5, %xmm9
	movsd	152(%rsp), %xmm10
	mulsd	%xmm6, %xmm10
	addsd	%xmm10, %xmm9
	movsd	160(%rsp), %xmm10
	mulsd	%xmm7, %xmm10
	addsd	%xmm10, %xmm9
	divsd	176(%rsp), %xmm9

	/* blend with flat: l = flat*l + (1-flat)*s2, r likewise */
	movsd	320(%rsp,%r10,8), %xmm10	/* flat[c] */
	movsd	.Lc_one(%rip), %xmm11
	subsd	%xmm10, %xmm11			/* 1-flat */
	movapd	%xmm2, %xmm12
	mulsd	%xmm11, %xmm12			/* (1-flat)*s2 */
	mulsd	%xmm10, %xmm9
	addsd	%xmm12, %xmm9			/* l */
	mulsd	%xmm10, %xmm8
	addsd	%xmm12, %xmm8			/* r */

	/* if (r-s2)*(s2-l) <= 0 : l = r = s2 */
	movapd	%xmm8, %xmm13
	subsd	%xmm2, %xmm13
	movapd	%xmm2, %xmm14
	subsd	%xmm9, %xmm14
	mulsd	%xmm14, %xmm13
	xorpd	%xmm15, %xmm15
	ucomisd	%xmm15, %xmm13
	ja	.Lnoclamp
	movapd	%xmm2, %xmm9
	movapd	%xmm2, %xmm8
.Lnoclamp:
	/* store left[c][k] = l, right[c][k] = r */
	imulq	$56, %r10, %rax
	movq	32(%rsp), %rdx
	addq	%rax, %rdx
	movsd	%xmm9, (%rdx,%r11,8)
	movq	40(%rsp), %rdx
	addq	%rax, %rdx
	movsd	%xmm8, (%rdx,%r11,8)

	incq	%r11
	cmpq	$7, %r11
	jl	.Lrk

	/* clamp rho and p of left[c] and right[c] */
	imulq	$56, %r10, %rax
	movq	32(%rsp), %rdx
	addq	%rax, %rdx
	movsd	(%rdx), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, (%rdx)
	movsd	32(%rdx), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 32(%rdx)
	movq	40(%rsp), %rdx
	addq	%rax, %rdx
	movsd	(%rdx), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, (%rdx)
	movsd	32(%rdx), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 32(%rdx)

	incq	%r10
	leaq	2(%r12), %rax
	cmpq	%rax, %r10
	jl	.Lrc

	/* ---------------- Steps 3 and 4: fluxes ---------------- */
	xorl	%r10d, %r10d		/* face f */
.Lface:
	imulq	$56, %r10, %rax
	movq	40(%rsp), %rdi
	addq	%rax, %rdi		/* L = right[f-1] */
	movq	32(%rsp), %rsi
	addq	%rax, %rsi
	addq	$56, %rsi		/* R = left[f] */

	/* tiny check */
	movsd	(%rdi), %xmm0
	minsd	(%rsi), %xmm0
	minsd	32(%rdi), %xmm0
	minsd	32(%rsi), %xmm0
	ucomisd	0(%rsp), %xmm0
	jb	.Lzero

	/* states: s=0 -> L, s=1 -> R */
	xorl	%r9d, %r9d
.Lstate:
	movq	%rdi, %rax
	testq	%r9, %r9
	je	.Lst_have
	movq	%rsi, %rax
.Lst_have:
	imulq	$40, %r9, %rcx		/* 40*s */
	movsd	0(%rax), %xmm0		/* rho */
	movsd	8(%rax), %xmm1		/* u */
	movsd	16(%rax), %xmm2		/* v */
	movsd	24(%rax), %xmm3		/* w */
	movsd	32(%rax), %xmm4		/* p */
	movsd	40(%rax), %xmm5		/* gamma */
	movsd	48(%rax), %xmm6		/* re */
	movapd	%xmm1, %xmm7
	mulsd	%xmm1, %xmm7
	movapd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	.Lc_05(%rip), %xmm7
	addsd	%xmm6, %xmm7		/* E */
	/* U at 136+40s */
	movsd	%xmm0, 136(%rsp,%rcx)
	movapd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, 144(%rsp,%rcx)
	movapd	%xmm0, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	%xmm10, 152(%rsp,%rcx)
	movapd	%xmm0, %xmm11
	mulsd	%xmm3, %xmm11
	movsd	%xmm11, 160(%rsp,%rcx)
	movsd	%xmm7, 168(%rsp,%rcx)
	/* F at 216+40s */
	movsd	%xmm9, 216(%rsp,%rcx)
	movapd	%xmm9, %xmm12
	mulsd	%xmm1, %xmm12
	addsd	%xmm4, %xmm12
	movsd	%xmm12, 224(%rsp,%rcx)
	movapd	%xmm10, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, 232(%rsp,%rcx)
	movapd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, 240(%rsp,%rcx)
	movapd	%xmm7, %xmm12
	addsd	%xmm4, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, 248(%rsp,%rcx)
	/* c = sqrt(gamma*p/rho) at 104+8s */
	movapd	%xmm5, %xmm12
	mulsd	%xmm4, %xmm12
	divsd	%xmm0, %xmm12
	sqrtsd	%xmm12, %xmm12
	movsd	%xmm12, 104(%rsp,%r9,8)
	incq	%r9
	cmpq	$2, %r9
	jl	.Lstate

	/* SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
	movsd	8(%rdi), %xmm0
	subsd	104(%rsp), %xmm0
	movsd	8(%rsi), %xmm1
	subsd	112(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	8(%rdi), %xmm2
	addsd	104(%rsp), %xmm2
	movsd	8(%rsi), %xmm3
	addsd	112(%rsp), %xmm3
	maxsd	%xmm3, %xmm2
	movsd	%xmm0, 120(%rsp)	/* SL */
	movsd	%xmm2, 128(%rsp)	/* SR */

	/* hybrid branch */
	testq	%r15, %r15
	je	.Lnohyb
	cmpq	$0, (%r14,%r10,8)
	jne	.Lhyb
	cmpq	$0, 8(%r14,%r10,8)
	je	.Lnohyb
.Lhyb:
	xorpd	%xmm1, %xmm1
	movsd	120(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_L
	movsd	128(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_R
	movsd	128(%rsp), %xmm0	/* SR */
	movsd	120(%rsp), %xmm1	/* SL */
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2		/* SR*SL */
	movapd	%xmm0, %xmm3
	subsd	%xmm1, %xmm3		/* SR-SL */
	xorl	%r9d, %r9d
.Lmix:
	movsd	216(%rsp,%r9,8), %xmm4	/* FL[i] */
	mulsd	%xmm0, %xmm4
	movsd	256(%rsp,%r9,8), %xmm5	/* FR[i] */
	mulsd	%xmm1, %xmm5
	subsd	%xmm5, %xmm4
	movsd	176(%rsp,%r9,8), %xmm5	/* UR[i] */
	subsd	136(%rsp,%r9,8), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, 64(%rsp,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lmix
	jmp	.Lvisc

.Lnohyb:
	xorpd	%xmm1, %xmm1
	movsd	120(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_L
	movsd	128(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_R

	/* ---------- HLLC ---------- */
	movsd	120(%rsp), %xmm0	/* SL */
	movsd	8(%rdi), %xmm1		/* uL */
	movsd	128(%rsp), %xmm3	/* SR */
	movsd	8(%rsi), %xmm4		/* uR */
	movapd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	mulsd	(%rdi), %xmm2		/* lm = rhoL*(SL-uL) */
	movapd	%xmm3, %xmm5
	subsd	%xmm4, %xmm5
	mulsd	(%rsi), %xmm5		/* rm = rhoR*(SR-uR) */
	/* qs = (rm*uR - lm*uL + pL - pR)/(rm-lm) */
	movapd	%xmm5, %xmm6
	mulsd	%xmm4, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	%xmm1, %xmm7
	subsd	%xmm7, %xmm6
	addsd	32(%rdi), %xmm6
	subsd	32(%rsi), %xmm6
	movapd	%xmm5, %xmm7
	subsd	%xmm2, %xmm7
	divsd	%xmm7, %xmm6		/* qs */
	/* ps = lm*(qs-uL) + pL */
	movapd	%xmm6, %xmm8
	subsd	%xmm1, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	32(%rdi), %xmm8		/* ps */
	movsd	%xmm6, 296(%rsp)
	movsd	%xmm8, 304(%rsp)
	/* choose K */
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm6
	jae	.Lhk_L
	movq	%rsi, %rax
	leaq	176(%rsp), %rdx		/* U_K */
	leaq	256(%rsp), %r11		/* F_K */
	movsd	128(%rsp), %xmm10	/* S = SR */
	jmp	.Lhk_go
.Lhk_L:
	movq	%rdi, %rax
	leaq	136(%rsp), %rdx
	leaq	216(%rsp), %r11
	movsd	120(%rsp), %xmm10	/* S = SL */
.Lhk_go:
	movsd	296(%rsp), %xmm12	/* qs */
	movsd	304(%rsp), %xmm13	/* ps */
	movsd	8(%rax), %xmm0		/* uK */
	movapd	%xmm10, %xmm1
	subsd	%xmm0, %xmm1		/* nk = S-uK */
	movapd	%xmm10, %xmm2
	subsd	%xmm12, %xmm2		/* dk = S-qs */
	movapd	%xmm1, %xmm11
	divsd	%xmm2, %xmm11		/* t = nk/dk */
	movsd	(%rax), %xmm3		/* rhoK */
	mulsd	%xmm11, %xmm3		/* Us0 */
	movapd	%xmm3, %xmm4
	mulsd	%xmm12, %xmm4		/* Us1 */
	movsd	16(%rdx), %xmm5
	mulsd	%xmm11, %xmm5		/* Us2 */
	movsd	24(%rdx), %xmm6
	mulsd	%xmm11, %xmm6		/* Us3 */
	movsd	32(%rdx), %xmm7
	mulsd	%xmm1, %xmm7		/* U4K*nk */
	movapd	%xmm13, %xmm8
	mulsd	%xmm12, %xmm8		/* ps*qs */
	addsd	%xmm8, %xmm7
	movsd	32(%rax), %xmm8		/* pK */
	mulsd	%xmm0, %xmm8		/* pK*uK */
	subsd	%xmm8, %xmm7
	divsd	%xmm2, %xmm7		/* Us4 */
	movsd	%xmm3, 64(%rsp)
	movsd	%xmm4, 72(%rsp)
	movsd	%xmm5, 80(%rsp)
	movsd	%xmm6, 88(%rsp)
	movsd	%xmm7, 96(%rsp)
	/* F = F_K + S*(Us - U_K) */
	xorl	%r9d, %r9d
.Lh_loop:
	movsd	64(%rsp,%r9,8), %xmm0
	subsd	(%rdx,%r9,8), %xmm0
	mulsd	%xmm10, %xmm0
	addsd	(%r11,%r9,8), %xmm0
	movsd	%xmm0, 64(%rsp,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lh_loop
	jmp	.Lvisc

.Lcopy_L:
	leaq	216(%rsp), %rdx
	jmp	.Lcopy
.Lcopy_R:
	leaq	256(%rsp), %rdx
.Lcopy:
	xorl	%r9d, %r9d
.Lcopy_loop:
	movsd	(%rdx,%r9,8), %xmm0
	movsd	%xmm0, 64(%rsp,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lcopy_loop
	jmp	.Lvisc

.Lzero:
	xorpd	%xmm0, %xmm0
	xorl	%r9d, %r9d
.Lzero_loop:
	movsd	%xmm0, 64(%rsp,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lzero_loop

	/* ---------------- Step 4: artificial viscosity ---------------- */
.Lvisc:
	movsd	24(%rsp), %xmm0		/* cvisc */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lstore
	leaq	2(%r10), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %rdi	/* A = cell f-1 (raw) */
	leaq	56(%rdi), %rsi		/* B = cell f (raw) */

	/* C_X for X = A (136..175), B (176..215) */
	xorl	%r9d, %r9d
.Lcv_loop:
	movq	%rdi, %rax
	testq	%r9, %r9
	je	.Lcv_have
	movq	%rsi, %rax
.Lcv_have:
	imulq	$40, %r9, %rcx
	movsd	0(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	16(%rax), %xmm2
	movsd	24(%rax), %xmm3
	movsd	48(%rax), %xmm6
	movapd	%xmm1, %xmm7
	mulsd	%xmm1, %xmm7
	movapd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	.Lc_05(%rip), %xmm7
	addsd	%xmm6, %xmm7		/* E */
	movsd	%xmm0, 136(%rsp,%rcx)
	movapd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, 144(%rsp,%rcx)
	movapd	%xmm0, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	%xmm9, 152(%rsp,%rcx)
	movapd	%xmm0, %xmm9
	mulsd	%xmm3, %xmm9
	movsd	%xmm9, 160(%rsp,%rcx)
	movsd	%xmm7, 168(%rsp,%rcx)
	incq	%r9
	cmpq	$2, %r9
	jl	.Lcv_loop

	/* nu = cvisc * max(uA-uB, 0) */
	movsd	8(%rdi), %xmm0
	subsd	8(%rsi), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	24(%rsp), %xmm0
	xorl	%r9d, %r9d
.Lvloop:
	movsd	136(%rsp,%r9,8), %xmm1
	subsd	176(%rsp,%r9,8), %xmm1	/* C_A - C_B */
	mulsd	%xmm0, %xmm1
	addsd	64(%rsp,%r9,8), %xmm1
	movsd	%xmm1, 64(%rsp,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lvloop

	/* store the 5 flux components of face f */
.Lstore:
	imulq	$40, %r10, %rax
	leaq	(%rbx,%rax), %rdx
	xorl	%r9d, %r9d
.Lsloop:
	movsd	64(%rsp,%r9,8), %xmm0
	movsd	%xmm0, (%rdx,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lsloop

	incq	%r10
	cmpq	%r12, %r10
	jle	.Lface

	/* ---------------- epilogue ---------------- */
	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section	.rodata
	.align	8
.Lc_one:	.double	1.0
.Lc_05:		.double	0.5
.Lc_qtr:	.double	0.25
.Lc_3:		.double	3.0
.Lc_4:		.double	4.0
.Lc_5:		.double	5.0
.Lc_6:		.double	6.0
.Lc_7:		.double	7.0
.Lc_11:		.double	11.0
.Lc_085:	.double	0.85
.Lc_010:	.double	0.10
.Lc_075:	.double	0.75
.Lc_050:	.double	0.50
.Lc_tiny1:	.double	1e-99
.Lc_tiny2:	.double	1e-36
.Lc_13_12:	.double	1.0833333333333333
.Lc_01:		.double	0.1
.Lc_06:		.double	0.6
.Lc_03:		.double	0.3

	.section	.note.GNU-stack,"",@progbits
