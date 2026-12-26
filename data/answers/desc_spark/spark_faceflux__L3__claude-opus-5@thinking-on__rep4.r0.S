/* spark_faceflux: WENO-Z reconstruction + HLL/HLLC Riemann solver + artificial viscosity
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres, double cvisc,
 *                     double *flux)
 * rdi=n rsi=q rdx=shock rcx=hybrid r8=flux
 * xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
 */
	.text

/* ---- stack frame layout (offsets from %rbp) ---- */
	.equ	ST_L,  -112		/* 7 doubles: left-face state of current cell  */
	.equ	ST_R,  -168		/* 7 doubles: right-face state of current cell */
	.equ	ST_P,  -224		/* 7 doubles: right-face state of previous cell*/
	.equ	V_TINY,-232
	.equ	V_SMD, -240
	.equ	V_SMP, -248
	.equ	V_CVI, -256
	.equ	V_HYB, -264
	.equ	A_UL,  -320		/* 5 doubles */
	.equ	A_FL,  -360		/* 5 doubles */
	.equ	A_UR,  -400		/* 5 doubles */
	.equ	A_FR,  -440		/* 5 doubles */
	.equ	V_SLW, -448
	.equ	V_SRW, -456
	.equ	V_QS,  -464
	.equ	V_PS,  -472
	.equ	V_CF,  -480
	.equ	V_AL,  -488
	.equ	V_AR,  -496

/* build conserved vector, physical flux and sound speed of one state */
	.macro	CONS sb, ub, fb, asl
	vmovsd	\sb+0(%rbp), %xmm0		/* rho   */
	vmovsd	\sb+8(%rbp), %xmm1		/* u     */
	vmovsd	\sb+16(%rbp), %xmm2		/* v     */
	vmovsd	\sb+24(%rbp), %xmm3		/* w     */
	vmovsd	\sb+32(%rbp), %xmm4		/* p     */
	vmovsd	\sb+40(%rbp), %xmm5		/* gamma */
	vmulsd	%xmm4, %xmm5, %xmm5
	vdivsd	%xmm0, %xmm5, %xmm5
	vsqrtsd	%xmm5, %xmm5, %xmm5
	vmovsd	%xmm5, \asl(%rbp)		/* sound speed */
	vmulsd	%xmm1, %xmm1, %xmm6
	vmulsd	%xmm2, %xmm2, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm3, %xmm3, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6		/* u^2+v^2+w^2 */
	vmulsd	.LC_05(%rip), %xmm0, %xmm7
	vmulsd	%xmm6, %xmm7, %xmm7
	vaddsd	\sb+48(%rbp), %xmm7, %xmm7	/* E */
	vmovsd	%xmm0, \ub+0(%rbp)
	vmulsd	%xmm1, %xmm0, %xmm8		/* rho*u */
	vmovsd	%xmm8, \ub+8(%rbp)
	vmulsd	%xmm2, %xmm0, %xmm9
	vmovsd	%xmm9, \ub+16(%rbp)
	vmulsd	%xmm3, %xmm0, %xmm9
	vmovsd	%xmm9, \ub+24(%rbp)
	vmovsd	%xmm7, \ub+32(%rbp)
	vmovsd	%xmm8, \fb+0(%rbp)
	vmulsd	%xmm1, %xmm8, %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vmovsd	%xmm9, \fb+8(%rbp)
	vmulsd	%xmm2, %xmm8, %xmm9
	vmovsd	%xmm9, \fb+16(%rbp)
	vmulsd	%xmm3, %xmm8, %xmm9
	vmovsd	%xmm9, \fb+24(%rbp)
	vaddsd	%xmm4, %xmm7, %xmm9
	vmulsd	%xmm1, %xmm9, %xmm9
	vmovsd	%xmm9, \fb+32(%rbp)
	.endm

	.globl	spark_faceflux
	.type	spark_faceflux,@function
spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$520, %rsp

	mov	%rsi, %r12			/* q     */
	mov	%rdx, %r13			/* shock */
	mov	%r8,  %r14			/* flux  */
	mov	%rdi, %r15			/* n     */
	mov	%rcx, V_HYB(%rbp)
	vmovsd	%xmm0, V_TINY(%rbp)
	vmovsd	%xmm1, V_SMD(%rbp)
	vmovsd	%xmm2, V_SMP(%rbp)
	vmovsd	%xmm3, V_CVI(%rbp)

