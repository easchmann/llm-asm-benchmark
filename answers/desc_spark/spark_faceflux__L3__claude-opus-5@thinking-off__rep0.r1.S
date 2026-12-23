/*  spark_faceflux : flattening + WENO-Z reconstruction + HLLC/HLL Riemann
 *                   solver + artificial viscosity.   x86-64 SysV, SSE2.
 */

	.section .rodata
	.align 16
LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align 8
LC1:	.double	1.0
LChalf:	.double	0.5
LCqtr:	.double	0.25
LC85:	.double	0.85
LC75:	.double	0.75
LCi10:	.double	10.0
LCi2:	.double	2.0
LCe99:	.double	1.0e-99
LCe36:	.double	1.0e-36
LC1312:	.double	1.08333333333333333333333333333333
LCi6:	.double	0.166666666666666666666666666666667
LCp1:	.double	0.1
LCp6:	.double	0.6
LCp3:	.double	0.3
LC3:	.double	3.0
LC4:	.double	4.0
LC5:	.double	5.0
LC7:	.double	7.0
LC11:	.double	11.0

/* ---------------- stack frame offsets (relative to %rbp) ---------------- */
	.equ	PR,   -64		/* previous cell right-face state (7) */
	.equ	CL,   -128		/* current cell left-face state   (7) */
	.equ	CR,   -192		/* current cell right-face state  (7) */
	.equ	FLCO, -200		/* flattening coefficient             */
	.equ	TINY, -208
	.equ	SMLD, -216
	.equ	SMLP, -224
	.equ	CVSC, -232
	.equ	HYB,  -240
	.equ	ALv,  -248
	.equ	ARv,  -256
	.equ	ELv,  -264
	.equ	ERv,  -272
	.equ	SLv,  -280
	.equ	SRv,  -288
	.equ	QSv,  -296
	.equ	PSv,  -304
	.equ	FLX,  -352		/* left  physical flux (5)            */
	.equ	FRX,  -392		/* right physical flux (5)            */
	.equ	ULX,  -432		/* left  conserved     (5)            */
	.equ	URX,  -472		/* right conserved     (5)            */
	.equ	FACE, -512		/* resulting face flux (5)            */
	.equ	SARR, -552		/* s0..s4 for reconstruction          */
	.equ	RECR, -560
	.equ	RECL, -568
	.equ	SRHO, -576		/* selected side for the HLLC star    */
	.equ	SU,   -584
	.equ	SV,   -592
	.equ	SW,   -600
	.equ	SP,   -608
	.equ	SE,   -616
	.equ	SS,   -624

	.text
	.globl	spark_faceflux
	.type	spark_faceflux,@function
spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp,%rbp
	subq	$704,%rsp
	andq	$-16,%rsp

	movq	%rdi,%r15			/* n     */
	movq	%rsi,%r12			/* q     */
	movq	%rdx,%r13			/* shock */
	movq	%r8,%r14			/* flux  */
	movq	%rcx,HYB(%rbp)
	movsd	%xmm0,TINY(%rbp)
	movsd	%xmm1,SMLD(%rbp)
	movsd	%xmm2,SMLP(%rbp)
	movsd	%xmm3,CVSC(%rbp)

	movq	$-1,%rbx			/* c = -1 */
.Lcell:
	call	.Lflat				/* -> FLCO */

	leaq	4(%rbx),%rax
	imulq	$56,%rax,%rax
	addq	%r12,%rax			/* &q[cell c][0] */
	xorq	%rcx,%rcx
.Lvar:
	leaq	(%rax,%rcx,8),%rdx
	movsd	-112(%rdx),%xmm0
	movsd	%xmm0,SARR+0(%rbp)
	movsd	-56(%rdx),%xmm0
	movsd	%xmm0,SARR+8(%rbp)
	movsd	(%rdx),%xmm0
	movsd	%xmm0,SARR+16(%rbp)
	movsd	56(%rdx),%xmm0
	movsd	%xmm0,SARR+24(%rbp)
	movsd	112(%rdx),%xmm0
	movsd	%xmm0,SARR+32(%rbp)
	call	.Lrecon
	leaq	CL(%rbp),%rdx
	movsd	RECL(%rbp),%xmm0
	movsd	%xmm0,(%rdx,%rcx,8)
	leaq	CR(%rbp),%rdx
	movsd	RECR(%rbp),%xmm0
	movsd	%xmm0,(%rdx,%rcx,8)
	incq	%rcx
	cmpq	$7,%rcx
	jl	.Lvar

	/* floors on density and pressure of both face states */
	movsd	SMLD(%rbp),%xmm0
	movsd	CL+0(%rbp),%xmm1
	maxsd	%xmm0,%xmm1
	movsd	%xmm1,CL+0(%rbp)
	movsd	CR+0(%rbp),%xmm1
	maxsd	%xmm0,%xmm1
	movsd	%xmm1,CR+0(%rbp)
	movsd	SMLP(%rbp),%xmm0
	movsd	CL+32(%rbp),%xmm1
	maxsd	%xmm0,%xmm1
	movsd	%xmm1,CL+32(%rbp)
	movsd	CR+32(%rbp),%xmm1
	maxsd	%xmm0,%xmm1
	movsd	%xmm1,CR+32(%rbp)

	testq	%rbx,%rbx
	js	.Lnoface
	call	.Lface
