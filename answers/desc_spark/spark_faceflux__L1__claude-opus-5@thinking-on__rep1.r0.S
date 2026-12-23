/* spark_faceflux: WENO-Z reconstruction + HLL/HLLC Riemann flux + artificial viscosity
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres, double cvisc,
 *                     double *flux)
 * System V AMD64, AT&T syntax, SSE2/AVX only.
 */

	.section .rodata
	.align 16
.LABS:	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff
.LONE:	.double 1.0
.LHALF:	.double 0.5
.LQTR:	.double 0.25
.LTHREE:.double 3.0
.LFOUR:	.double 4.0
.LFIVE:	.double 5.0
.LSIX:	.double 6.0
.LSEVEN:.double 7.0
.LELEV:	.double 11.0
.L1312:	.quad 0x3ff1555555555555	/* 13.0/12.0 */
.LE36:	.double 1e-36
.LE99:	.double 1e-99
.LP85:	.double 0.85
.LP75:	.double 0.75
.LD10:	.quad 0x3fb9999999999998	/* 0.85 - 0.75 as computed in double */
.LP01:	.double 0.1
.LP06:	.double 0.6
.LP03:	.double 0.3

/* ---- stack frame layout (relative to %rbp which equals %rsp) ---- */
	.set SLC,   0		/* left[c]   : 7 doubles  (R state of face) */
	.set SRC,   56		/* right[c]  : 7 doubles */
	.set SPR,   112		/* right[c-1]: 7 doubles  (L state of face) */
	.set FLV,   168		/* F_L : 5 doubles */
	.set FRV,   208		/* F_R : 5 doubles */
	.set ULV,   248		/* U_L : 5 doubles */
	.set URV,   288		/* U_R : 5 doubles */
	.set FOV,   328		/* F   : 5 doubles */
	.set CTINY, 368
	.set CSD,   376
	.set CSP,   384
	.set CCV,   392
	.set CHYB,  400
	.set CFLAT, 408
	.set TSL,   416
	.set TSR,   424
	.set TQS,   432
	.set TPS,   440

	.text

.macro TINYCHK off
	vmovsd	\off(%rbp), %xmm0
	vcomisd	%xmm14, %xmm0
	jbe	9f
	vcomisd	%xmm15, %xmm0
	jb	.Lzeroflux
9:
.endm

	.globl spark_faceflux
	.type spark_faceflux,@function
spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$520, %rsp
	movq	%rsp, %rbp

	movq	%rdi, %r15		/* n */
	movq	%rsi, %r12		/* q */
	movq	%rdx, %r14		/* shock */
	movq	%r8,  %r13		/* flux */
	movq	%rcx, CHYB(%rbp)
	vmovsd	%xmm0, CTINY(%rbp)
	vmovsd	%xmm1, CSD(%rbp)
	vmovsd	%xmm2, CSP(%rbp)
	vmovsd	%xmm3, CCV(%rbp)

	/* cell -1 : build states, move right[-1] into prev */
	movq	$-1, %rdi
	call	.Lcell_states
	call	.Lcopy_rp

	xorq	%rbx, %rbx		/* f = 0 */
.Lfaceloop:
	movq	%rbx, %rdi
	call	.Lcell_states		/* left[f] in SLC, right[f] in SRC */