/* reconstruct cell -1, keep its right-face state as "previous" */
	mov	$-1, %rax
	call	.Lrecon
	xor	%r9, %r9
.Lcp0:
	vmovsd	ST_R(%rbp,%r9), %xmm0
	vmovsd	%xmm0, ST_P(%rbp,%r9)
	add	$8, %r9
	cmp	$56, %r9
	jne	.Lcp0

	xor	%r10, %r10			/* face index f */

/* =========================== face loop =========================== */
.Lfaceloop:
	mov	%r10, %rax
	call	.Lrecon				/* states of cell f */
	mov	%r10, %rax
	imul	$40, %rax, %rax
	lea	(%r14,%rax), %r11		/* &flux[5*f] */

/* ---- tiny check ---- */
	vmovsd	V_TINY(%rbp), %xmm0
	vucomisd ST_P+0(%rbp), %xmm0
	ja	.Lzero
	vucomisd ST_P+32(%rbp), %xmm0
	ja	.Lzero
	vucomisd ST_L+0(%rbp), %xmm0
	ja	.Lzero
	vucomisd ST_L+32(%rbp), %xmm0
	ja	.Lzero
	jmp	.Lrsolve
.Lzero:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r11)
	vmovsd	%xmm0, 8(%r11)
	vmovsd	%xmm0, 16(%r11)
	vmovsd	%xmm0, 24(%r11)
	vmovsd	%xmm0, 32(%r11)
	jmp	.Lvisc

.Lrsolve:
	CONS	ST_P, A_UL, A_FL, V_AL
	CONS	ST_L, A_UR, A_FR, V_AR

/* ---- Davis wave speeds ---- */
	vmovsd	ST_P+8(%rbp), %xmm0
	vmovsd	V_AL(%rbp), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm2		/* uL-aL */
	vaddsd	%xmm1, %xmm0, %xmm3		/* uL+aL */
	vmovsd	ST_L+8(%rbp), %xmm0
	vmovsd	V_AR(%rbp), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm4		/* uR-aR */
	vaddsd	%xmm1, %xmm0, %xmm5		/* uR+aR */
	vminsd	%xmm4, %xmm2, %xmm2
	vmaxsd	%xmm5, %xmm3, %xmm3
	vmovsd	%xmm2, V_SLW(%rbp)
	vmovsd	%xmm3, V_SRW(%rbp)

/* ---- solver selection ---- */
	cmpq	$0, V_HYB(%rbp)
	je	.Lhllc
	cmpq	$0, (%r13,%r10,8)		/* shock[f]   (cell f-1) */
	jne	.Lhll
	cmpq	$0, 8(%r13,%r10,8)		/* shock[f+1] (cell f)   */
	jne	.Lhll
	jmp	.Lhllc

/* ------------------------------ HLL ------------------------------ */
.Lhll:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	V_SLW(%rbp), %xmm1
	vucomisd %xmm0, %xmm1
	ja	.LcopyFL			/* SL > 0 */
	vmovsd	V_SRW(%rbp), %xmm2
	vucomisd %xmm0, %xmm2
	jb	.LcopyFR			/* SR < 0 */
	vsubsd	%xmm1, %xmm2, %xmm3		/* SR-SL */
	vmulsd	%xmm1, %xmm2, %xmm4		/* SR*SL */
	xor	%r9, %r9
.Lhllloop:
	vmovsd	A_FL(%rbp,%r9), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	A_FR(%rbp,%r9), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	A_UR(%rbp,%r9), %xmm6
	vsubsd	A_UL(%rbp,%r9), %xmm6, %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vdivsd	%xmm3, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%r9)
	add	$8, %r9
	cmp	$40, %r9
	jne	.Lhllloop
	jmp	.Lvisc