.Lnoface:
	movsd	CR+0(%rbp),%xmm0
	movsd	%xmm0,PR+0(%rbp)
	movsd	CR+8(%rbp),%xmm0
	movsd	%xmm0,PR+8(%rbp)
	movsd	CR+16(%rbp),%xmm0
	movsd	%xmm0,PR+16(%rbp)
	movsd	CR+24(%rbp),%xmm0
	movsd	%xmm0,PR+24(%rbp)
	movsd	CR+32(%rbp),%xmm0
	movsd	%xmm0,PR+32(%rbp)
	movsd	CR+40(%rbp),%xmm0
	movsd	%xmm0,PR+40(%rbp)
	movsd	CR+48(%rbp),%xmm0
	movsd	%xmm0,PR+48(%rbp)

	incq	%rbx
	cmpq	%r15,%rbx
	jle	.Lcell

	movq	%rbp,%rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* ======================= flattening coefficient ======================= */
/* in: %rbx = c   out: FLCO                                              */
.Lflat:
	leaq	4(%rbx),%rax
	imulq	$56,%rax,%rax
	addq	%r12,%rax
	leaq	-56(%rax),%rdx			/* j = c-1 */
	movsd	LC1(%rip),%xmm7			/* running minimum */
	movq	$3,%r11
.Lflatj:
	movsd	88(%rdx),%xmm0			/* p(j+1) */
	subsd	-24(%rdx),%xmm0			/* p(j-1) */
	andpd	LCabs(%rip),%xmm0		/* d */
	movsd	144(%rdx),%xmm1			/* p(j+2) */
	subsd	-80(%rdx),%xmm1			/* p(j-2) */
	andpd	LCabs(%rip),%xmm1
	maxsd	LCe99(%rip),%xmm1
	movapd	%xmm0,%xmm2
	divsd	%xmm1,%xmm2			/* beta */
	movsd	40(%rdx),%xmm3			/* gamma(j) */
	mulsd	32(%rdx),%xmm3			/* * p(j)   */
	movapd	%xmm0,%xmm4
	divsd	%xmm3,%xmm4			/* z */
	movsd	64(%rdx),%xmm5			/* u(j+1) */
	comisd	-48(%rdx),%xmm5			/* vs u(j-1) */
	jae	.Lflatnext			/* value = 1 -> min unchanged */
	movsd	LC85(%rip),%xmm6
	subsd	%xmm2,%xmm6
	mulsd	LCi10(%rip),%xmm6
	xorpd	%xmm8,%xmm8
	maxsd	%xmm8,%xmm6
	minsd	LC1(%rip),%xmm6
	movsd	LC75(%rip),%xmm9
	subsd	%xmm4,%xmm9
	mulsd	LCi2(%rip),%xmm9
	minsd	LC1(%rip),%xmm9
	maxsd	%xmm9,%xmm6
	minsd	%xmm6,%xmm7
.Lflatnext:
	addq	$56,%rdx
	decq	%r11
	jnz	.Lflatj
	movsd	%xmm7,FLCO(%rbp)
	ret

