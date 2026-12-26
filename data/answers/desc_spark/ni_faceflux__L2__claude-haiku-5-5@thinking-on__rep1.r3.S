/* ni_faceflux - x86-64 System V, GNU as (AT&T syntax)

   void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
                    double tiny, double smalldens, double smallpres,
                    double cvisc, double *flux)

   n -> %rdi, q -> %rsi, shock -> %rdx, hybrid -> %rcx,
   tiny -> %xmm0, smalldens -> %xmm1, smallpres -> %xmm2, cvisc -> %xmm3,
   flux -> %r8

   Callee-saved registers used: %rbx (n), %r12 (q), %r13 (shock),
   %r14 (flux), %r15 (face index f). Locals live at literal offsets from %rsp.

   Cell i (-3..n+2) raw pointer = q + 56*(i+3).
   Cell A = f-1 raw pointer = q + 56*(f+2).  Cell B = f = A + 56.

   Frame layout (byte offsets from %rsp):
     0 TINY, 8 SDEN, 16 SPRS, 24 CVIS, 32 KAD, 40 KTD, 48 HYB, 56 HF,
     64 PH (pass: 0 = cell A, 1 = cell B), 72 CPTR, 80 FLT,
     88 BT1, 96 BT2, 104 BT3, 112 TAU, 120 W1, 128 W2, 136 W3,
     160 RP[0..6] (q+), 216 RM[0..6] (q-),
     272 STL[0..6], 328 STR[0..6],
     384 CL, 392 CR, 400 SL, 408 SR, 416 EL, 424 ER,
     432 FLV[0..4], 472 FRV[0..4], 512 ULV[0..4], 552 URV[0..4],
     592 USL[0..4], 632 USR[0..4], 672 FRES[0..4],
     792 NL, 800 NR, 808 DL, 816 DR, 824 QS, 832 PST, 840 NU
*/

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$848, %rsp

	movq	%rdi, %rbx
	movq	%rsi, %r12
	movq	%rdx, %r13
	movq	%r8, %r14
	movq	%rcx, 48(%rsp)
	movsd	%xmm0, 0(%rsp)
	movsd	%xmm1, 8(%rsp)
	movsd	%xmm2, 16(%rsp)
	movsd	%xmm3, 24(%rsp)
	movsd	C_085(%rip), %xmm4
	subsd	C_075(%rip), %xmm4
	movsd	%xmm4, 32(%rsp)
	movsd	C_075(%rip), %xmm4
	subsd	C_025(%rip), %xmm4
	movsd	%xmm4, 40(%rsp)

	xorl	%r15d, %r15d
.Lface:
	cmpq	%rbx, %r15
	jg	.Ldone

	/* first reconstruction: cell A = f-1, pointer q + 56*(f+2) */
	movq	%r15, %r10
	imulq	$56, %r10, %r10
	addq	$112, %r10
	addq	%r12, %r10
	movq	%r10, 72(%rsp)
	movq	$0, 64(%rsp)
	jmp	.Lrecon

.Lrecon_end:
	cmpq	$0, 64(%rsp)
	jne	.Lgot_b
	/* pass 1 done: STL <- q+ of A */
	movsd	160(%rsp), %xmm0
	movsd	%xmm0, 272(%rsp)
	movsd	168(%rsp), %xmm0
	movsd	%xmm0, 280(%rsp)
	movsd	176(%rsp), %xmm0
	movsd	%xmm0, 288(%rsp)
	movsd	184(%rsp), %xmm0
	movsd	%xmm0, 296(%rsp)
	movsd	192(%rsp), %xmm0
	movsd	%xmm0, 304(%rsp)
	movsd	200(%rsp), %xmm0
	movsd	%xmm0, 312(%rsp)
	movsd	208(%rsp), %xmm0
	movsd	%xmm0, 320(%rsp)
	/* pass 2: cell B = f, pointer q + 56*(f+3) */
	movq	$1, 64(%rsp)
	addq	$56, 72(%rsp)
	jmp	.Lrecon

