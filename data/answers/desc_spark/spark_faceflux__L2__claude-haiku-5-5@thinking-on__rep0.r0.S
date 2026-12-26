/*
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * x86-64 System V, GNU as (AT&T). Scalar SSE2 only. No calls.
 *
 * Interpretation notes:
 *  - U and W vectors are 5-component: (rho, rho*u, rho*v, rho*w, E).
 *  - Zero-flux test (tiny) is applied first; hybrid switch is used only
 *    when the Riemann flux was not zeroed.
 *  - Scratch lives in a fixed-size stack frame (independent of n).
 *
 * Frame layout (offsets from %rsp):
 *   0 tiny  8 smalldens  16 smallpres  24 cvisc  32 hybrid  40 n  48 q
 *  56 shock  64 flux  72 fC  80 jk  88 C  96 s
 *  128 VL[7]  184 VR[7]
 *  240 P1 248 P2 256 P3 264 M1 272 M2 280 M3
 *  288 B1 296 B2 304 B3 312 tau 320 W1 328 W2 336 W3
 *  344 cc  352 qplus  360 qminus
 *  368 rhoL 376 uL 384 vL 392 wL 400 pL 408 gL 416 epsL
 *  424 rhoR 432 uR 440 vR 448 wR 456 pR 464 gR 472 epsR
 *  480 cL 488 cR 496 SL 504 SR 512 EL 520 ER 528 qs 536 ps
 *  544 NL 552 DL 560 NR 568 DR
 *  576 FL[5] 616 FR[5] 656 UL[5] 696 UR[5] 736 USL[5] 776 USR[5]
 *  816 FX[5] 864 WA[5] 904 WB[5] 944 nu
 */

	.macro WVEC ptr, dst
	movsd	0(\ptr), %xmm0
	movsd	8(\ptr), %xmm1
	movsd	16(\ptr), %xmm2
	movsd	24(\ptr), %xmm3
	movsd	48(\ptr), %xmm4
	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm0, %xmm6
	mulsd	.LC05(%rip), %xmm6
	mulsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm0, \dst(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, (\dst+8)(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, (\dst+16)(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, (\dst+24)(%rsp)
	movsd	%xmm6, (\dst+32)(%rsp)
	.endm

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$960, %rsp

	movsd	%xmm0, 0(%rsp)
	movsd	%xmm1, 8(%rsp)
	movsd	%xmm2, 16(%rsp)
	movsd	%xmm3, 24(%rsp)
	movq	%rcx, 32(%rsp)
	movq	%rdi, 40(%rsp)
	movq	%rsi, 48(%rsp)
	movq	%rdx, 56(%rsp)
	movq	%r8, 64(%rsp)

	movq	%rdi, %r13			/* n */
	movq	%rsi, %r14			/* q */
	movq	%rdx, %r15			/* shock */
	xorq	%r12, %r12			/* f = 0 */

/* ------------------------------------------------------------------ */
.Lface_loop:
	movq	$0, 96(%rsp)			/* s = 0 (cell A), then 1 (cell B) */

.Lpass_loop:
	/* C = f + s - 1 */
	movq	%r12, %rax
	addq	96(%rsp), %rax
	subq	$1, %rax
	movq	%rax, 88(%rsp)

	/* flattening: fC = min over j = C-1..C+1 of ftilde(j) */
	movsd	.LONE(%rip), %xmm0
	movsd	%xmm0, 72(%rsp)
	movq	$0, 80(%rsp)
.Lflat_loop:
	movq	88(%rsp), %rax
	addq	80(%rsp), %rax
	subq	$1, %rax			/* j */
	leaq	4(%rax), %rcx
	imulq	$56, %rcx, %rcx
	addq	%r14, %rcx			/* rcx = &cell j */

	movsd	88(%rcx), %xmm2		/* p_{j+1} */
	subsd	-24(%rcx), %xmm2	/* - p_{j-1} */
	andpd	.LABSMASK(%rip), %xmm2	/* Dp */
	movsd	144(%rcx), %xmm1	/* p_{j+2} */
	subsd	-80(%rcx), %xmm1	/* - p_{j-2} */
	andpd	.LABSMASK(%rip), %xmm1
	maxsd	.LETA(%rip), %xmm1	/* den */
	movapd	%xmm2, %xmm0
	divsd	%xmm1, %xmm0		/* b */
	movsd	40(%rcx), %xmm3		/* gamma_j */
	mulsd	32(%rcx), %xmm3		/* gamma_j * p_j */
	movapd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4		/* Z */
	movsd	.LC085(%rip), %xmm5
	subsd	%xmm0, %xmm5		/* 0.85 - b */
	movsd	.LC085(%rip), %xmm6
	subsd	.LC075(%rip), %xmm6	/* 0.85 - 0.75 */
	divsd	%xmm6, %xmm5
	minsd	.LONE(%rip), %xmm5
	maxsd	.LZERO(%rip), %xmm5	/* a_j */
	movsd	.LC075(%rip), %xmm6
	subsd	%xmm4, %xmm6		/* 0.75 - Z */
	divsd	.LC05(%rip), %xmm6	/* / (0.75 - 0.25) */
	minsd	.LONE(%rip), %xmm6
	maxsd	%xmm6, %xmm5		/* t = max(a, g) */
	movsd	64(%rcx), %xmm7		/* u_{j+1} */
	ucomisd	-48(%rcx), %xmm7	/* vs u_{j-1} */
	jb	.Lft_keep
	movsd	.LONE(%rip), %xmm5
.Lft_keep:
	movsd	72(%rsp), %xmm1
	minsd	%xmm5, %xmm1
	movsd	%xmm1, 72(%rsp)

	addq	$1, 80(%rsp)
	cmpq	$3, 80(%rsp)
	jl	.Lflat_loop

	/* reconstruction setup: rsi = &cell C */
	movq	88(%rsp), %rsi
	addq	$4, %rsi
	imulq	$56, %rsi, %rsi
	addq	%r14, %rsi
	xorl	%edx, %edx			/* rdx = 8*v */

.Lrecon_v:
	movsd	-112(%rsi,%rdx), %xmm0	/* a = q_{-2} */
	movsd	-56(%rsi,%rdx), %xmm1	/* b = q_{-1} */
	movsd	(%rsi,%rdx), %xmm2	/* c = q_0 */
	movsd	56(%rsi,%rdx), %xmm3	/* d = q_1 */
	movsd	112(%rsi,%rdx), %xmm4	/* e = q_2 */
	movsd	%xmm2, 344(%rsp)

	/* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5		/* 2b */
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6		/* t1 */
	mulsd	%xmm6, %xmm6
	mulsd	.LC1312(%rip), %xmm6
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5		/* 2b */
	addsd	%xmm5, %xmm5		/* 4b */
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7		/* a-4b */
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5		/* 2c */
	addsd	%xmm2, %xmm5		/* 3c */
	addsd	%xmm5, %xmm7		/* t2 */
	mulsd	%xmm7, %xmm7
	mulsd	.LC025(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 288(%rsp)

	/* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5		/* 2c */
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6		/* t3 */
	mulsd	%xmm6, %xmm6
	mulsd	.LC1312(%rip), %xmm6
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7		/* t4 */
	mulsd	%xmm7, %xmm7
	mulsd	.LC025(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 296(%rsp)

	/* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5		/* 2d */
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6		/* t5 */
	mulsd	%xmm6, %xmm6
	mulsd	.LC1312(%rip), %xmm6
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7		/* 2c */
	addsd	%xmm2, %xmm7		/* 3c */
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5		/* 2d */
	addsd	%xmm5, %xmm5		/* 4d */
	subsd	%xmm5, %xmm7
	addsd	%xmm4, %xmm7		/* t6 */
	mulsd	%xmm7, %xmm7
	mulsd	.LC025(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 304(%rsp)

	/* P1 = a/3 - 7b/6 + 11c/6 */
	movapd	%xmm0, %xmm5
	mulsd	.LTHIRD(%rip), %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.LSEVSIX(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.LELEVSIX(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 240(%rsp)

	/* P2 = -b/6 + 5c/6 + d/3 */
	movapd	%xmm2, %xmm5
	mulsd	.LFIVESIX(%rip), %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.LSIXTH(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	.LTHIRD(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 248(%rsp)

	/* P3 = c/3 + 5d/6 - e/6 */
	movapd	%xmm2, %xmm5
	mulsd	.LTHIRD(%rip), %xmm5
	movapd	%xmm3, %xmm6
	mulsd	.LFIVESIX(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm4, %xmm6
	mulsd	.LSIXTH(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, 256(%rsp)

	/* M1 = -a/6 + 5b/6 + c/3 */
	movapd	%xmm1, %xmm5
	mulsd	.LFIVESIX(%rip), %xmm5
	movapd	%xmm0, %xmm6
	mulsd	.LSIXTH(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.LTHIRD(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 264(%rsp)

	/* M2 = b/3 + 5c/6 - d/6 */
	movapd	%xmm1, %xmm5
	mulsd	.LTHIRD(%rip), %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.LFIVESIX(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	.LSIXTH(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, 272(%rsp)

	/* M3 = 11c/6 - 7d/6 + e/3 */
	movapd	%xmm2, %xmm5
	mulsd	.LELEVSIX(%rip), %xmm5
	movapd	%xmm3, %xmm6
	mulsd	.LSEVSIX(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm4, %xmm6
	mulsd	.LTHIRD(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 280(%rsp)

	/* tau5 = |beta1 - beta3| */
	movsd	288(%rsp), %xmm0
	subsd	304(%rsp), %xmm0
	andpd	.LABSMASK(%rip), %xmm0
	movsd	%xmm0, 312(%rsp)

	/* W_k = 1 + tau5/(beta_k + 1e-36) */
	movsd	288(%rsp), %xmm1
	addsd	.LC1E36(%rip), %xmm1
	movsd	312(%rsp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.LONE(%rip), %xmm2
	movsd	%xmm2, 320(%rsp)

	movsd	296(%rsp), %xmm1
	addsd	.LC1E36(%rip), %xmm1
	movsd	312(%rsp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.LONE(%rip), %xmm2
	movsd	%xmm2, 328(%rsp)

	movsd	304(%rsp), %xmm1
	addsd	.LC1E36(%rip), %xmm1
	movsd	312(%rsp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.LONE(%rip), %xmm2
	movsd	%xmm2, 336(%rsp)

	/* q+ : g+ = (0.1, 0.6, 0.3) */
	movsd	320(%rsp), %xmm0
	mulsd	.LC01(%rip), %xmm0
	movsd	328(%rsp), %xmm1
	mulsd	.LC06(%rip), %xmm1
	movsd	336(%rsp), %xmm2
	mulsd	.LC03(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	mulsd	240(%rsp), %xmm0
	mulsd	248(%rsp), %xmm1
	mulsd	256(%rsp), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	divsd	%xmm3, %xmm0
	movsd	72(%rsp), %xmm4		/* f_C */
	mulsd	%xmm4, %xmm0
	movsd	.LONE(%rip), %xmm5
	subsd	%xmm4, %xmm5
	mulsd	344(%rsp), %xmm5
	addsd	%xmm5, %xmm0
	movsd	%xmm0, 352(%rsp)

	/* q- : g- = (0.3, 0.6, 0.1) */
	movsd	320(%rsp), %xmm0
	mulsd	.LC03(%rip), %xmm0
	movsd	328(%rsp), %xmm1
	mulsd	.LC06(%rip), %xmm1
	movsd	336(%rsp), %xmm2
	mulsd	.LC01(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	mulsd	264(%rsp), %xmm0
	mulsd	272(%rsp), %xmm1
	mulsd	280(%rsp), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	divsd	%xmm3, %xmm0
	movsd	72(%rsp), %xmm4
	mulsd	%xmm4, %xmm0
	movsd	.LONE(%rip), %xmm5
	subsd	%xmm4, %xmm5
	mulsd	344(%rsp), %xmm5
	addsd	%xmm5, %xmm0
	movsd	%xmm0, 360(%rsp)

	/* monotonicity check */
	movsd	352(%rsp), %xmm6	/* qp */
	movsd	360(%rsp), %xmm7	/* qm */
	movsd	344(%rsp), %xmm5	/* c */
	movapd	%xmm6, %xmm0
	subsd	%xmm5, %xmm0		/* qp - c */
	movapd	%xmm5, %xmm1
	subsd	%xmm7, %xmm1		/* c - qm */
	mulsd	%xmm1, %xmm0
	ucomisd	.LZERO(%rip), %xmm0
	jp	.Lkeep_k
	ja	.Lkeep_k
	movapd	%xmm5, %xmm6
	movapd	%xmm5, %xmm7
.Lkeep_k:
	movapd	%xmm6, %xmm0
	movapd	%xmm7, %xmm1

	cmpq	$0, 96(%rsp)
	jne	.Lstore_m
	movsd	%xmm0, 128(%rsp,%rdx)	/* VL[v] = Q+ of cell A */
	jmp	.Lnext_v
.Lstore_m:
	movsd	%xmm1, 184(%rsp,%rdx)	/* VR[v] = Q- of cell B */
.Lnext_v:
	addq	$8, %rdx
	cmpq	$56, %rdx
	jb	.Lrecon_v

	addq	$1, 96(%rsp)
	cmpq	$2, 96(%rsp)
	jb	.Lpass_loop

/* ------------------------------ Riemann ----------------------------- */
	/* face states, with density/pressure floors */
	movsd	128(%rsp), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 368(%rsp)
	movsd	136(%rsp), %xmm0
	movsd	%xmm0, 376(%rsp)
	movsd	144(%rsp), %xmm0
	movsd	%xmm0, 384(%rsp)
	movsd	152(%rsp), %xmm0
	movsd	%xmm0, 392(%rsp)
	movsd	160(%rsp), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 400(%rsp)
	movsd	168(%rsp), %xmm0
	movsd	%xmm0, 408(%rsp)
	movsd	176(%rsp), %xmm0
	movsd	%xmm0, 416(%rsp)

	movsd	184(%rsp), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 424(%rsp)
	movsd	192(%rsp), %xmm0
	movsd	%xmm0, 432(%rsp)
	movsd	200(%rsp), %xmm0
	movsd	%xmm0, 440(%rsp)
	movsd	208(%rsp), %xmm0
	movsd	%xmm0, 448(%rsp)
	movsd	216(%rsp), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 456(%rsp)
	movsd	224(%rsp), %xmm0
	movsd	%xmm0, 464(%rsp)
	movsd	232(%rsp), %xmm0
	movsd	%xmm0, 472(%rsp)

	/* zero-flux test: 0 < x < tau for rho or p on either side */
	movsd	368(%rsp), %xmm0
	ucomisd	0(%rsp), %xmm0
	jb	.Lzero
	movsd	400(%rsp), %xmm0
	ucomisd	0(%rsp), %xmm0
	jb	.Lzero
	movsd	424(%rsp), %xmm0
	ucomisd	0(%rsp), %xmm0
	jb	.Lzero
	movsd	456(%rsp), %xmm0
	ucomisd	0(%rsp), %xmm0
	jb	.Lzero

	/* sound speeds */
	movsd	408(%rsp), %xmm0	/* gL */
	mulsd	400(%rsp), %xmm0	/* gL pL */
	divsd	368(%rsp), %xmm0	/* / rhoL */
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 480(%rsp)
	movsd	464(%rsp), %xmm0	/* gR */
	mulsd	456(%rsp), %xmm0	/* gR pR */
	divsd	424(%rsp), %xmm0	/* / rhoR */
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 488(%rsp)

	/* SL, SR */
	movsd	376(%rsp), %xmm0
	subsd	480(%rsp), %xmm0
	movsd	432(%rsp), %xmm1
	subsd	488(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 496(%rsp)
	movsd	376(%rsp), %xmm0
	addsd	480(%rsp), %xmm0
	movsd	432(%rsp), %xmm1
	addsd	488(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 504(%rsp)

	/* EL = 1/2 rho |u|^2 + eps */
	movsd	376(%rsp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	384(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	392(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	368(%rsp), %xmm1
	mulsd	.LC05(%rip), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	416(%rsp), %xmm1
	movsd	%xmm1, 512(%rsp)

	/* ER */
	movsd	432(%rsp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	440(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	448(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	424(%rsp), %xmm1
	mulsd	.LC05(%rip), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	472(%rsp), %xmm1
	movsd	%xmm1, 520(%rsp)

	/* FL (576..) and UL (656..) */
	movsd	368(%rsp), %xmm0	/* rho */
	movsd	376(%rsp), %xmm1	/* u */
	movsd	384(%rsp), %xmm2	/* v */
	movsd	392(%rsp), %xmm3	/* w */
	movsd	400(%rsp), %xmm4	/* p */
	movsd	512(%rsp), %xmm5	/* E */
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6		/* rho u */
	movsd	%xmm6, 576(%rsp)
	movsd	%xmm6, 664(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm1, %xmm7
	addsd	%xmm4, %xmm7
	movsd	%xmm7, 584(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 592(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 600(%rsp)
	movapd	%xmm5, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, 608(%rsp)
	movsd	%xmm0, 656(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 672(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 680(%rsp)
	movsd	%xmm5, 688(%rsp)

	/* FR (616..) and UR (696..) */
	movsd	424(%rsp), %xmm0
	movsd	432(%rsp), %xmm1
	movsd	440(%rsp), %xmm2
	movsd	448(%rsp), %xmm3
	movsd	456(%rsp), %xmm4
	movsd	520(%rsp), %xmm5
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 616(%rsp)
	movsd	%xmm6, 704(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm1, %xmm7
	addsd	%xmm4, %xmm7
	movsd	%xmm7, 624(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 632(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 640(%rsp)
	movapd	%xmm5, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, 648(%rsp)
	movsd	%xmm0, 696(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 712(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 720(%rsp)
	movsd	%xmm5, 728(%rsp)

	/* NL, NR */
	movsd	496(%rsp), %xmm0
	subsd	376(%rsp), %xmm0
	movsd	%xmm0, 544(%rsp)
	movsd	504(%rsp), %xmm0
	subsd	432(%rsp), %xmm0
	movsd	%xmm0, 560(%rsp)

	/* q* */
	movsd	424(%rsp), %xmm2	/* rhoR */
	mulsd	432(%rsp), %xmm2	/* rhoR uR */
	mulsd	560(%rsp), %xmm2	/* * NR */
	movsd	368(%rsp), %xmm3	/* rhoL */
	mulsd	376(%rsp), %xmm3	/* rhoL uL */
	mulsd	544(%rsp), %xmm3	/* * NL */
	subsd	%xmm3, %xmm2
	addsd	400(%rsp), %xmm2	/* + pL */
	subsd	456(%rsp), %xmm2	/* - pR */
	movsd	424(%rsp), %xmm4
	mulsd	560(%rsp), %xmm4	/* rhoR NR */
	movsd	368(%rsp), %xmm5
	mulsd	544(%rsp), %xmm5	/* rhoL NL */
	subsd	%xmm5, %xmm4
	divsd	%xmm4, %xmm2
	movsd	%xmm2, 528(%rsp)

	/* DL, DR */
	movsd	496(%rsp), %xmm0
	subsd	528(%rsp), %xmm0
	movsd	%xmm0, 552(%rsp)
	movsd	504(%rsp), %xmm0
	subsd	528(%rsp), %xmm0
	movsd	%xmm0, 568(%rsp)

	/* p* = rhoL NL (qs - uL) + pL */
	movsd	368(%rsp), %xmm1
	mulsd	544(%rsp), %xmm1
	movsd	528(%rsp), %xmm0
	subsd	376(%rsp), %xmm0
	mulsd	%xmm0, %xmm1
	addsd	400(%rsp), %xmm1
	movsd	%xmm1, 536(%rsp)

	/* U*L */
	movsd	368(%rsp), %xmm0
	mulsd	544(%rsp), %xmm0
	divsd	552(%rsp), %xmm0	/* K_L = rhoL NL / DL */
	movsd	%xmm0, 736(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	528(%rsp), %xmm1
	movsd	%xmm1, 744(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	384(%rsp), %xmm1
	movsd	%xmm1, 752(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	392(%rsp), %xmm1
	movsd	%xmm1, 760(%rsp)
	movsd	512(%rsp), %xmm1
	mulsd	544(%rsp), %xmm1
	movsd	536(%rsp), %xmm2
	mulsd	528(%rsp), %xmm2
	addsd	%xmm2, %xmm1
	movsd	400(%rsp), %xmm2
	mulsd	376(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	divsd	552(%rsp), %xmm1
	movsd	%xmm1, 768(%rsp)

	/* U*R */
	movsd	424(%rsp), %xmm0
	mulsd	560(%rsp), %xmm0
	divsd	568(%rsp), %xmm0	/* K_R = rhoR NR / DR */
	movsd	%xmm0, 776(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	528(%rsp), %xmm1
	movsd	%xmm1, 784(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	440(%rsp), %xmm1
	movsd	%xmm1, 792(%rsp)
	movapd	%xmm0, %xmm1
	mulsd	448(%rsp), %xmm1
	movsd	%xmm1, 800(%rsp)
	movsd	520(%rsp), %xmm1
	mulsd	560(%rsp), %xmm1
	movsd	536(%rsp), %xmm2
	mulsd	528(%rsp), %xmm2
	addsd	%xmm2, %xmm1
	movsd	456(%rsp), %xmm2
	mulsd	432(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	divsd	568(%rsp), %xmm1
	movsd	%xmm1, 808(%rsp)

	/* flux selection */
	cmpq	$0, 32(%rsp)
	je	.Lnormal_sel
	movq	(%r15,%r12,8), %rcx		/* shock[f]   = shock of cell f-1 */
	movq	8(%r15,%r12,8), %rdx		/* shock[f+1] = shock of cell f   */
	orq	%rdx, %rcx
	je	.Lnormal_sel
	movsd	496(%rsp), %xmm0
	ucomisd	.LZERO(%rip), %xmm0
	ja	.Lmode_FL
	movsd	504(%rsp), %xmm1
	ucomisd	.LZERO(%rip), %xmm1
	jb	.Lmode_FR
	jmp	.Lmode_HLL

.Lnormal_sel:
	movsd	496(%rsp), %xmm0
	ucomisd	.LZERO(%rip), %xmm0
	jae	.Lmode_FL
	movsd	528(%rsp), %xmm0
	ucomisd	.LZERO(%rip), %xmm0
	jae	.Lmode_B
	movsd	504(%rsp), %xmm0
	ucomisd	.LZERO(%rip), %xmm0
	jae	.Lmode_C
	jmp	.Lmode_FR

.Lmode_FL:
	xorl	%ecx, %ecx
.Lmode_FL_loop:
	movsd	576(%rsp,%rcx), %xmm0
	movsd	%xmm0, 816(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jb	.Lmode_FL_loop
	jmp	.Lvisc

.Lmode_FR:
	xorl	%ecx, %ecx
.Lmode_FR_loop:
	movsd	616(%rsp,%rcx), %xmm0
	movsd	%xmm0, 816(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jb	.Lmode_FR_loop
	jmp	.Lvisc

/* F = F_L + S_L (U*_L - U_L) */
.Lmode_B:
	xorl	%ecx, %ecx
.Lmode_B_loop:
	movsd	736(%rsp,%rcx), %xmm0
	subsd	656(%rsp,%rcx), %xmm0
	mulsd	496(%rsp), %xmm0
	addsd	576(%rsp,%rcx), %xmm0
	movsd	%xmm0, 816(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jb	.Lmode_B_loop
	jmp	.Lvisc

/* F = F_R + S_R (U*_R - U_R) */
.Lmode_C:
	xorl	%ecx, %ecx
.Lmode_C_loop:
	movsd	776(%rsp,%rcx), %xmm0
	subsd	696(%rsp,%rcx), %xmm0
	mulsd	504(%rsp), %xmm0
	addsd	616(%rsp,%rcx), %xmm0
	movsd	%xmm0, 816(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jb	.Lmode_C_loop
	jmp	.Lvisc

/* HLL: (SR FL - SL FR + SR SL (UR - UL)) / (SR - SL) */
.Lmode_HLL:
	xorl	%ecx, %ecx
.Lmode_HLL_loop:
	movsd	504(%rsp), %xmm0
	mulsd	576(%rsp,%rcx), %xmm0
	movsd	496(%rsp), %xmm1
	mulsd	616(%rsp,%rcx), %xmm1
	subsd	%xmm1, %xmm0
	movsd	504(%rsp), %xmm2
	mulsd	496(%rsp), %xmm2
	movsd	696(%rsp,%rcx), %xmm3
	subsd	656(%rsp,%rcx), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm0
	movsd	504(%rsp), %xmm4
	subsd	496(%rsp), %xmm4
	divsd	%xmm4, %xmm0
	movsd	%xmm0, 816(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jb	.Lmode_HLL_loop
	jmp	.Lvisc

/* zero Riemann flux */
.Lzero:
	pxor	%xmm0, %xmm0
	movsd	%xmm0, 816(%rsp)
	movsd	%xmm0, 824(%rsp)
	movsd	%xmm0, 832(%rsp)
	movsd	%xmm0, 840(%rsp)
	movsd	%xmm0, 848(%rsp)

/* artificial viscosity and store */
.Lvisc:
	leaq	3(%r12), %rdi
	imulq	$56, %rdi, %rdi
	addq	%r14, %rdi			/* &cell A = &cell f-1 */
	leaq	56(%rdi), %rsi			/* &cell B = &cell f   */

	movsd	8(%rdi), %xmm0
	subsd	8(%rsi), %xmm0			/* uA - uB */
	pxor	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	24(%rsp), %xmm0			/* nu = cvisc * max(uA-uB, 0) */
	movsd	%xmm0, 944(%rsp)

	WVEC	%rdi, 864			/* WA */
	WVEC	%rsi, 904			/* WB */

	xorl	%ecx, %ecx
	movq	%r12, %rbp
	imulq	$40, %rbp, %rbp
	addq	64(%rsp), %rbp			/* &flux[5f] */
.Lvisc_loop:
	movsd	864(%rsp,%rcx), %xmm0
	subsd	904(%rsp,%rcx), %xmm0
	mulsd	944(%rsp), %xmm0
	addsd	816(%rsp,%rcx), %xmm0
	movsd	%xmm0, (%rbp,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jb	.Lvisc_loop

/* ------------------------------------------------------------------ */
.Lface_next:
	addq	$1, %r12
	cmpq	%r13, %r12
	jle	.Lface_loop

	addq	$960, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

/* ------------------------------------------------------------------ */
	.section	.rodata
	.p2align	4
.LABSMASK:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.p2align	3
.LONE:		.double	1.0
.LZERO:		.double	0.0
.LETA:		.double	1e-99
.LC1E36:	.double	1e-36
.LC085:		.double	0.85
.LC075:		.double	0.75
.LC05:		.double	0.5
.LC025:		.double	0.25
.LC1312:	.double	1.0833333333333333
.LTHIRD:	.double	0.3333333333333333
.LSEVSIX:	.double	1.1666666666666667
.LELEVSIX:	.double	1.8333333333333333
.LFIVESIX:	.double	0.8333333333333334
.LSIXTH:	.double	0.16666666666666666
.LC01:		.double	0.1
.LC06:		.double	0.6
.LC03:		.double	0.3

	.section	.note.GNU-stack,"",@progbits