/* =================== WENO-Z reconstruction (1 variable) =================== */
/* in: SARR[0..4], FLCO   out: RECL, RECR.  GP registers untouched.          */
.Lrecon:
	movsd	SARR+0(%rbp),%xmm0
	movsd	SARR+8(%rbp),%xmm1
	movsd	SARR+16(%rbp),%xmm2
	movsd	SARR+24(%rbp),%xmm3
	movsd	SARR+32(%rbp),%xmm4

	/* b1 -> xmm5 */
	movapd	%xmm0,%xmm5
	movapd	%xmm1,%xmm6
	addsd	%xmm6,%xmm6
	subsd	%xmm6,%xmm5
	addsd	%xmm2,%xmm5
	mulsd	%xmm5,%xmm5
	mulsd	LC1312(%rip),%xmm5
	movapd	%xmm0,%xmm6
	movsd	LC4(%rip),%xmm7
	mulsd	%xmm1,%xmm7
	subsd	%xmm7,%xmm6
	movsd	LC3(%rip),%xmm7
	mulsd	%xmm2,%xmm7
	addsd	%xmm7,%xmm6
	mulsd	%xmm6,%xmm6
	mulsd	LCqtr(%rip),%xmm6
	addsd	%xmm6,%xmm5

	/* b2 -> xmm6 */
	movapd	%xmm1,%xmm6
	movapd	%xmm2,%xmm7
	addsd	%xmm7,%xmm7
	subsd	%xmm7,%xmm6
	addsd	%xmm3,%xmm6
	mulsd	%xmm6,%xmm6
	mulsd	LC1312(%rip),%xmm6
	movapd	%xmm1,%xmm7
	subsd	%xmm3,%xmm7
	mulsd	%xmm7,%xmm7
	mulsd	LCqtr(%rip),%xmm7
	addsd	%xmm7,%xmm6

	/* b3 -> xmm7 */
	movapd	%xmm2,%xmm7
	movapd	%xmm3,%xmm8
	addsd	%xmm8,%xmm8
	subsd	%xmm8,%xmm7
	addsd	%xmm4,%xmm7
	mulsd	%xmm7,%xmm7
	mulsd	LC1312(%rip),%xmm7
	movsd	LC3(%rip),%xmm8
	mulsd	%xmm2,%xmm8
	movsd	LC4(%rip),%xmm9
	mulsd	%xmm3,%xmm9
	subsd	%xmm9,%xmm8
	addsd	%xmm4,%xmm8
	mulsd	%xmm8,%xmm8
	mulsd	LCqtr(%rip),%xmm8
	addsd	%xmm8,%xmm7

	/* tau -> xmm8 */
	movapd	%xmm5,%xmm8
	subsd	%xmm7,%xmm8
	andpd	LCabs(%rip),%xmm8
	movsd	LCe36(%rip),%xmm9

	movapd	%xmm5,%xmm10
	addsd	%xmm9,%xmm10
	movapd	%xmm8,%xmm5
	divsd	%xmm10,%xmm5
	addsd	LC1(%rip),%xmm5			/* c1 */
	movapd	%xmm6,%xmm10
	addsd	%xmm9,%xmm10
	movapd	%xmm8,%xmm6
	divsd	%xmm10,%xmm6
	addsd	LC1(%rip),%xmm6			/* c2 */
	movapd	%xmm7,%xmm10
	addsd	%xmm9,%xmm10
	movapd	%xmm8,%xmm7
	divsd	%xmm10,%xmm7
	addsd	LC1(%rip),%xmm7			/* c3 */

	/* ---- right face value ---- */
	movapd	%xmm0,%xmm9
	addsd	%xmm9,%xmm9
	movsd	LC7(%rip),%xmm10
	mulsd	%xmm1,%xmm10
	subsd	%xmm10,%xmm9
	movsd	LC11(%rip),%xmm10
	mulsd	%xmm2,%xmm10
	addsd	%xmm10,%xmm9
	mulsd	LCi6(%rip),%xmm9		/* pr1 */
	movsd	LC5(%rip),%xmm10
	mulsd	%xmm2,%xmm10
	subsd	%xmm1,%xmm10
	movapd	%xmm3,%xmm11
	addsd	%xmm11,%xmm11
	addsd	%xmm11,%xmm10
	mulsd	LCi6(%rip),%xmm10		/* pr2 */
	movapd	%xmm2,%xmm11
	addsd	%xmm11,%xmm11
	movsd	LC5(%rip),%xmm12
	mulsd	%xmm3,%xmm12
	addsd	%xmm12,%xmm11
	subsd	%xmm4,%xmm11
	mulsd	LCi6(%rip),%xmm11		/* pr3 */
	movsd	LCp1(%rip),%xmm12
	mulsd	%xmm5,%xmm12
	movsd	LCp6(%rip),%xmm13
	mulsd	%xmm6,%xmm13
	movsd	LCp3(%rip),%xmm14
	mulsd	%xmm7,%xmm14
	mulsd	%xmm12,%xmm9
	mulsd	%xmm13,%xmm10
	mulsd	%xmm14,%xmm11
	addsd	%xmm10,%xmm9
	addsd	%xmm11,%xmm9
	movapd	%xmm12,%xmm15
	addsd	%xmm13,%xmm15
	addsd	%xmm14,%xmm15
	divsd	%xmm15,%xmm9
	movsd	%xmm9,RECR(%rbp)

	/* ---- left face value ---- */
	movsd	LC5(%rip),%xmm9
	mulsd	%xmm1,%xmm9
	subsd	%xmm0,%xmm9
	movapd	%xmm2,%xmm10
	addsd	%xmm10,%xmm10
	addsd	%xmm10,%xmm9
	mulsd	LCi6(%rip),%xmm9		/* pl1 */
	movapd	%xmm1,%xmm10
	addsd	%xmm10,%xmm10
	movsd	LC5(%rip),%xmm11
	mulsd	%xmm2,%xmm11
	addsd	%xmm11,%xmm10
	subsd	%xmm3,%xmm10
	mulsd	LCi6(%rip),%xmm10		/* pl2 */
	movsd	LC11(%rip),%xmm11
	mulsd	%xmm2,%xmm11
	movsd	LC7(%rip),%xmm12
	mulsd	%xmm3,%xmm12
	subsd	%xmm12,%xmm11
	movapd	%xmm4,%xmm12
	addsd	%xmm12,%xmm12
	addsd	%xmm12,%xmm11
	mulsd	LCi6(%rip),%xmm11		/* pl3 */
	movsd	LCp3(%rip),%xmm12
	mulsd	%xmm5,%xmm12
	movsd	LCp6(%rip),%xmm13
	mulsd	%xmm6,%xmm13
	movsd	LCp1(%rip),%xmm14
	mulsd	%xmm7,%xmm14
	mulsd	%xmm12,%xmm9
	mulsd	%xmm13,%xmm10
	mulsd	%xmm14,%xmm11
	addsd	%xmm10,%xmm9
	addsd	%xmm11,%xmm9
	movapd	%xmm12,%xmm15
	addsd	%xmm13,%xmm15
	addsd	%xmm14,%xmm15
	divsd	%xmm15,%xmm9			/* left */

	/* ---- flattening mix ---- */
	movsd	FLCO(%rbp),%xmm13
	movsd	LC1(%rip),%xmm14
	subsd	%xmm13,%xmm14
	movapd	%xmm2,%xmm15
	mulsd	%xmm14,%xmm15			/* (1-f)*s2 */
	mulsd	%xmm13,%xmm9
	addsd	%xmm15,%xmm9			/* left  */
	movsd	RECR(%rbp),%xmm10
	mulsd	%xmm13,%xmm10
	addsd	%xmm15,%xmm10			/* right */

	/* ---- monotonicity ---- */
	movapd	%xmm10,%xmm11
	subsd	%xmm2,%xmm11
	movapd	%xmm2,%xmm12
	subsd	%xmm9,%xmm12
	mulsd	%xmm12,%xmm11
	xorpd	%xmm15,%xmm15
	comisd	%xmm15,%xmm11
	ja	.Lreconok
	movapd	%xmm2,%xmm9
	movapd	%xmm2,%xmm10