/* ------------------------------ HLLC ----------------------------- */
.Lhllc:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	V_SLW(%rbp), %xmm1
	vucomisd %xmm0, %xmm1
	jae	.LcopyFL			/* SL >= 0 */
	vmovsd	V_SRW(%rbp), %xmm2
	vsubsd	ST_P+8(%rbp), %xmm1, %xmm3	/* SL-uL */
	vsubsd	ST_L+8(%rbp), %xmm2, %xmm4	/* SR-uR */
	vmovsd	ST_P+0(%rbp), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5		/* rhoL*(SL-uL) */
	vmovsd	ST_L+0(%rbp), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6		/* rhoR*(SR-uR) */
	vsubsd	%xmm5, %xmm6, %xmm7		/* denominator  */
	vmovsd	A_UR+8(%rbp), %xmm8		/* rhoR*uR */
	vmulsd	%xmm4, %xmm8, %xmm8
	vmovsd	A_UL+8(%rbp), %xmm9		/* rhoL*uL */
	vmulsd	%xmm3, %xmm9, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm8
	vaddsd	ST_P+32(%rbp), %xmm8, %xmm8
	vsubsd	ST_L+32(%rbp), %xmm8, %xmm8
	vdivsd	%xmm7, %xmm8, %xmm8		/* qs */
	vmovsd	%xmm8, V_QS(%rbp)
	vsubsd	ST_P+8(%rbp), %xmm8, %xmm9	/* qs-uL */
	vmulsd	%xmm5, %xmm9, %xmm9
	vaddsd	ST_P+32(%rbp), %xmm9, %xmm9	/* ps */
	vmovsd	%xmm9, V_PS(%rbp)

	vxorpd	%xmm0, %xmm0, %xmm0
	vucomisd %xmm0, %xmm8
	jae	.Lstar_left			/* qs >= 0 */
	vmovsd	V_SRW(%rbp), %xmm2
	vucomisd %xmm0, %xmm2
	jb	.LcopyFR			/* SR < 0  */
.Lstar_right:
	lea	ST_L(%rbp), %rsi
	lea	A_UR(%rbp), %rdi
	lea	A_FR(%rbp), %rdx
	vmovsd	V_SRW(%rbp), %xmm15
	jmp	.Lstar
.Lstar_left:
	lea	ST_P(%rbp), %rsi
	lea	A_UL(%rbp), %rdi
	lea	A_FL(%rbp), %rdx
	vmovsd	V_SLW(%rbp), %xmm15