/* ------------------------------------------------------------------ */
/* step 3: Riemann flux, L = SPR, R = SLC                              */
/* ------------------------------------------------------------------ */
	vxorpd	%xmm14, %xmm14, %xmm14
	vmovsd	CTINY(%rbp), %xmm15
	TINYCHK	SPR+0
	TINYCHK	SLC+0
	TINYCHK	SPR+32
	TINYCHK	SLC+32

	/* sound speeds */
	vmovsd	SPR+40(%rbp), %xmm0
	vmulsd	SPR+32(%rbp), %xmm0, %xmm0
	vdivsd	SPR+0(%rbp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0		/* cL */
	vmovsd	SLC+40(%rbp), %xmm1
	vmulsd	SLC+32(%rbp), %xmm1, %xmm1
	vdivsd	SLC+0(%rbp), %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1		/* cR */

	vmovsd	SPR+8(%rbp), %xmm2		/* uL */
	vmovsd	SLC+8(%rbp), %xmm3		/* uR */
	vsubsd	%xmm0, %xmm2, %xmm4
	vsubsd	%xmm1, %xmm3, %xmm5
	vminsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, TSL(%rbp)		/* SL */
	vaddsd	%xmm0, %xmm2, %xmm4
	vaddsd	%xmm1, %xmm3, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, TSR(%rbp)		/* SR */

	/* ---- left conserved / flux ---- */
	vmulsd	%xmm2, %xmm2, %xmm6
	vmovsd	SPR+16(%rbp), %xmm7
	vmulsd	%xmm7, %xmm7, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vmovsd	SPR+24(%rbp), %xmm9
	vmulsd	%xmm9, %xmm9, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vmovsd	.LHALF(%rip), %xmm8
	vmulsd	SPR+0(%rbp), %xmm8, %xmm8
	vmulsd	%xmm6, %xmm8, %xmm8
	vaddsd	SPR+48(%rbp), %xmm8, %xmm8	/* EL */
	vmovsd	SPR+0(%rbp), %xmm10		/* rhoL */
	vmovsd	%xmm10, ULV+0(%rbp)
	vmulsd	%xmm2, %xmm10, %xmm11		/* rhoL*uL */
	vmovsd	%xmm11, ULV+8(%rbp)
	vmovsd	%xmm11, FLV+0(%rbp)
	vmulsd	%xmm7, %xmm10, %xmm12
	vmovsd	%xmm12, ULV+16(%rbp)
	vmulsd	%xmm9, %xmm10, %xmm12
	vmovsd	%xmm12, ULV+24(%rbp)
	vmovsd	%xmm8, ULV+32(%rbp)
	vmulsd	%xmm2, %xmm11, %xmm12
	vaddsd	SPR+32(%rbp), %xmm12, %xmm12
	vmovsd	%xmm12, FLV+8(%rbp)
	vmulsd	%xmm7, %xmm11, %xmm12
	vmovsd	%xmm12, FLV+16(%rbp)
	vmulsd	%xmm9, %xmm11, %xmm12
	vmovsd	%xmm12, FLV+24(%rbp)
	vaddsd	SPR+32(%rbp), %xmm8, %xmm12
	vmulsd	%xmm2, %xmm12, %xmm12
	vmovsd	%xmm12, FLV+32(%rbp)

	/* ---- right conserved / flux ---- */
	vmulsd	%xmm3, %xmm3, %xmm6
	vmovsd	SLC+16(%rbp), %xmm7
	vmulsd	%xmm7, %xmm7, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vmovsd	SLC+24(%rbp), %xmm9
	vmulsd	%xmm9, %xmm9, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vmovsd	.LHALF(%rip), %xmm8
	vmulsd	SLC+0(%rbp), %xmm8, %xmm8
	vmulsd	%xmm6, %xmm8, %xmm8
	vaddsd	SLC+48(%rbp), %xmm8, %xmm8	/* ER */
	vmovsd	SLC+0(%rbp), %xmm10
	vmovsd	%xmm10, URV+0(%rbp)
	vmulsd	%xmm3, %xmm10, %xmm11
	vmovsd	%xmm11, URV+8(%rbp)
	vmovsd	%xmm11, FRV+0(%rbp)
	vmulsd	%xmm7, %xmm10, %xmm12
	vmovsd	%xmm12, URV+16(%rbp)
	vmulsd	%xmm9, %xmm10, %xmm12
	vmovsd	%xmm12, URV+24(%rbp)
	vmovsd	%xmm8, URV+32(%rbp)
	vmulsd	%xmm3, %xmm11, %xmm12
	vaddsd	SLC+32(%rbp), %xmm12, %xmm12
	vmovsd	%xmm12, FRV+8(%rbp)
	vmulsd	%xmm7, %xmm11, %xmm12
	vmovsd	%xmm12, FRV+16(%rbp)
	vmulsd	%xmm9, %xmm11, %xmm12
	vmovsd	%xmm12, FRV+24(%rbp)
	vaddsd	SLC+32(%rbp), %xmm8, %xmm12
	vmulsd	%xmm3, %xmm12, %xmm12
	vmovsd	%xmm12, FRV+32(%rbp)

	/* ---- branch selection ---- */
	cmpq	$0, CHYB(%rbp)
	je	.Lnotshock
	cmpq	$0, (%r14,%rbx,8)		/* shock of cell f-1 */
	jne	.Lhll
	cmpq	$0, 8(%r14,%rbx,8)		/* shock of cell f   */
	jne	.Lhll
.Lnotshock:
	vmovsd	TSL(%rbp), %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vcomisd	%xmm1, %xmm0
	jae	.LuseFL
	jmp	.Lstar

/* ---- HLL (hybrid, shocked) ---- */
.Lhll:
	vmovsd	TSL(%rbp), %xmm0
	vmovsd	TSR(%rbp), %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vcomisd	%xmm2, %xmm0
	ja	.LuseFL
	vcomisd	%xmm2, %xmm1
	jb	.LuseFR
	vmulsd	%xmm0, %xmm1, %xmm3		/* SR*SL */
	vsubsd	%xmm0, %xmm1, %xmm4		/* SR-SL */
	xorq	%rax, %rax
.Lhllloop:
	vmovsd	FLV(%rbp,%rax,8), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5
	vmovsd	FRV(%rbp,%rax,8), %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	URV(%rbp,%rax,8), %xmm6
	vsubsd	ULV(%rbp,%rax,8), %xmm6, %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vdivsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, FOV(%rbp,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jb	.Lhllloop
	jmp	.Lvisc

/* ---- HLLC star region ---- */
.Lstar:
	vmovsd	TSR(%rbp), %xmm1
	vsubsd	SLC+8(%rbp), %xmm1, %xmm1	/* SR-uR */
	vmovsd	TSL(%rbp), %xmm0
	vsubsd	SPR+8(%rbp), %xmm0, %xmm0	/* SL-uL */
	vmovsd	SLC+0(%rbp), %xmm2		/* rhoR */
	vmulsd	SLC+8(%rbp), %xmm2, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3		/* rhoR*uR*(SR-uR) */
	vmovsd	SPR+0(%rbp), %xmm4		/* rhoL */
	vmulsd	SPR+8(%rbp), %xmm4, %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5		/* rhoL*uL*(SL-uL) */
	vsubsd	%xmm5, %xmm3, %xmm3
	vaddsd	SPR+32(%rbp), %xmm3, %xmm3
	vsubsd	SLC+32(%rbp), %xmm3, %xmm3	/* numerator */
	vmulsd	%xmm1, %xmm2, %xmm6		/* rhoR*(SR-uR) */
	vmulsd	%xmm0, %xmm4, %xmm7		/* rhoL*(SL-uL) */
	vsubsd	%xmm7, %xmm6, %xmm6
	vdivsd	%xmm6, %xmm3, %xmm3		/* qs */
	vmovsd	%xmm3, TQS(%rbp)
	vsubsd	SPR+8(%rbp), %xmm3, %xmm8	/* qs-uL */
	vmulsd	%xmm7, %xmm8, %xmm8
	vaddsd	SPR+32(%rbp), %xmm8, %xmm8	/* ps */
	vmovsd	%xmm8, TPS(%rbp)

	vxorpd	%xmm9, %xmm9, %xmm9
	vcomisd	%xmm9, %xmm3
	jae	.LstarL
	vmovsd	TSR(%rbp), %xmm10
	vcomisd	%xmm9, %xmm10
	jae	.LstarR
	jmp	.LuseFR
.LstarL:
	leaq	SPR(%rbp), %rsi
	leaq	ULV(%rbp), %rdi
	leaq	FLV(%rbp), %r9
	vmovsd	TSL(%rbp), %xmm15
	jmp	.Lstarcommon
.LstarR:
	leaq	SLC(%rbp), %rsi
	leaq	URV(%rbp), %rdi
	leaq	FRV(%rbp), %r9
	vmovsd	TSR(%rbp), %xmm15
.Lstarcommon:
	vmovsd	TQS(%rbp), %xmm3		/* qs */
	vsubsd	%xmm3, %xmm15, %xmm4		/* d = S-qs */
	vmovsd	0(%rsi), %xmm5			/* rho_K */
	vsubsd	8(%rsi), %xmm15, %xmm6		/* S-u_K */
	vmulsd	%xmm6, %xmm5, %xmm7
	vdivsd	%xmm4, %xmm7, %xmm7		/* Us0 */
	/* v = 0 */
	vsubsd	0(%rdi), %xmm7, %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8
	vaddsd	0(%r9), %xmm8, %xmm8
	vmovsd	%xmm8, FOV+0(%rbp)
	/* v = 1 */
	vmulsd	%xmm3, %xmm7, %xmm8
	vsubsd	8(%rdi), %xmm8, %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8
	vaddsd	8(%r9), %xmm8, %xmm8
	vmovsd	%xmm8, FOV+8(%rbp)
	/* v = 2 */
	vmovsd	16(%rsi), %xmm8
	vmulsd	%xmm5, %xmm8, %xmm8
	vmulsd	%xmm6, %xmm8, %xmm8
	vdivsd	%xmm4, %xmm8, %xmm8
	vsubsd	16(%rdi), %xmm8, %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8
	vaddsd	16(%r9), %xmm8, %xmm8
	vmovsd	%xmm8, FOV+16(%rbp)
	/* v = 3 */
	vmovsd	24(%rsi), %xmm8
	vmulsd	%xmm5, %xmm8, %xmm8
	vmulsd	%xmm6, %xmm8, %xmm8
	vdivsd	%xmm4, %xmm8, %xmm8
	vsubsd	24(%rdi), %xmm8, %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8
	vaddsd	24(%r9), %xmm8, %xmm8
	vmovsd	%xmm8, FOV+24(%rbp)
	/* v = 4 */
	vmovsd	32(%rdi), %xmm8			/* E_K */
	vmulsd	%xmm6, %xmm8, %xmm8
	vdivsd	%xmm4, %xmm8, %xmm8
	vmovsd	TPS(%rbp), %xmm9
	vmulsd	%xmm3, %xmm9, %xmm9		/* ps*qs */
	vmovsd	32(%rsi), %xmm10
	vmulsd	8(%rsi), %xmm10, %xmm10		/* p_K*u_K */
	vsubsd	%xmm10, %xmm9, %xmm9
	vdivsd	%xmm4, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vsubsd	32(%rdi), %xmm8, %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8
	vaddsd	32(%r9), %xmm8, %xmm8
	vmovsd	%xmm8, FOV+32(%rbp)
	jmp	.Lvisc

.LuseFL:
	vmovupd	FLV+0(%rbp), %xmm0
	vmovupd	FLV+16(%rbp), %xmm1
	vmovsd	FLV+32(%rbp), %xmm2
	vmovupd	%xmm0, FOV+0(%rbp)
	vmovupd	%xmm1, FOV+16(%rbp)
	vmovsd	%xmm2, FOV+32(%rbp)
	jmp	.Lvisc
.LuseFR:
	vmovupd	FRV+0(%rbp), %xmm0
	vmovupd	FRV+16(%rbp), %xmm1
	vmovsd	FRV+32(%rbp), %xmm2
	vmovupd	%xmm0, FOV+0(%rbp)
	vmovupd	%xmm1, FOV+16(%rbp)
	vmovsd	%xmm2, FOV+32(%rbp)
	jmp	.Lvisc
.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovupd	%xmm0, FOV+0(%rbp)
	vmovupd	%xmm0, FOV+16(%rbp)
	vmovsd	%xmm0, FOV+32(%rbp)

/* ------------------------------------------------------------------ */
/* step 4: artificial viscosity and store                              */
/* ------------------------------------------------------------------ */
.Lvisc:
	leaq	3(%rbx), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax			/* &Q(f-1,0) */
	vmovsd	8(%rax), %xmm0
	vsubsd	64(%rax), %xmm0, %xmm0		/* uA - uB */
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	CCV(%rbp), %xmm0, %xmm15	/* nu */
	leaq	(%rbx,%rbx,4), %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx			/* &flux[5f] */
	vmovsd	0(%rax), %xmm2			/* rhoA */
	vmovsd	56(%rax), %xmm3			/* rhoB */
	/* mass */
	vsubsd	%xmm3, %xmm2, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	FOV+0(%rbp), %xmm4, %xmm4
	vmovsd	%xmm4, 0(%rcx)
	/* x-momentum */
	vmulsd	8(%rax), %xmm2, %xmm4
	vmulsd	64(%rax), %xmm3, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	FOV+8(%rbp), %xmm4, %xmm4
	vmovsd	%xmm4, 8(%rcx)
	/* y-momentum */
	vmulsd	16(%rax), %xmm2, %xmm4
	vmulsd	72(%rax), %xmm3, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	FOV+16(%rbp), %xmm4, %xmm4
	vmovsd	%xmm4, 16(%rcx)
	/* z-momentum */
	vmulsd	24(%rax), %xmm2, %xmm4
	vmulsd	80(%rax), %xmm3, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	FOV+24(%rbp), %xmm4, %xmm4
	vmovsd	%xmm4, 24(%rcx)
	/* energy */
	vmovsd	8(%rax), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vmovsd	16(%rax), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	24(%rax), %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	.LHALF(%rip), %xmm2, %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	48(%rax), %xmm5, %xmm5		/* CA4 */
	vmovsd	64(%rax), %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmovsd	72(%rax), %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	80(%rax), %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	.LHALF(%rip), %xmm3, %xmm7
	vmulsd	%xmm6, %xmm7, %xmm7
	vaddsd	104(%rax), %xmm7, %xmm7		/* CB4 */
	vsubsd	%xmm7, %xmm5, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	FOV+32(%rbp), %xmm4, %xmm4
	vmovsd	%xmm4, 32(%rcx)

	call	.Lcopy_rp
	incq	%rbx
	cmpq	%r15, %rbx
	jle	.Lfaceloop

	addq	$520, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size spark_faceflux, .-spark_faceflux

/* ------------------------------------------------------------------ */
/* copy right[c] -> prev (56 bytes)                                    */
/* ------------------------------------------------------------------ */
.Lcopy_rp:
	vmovupd	SRC+0(%rbp), %xmm0
	vmovupd	SRC+16(%rbp), %xmm1
	vmovupd	SRC+32(%rbp), %xmm2
	vmovsd	SRC+48(%rbp), %xmm3
	vmovupd	%xmm0, SPR+0(%rbp)
	vmovupd	%xmm1, SPR+16(%rbp)
	vmovupd	%xmm2, SPR+32(%rbp)
	vmovsd	%xmm3, SPR+48(%rbp)
	ret

/* ------------------------------------------------------------------ */
/* step 1: flattening coefficient for cell %rdi -> %xmm0               */
/* clobbers rax, rcx, rsi, xmm0-xmm7                                   */
/* ------------------------------------------------------------------ */
.Lcompute_flat:
	leaq	4(%rdi), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax			/* &Q(c,0) */
	vmovsd	.LONE(%rip), %xmm7		/* m = 1 */
	movq	$-56, %rcx
.Lcf_loop:
	leaq	(%rax,%rcx), %rsi		/* &Q(j,0) */
	vmovsd	88(%rsi), %xmm0			/* p[j+1] */
	vsubsd	-24(%rsi), %xmm0, %xmm0		/* - p[j-1] */
	vandpd	.LABS(%rip), %xmm0, %xmm0	/* d1 */
	vmovsd	144(%rsi), %xmm1		/* p[j+2] */
	vsubsd	-80(%rsi), %xmm1, %xmm1		/* - p[j-2] */
	vandpd	.LABS(%rip), %xmm1, %xmm1	/* d2 */
	vmaxsd	.LE99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* beta */
	vmovsd	40(%rsi), %xmm3			/* gamma[j] */
	vmulsd	32(%rsi), %xmm3, %xmm3		/* * p[j] */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.LP85(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	.LD10(%rip), %xmm4, %xmm4
	vminsd	.LONE(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4		/* g */
	vmovsd	64(%rsi), %xmm5			/* u[j+1] */
	vcomisd	-48(%rsi), %xmm5		/* vs u[j-1] */
	jb	.Lcf_lt
	vmovsd	.LONE(%rip), %xmm4
	jmp	.Lcf_m
.Lcf_lt:
	vmovsd	.LP75(%rip), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vdivsd	.LHALF(%rip), %xmm6, %xmm6
	vminsd	.LONE(%rip), %xmm6, %xmm6
	vmaxsd	%xmm6, %xmm4, %xmm4
.Lcf_m:
	vminsd	%xmm4, %xmm7, %xmm7
	addq	$56, %rcx
	cmpq	$112, %rcx
	jne	.Lcf_loop
	vmovapd	%xmm7, %xmm0
	ret

/* ------------------------------------------------------------------ */
/* steps 1+2: flattening and WENO-Z face states of cell %rdi           */
/* writes left[c] -> SLC, right[c] -> SRC                              */
/* ------------------------------------------------------------------ */
.Lcell_states:
	call	.Lcompute_flat
	vmovsd	%xmm0, CFLAT(%rbp)
	leaq	4(%rdi), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax			/* &Q(c,0) */
	xorq	%rcx, %rcx
.Lws_loop:
	leaq	(%rax,%rcx), %rsi
	vmovsd	-112(%rsi), %xmm0		/* s0 */
	vmovsd	-56(%rsi), %xmm1		/* s1 */
	vmovsd	(%rsi), %xmm2			/* s2 */
	vmovsd	56(%rsi), %xmm3			/* s3 */
	vmovsd	112(%rsi), %xmm4		/* s4 */

	/* b1 */
	vaddsd	%xmm1, %xmm1, %xmm8
	vsubsd	%xmm8, %xmm0, %xmm8
	vaddsd	%xmm2, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.L1312(%rip), %xmm8, %xmm8
	vmulsd	.LFOUR(%rip), %xmm1, %xmm9
	vsubsd	%xmm9, %xmm0, %xmm9
	vmulsd	.LTHREE(%rip), %xmm2, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	%xmm9, %xmm9, %xmm9
	vmulsd	.LQTR(%rip), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm5		/* b1 */
	/* b2 */
	vaddsd	%xmm2, %xmm2, %xmm8
	vsubsd	%xmm8, %xmm1, %xmm8
	vaddsd	%xmm3, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.L1312(%rip), %xmm8, %xmm8
	vsubsd	%xmm3, %xmm1, %xmm9
	vmulsd	%xmm9, %xmm9, %xmm9
	vmulsd	.LQTR(%rip), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm6		/* b2 */
	/* b3 */
	vaddsd	%xmm3, %xmm3, %xmm8
	vsubsd	%xmm8, %xmm2, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.L1312(%rip), %xmm8, %xmm8
	vmulsd	.LTHREE(%rip), %xmm2, %xmm9
	vmulsd	.LFOUR(%rip), %xmm3, %xmm10
	vsubsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vmulsd	%xmm9, %xmm9, %xmm9
	vmulsd	.LQTR(%rip), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm7		/* b3 */

	/* tau and c1,c2,c3 */
	vsubsd	%xmm7, %xmm5, %xmm8
	vandpd	.LABS(%rip), %xmm8, %xmm8	/* tau */
	vmovsd	.LE36(%rip), %xmm9
	vaddsd	%xmm9, %xmm5, %xmm10
	vdivsd	%xmm10, %xmm8, %xmm10
	vaddsd	.LONE(%rip), %xmm10, %xmm12	/* c1 */
	vaddsd	%xmm9, %xmm6, %xmm10
	vdivsd	%xmm10, %xmm8, %xmm10
	vaddsd	.LONE(%rip), %xmm10, %xmm13	/* c2 */
	vaddsd	%xmm9, %xmm7, %xmm10
	vdivsd	%xmm10, %xmm8, %xmm10
	vaddsd	.LONE(%rip), %xmm10, %xmm14	/* c3 */

	/* ---- right-biased value ---- */
	vmulsd	.LP01(%rip), %xmm12, %xmm8
	vmulsd	.LP06(%rip), %xmm13, %xmm9
	vmulsd	.LP03(%rip), %xmm14, %xmm10
	vaddsd	%xmm9, %xmm8, %xmm11
	vaddsd	%xmm10, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm8, %xmm8		/* w1 */
	vdivsd	%xmm11, %xmm9, %xmm9		/* w2 */
	vdivsd	%xmm11, %xmm10, %xmm10		/* w3 */
	vaddsd	%xmm0, %xmm0, %xmm11
	vmulsd	.LSEVEN(%rip), %xmm1, %xmm15
	vsubsd	%xmm15, %xmm11, %xmm11
	vmulsd	.LELEV(%rip), %xmm2, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm11
	vmulsd	%xmm8, %xmm11, %xmm11
	vdivsd	.LSIX(%rip), %xmm11, %xmm11
	vmulsd	.LFIVE(%rip), %xmm2, %xmm15
	vsubsd	%xmm1, %xmm15, %xmm15
	vaddsd	%xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm15, %xmm15
	vmulsd	%xmm9, %xmm15, %xmm15
	vdivsd	.LSIX(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm11
	vaddsd	%xmm2, %xmm2, %xmm15
	vmulsd	.LFIVE(%rip), %xmm3, %xmm6
	vaddsd	%xmm6, %xmm15, %xmm15
	vsubsd	%xmm4, %xmm15, %xmm15
	vmulsd	%xmm10, %xmm15, %xmm15
	vdivsd	.LSIX(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm5		/* r */

	/* ---- left-biased value ---- */
	vmulsd	.LP03(%rip), %xmm12, %xmm8
	vmulsd	.LP06(%rip), %xmm13, %xmm9
	vmulsd	.LP01(%rip), %xmm14, %xmm10
	vaddsd	%xmm9, %xmm8, %xmm11
	vaddsd	%xmm10, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm8, %xmm8
	vdivsd	%xmm11, %xmm9, %xmm9
	vdivsd	%xmm11, %xmm10, %xmm10
	vmulsd	.LFIVE(%rip), %xmm1, %xmm15
	vsubsd	%xmm0, %xmm15, %xmm15
	vaddsd	%xmm2, %xmm2, %xmm7
	vaddsd	%xmm7, %xmm15, %xmm15
	vmulsd	%xmm8, %xmm15, %xmm15
	vdivsd	.LSIX(%rip), %xmm15, %xmm11
	vaddsd	%xmm1, %xmm1, %xmm15
	vmulsd	.LFIVE(%rip), %xmm2, %xmm7
	vaddsd	%xmm7, %xmm15, %xmm15
	vsubsd	%xmm3, %xmm15, %xmm15
	vmulsd	%xmm9, %xmm15, %xmm15
	vdivsd	.LSIX(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm11
	vmulsd	.LELEV(%rip), %xmm2, %xmm15
	vmulsd	.LSEVEN(%rip), %xmm3, %xmm7
	vsubsd	%xmm7, %xmm15, %xmm15
	vaddsd	%xmm4, %xmm4, %xmm7
	vaddsd	%xmm7, %xmm15, %xmm15
	vmulsd	%xmm10, %xmm15, %xmm15
	vdivsd	.LSIX(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm6		/* l */

	/* flattening blend */
	vmovsd	CFLAT(%rbp), %xmm7
	vmovsd	.LONE(%rip), %xmm15
	vsubsd	%xmm7, %xmm15, %xmm15
	vmulsd	%xmm2, %xmm15, %xmm15		/* (1-flat)*s2 */
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm15, %xmm5, %xmm5
	vmulsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm15, %xmm6, %xmm6
	/* monotonicity check */
	vsubsd	%xmm2, %xmm5, %xmm8
	vsubsd	%xmm6, %xmm2, %xmm9
	vmulsd	%xmm9, %xmm8, %xmm8
	vxorpd	%xmm9, %xmm9, %xmm9
	vcomisd	%xmm9, %xmm8
	ja	.Lws_keep
	vmovapd	%xmm2, %xmm5
	vmovapd	%xmm2, %xmm6
.Lws_keep:
	vmovsd	%xmm5, SRC(%rbp,%rcx,1)
	vmovsd	%xmm6, SLC(%rbp,%rcx,1)
	addq	$8, %rcx
	cmpq	$56, %rcx
	jb	.Lws_loop

	/* floors on density and pressure */
	vmovsd	CSD(%rbp), %xmm0
	vmovsd	SLC+0(%rbp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, SLC+0(%rbp)
	vmovsd	SRC+0(%rbp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, SRC+0(%rbp)
	vmovsd	CSP(%rbp), %xmm0
	vmovsd	SLC+32(%rbp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, SLC+32(%rbp)
	vmovsd	SRC+32(%rbp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, SRC+32(%rbp)
	ret

	.section .note.GNU-stack,"",@progbits