.Lreconok:
	movsd	%xmm10,RECR(%rbp)
	movsd	%xmm9,RECL(%rbp)
	ret

/* ============ Riemann solver + viscosity for face f = %rbx ============ */
.Lface:
	/* ---- tiny test ---- */
	movsd	TINY(%rbp),%xmm14
	xorpd	%xmm15,%xmm15
	movsd	PR+0(%rbp),%xmm0
	comisd	%xmm15,%xmm0
	jbe	.Lchk2
	comisd	%xmm14,%xmm0
	jb	.Lzeroflux
.Lchk2:
	movsd	PR+32(%rbp),%xmm0
	comisd	%xmm15,%xmm0
	jbe	.Lchk3
	comisd	%xmm14,%xmm0
	jb	.Lzeroflux
.Lchk3:
	movsd	CL+0(%rbp),%xmm0
	comisd	%xmm15,%xmm0
	jbe	.Lchk4
	comisd	%xmm14,%xmm0
	jb	.Lzeroflux
.Lchk4:
	movsd	CL+32(%rbp),%xmm0
	comisd	%xmm15,%xmm0
	jbe	.Lstates
	comisd	%xmm14,%xmm0
	jb	.Lzeroflux

.Lstates:
	/* ---------------- left state ---------------- */
	movsd	PR+40(%rbp),%xmm0
	mulsd	PR+32(%rbp),%xmm0
	divsd	PR+0(%rbp),%xmm0
	sqrtsd	%xmm0,%xmm0
	movsd	%xmm0,ALv(%rbp)
	movsd	PR+8(%rbp),%xmm0
	mulsd	%xmm0,%xmm0
	movsd	PR+16(%rbp),%xmm1
	mulsd	%xmm1,%xmm1
	addsd	%xmm1,%xmm0
	movsd	PR+24(%rbp),%xmm1
	mulsd	%xmm1,%xmm1
	addsd	%xmm1,%xmm0
	mulsd	LChalf(%rip),%xmm0
	mulsd	PR+0(%rbp),%xmm0
	addsd	PR+48(%rbp),%xmm0
	movsd	%xmm0,ELv(%rbp)

	movsd	PR+0(%rbp),%xmm1
	movsd	%xmm1,ULX+0(%rbp)
	movsd	PR+8(%rbp),%xmm2
	movapd	%xmm1,%xmm3
	mulsd	%xmm2,%xmm3
	movsd	%xmm3,ULX+8(%rbp)
	movsd	%xmm3,FLX+0(%rbp)
	movsd	PR+16(%rbp),%xmm4
	movsd	PR+24(%rbp),%xmm5
	movapd	%xmm1,%xmm6
	mulsd	%xmm4,%xmm6
	movsd	%xmm6,ULX+16(%rbp)
	movapd	%xmm1,%xmm6
	mulsd	%xmm5,%xmm6
	movsd	%xmm6,ULX+24(%rbp)
	movsd	ELv(%rbp),%xmm7
	movsd	%xmm7,ULX+32(%rbp)
	movapd	%xmm3,%xmm6
	mulsd	%xmm2,%xmm6
	addsd	PR+32(%rbp),%xmm6
	movsd	%xmm6,FLX+8(%rbp)
	movapd	%xmm3,%xmm6
	mulsd	%xmm4,%xmm6
	movsd	%xmm6,FLX+16(%rbp)
	movapd	%xmm3,%xmm6
	mulsd	%xmm5,%xmm6
	movsd	%xmm6,FLX+24(%rbp)
	movapd	%xmm7,%xmm6
	addsd	PR+32(%rbp),%xmm6
	mulsd	%xmm2,%xmm6
	movsd	%xmm6,FLX+32(%rbp)

	/* ---------------- right state ---------------- */
	movsd	CL+40(%rbp),%xmm0
	mulsd	CL+32(%rbp),%xmm0
	divsd	CL+0(%rbp),%xmm0
	sqrtsd	%xmm0,%xmm0
	movsd	%xmm0,ARv(%rbp)
	movsd	CL+8(%rbp),%xmm0
	mulsd	%xmm0,%xmm0
	movsd	CL+16(%rbp),%xmm1
	mulsd	%xmm1,%xmm1
	addsd	%xmm1,%xmm0
	movsd	CL+24(%rbp),%xmm1
	mulsd	%xmm1,%xmm1
	addsd	%xmm1,%xmm0
	mulsd	LChalf(%rip),%xmm0
	mulsd	CL+0(%rbp),%xmm0
	addsd	CL+48(%rbp),%xmm0
	movsd	%xmm0,ERv(%rbp)

	movsd	CL+0(%rbp),%xmm1
	movsd	%xmm1,URX+0(%rbp)
	movsd	CL+8(%rbp),%xmm2
	movapd	%xmm1,%xmm3
	mulsd	%xmm2,%xmm3
	movsd	%xmm3,URX+8(%rbp)
	movsd	%xmm3,FRX+0(%rbp)
	movsd	CL+16(%rbp),%xmm4
	movsd	CL+24(%rbp),%xmm5
	movapd	%xmm1,%xmm6
	mulsd	%xmm4,%xmm6
	movsd	%xmm6,URX+16(%rbp)
	movapd	%xmm1,%xmm6
	mulsd	%xmm5,%xmm6
	movsd	%xmm6,URX+24(%rbp)
	movsd	ERv(%rbp),%xmm7
	movsd	%xmm7,URX+32(%rbp)
	movapd	%xmm3,%xmm6
	mulsd	%xmm2,%xmm6
	addsd	CL+32(%rbp),%xmm6
	movsd	%xmm6,FRX+8(%rbp)
	movapd	%xmm3,%xmm6
	mulsd	%xmm4,%xmm6
	movsd	%xmm6,FRX+16(%rbp)
	movapd	%xmm3,%xmm6
	mulsd	%xmm5,%xmm6
	movsd	%xmm6,FRX+24(%rbp)
	movapd	%xmm7,%xmm6
	addsd	CL+32(%rbp),%xmm6
	mulsd	%xmm2,%xmm6
	movsd	%xmm6,FRX+32(%rbp)

	/* ---------------- wave speeds ---------------- */
	movsd	PR+8(%rbp),%xmm0
	subsd	ALv(%rbp),%xmm0
	movsd	CL+8(%rbp),%xmm1
	subsd	ARv(%rbp),%xmm1
	minsd	%xmm1,%xmm0
	movsd	%xmm0,SLv(%rbp)
	movsd	PR+8(%rbp),%xmm0
	addsd	ALv(%rbp),%xmm0
	movsd	CL+8(%rbp),%xmm1
	addsd	ARv(%rbp),%xmm1
	maxsd	%xmm1,%xmm0
	movsd	%xmm0,SRv(%rbp)

	cmpq	$0,HYB(%rbp)
	je	.Lhllc
	movq	(%r13,%rbx,8),%rax
	orq	8(%r13,%rbx,8),%rax
	jz	.Lhllc