.Lgot_b:
	/* STR <- q- of B */
	movsd	216(%rsp), %xmm0
	movsd	%xmm0, 328(%rsp)
	movsd	224(%rsp), %xmm0
	movsd	%xmm0, 336(%rsp)
	movsd	232(%rsp), %xmm0
	movsd	%xmm0, 344(%rsp)
	movsd	240(%rsp), %xmm0
	movsd	%xmm0, 352(%rsp)
	movsd	248(%rsp), %xmm0
	movsd	%xmm0, 360(%rsp)
	movsd	256(%rsp), %xmm0
	movsd	%xmm0, 368(%rsp)
	movsd	264(%rsp), %xmm0
	movsd	%xmm0, 376(%rsp)

	/* shock flag H = shock[f] != 0 || shock[f+1] != 0 */
	movq	(%r13,%r15,8), %rax
	orq	8(%r13,%r15,8), %rax
	xorl	%ecx, %ecx
	testq	%rax, %rax
	setne	%cl
	movq	%rcx, 56(%rsp)

	/* clamp density and pressure */
	movsd	272(%rsp), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 272(%rsp)
	movsd	304(%rsp), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 304(%rsp)
	movsd	328(%rsp), %xmm0
	maxsd	8(%rsp), %xmm0
	movsd	%xmm0, 328(%rsp)
	movsd	360(%rsp), %xmm0
	maxsd	16(%rsp), %xmm0
	movsd	%xmm0, 360(%rsp)

	/* zero-flux test: 0 < rho < tiny or 0 < p < tiny on either side */
	xorpd	%xmm14, %xmm14
	movsd	0(%rsp), %xmm13
	movsd	272(%rsp), %xmm0
	ucomisd	%xmm14, %xmm0
	jbe	.Lzk1
	ucomisd	%xmm0, %xmm13
	ja	.Lzero
.Lzk1:
	movsd	304(%rsp), %xmm0
	ucomisd	%xmm14, %xmm0
	jbe	.Lzk2
	ucomisd	%xmm0, %xmm13
	ja	.Lzero
.Lzk2:
	movsd	328(%rsp), %xmm0
	ucomisd	%xmm14, %xmm0
	jbe	.Lzk3
	ucomisd	%xmm0, %xmm13
	ja	.Lzero
.Lzk3:
	movsd	360(%rsp), %xmm0
	ucomisd	%xmm14, %xmm0
	jbe	.Lzk4
	ucomisd	%xmm0, %xmm13
	ja	.Lzero
.Lzk4:
	jmp	.Lnz

.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 672(%rsp)
	movsd	%xmm0, 680(%rsp)
	movsd	%xmm0, 688(%rsp)
	movsd	%xmm0, 696(%rsp)
	movsd	%xmm0, 704(%rsp)
	jmp	.Lvisc