.Lstar:
	vmovsd	V_QS(%rbp), %xmm14		/* qs      */
	vsubsd	%xmm14, %xmm15, %xmm13		/* S - qs  */
	vsubsd	8(%rsi), %xmm15, %xmm0
	vdivsd	%xmm13, %xmm0, %xmm0		/* r       */
	vmovsd	(%rsi), %xmm1			/* rho     */
	vmulsd	%xmm0, %xmm1, %xmm2		/* star0   */
	vmulsd	%xmm14, %xmm2, %xmm3		/* star1   */
	vmovsd	16(%rdi), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4		/* star2   */
	vmovsd	24(%rdi), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5		/* star3   */
	vmovsd	32(%rdi), %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6		/* E*r     */
	vmovsd	V_PS(%rbp), %xmm7
	vmulsd	%xmm14, %xmm7, %xmm7		/* ps*qs   */
	vmovsd	32(%rsi), %xmm8
	vmulsd	8(%rsi), %xmm8, %xmm8		/* p*u     */
	vsubsd	%xmm8, %xmm7, %xmm7
	vdivsd	%xmm13, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6		/* star4   */
	vsubsd	0(%rdi), %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	0(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, 0(%r11)
	vsubsd	8(%rdi), %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	8(%rdx), %xmm3, %xmm3
	vmovsd	%xmm3, 8(%r11)
	vsubsd	16(%rdi), %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	16(%rdx), %xmm4, %xmm4
	vmovsd	%xmm4, 16(%r11)
	vsubsd	24(%rdi), %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	24(%rdx), %xmm5, %xmm5
	vmovsd	%xmm5, 24(%r11)
	vsubsd	32(%rdi), %xmm6, %xmm6
	vmulsd	%xmm15, %xmm6, %xmm6
	vaddsd	32(%rdx), %xmm6, %xmm6
	vmovsd	%xmm6, 32(%r11)
	jmp	.Lvisc

.LcopyFL:
	xor	%r9, %r9
.LcpFL:
	vmovsd	A_FL(%rbp,%r9), %xmm0
	vmovsd	%xmm0, (%r11,%r9)
	add	$8, %r9
	cmp	$40, %r9
	jne	.LcpFL
	jmp	.Lvisc
.LcopyFR:
	xor	%r9, %r9
.LcpFR:
	vmovsd	A_FR(%rbp,%r9), %xmm0
	vmovsd	%xmm0, (%r11,%r9)
	add	$8, %r9
	cmp	$40, %r9
	jne	.LcpFR

/* --------------------------- viscosity --------------------------- */
.Lvisc:
	lea	3(%r10), %rax
	imul	$56, %rax, %rax
	add	%r12, %rax			/* &q[cell f-1] */
	vmovsd	8(%rax), %xmm0
	vsubsd	64(%rax), %xmm0, %xmm0		/* uA - uB */
	vxorpd	%xmm15, %xmm15, %xmm15
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmulsd	V_CVI(%rbp), %xmm0, %xmm0	/* nu */
	/* conserved vector of A */
	vmovsd	0(%rax), %xmm8
	vmovsd	8(%rax), %xmm1
	vmovsd	16(%rax), %xmm2
	vmovsd	24(%rax), %xmm3
	vmulsd	%xmm1, %xmm1, %xmm4
	vmulsd	%xmm2, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	.LC_05(%rip), %xmm4, %xmm4
	vmulsd	%xmm8, %xmm4, %xmm12
	vaddsd	48(%rax), %xmm12, %xmm12	/* EA */
	vmulsd	%xmm8, %xmm1, %xmm9
	vmulsd	%xmm8, %xmm2, %xmm10
	vmulsd	%xmm8, %xmm3, %xmm11
	/* conserved vector of B, differences */
	vmovsd	56(%rax), %xmm13
	vmovsd	64(%rax), %xmm1
	vmovsd	72(%rax), %xmm2
	vmovsd	80(%rax), %xmm3
	vmulsd	%xmm1, %xmm1, %xmm4
	vmulsd	%xmm2, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	.LC_05(%rip), %xmm4, %xmm4
	vmulsd	%xmm13, %xmm4, %xmm14
	vaddsd	104(%rax), %xmm14, %xmm14	/* EB */
	vsubsd	%xmm13, %xmm8, %xmm8
	vmulsd	%xmm13, %xmm1, %xmm5
	vsubsd	%xmm5, %xmm9, %xmm9
	vmulsd	%xmm13, %xmm2, %xmm5
	vsubsd	%xmm5, %xmm10, %xmm10
	vmulsd	%xmm13, %xmm3, %xmm5
	vsubsd	%xmm5, %xmm11, %xmm11
	vsubsd	%xmm14, %xmm12, %xmm12
	/* flux += nu*(UA-UB) */
	vmulsd	%xmm0, %xmm8, %xmm8
	vaddsd	0(%r11), %xmm8, %xmm8
	vmovsd	%xmm8, 0(%r11)
	vmulsd	%xmm0, %xmm9, %xmm9
	vaddsd	8(%r11), %xmm9, %xmm9
	vmovsd	%xmm9, 8(%r11)
	vmulsd	%xmm0, %xmm10, %xmm10
	vaddsd	16(%r11), %xmm10, %xmm10
	vmovsd	%xmm10, 16(%r11)
	vmulsd	%xmm0, %xmm11, %xmm11
	vaddsd	24(%r11), %xmm11, %xmm11
	vmovsd	%xmm11, 24(%r11)
	vmulsd	%xmm0, %xmm12, %xmm12
	vaddsd	32(%r11), %xmm12, %xmm12
	vmovsd	%xmm12, 32(%r11)

/* current right state becomes previous */
	xor	%r9, %r9
.Lcp1:
	vmovsd	ST_R(%rbp,%r9), %xmm0
	vmovsd	%xmm0, ST_P(%rbp,%r9)
	add	$8, %r9
	cmp	$56, %r9
	jne	.Lcp1

	inc	%r10
	cmp	%r15, %r10
	jle	.Lfaceloop

	add	$520, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

/* ================================================================= *
 * .Lrecon : cell index in %rax -> ST_L[7], ST_R[7]                  *
 * clobbers rax,rbx,rcx,r9,r11 and all xmm; preserves r10,r12..r15   *
 * ================================================================= */
.Lrecon:
	lea	4(%rax), %rcx
	imul	$56, %rcx, %rcx
	lea	(%r12,%rcx), %rbx		/* &q[cell c][0] */

/* ---------------- step 1: flattening coefficient ---------------- */
	vmovsd	.LC_one(%rip), %xmm14		/* running minimum */
	lea	-56(%rbx), %rcx			/* cell j = c-1    */
	mov	$3, %r11
.Lflat:
	vmovsd	88(%rcx), %xmm0			/* p[j+1] */
	vsubsd	-24(%rcx), %xmm0, %xmm0		/* -p[j-1] */
	vandpd	.LC_abs(%rip), %xmm0, %xmm0	/* d */
	vmovsd	144(%rcx), %xmm1		/* p[j+2] */
	vsubsd	-80(%rcx), %xmm1, %xmm1		/* -p[j-2] */
	vandpd	.LC_abs(%rip), %xmm1, %xmm1
	vmaxsd	.LC_1em99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* beta */
	vmovsd	40(%rcx), %xmm3			/* gamma[j] */
	vmulsd	32(%rcx), %xmm3, %xmm3		/* gamma*p  */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.LC_one(%rip), %xmm4		/* default value 1 */
	vmovsd	64(%rcx), %xmm5			/* u[j+1] */
	vucomisd -48(%rcx), %xmm5		/* vs u[j-1] */
	jae	.Lflat_set
	vmovsd	.LC_085(%rip), %xmm6
	vsubsd	%xmm2, %xmm6, %xmm6
	vdivsd	.LC_den1(%rip), %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm6
	vminsd	.LC_one(%rip), %xmm6, %xmm6	/* clamp 0..1 */
	vmovsd	.LC_075(%rip), %xmm7
	vsubsd	%xmm3, %xmm7, %xmm7
	vdivsd	.LC_05(%rip), %xmm7, %xmm7
	vminsd	.LC_one(%rip), %xmm7, %xmm7	/* cap at 1   */
	vmaxsd	%xmm7, %xmm6, %xmm4
.Lflat_set:
	vminsd	%xmm4, %xmm14, %xmm14
	add	$56, %rcx
	dec	%r11
	jnz	.Lflat
	vmovsd	%xmm14, V_CF(%rbp)

/* ---------------- step 2: WENO-Z reconstruction ----------------- */
	xor	%r9, %r9			/* variable offset */
.Lvarloop:
	vmovsd	-112(%rbx,%r9), %xmm0		/* s0 */
	vmovsd	-56(%rbx,%r9), %xmm1		/* s1 */
	vmovsd	(%rbx,%r9), %xmm2		/* s2 */
	vmovsd	56(%rbx,%r9), %xmm3		/* s3 */
	vmovsd	112(%rbx,%r9), %xmm4		/* s4 */

	/* b1 */
	vaddsd	%xmm1, %xmm1, %xmm5
	vsubsd	%xmm5, %xmm0, %xmm5
	vaddsd	%xmm2, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC_1312(%rip), %xmm5, %xmm8
	vmulsd	.LC_4(%rip), %xmm1, %xmm6
	vsubsd	%xmm6, %xmm0, %xmm6
	vmulsd	.LC_3(%rip), %xmm2, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC_025(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm8, %xmm8
	/* b2 */
	vaddsd	%xmm2, %xmm2, %xmm5
	vsubsd	%xmm5, %xmm1, %xmm5
	vaddsd	%xmm3, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC_1312(%rip), %xmm5, %xmm9
	vsubsd	%xmm3, %xmm1, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC_025(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm9, %xmm9
	/* b3 */
	vaddsd	%xmm3, %xmm3, %xmm5
	vsubsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC_1312(%rip), %xmm5, %xmm10
	vmulsd	.LC_3(%rip), %xmm2, %xmm6
	vmulsd	.LC_4(%rip), %xmm3, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC_025(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm10, %xmm10
	/* tau and c1,c2,c3 */
	vsubsd	%xmm10, %xmm8, %xmm11
	vandpd	.LC_abs(%rip), %xmm11, %xmm11
	vaddsd	.LC_1em36(%rip), %xmm8, %xmm12
	vdivsd	%xmm12, %xmm11, %xmm12
	vaddsd	.LC_one(%rip), %xmm12, %xmm12
	vaddsd	.LC_1em36(%rip), %xmm9, %xmm13
	vdivsd	%xmm13, %xmm11, %xmm13
	vaddsd	.LC_one(%rip), %xmm13, %xmm13
	vaddsd	.LC_1em36(%rip), %xmm10, %xmm15
	vdivsd	%xmm15, %xmm11, %xmm15
	vaddsd	.LC_one(%rip), %xmm15, %xmm15

	/* right face value -> xmm14 */
	vmulsd	.LC_01(%rip), %xmm12, %xmm8
	vmulsd	.LC_06(%rip), %xmm13, %xmm9
	vmulsd	.LC_03(%rip), %xmm15, %xmm10
	vaddsd	%xmm0, %xmm0, %xmm5
	vmulsd	.LC_7(%rip), %xmm1, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmulsd	.LC_11(%rip), %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vdivsd	.LC_6(%rip), %xmm5, %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5
	vmulsd	.LC_5(%rip), %xmm2, %xmm6
	vsubsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm3, %xmm3, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vdivsd	.LC_6(%rip), %xmm6, %xmm6
	vmulsd	%xmm9, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm2, %xmm2, %xmm6
	vmulsd	.LC_5(%rip), %xmm3, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vsubsd	%xmm4, %xmm6, %xmm6
	vdivsd	.LC_6(%rip), %xmm6, %xmm6
	vmulsd	%xmm10, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm9, %xmm8, %xmm11
	vaddsd	%xmm10, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm5, %xmm14

	/* left face value -> xmm5 */
	vmulsd	.LC_03(%rip), %xmm12, %xmm8
	vmulsd	.LC_06(%rip), %xmm13, %xmm9
	vmulsd	.LC_01(%rip), %xmm15, %xmm10
	vmulsd	.LC_5(%rip), %xmm1, %xmm5
	vsubsd	%xmm0, %xmm5, %xmm5
	vaddsd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vdivsd	.LC_6(%rip), %xmm5, %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	%xmm1, %xmm1, %xmm6
	vmulsd	.LC_5(%rip), %xmm2, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vdivsd	.LC_6(%rip), %xmm6, %xmm6
	vmulsd	%xmm9, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	.LC_11(%rip), %xmm2, %xmm6
	vmulsd	.LC_7(%rip), %xmm3, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm4, %xmm4, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vdivsd	.LC_6(%rip), %xmm6, %xmm6
	vmulsd	%xmm10, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm9, %xmm8, %xmm11
	vaddsd	%xmm10, %xmm11, %xmm11
	vdivsd	%xmm11, %xmm5, %xmm5

	/* flattening mix */
	vmovsd	V_CF(%rbp), %xmm7
	vmovsd	.LC_one(%rip), %xmm6
	vsubsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6		/* (1-f)*s2 */
	vmulsd	%xmm7, %xmm14, %xmm14
	vaddsd	%xmm6, %xmm14, %xmm14
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm6, %xmm5, %xmm5
	/* monotonicity */
	vsubsd	%xmm2, %xmm14, %xmm8
	vsubsd	%xmm5, %xmm2, %xmm9
	vmulsd	%xmm9, %xmm8, %xmm8
	vxorpd	%xmm10, %xmm10, %xmm10
	vucomisd %xmm10, %xmm8
	ja	.Lkeep
	vmovapd	%xmm2, %xmm14
	vmovapd	%xmm2, %xmm5
.Lkeep:
	vmovsd	%xmm5, ST_L(%rbp,%r9)
	vmovsd	%xmm14, ST_R(%rbp,%r9)
	add	$8, %r9
	cmp	$56, %r9
	jne	.Lvarloop

/* floors on density and pressure */
	vmovsd	V_SMD(%rbp), %xmm0
	vmaxsd	ST_L+0(%rbp), %xmm0, %xmm1
	vmovsd	%xmm1, ST_L+0(%rbp)
	vmaxsd	ST_R+0(%rbp), %xmm0, %xmm1
	vmovsd	%xmm1, ST_R+0(%rbp)
	vmovsd	V_SMP(%rbp), %xmm0
	vmaxsd	ST_L+32(%rbp), %xmm0, %xmm1
	vmovsd	%xmm1, ST_L+32(%rbp)
	vmaxsd	ST_R+32(%rbp), %xmm0, %xmm1
	vmovsd	%xmm1, ST_R+32(%rbp)
	ret

	.size	spark_faceflux, .-spark_faceflux

/* ---------------------------- constants --------------------------- */
	.section .rodata
	.align	16
.LC_abs:	.quad	0x7fffffffffffffff
		.quad	0x7fffffffffffffff
	.align	8
.LC_one:	.double	1.0
.LC_05:		.double	0.5
.LC_025:	.double	0.25
.LC_085:	.double	0.85
.LC_075:	.double	0.75
.LC_den1:	.quad	0x3fb9999999999998	/* 0.85 - 0.75 */
.LC_1312:	.quad	0x3ff1555555555555	/* 13.0/12.0   */
.LC_1em99:	.double	1e-99
.LC_1em36:	.double	1e-36
.LC_01:		.double	0.1
.LC_03:		.double	0.3
.LC_06:		.double	0.6
.LC_3:		.double	3.0
.LC_4:		.double	4.0
.LC_5:		.double	5.0
.LC_6:		.double	6.0
.LC_7:		.double	7.0
.LC_11:		.double	11.0

	.section	.note.GNU-stack,"",@progbits