/* ---------------------------- HLL ---------------------------- */
	xorpd	%xmm15,%xmm15
	movsd	SLv(%rbp),%xmm0
	comisd	%xmm15,%xmm0
	ja	.LuseFL
	movsd	SRv(%rbp),%xmm0
	comisd	%xmm15,%xmm0
	jb	.LuseFR
	movsd	SRv(%rbp),%xmm6
	movsd	SLv(%rbp),%xmm7
	movapd	%xmm6,%xmm8
	subsd	%xmm7,%xmm8			/* SR-SL */
	movapd	%xmm6,%xmm9
	mulsd	%xmm7,%xmm9			/* SR*SL */
	leaq	FLX(%rbp),%rdi
	leaq	FRX(%rbp),%rsi
	leaq	ULX(%rbp),%r8
	leaq	URX(%rbp),%r9
	leaq	FACE(%rbp),%r10
	xorq	%rcx,%rcx
.Lhllloop:
	movsd	(%rdi,%rcx,8),%xmm0
	mulsd	%xmm6,%xmm0
	movsd	(%rsi,%rcx,8),%xmm1
	mulsd	%xmm7,%xmm1
	subsd	%xmm1,%xmm0
	movsd	(%r9,%rcx,8),%xmm2
	subsd	(%r8,%rcx,8),%xmm2
	mulsd	%xmm9,%xmm2
	addsd	%xmm2,%xmm0
	divsd	%xmm8,%xmm0
	movsd	%xmm0,(%r10,%rcx,8)
	incq	%rcx
	cmpq	$5,%rcx
	jl	.Lhllloop
	jmp	.Lvisc