.Lnz:
	/* sound speeds */
	movsd	312(%rsp), %xmm0
	mulsd	304(%rsp), %xmm0
	divsd	272(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 384(%rsp)
	movsd	368(%rsp), %xmm0
	mulsd	360(%rsp), %xmm0
	divsd	328(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 392(%rsp)

	/* S_L and S_R */
	movsd	280(%rsp), %xmm0
	subsd	384(%rsp), %xmm0
	movsd	336(%rsp), %xmm1
	subsd	392(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 400(%rsp)
	movsd	280(%rsp), %xmm0
	addsd	384(%rsp), %xmm0
	movsd	336(%rsp), %xmm1
	addsd	392(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 408(%rsp)

	/* total energy left: E = 0.5 rho |u|^2 + eps */
	movsd	280(%rsp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	288(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	296(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	272(%rsp), %xmm0
	mulsd	C_HALF(%rip), %xmm0
	addsd	320(%rsp), %xmm0
	movsd	%xmm0, 416(%rsp)

	/* total energy right */
	movsd	336(%rsp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	344(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	352(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	328(%rsp), %xmm0
	mulsd	C_HALF(%rip), %xmm0
	addsd	376(%rsp), %xmm0
	movsd	%xmm0, 424(%rsp)

	/* physical fluxes and conserved states, left side */
	movsd	272(%rsp), %xmm0
	movsd	280(%rsp), %xmm1
	movsd	288(%rsp), %xmm2
	movsd	296(%rsp), %xmm3
	movsd	304(%rsp), %xmm4
	movsd	416(%rsp), %xmm5
	movsd	%xmm0, 512(%rsp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 520(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 528(%rsp)
	movapd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 536(%rsp)
	movsd	%xmm5, 544(%rsp)
	movsd	%xmm6, 432(%rsp)
	movapd	%xmm6, %xmm9
	mulsd	%xmm1, %xmm9
	addsd	%xmm4, %xmm9
	movsd	%xmm9, 440(%rsp)
	movapd	%xmm6, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	%xmm9, 448(%rsp)
	movapd	%xmm6, %xmm9
	mulsd	%xmm3, %xmm9
	movsd	%xmm9, 456(%rsp)
	movapd	%xmm5, %xmm9
	addsd	%xmm4, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, 464(%rsp)

	/* physical fluxes and conserved states, right side */
	movsd	328(%rsp), %xmm0
	movsd	336(%rsp), %xmm1
	movsd	344(%rsp), %xmm2
	movsd	352(%rsp), %xmm3
	movsd	360(%rsp), %xmm4
	movsd	424(%rsp), %xmm5
	movsd	%xmm0, 552(%rsp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 560(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 568(%rsp)
	movapd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 576(%rsp)
	movsd	%xmm5, 584(%rsp)
	movsd	%xmm6, 472(%rsp)
	movapd	%xmm6, %xmm9
	mulsd	%xmm1, %xmm9
	addsd	%xmm4, %xmm9
	movsd	%xmm9, 480(%rsp)
	movapd	%xmm6, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	%xmm9, 488(%rsp)
	movapd	%xmm6, %xmm9
	mulsd	%xmm3, %xmm9
	movsd	%xmm9, 496(%rsp)
	movapd	%xmm5, %xmm9
	addsd	%xmm4, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, 504(%rsp)

	/* q* = (rhoR uR NR - rhoL uL NL + pL - pR) / (rhoR NR - rhoL NL) */
	movsd	408(%rsp), %xmm1
	subsd	336(%rsp), %xmm1          /* NR = SR - uR */
	movsd	%xmm1, 800(%rsp)
	movsd	400(%rsp), %xmm4
	subsd	280(%rsp), %xmm4          /* NL = SL - uL */
	movsd	%xmm4, 792(%rsp)
	movsd	328(%rsp), %xmm0
	mulsd	336(%rsp), %xmm0
	mulsd	%xmm1, %xmm0              /* rhoR uR NR */
	movsd	272(%rsp), %xmm2
	mulsd	280(%rsp), %xmm2
	mulsd	%xmm4, %xmm2              /* rhoL uL NL */
	subsd	%xmm2, %xmm0
	addsd	304(%rsp), %xmm0          /* + pL */
	subsd	360(%rsp), %xmm0          /* - pR */
	movsd	328(%rsp), %xmm2
	mulsd	%xmm1, %xmm2              /* rhoR NR */
	movsd	272(%rsp), %xmm3
	mulsd	%xmm4, %xmm3              /* rhoL NL */
	subsd	%xmm3, %xmm2
	divsd	%xmm2, %xmm0
	movsd	%xmm0, 824(%rsp)          /* q* */

	/* D_L = SL - q*, D_R = SR - q* */
	movsd	400(%rsp), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, 808(%rsp)
	movsd	408(%rsp), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, 816(%rsp)

	/* p* = rhoL NL (q* - uL) + pL */
	movsd	824(%rsp), %xmm0
	subsd	280(%rsp), %xmm0
	mulsd	272(%rsp), %xmm0
	mulsd	792(%rsp), %xmm0
	addsd	304(%rsp), %xmm0
	movsd	%xmm0, 832(%rsp)

	/* U*_L */
	movsd	272(%rsp), %xmm0
	mulsd	792(%rsp), %xmm0
	divsd	808(%rsp), %xmm0          /* fL = rhoL NL / DL */
	movapd	%xmm0, %xmm1
	movsd	%xmm1, 592(%rsp)
	movapd	%xmm1, %xmm2
	mulsd	824(%rsp), %xmm2
	movsd	%xmm2, 600(%rsp)
	movapd	%xmm1, %xmm2
	mulsd	288(%rsp), %xmm2
	movsd	%xmm2, 608(%rsp)
	movapd	%xmm1, %xmm2
	mulsd	296(%rsp), %xmm2
	movsd	%xmm2, 616(%rsp)
	movsd	416(%rsp), %xmm2
	mulsd	792(%rsp), %xmm2          /* EL NL */
	movsd	832(%rsp), %xmm3
	mulsd	824(%rsp), %xmm3          /* p* q* */
	addsd	%xmm3, %xmm2
	movsd	304(%rsp), %xmm3
	mulsd	280(%rsp), %xmm3          /* pL uL */
	subsd	%xmm3, %xmm2
	divsd	808(%rsp), %xmm2
	movsd	%xmm2, 624(%rsp)

	/* U*_R */
	movsd	328(%rsp), %xmm0
	mulsd	800(%rsp), %xmm0
	divsd	816(%rsp), %xmm0          /* fR = rhoR NR / DR */
	movapd	%xmm0, %xmm1
	movsd	%xmm1, 632(%rsp)
	movapd	%xmm1, %xmm2
	mulsd	824(%rsp), %xmm2
	movsd	%xmm2, 640(%rsp)
	movapd	%xmm1, %xmm2
	mulsd	344(%rsp), %xmm2
	movsd	%xmm2, 648(%rsp)
	movapd	%xmm1, %xmm2
	mulsd	352(%rsp), %xmm2
	movsd	%xmm2, 656(%rsp)
	movsd	424(%rsp), %xmm2
	mulsd	800(%rsp), %xmm2          /* ER NR */
	movsd	832(%rsp), %xmm3
	mulsd	824(%rsp), %xmm3          /* p* q* */
	addsd	%xmm3, %xmm2
	movsd	360(%rsp), %xmm3
	mulsd	336(%rsp), %xmm3          /* pR uR */
	subsd	%xmm3, %xmm2
	divsd	816(%rsp), %xmm2
	movsd	%xmm2, 664(%rsp)

	/* choose F^R */
	xorpd	%xmm14, %xmm14
	cmpq	$0, 48(%rsp)
	je	.Lstd
	cmpq	$0, 56(%rsp)
	je	.Lstd
	movsd	400(%rsp), %xmm0
	ucomisd	%xmm14, %xmm0
	ja	.Lcopy_fl                 /* SL > 0 */
	movsd	408(%rsp), %xmm1
	ucomisd	%xmm1, %xmm14
	ja	.Lcopy_fr                 /* SR < 0 */
	jmp	.Lhll

.Lstd:
	movsd	400(%rsp), %xmm0
	ucomisd	%xmm14, %xmm0
	jae	.Lcopy_fl                 /* SL >= 0 */
	movsd	824(%rsp), %xmm1
	ucomisd	%xmm14, %xmm1
	jae	.Lstd_c2                  /* q* >= 0 */
	movsd	408(%rsp), %xmm2
	ucomisd	%xmm14, %xmm2
	jae	.Lstd_c3                  /* SR >= 0 */
	jmp	.Lcopy_fr

.Lstd_c2:
	/* F_L + S_L (U*_L - U_L) */
	movsd	400(%rsp), %xmm0
	xorl	%r9d, %r9d
.Lc2l:
	movsd	592(%rsp,%r9), %xmm1
	subsd	512(%rsp,%r9), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	432(%rsp,%r9), %xmm1
	movsd	%xmm1, 672(%rsp,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lc2l
	jmp	.Lvisc

.Lstd_c3:
	/* F_R + S_R (U*_R - U_R) */
	movsd	408(%rsp), %xmm0
	xorl	%r9d, %r9d
.Lc3l:
	movsd	632(%rsp,%r9), %xmm1
	subsd	552(%rsp,%r9), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	472(%rsp,%r9), %xmm1
	movsd	%xmm1, 672(%rsp,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lc3l
	jmp	.Lvisc

.Lcopy_fl:
	xorl	%r9d, %r9d
.Lcpl:
	movsd	432(%rsp,%r9), %xmm0
	movsd	%xmm0, 672(%rsp,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lcpl
	jmp	.Lvisc

.Lcopy_fr:
	xorl	%r9d, %r9d
.Lcpr:
	movsd	472(%rsp,%r9), %xmm0
	movsd	%xmm0, 672(%rsp,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lcpr
	jmp	.Lvisc

.Lhll:
	/* (SR F_L - SL F_R + SR SL (U_R - U_L)) / (SR - SL) */
	movsd	408(%rsp), %xmm15
	subsd	400(%rsp), %xmm15         /* SR - SL */
	movsd	408(%rsp), %xmm0
	mulsd	400(%rsp), %xmm0          /* SR SL */
	xorl	%r9d, %r9d
.Lhl:
	movsd	408(%rsp), %xmm4
	mulsd	432(%rsp,%r9), %xmm4      /* SR F_L */
	movsd	400(%rsp), %xmm5
	mulsd	472(%rsp,%r9), %xmm5      /* SL F_R */
	subsd	%xmm5, %xmm4
	movsd	552(%rsp,%r9), %xmm6
	subsd	512(%rsp,%r9), %xmm6      /* U_R - U_L */
	mulsd	%xmm0, %xmm6
	addsd	%xmm6, %xmm4
	divsd	%xmm15, %xmm4
	movsd	%xmm4, 672(%rsp,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lhl
	jmp	.Lvisc

/* ---------------- artificial viscosity and store ---------------- */
.Lvisc:
	/* r10 = cell A raw pointer = q + 56*(f+2) */
	movq	%r15, %r10
	imulq	$56, %r10, %r10
	addq	$112, %r10
	addq	%r12, %r10

	/* nu = cvisc * max(uA - uB, 0) */
	movsd	8(%r10), %xmm0
	subsd	64(%r10), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm0, %xmm1
	mulsd	24(%rsp), %xmm1
	movsd	%xmm1, 840(%rsp)

	/* W_A = (rho, rho u, rho v, rho w, E^v) in xmm0..xmm4 */
	movsd	0(%r10), %xmm0
	movsd	8(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	16(%r10), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	24(%r10), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%r10), %xmm4
	mulsd	%xmm4, %xmm4
	movsd	16(%r10), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4
	movsd	24(%r10), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	mulsd	C_HALF(%rip), %xmm4
	addsd	48(%r10), %xmm4

	/* W_B = (rho, rho u, rho v, rho w, E^v) in xmm5..xmm9 */
	movsd	56(%r10), %xmm5
	movsd	64(%r10), %xmm6
	mulsd	%xmm5, %xmm6
	movsd	72(%r10), %xmm7
	mulsd	%xmm5, %xmm7
	movsd	80(%r10), %xmm8
	mulsd	%xmm5, %xmm8
	movsd	64(%r10), %xmm9
	mulsd	%xmm9, %xmm9
	movsd	72(%r10), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	movsd	80(%r10), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm5, %xmm9
	mulsd	C_HALF(%rip), %xmm9
	addsd	104(%r10), %xmm9

	/* flux = F^R + nu (W_A - W_B) */
	movq	%r15, %rax
	imulq	$40, %rax, %rax
	addq	%r14, %rax
	movsd	840(%rsp), %xmm15

	movsd	672(%rsp), %xmm10
	movapd	%xmm0, %xmm11
	subsd	%xmm5, %xmm11
	mulsd	%xmm15, %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm10, 0(%rax)

	movsd	680(%rsp), %xmm10
	movapd	%xmm1, %xmm11
	subsd	%xmm6, %xmm11
	mulsd	%xmm15, %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm10, 8(%rax)

	movsd	688(%rsp), %xmm10
	movapd	%xmm2, %xmm11
	subsd	%xmm7, %xmm11
	mulsd	%xmm15, %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm10, 16(%rax)

	movsd	696(%rsp), %xmm10
	movapd	%xmm3, %xmm11
	subsd	%xmm8, %xmm11
	mulsd	%xmm15, %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm10, 24(%rax)

	movsd	704(%rsp), %xmm10
	movapd	%xmm4, %xmm11
	subsd	%xmm9, %xmm11
	mulsd	%xmm15, %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm10, 32(%rax)

	incq	%r15
	jmp	.Lface

/* ---------------- WENO-Z reconstruction for one cell ---------------- */
/* Input: 72(%rsp) = cell pointer (cell C), 64(%rsp) = pass.            */
/* Output: RP = q+ (7 values), RM = q- (7 values); then jump to         */
/* .Lrecon_end.                                                          */
.Lrecon:
	movq	72(%rsp), %r10

	/* flattening coefficient f_C */
	movsd	88(%r10), %xmm0
	subsd	-24(%r10), %xmm0
	andpd	C_ABS(%rip), %xmm0        /* dp */
	movsd	144(%r10), %xmm1
	subsd	-80(%r10), %xmm1
	andpd	C_ABS(%rip), %xmm1
	maxsd	C_ETA(%rip), %xmm1        /* den */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2              /* b */
	movsd	40(%r10), %xmm3
	mulsd	32(%r10), %xmm3           /* gamma p */
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4              /* Z */
	movsd	C_085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	32(%rsp), %xmm5
	minsd	C_ONE(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm5, %xmm6              /* a */
	movsd	64(%r10), %xmm7           /* u(+1) */
	movsd	8(%r10), %xmm8            /* u(0) */
	ucomisd	%xmm7, %xmm8
	ja	.Lfl_c                    /* u(0) > u(+1) */
	movsd	C_ONE(%rip), %xmm6
	jmp	.Lfl_d
.Lfl_c:
	movsd	C_075(%rip), %xmm9
	subsd	%xmm4, %xmm9
	divsd	40(%rsp), %xmm9
	minsd	C_ONE(%rip), %xmm9
	maxsd	%xmm9, %xmm6
.Lfl_d:
	movsd	%xmm6, 80(%rsp)

	xorl	%r9d, %r9d
.Lrv:
	movsd	-112(%r10,%r9,1), %xmm0   /* a = q(-2) */
	movsd	-56(%r10,%r9,1), %xmm1    /* b = q(-1) */
	movsd	(%r10,%r9,1), %xmm2       /* c = q(0) */
	movsd	56(%r10,%r9,1), %xmm3     /* d = q(+1) */
	movsd	112(%r10,%r9,1), %xmm4    /* e = q(+2) */

	/* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5              /* 2b */
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6              /* t1 */
	addsd	%xmm5, %xmm5              /* 4b */
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7              /* a-4b */
	movapd	%xmm2, %xmm8
	addsd	%xmm2, %xmm8
	addsd	%xmm2, %xmm8              /* 3c */
	addsd	%xmm8, %xmm7              /* s1 */
	mulsd	%xmm6, %xmm6
	mulsd	C_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	C_QUART(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 88(%rsp)           /* beta1 */

	/* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5              /* 2c */
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6              /* t2 */
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7              /* b-d */
	mulsd	%xmm6, %xmm6
	mulsd	C_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	C_QUART(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 96(%rsp)           /* beta2 */

	/* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5              /* 2d */
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6              /* t3 */
	addsd	%xmm5, %xmm5              /* 4d */
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7              /* 3c */
	subsd	%xmm5, %xmm7
	addsd	%xmm4, %xmm7              /* s3 */
	mulsd	%xmm6, %xmm6
	mulsd	C_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	C_QUART(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 104(%rsp)          /* beta3 */

	/* tau5 = |beta1 - beta3| */
	movsd	88(%rsp), %xmm5
	subsd	104(%rsp), %xmm5
	andpd	C_ABS(%rip), %xmm5
	movsd	%xmm5, 112(%rsp)

	/* w_k = 1 + tau5 / (beta_k + 1e-36) */
	movsd	112(%rsp), %xmm5
	movsd	88(%rsp), %xmm6
	addsd	C_EPSB(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	C_ONE(%rip), %xmm7
	movsd	%xmm7, 120(%rsp)
	movsd	96(%rsp), %xmm6
	addsd	C_EPSB(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	C_ONE(%rip), %xmm7
	movsd	%xmm7, 128(%rsp)
	movsd	104(%rsp), %xmm6
	addsd	C_EPSB(%rip), %xmm6
	movapd	%xmm5, %xmm7
	divsd	%xmm6, %xmm7
	addsd	C_ONE(%rip), %xmm7
	movsd	%xmm7, 136(%rsp)

	/* unnormalised alphas */
	movsd	120(%rsp), %xmm8          /* w1 */
	movsd	128(%rsp), %xmm9          /* w2 */
	movsd	136(%rsp), %xmm10         /* w3 */
	movapd	%xmm8, %xmm11
	mulsd	C_P3(%rip), %xmm11        /* am1 = 0.3 w1 */
	mulsd	C_P1(%rip), %xmm8         /* ap1 = 0.1 w1 */
	mulsd	C_P2(%rip), %xmm9         /* ap2 = 0.6 w2 */
	movapd	%xmm9, %xmm12             /* am2 = 0.6 w2 */
	movapd	%xmm10, %xmm13
	mulsd	C_P1(%rip), %xmm13        /* am3 = 0.1 w3 */
	mulsd	C_P3(%rip), %xmm10        /* ap3 = 0.3 w3 */

	movapd	%xmm8, %xmm14
	addsd	%xmm9, %xmm14
	addsd	%xmm10, %xmm14            /* sumP */
	movapd	%xmm11, %xmm15
	addsd	%xmm12, %xmm15
	addsd	%xmm13, %xmm15            /* sumM */

	divsd	%xmm14, %xmm8             /* omega+_1 */
	divsd	%xmm14, %xmm9             /* omega+_2 */
	divsd	%xmm14, %xmm10            /* omega+_3 */
	divsd	%xmm15, %xmm11            /* omega-_1 */
	divsd	%xmm15, %xmm12            /* omega-_2 */
	divsd	%xmm15, %xmm13            /* omega-_3 */

	/* P1 = a/3 - 7b/6 + 11c/6 */
	movapd	%xmm0, %xmm5
	mulsd	C_THIRD(%rip), %xmm5
	movapd	%xmm1, %xmm6
	mulsd	C_T76(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	C_T116(%rip), %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm8, %xmm5
	movapd	%xmm5, %xmm14             /* qP accumulator */

	/* P2 = -b/6 + 5c/6 + d/3 */
	movapd	%xmm2, %xmm6
	mulsd	C_T56(%rip), %xmm6
	movapd	%xmm1, %xmm5
	mulsd	C_T16(%rip), %xmm5
	subsd	%xmm5, %xmm6
	movapd	%xmm3, %xmm5
	mulsd	C_THIRD(%rip), %xmm5
	addsd	%xmm5, %xmm6
	mulsd	%xmm9, %xmm6
	addsd	%xmm6, %xmm14

	/* P3 = c/3 + 5d/6 - e/6 */
	movapd	%xmm2, %xmm6
	mulsd	C_THIRD(%rip), %xmm6
	movapd	%xmm3, %xmm5
	mulsd	C_T56(%rip), %xmm5
	addsd	%xmm5, %xmm6
	movapd	%xmm4, %xmm5
	mulsd	C_T16(%rip), %xmm5
	subsd	%xmm5, %xmm6
	mulsd	%xmm10, %xmm6
	addsd	%xmm6, %xmm14

	/* M1 = -a/6 + 5b/6 + c/3 */
	movapd	%xmm1, %xmm6
	mulsd	C_T56(%rip), %xmm6
	movapd	%xmm0, %xmm5
	mulsd	C_T16(%rip), %xmm5
	subsd	%xmm5, %xmm6
	movapd	%xmm2, %xmm5
	mulsd	C_THIRD(%rip), %xmm5
	addsd	%xmm5, %xmm6
	mulsd	%xmm11, %xmm6
	movapd	%xmm6, %xmm15            /* qM accumulator */

	/* M2 = b/3 + 5c/6 - d/6 */
	movapd	%xmm2, %xmm6
	mulsd	C_T56(%rip), %xmm6
	movapd	%xmm3, %xmm5
	mulsd	C_T16(%rip), %xmm5
	subsd	%xmm5, %xmm6
	movapd	%xmm1, %xmm5
	mulsd	C_THIRD(%rip), %xmm5
	addsd	%xmm5, %xmm6
	mulsd	%xmm12, %xmm6
	addsd	%xmm6, %xmm15

	/* M3 = 11c/6 - 7d/6 + e/3 */
	movapd	%xmm2, %xmm6
	mulsd	C_T116(%rip), %xmm6
	movapd	%xmm3, %xmm5
	mulsd	C_T76(%rip), %xmm5
	subsd	%xmm5, %xmm6
	movapd	%xmm4, %xmm5
	mulsd	C_THIRD(%rip), %xmm5
	addsd	%xmm5, %xmm6
	mulsd	%xmm13, %xmm6
	addsd	%xmm6, %xmm15

	/* blend with flattening: q = f qW + (1-f) c */
	movsd	80(%rsp), %xmm5          /* f */
	movsd	C_ONE(%rip), %xmm6
	subsd	%xmm5, %xmm6
	mulsd	%xmm2, %xmm6             /* (1-f) c */
	mulsd	%xmm5, %xmm14
	addsd	%xmm6, %xmm14            /* q+ */
	mulsd	%xmm5, %xmm15
	addsd	%xmm6, %xmm15            /* q- */

	/* monotonicity: if (q+ - c)(c - q-) <= 0, both become c */
	movapd	%xmm14, %xmm5
	subsd	%xmm2, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm15, %xmm6
	mulsd	%xmm6, %xmm5
	xorpd	%xmm6, %xmm6
	ucomisd	%xmm6, %xmm5
	ja	.Lmono_ok
	movapd	%xmm2, %xmm14
	movapd	%xmm2, %xmm15
.Lmono_ok:
	movsd	%xmm14, 160(%rsp,%r9,1)
	movsd	%xmm15, 216(%rsp,%r9,1)

	addq	$8, %r9
	cmpq	$56, %r9
	jb	.Lrv
	jmp	.Lrecon_end

/* ---------------- constants ---------------- */
	.section .rodata
	.p2align 4
C_ABS:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.p2align 3
C_ONE:	.double 1.0
C_HALF:	.double 0.5
C_THIRD:	.double 0.33333333333333331
C_T16:	.double 0.16666666666666666
C_T56:	.double 0.83333333333333337
C_T76:	.double 1.1666666666666667
C_T116:	.double 1.8333333333333333
C_1312:	.double 1.0833333333333333
C_QUART:	.double 0.25
C_EPSB:	.double 1e-36
C_ETA:	.double 1e-99
C_085:	.double 0.85
C_075:	.double 0.75
C_025:	.double 0.25
C_P1:	.double 0.1
C_P2:	.double 0.6
C_P3:	.double 0.3

	.text
.Ldone:
	addq	$848, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section .note.GNU-stack,"",@progbits