/* ---------------------------- HLLC ---------------------------- */
.Lhllc:
	xorpd	%xmm15,%xmm15
	movsd	SLv(%rbp),%xmm0
	comisd	%xmm15,%xmm0
	jae	.LuseFL
	movsd	SRv(%rbp),%xmm1
	subsd	CL+8(%rbp),%xmm1		/* SR-uR */
	movsd	CL+0(%rbp),%xmm2
	mulsd	%xmm1,%xmm2			/* rhoR*(SR-uR) */
	movsd	SLv(%rbp),%xmm3
	subsd	PR+8(%rbp),%xmm3		/* SL-uL */
	movsd	PR+0(%rbp),%xmm4
	mulsd	%xmm3,%xmm4			/* rhoL*(SL-uL) */
	movapd	%xmm2,%xmm5
	subsd	%xmm4,%xmm5			/* den */
	movapd	%xmm2,%xmm6
	mulsd	CL+8(%rbp),%xmm6
	movapd	%xmm4,%xmm7
	mulsd	PR+8(%rbp),%xmm7
	subsd	%xmm7,%xmm6
	addsd	PR+32(%rbp),%xmm6
	subsd	CL+32(%rbp),%xmm6		/* num */
	divsd	%xmm5,%xmm6			/* qs  */
	movsd	%xmm6,QSv(%rbp)
	movapd	%xmm6,%xmm7
	subsd	PR+8(%rbp),%xmm7
	mulsd	%xmm4,%xmm7
	addsd	PR+32(%rbp),%xmm7		/* ps */
	movsd	%xmm7,PSv(%rbp)
	comisd	%xmm15,%xmm6
	jae	.Lstarleft
	movsd	SRv(%rbp),%xmm0
	comisd	%xmm15,%xmm0
	jb	.LuseFR

	/* star state on the right side */
	movsd	CL+0(%rbp),%xmm0
	movsd	%xmm0,SRHO(%rbp)
	movsd	CL+8(%rbp),%xmm0
	movsd	%xmm0,SU(%rbp)
	movsd	CL+16(%rbp),%xmm0
	movsd	%xmm0,SV(%rbp)
	movsd	CL+24(%rbp),%xmm0
	movsd	%xmm0,SW(%rbp)
	movsd	CL+32(%rbp),%xmm0
	movsd	%xmm0,SP(%rbp)
	movsd	ERv(%rbp),%xmm0
	movsd	%xmm0,SE(%rbp)
	movsd	SRv(%rbp),%xmm0
	movsd	%xmm0,SS(%rbp)
	leaq	FRX(%rbp),%rdi
	leaq	URX(%rbp),%r8
	jmp	.Lstarcommon

.Lstarleft:
	movsd	PR+0(%rbp),%xmm0
	movsd	%xmm0,SRHO(%rbp)
	movsd	PR+8(%rbp),%xmm0
	movsd	%xmm0,SU(%rbp)
	movsd	PR+16(%rbp),%xmm0
	movsd	%xmm0,SV(%rbp)
	movsd	PR+24(%rbp),%xmm0
	movsd	%xmm0,SW(%rbp)
	movsd	PR+32(%rbp),%xmm0
	movsd	%xmm0,SP(%rbp)
	movsd	ELv(%rbp),%xmm0
	movsd	%xmm0,SE(%rbp)
	movsd	SLv(%rbp),%xmm0
	movsd	%xmm0,SS(%rbp)
	leaq	FLX(%rbp),%rdi
	leaq	ULX(%rbp),%r8

.Lstarcommon:
	movsd	SS(%rbp),%xmm0
	movapd	%xmm0,%xmm1
	subsd	SU(%rbp),%xmm0			/* S-u  */
	subsd	QSv(%rbp),%xmm1			/* S-qs */
	movapd	%xmm0,%xmm2
	divsd	%xmm1,%xmm2			/* r */
	movsd	SRHO(%rbp),%xmm4
	mulsd	%xmm2,%xmm4			/* rho*r */
	movsd	SS(%rbp),%xmm5			/* S */

	movapd	%xmm4,%xmm6
	subsd	(%r8),%xmm6
	mulsd	%xmm5,%xmm6
	addsd	(%rdi),%xmm6
	movsd	%xmm6,FACE+0(%rbp)

	movapd	%xmm4,%xmm6
	mulsd	QSv(%rbp),%xmm6
	subsd	8(%r8),%xmm6
	mulsd	%xmm5,%xmm6
	addsd	8(%rdi),%xmm6
	movsd	%xmm6,FACE+8(%rbp)

	movapd	%xmm4,%xmm6
	mulsd	SV(%rbp),%xmm6
	subsd	16(%r8),%xmm6
	mulsd	%xmm5,%xmm6
	addsd	16(%rdi),%xmm6
	movsd	%xmm6,FACE+16(%rbp)

	movapd	%xmm4,%xmm6
	mulsd	SW(%rbp),%xmm6
	subsd	24(%r8),%xmm6
	mulsd	%xmm5,%xmm6
	addsd	24(%rdi),%xmm6
	movsd	%xmm6,FACE+24(%rbp)

	movsd	SE(%rbp),%xmm6
	mulsd	%xmm2,%xmm6
	movsd	PSv(%rbp),%xmm7
	mulsd	QSv(%rbp),%xmm7
	movsd	SP(%rbp),%xmm8
	mulsd	SU(%rbp),%xmm8
	subsd	%xmm8,%xmm7
	divsd	%xmm1,%xmm7
	addsd	%xmm7,%xmm6
	subsd	32(%r8),%xmm6
	mulsd	%xmm5,%xmm6
	addsd	32(%rdi),%xmm6
	movsd	%xmm6,FACE+32(%rbp)
	jmp	.Lvisc

.LuseFL:
	movsd	FLX+0(%rbp),%xmm0
	movsd	%xmm0,FACE+0(%rbp)
	movsd	FLX+8(%rbp),%xmm0
	movsd	%xmm0,FACE+8(%rbp)
	movsd	FLX+16(%rbp),%xmm0
	movsd	%xmm0,FACE+16(%rbp)
	movsd	FLX+24(%rbp),%xmm0
	movsd	%xmm0,FACE+24(%rbp)
	movsd	FLX+32(%rbp),%xmm0
	movsd	%xmm0,FACE+32(%rbp)
	jmp	.Lvisc

.LuseFR:
	movsd	FRX+0(%rbp),%xmm0
	movsd	%xmm0,FACE+0(%rbp)
	movsd	FRX+8(%rbp),%xmm0
	movsd	%xmm0,FACE+8(%rbp)
	movsd	FRX+16(%rbp),%xmm0
	movsd	%xmm0,FACE+16(%rbp)
	movsd	FRX+24(%rbp),%xmm0
	movsd	%xmm0,FACE+24(%rbp)
	movsd	FRX+32(%rbp),%xmm0
	movsd	%xmm0,FACE+32(%rbp)
	jmp	.Lvisc

.Lzeroflux:
	xorpd	%xmm0,%xmm0
	movsd	%xmm0,FACE+0(%rbp)
	movsd	%xmm0,FACE+8(%rbp)
	movsd	%xmm0,FACE+16(%rbp)
	movsd	%xmm0,FACE+24(%rbp)
	movsd	%xmm0,FACE+32(%rbp)

/* ---------------------- artificial viscosity ---------------------- */
.Lvisc:
	leaq	4(%rbx),%rax
	imulq	$56,%rax,%rax
	addq	%r12,%rax			/* B = cell f ; A = B-56 */
	movsd	-48(%rax),%xmm0			/* uA */
	subsd	8(%rax),%xmm0			/* uA-uB */
	xorpd	%xmm15,%xmm15
	maxsd	%xmm15,%xmm0
	mulsd	CVSC(%rbp),%xmm0		/* nu */

	movsd	-56(%rax),%xmm1			/* rhoA */
	movsd	-48(%rax),%xmm2
	movsd	-40(%rax),%xmm3
	movsd	-32(%rax),%xmm4
	movapd	%xmm2,%xmm5
	mulsd	%xmm5,%xmm5
	movapd	%xmm3,%xmm6
	mulsd	%xmm6,%xmm6
	addsd	%xmm6,%xmm5
	movapd	%xmm4,%xmm6
	mulsd	%xmm6,%xmm6
	addsd	%xmm6,%xmm5
	mulsd	LChalf(%rip),%xmm5
	mulsd	%xmm1,%xmm5
	addsd	-8(%rax),%xmm5			/* EA */
	mulsd	%xmm1,%xmm2
	mulsd	%xmm1,%xmm3
	mulsd	%xmm1,%xmm4

	movsd	(%rax),%xmm6			/* rhoB */
	movsd	8(%rax),%xmm7
	movsd	16(%rax),%xmm8
	movsd	24(%rax),%xmm9
	movapd	%xmm7,%xmm10
	mulsd	%xmm10,%xmm10
	movapd	%xmm8,%xmm11
	mulsd	%xmm11,%xmm11
	addsd	%xmm11,%xmm10
	movapd	%xmm9,%xmm11
	mulsd	%xmm11,%xmm11
	addsd	%xmm11,%xmm10
	mulsd	LChalf(%rip),%xmm10
	mulsd	%xmm6,%xmm10
	addsd	48(%rax),%xmm10			/* EB */
	mulsd	%xmm6,%xmm7
	mulsd	%xmm6,%xmm8
	mulsd	%xmm6,%xmm9

	subsd	%xmm6,%xmm1
	subsd	%xmm7,%xmm2
	subsd	%xmm8,%xmm3
	subsd	%xmm9,%xmm4
	subsd	%xmm10,%xmm5
	mulsd	%xmm0,%xmm1
	mulsd	%xmm0,%xmm2
	mulsd	%xmm0,%xmm3
	mulsd	%xmm0,%xmm4
	mulsd	%xmm0,%xmm5
	addsd	FACE+0(%rbp),%xmm1
	addsd	FACE+8(%rbp),%xmm2
	addsd	FACE+16(%rbp),%xmm3
	addsd	FACE+24(%rbp),%xmm4
	addsd	FACE+32(%rbp),%xmm5

	leaq	(%rbx,%rbx,4),%rax
	shlq	$3,%rax
	addq	%r14,%rax
	movsd	%xmm1,(%rax)
	movsd	%xmm2,8(%rax)
	movsd	%xmm3,16(%rax)
	movsd	%xmm4,24(%rax)
	movsd	%xmm5,32(%rax)
	ret

	.size	spark_faceflux,.-spark_faceflux
	.section	.note.GNU-stack,"",@progbits
