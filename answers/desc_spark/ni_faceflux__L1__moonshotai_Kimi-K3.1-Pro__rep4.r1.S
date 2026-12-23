	.section .rodata
	.p2align 4
.LC_ABS:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.LC_ONE:
	.double	1.0
.LC_TWO:
	.double	2.0
.LC_THREE:
	.double	3.0
.LC_FOUR:
	.double	4.0
.LC_FIVE:
	.double	5.0
.LC_SIX:
	.double	6.0
.LC_SEVEN:
	.double	7.0
.LC_ELEVEN:
	.double	11.0
.LC_HALF:
	.double	0.5
.LC_QUARTER:
	.double	0.25
.LC_13_12:
	.double	1.083333333333333333333333333333
.LC_D01:
	.double	0.1
.LC_D03:
	.double	0.3
.LC_D06:
	.double	0.6
.LC_085:
	.double	0.85
.LC_075:
	.double	0.75
.LC_PEPS:
	.double	1.0e-99
.LC_WEPS:
	.double	1.0e-36

	.text

	/* Local stack-frame offsets from r15. */
	.equ	L_HYBRID,    0
	.equ	L_FLATP,     8
	.equ	L_LEFTP,    16
	.equ	L_RIGHTP,   24
	.equ	L_N2,       32

	/* WENO scratch. */
	.equ	W_R1,       48
	.equ	W_R2,       56
	.equ	W_R3,       64
	.equ	W_L1,       72
	.equ	W_L2,       80
	.equ	W_L3,       88
	.equ	W_B1,       96
	.equ	W_B2,      104
	.equ	W_B3,      112
	.equ	W_C1,      120
	.equ	W_C2,      128
	.equ	W_C3,      136
	.equ	W_TAU,     144
	.equ	W_RRAW,    152

	/* Riemann-solver and viscosity scratch. */
	.equ	R_U_L,      48
	.equ	R_U_R,      88
	.equ	R_F_L,     128
	.equ	R_F_R,     168
	.equ	R_SL,      208
	.equ	R_SR,      216
	.equ	R_QS,      224
	.equ	R_PS,      232
	.equ	R_US,      240
	.equ	R_LM,      280
	.equ	R_RM,      288
	.equ	R_S,       296
	.equ	R_NK,      304
	.equ	R_DK,      312
	.equ	R_CA,      328
	.equ	R_CB,      368
	.equ	R_NU,      408
	.equ	R_TMP_FA,  416
	.equ	R_TMP_FB,  456

	/*
	 * Form the five conserved variables and five physical fluxes for a
	 * primitive state.  The state pointer is the first macro argument;
	 * the other two are offsets from r15.  Only xmm0-xmm5 are clobbered.
	 */
	.macro	MAKE_UF st, ub, fb
	movsd	0(\st), %xmm0
	movsd	%xmm0, \ub+0(%r15)		/* rho */
	movsd	8(\st), %xmm1			/* u */

	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, \ub+8(%r15)		/* rho*u */
	movsd	%xmm2, \fb+0(%r15)		/* mass flux */

	movapd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	32(\st), %xmm3
	movsd	%xmm3, \fb+8(%r15)		/* rho*u*u+p */

	movsd	16(\st), %xmm3
	movapd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, \ub+16(%r15)		/* rho*v */
	movapd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, \fb+16(%r15)

	movsd	24(\st), %xmm3
	movapd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, \ub+24(%r15)		/* rho*w */
	movapd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, \fb+24(%r15)

	movapd	%xmm1, %xmm3
	mulsd	%xmm1, %xmm3			/* u^2 */
	movsd	16(\st), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3			/* +v^2 */
	movsd	24(\st), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3			/* +w^2 */
	mulsd	%xmm0, %xmm3
	mulsd	.LC_HALF(%rip), %xmm3
	addsd	48(\st), %xmm3
	movsd	%xmm3, \ub+32(%r15)		/* total energy */

	addsd	32(\st), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	%xmm3, \fb+32(%r15)
	.endm

	/* Copy five doubles from an r15-relative scratch area to flux. */
	.macro	COPY_FLUX fb
	movupd	\fb+0(%r15), %xmm0
	movupd	%xmm0, 0(%rbx)
	movupd	\fb+16(%r15), %xmm0
	movupd	%xmm0, 16(%rbx)
	movsd	\fb+32(%r15), %xmm0
	movsd	%xmm0, 32(%rbx)
	.endm

	.globl	ni_faceflux
	.type	ni_faceflux, @function
	.p2align 4
ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12			/* n */
	movq	%rsi, %r13			/* q */
	movq	%rdx, %r14			/* shock */
	movq	%r8, %rbx			/* current flux */
	movapd	%xmm0, %xmm12			/* tiny */
	movapd	%xmm1, %xmm13			/* smalldens */
	movapd	%xmm2, %xmm14			/* smallpres */
	movapd	%xmm3, %xmm15			/* cvisc */

	/*
	 * Allocate 512 bytes of locals followed by:
	 *   flat:  8*(n+2) bytes
	 *   left: 56*(n+2) bytes
	 *   right:56*(n+2) bytes
	 */
	leaq	2(%r12), %rax
	imulq	$120, %rax, %rax
	addq	$527, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, %r15

	movq	%rcx, L_HYBRID(%r15)
	leaq	2(%r12), %rax
	movq	%rax, L_N2(%r15)
	leaq	512(%r15), %rdx
	movq	%rdx, L_FLATP(%r15)
	leaq	(%rdx,%rax,8), %rcx
	movq	%rcx, L_LEFTP(%r15)
	imulq	$56, %rax, %rax
	leaq	(%rcx,%rax), %rdx
	movq	%rdx, L_RIGHTP(%r15)

	/* ------------------------------------------------------------------ */
	/* 1. Flattening coefficients.                                       */
	/* ------------------------------------------------------------------ */

	xorl	%edi, %edi
	leaq	112(%r13), %rcx			/* q cell c, initially c=-1 */
	movq	L_FLATP(%r15), %r8

.Lflat_loop:
	/* d1 = abs(p[c+1]-p[c-1]) */
	movsd	88(%rcx), %xmm0
	subsd	-24(%rcx), %xmm0
	andpd	.LC_ABS(%rip), %xmm0

	/* d2 = abs(p[c+2]-p[c-2]) */
	movsd	144(%rcx), %xmm1
	subsd	-80(%rcx), %xmm1
	andpd	.LC_ABS(%rip), %xmm1
	maxsd	.LC_PEPS(%rip), %xmm1

	/* b = d1/max(d2,1e-99) */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	/* a = max(0,min(1,(0.85-b)/0.1)) */
	movsd	.LC_085(%rip), %xmm3
	subsd	%xmm2, %xmm3
	divsd	.LC_D01(%rip), %xmm3
	minsd	.LC_ONE(%rip), %xmm3
	pxor	%xmm4, %xmm4
	maxsd	%xmm4, %xmm3

	/* z = d1/(gamma[c]*p[c]) */
	movsd	32(%rcx), %xmm1
	mulsd	40(%rcx), %xmm1
	divsd	%xmm1, %xmm0

	movsd	.LC_ONE(%rip), %xmm6		/* g = 1 */
	movsd	64(%rcx), %xmm1			/* u[c+1] */
	ucomisd	8(%rcx), %xmm1			/* compare with u[c] */
	jae	.Lflat_store

	/* If u[c+1] < u[c], g=max(a,min(1,(0.75-z)/0.5)). */
	movsd	.LC_075(%rip), %xmm1
	subsd	%xmm0, %xmm1
	divsd	.LC_HALF(%rip), %xmm1
	minsd	.LC_ONE(%rip), %xmm1
	maxsd	%xmm3, %xmm1
	movapd	%xmm1, %xmm6

.Lflat_store:
	minsd	.LC_ONE(%rip), %xmm6
	movsd	%xmm6, (%r8,%rdi,8)
	incq	%rdi
	addq	$56, %rcx
	cmpq	L_N2(%r15), %rdi
	jne	.Lflat_loop

	/* ------------------------------------------------------------------ */
	/* 2. Fifth-order WENO face states.                                  */
	/* ------------------------------------------------------------------ */

	xorl	%edi, %edi			/* j=c+1 */
	movq	%r13, %rcx			/* q cell c-2 */
	movq	L_LEFTP(%r15), %r8
	movq	L_RIGHTP(%r15), %r9

.Lweno_cell_loop:
	movq	L_FLATP(%r15), %rax
	movsd	(%rax,%rdi,8), %xmm11		/* flat[c] */
	xorl	%esi, %esi			/* variable k */

.Lweno_var_loop:
	leaq	(%rcx,%rsi,8), %r10		/* s0, variable k */

	/* R1=(2*s0-7*s1+11*s2)/6 */
	movsd	0(%r10), %xmm0
	mulsd	.LC_TWO(%rip), %xmm0
	movsd	56(%r10), %xmm1
	mulsd	.LC_SEVEN(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	112(%r10), %xmm1
	mulsd	.LC_ELEVEN(%rip), %xmm1
	addsd	%xmm1, %xmm0
	divsd	.LC_SIX(%rip), %xmm0
	movsd	%xmm0, W_R1(%r15)

	/* R2=(-s1+5*s2+2*s3)/6 */
	movsd	112(%r10), %xmm0
	mulsd	.LC_FIVE(%rip), %xmm0
	movsd	168(%r10), %xmm1
	mulsd	.LC_TWO(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	56(%r10), %xmm0
	divsd	.LC_SIX(%rip), %xmm0
	movsd	%xmm0, W_R2(%r15)

	/* R3=(2*s2+5*s3-s4)/6 */
	movsd	112(%r10), %xmm0
	mulsd	.LC_TWO(%rip), %xmm0
	movsd	168(%r10), %xmm1
	mulsd	.LC_FIVE(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	224(%r10), %xmm0
	divsd	.LC_SIX(%rip), %xmm0
	movsd	%xmm0, W_R3(%r15)

	/* L1=(-s0+5*s1+2*s2)/6 */
	movsd	56(%r10), %xmm0
	mulsd	.LC_FIVE(%rip), %xmm0
	movsd	112(%r10), %xmm1
	mulsd	.LC_TWO(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	0(%r10), %xmm0
	divsd	.LC_SIX(%rip), %xmm0
	movsd	%xmm0, W_L1(%r15)

	/* L2=(2*s1+5*s2-s3)/6 */
	movsd	56(%r10), %xmm0
	mulsd	.LC_TWO(%rip), %xmm0
	movsd	112(%r10), %xmm1
	mulsd	.LC_FIVE(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	168(%r10), %xmm0
	divsd	.LC_SIX(%rip), %xmm0
	movsd	%xmm0, W_L2(%r15)

	/* L3=(11*s2-7*s3+2*s4)/6 */
	movsd	112(%r10), %xmm0
	mulsd	.LC_ELEVEN(%rip), %xmm0
	movsd	168(%r10), %xmm1
	mulsd	.LC_SEVEN(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	224(%r10), %xmm1
	mulsd	.LC_TWO(%rip), %xmm1
	addsd	%xmm1, %xmm0
	divsd	.LC_SIX(%rip), %xmm0
	movsd	%xmm0, W_L3(%r15)

	/* b1 */
	movsd	0(%r10), %xmm0
	movsd	56(%r10), %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	112(%r10), %xmm0
	movapd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.LC_13_12(%rip), %xmm2

	movsd	0(%r10), %xmm0
	movsd	56(%r10), %xmm1
	mulsd	.LC_FOUR(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	112(%r10), %xmm1
	mulsd	.LC_THREE(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_QUARTER(%rip), %xmm0
	addsd	%xmm0, %xmm2
	movsd	%xmm2, W_B1(%r15)

	/* b2 */
	movsd	56(%r10), %xmm0
	movsd	112(%r10), %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	168(%r10), %xmm0
	movapd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.LC_13_12(%rip), %xmm2

	movsd	56(%r10), %xmm0
	subsd	168(%r10), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_QUARTER(%rip), %xmm0
	addsd	%xmm0, %xmm2
	movsd	%xmm2, W_B2(%r15)

	/* b3 */
	movsd	112(%r10), %xmm0
	movsd	168(%r10), %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	224(%r10), %xmm0
	movapd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.LC_13_12(%rip), %xmm2

	movsd	112(%r10), %xmm0
	mulsd	.LC_THREE(%rip), %xmm0
	movsd	168(%r10), %xmm1
	mulsd	.LC_FOUR(%rip), %xmm1
	subsd	%xmm1, %xmm0
	addsd	224(%r10), %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_QUARTER(%rip), %xmm0
	addsd	%xmm0, %xmm2
	movsd	%xmm2, W_B3(%r15)

	/* tau=abs(b1-b3) */
	movsd	W_B1(%r15), %xmm0
	subsd	W_B3(%r15), %xmm0
	andpd	.LC_ABS(%rip), %xmm0
	movsd	%xmm0, W_TAU(%r15)

	/* ck=1+tau/(bk+1e-36) */
	movsd	W_B1(%r15), %xmm1
	addsd	.LC_WEPS(%rip), %xmm1
	divsd	%xmm1, %xmm0
	addsd	.LC_ONE(%rip), %xmm0
	movsd	%xmm0, W_C1(%r15)

	movsd	W_TAU(%r15), %xmm0
	movsd	W_B2(%r15), %xmm1
	addsd	.LC_WEPS(%rip), %xmm1
	divsd	%xmm1, %xmm0
	addsd	.LC_ONE(%rip), %xmm0
	movsd	%xmm0, W_C2(%r15)

	movsd	W_TAU(%r15), %xmm0
	movsd	W_B3(%r15), %xmm1
	addsd	.LC_WEPS(%rip), %xmm1
	divsd	%xmm1, %xmm0
	addsd	.LC_ONE(%rip), %xmm0
	movsd	%xmm0, W_C3(%r15)

	/* Right state: ideal weights 0.1, 0.6, 0.3. */
	movsd	W_C1(%r15), %xmm0
	mulsd	.LC_D01(%rip), %xmm0
	movsd	W_C2(%r15), %xmm1
	mulsd	.LC_D06(%rip), %xmm1
	movsd	W_C3(%r15), %xmm2
	mulsd	.LC_D03(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	mulsd	W_R1(%r15), %xmm0
	mulsd	W_R2(%r15), %xmm1
	mulsd	W_R3(%r15), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, W_RRAW(%r15)

	/* Left state: ideal weights 0.3, 0.6, 0.1. */
	movsd	W_C1(%r15), %xmm0
	mulsd	.LC_D03(%rip), %xmm0
	movsd	W_C2(%r15), %xmm1
	mulsd	.LC_D06(%rip), %xmm1
	movsd	W_C3(%r15), %xmm2
	mulsd	.LC_D01(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	mulsd	W_L1(%r15), %xmm0
	mulsd	W_L2(%r15), %xmm1
	mulsd	W_L3(%r15), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	divsd	%xmm3, %xmm0

	/* l = flat*l+(1-flat)*s2 */
	movapd	%xmm11, %xmm2
	mulsd	%xmm0, %xmm2
	movsd	.LC_ONE(%rip), %xmm3
	subsd	%xmm11, %xmm3
	mulsd	112(%r10), %xmm3
	addsd	%xmm3, %xmm2

	/* r = flat*r+(1-flat)*s2 */
	movapd	%xmm11, %xmm1
	mulsd	W_RRAW(%r15), %xmm1
	movsd	.LC_ONE(%rip), %xmm3
	subsd	%xmm11, %xmm3
	mulsd	112(%r10), %xmm3
	addsd	%xmm3, %xmm1

	/* Monotonicity limiter. */
	movapd	%xmm1, %xmm3
	subsd	112(%r10), %xmm3
	movsd	112(%r10), %xmm4
	subsd	%xmm2, %xmm4
	mulsd	%xmm4, %xmm3
	pxor	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm3
	jbe	.Lweno_limiter_reset

	movsd	%xmm2, (%r8,%rsi,8)
	movsd	%xmm1, (%r9,%rsi,8)
	jmp	.Lweno_var_done

.Lweno_limiter_reset:
	movsd	112(%r10), %xmm0
	movsd	%xmm0, (%r8,%rsi,8)
	movsd	%xmm0, (%r9,%rsi,8)

.Lweno_var_done:
	incq	%rsi
	cmpq	$7, %rsi
	jne	.Lweno_var_loop

	/* Density and pressure floors in both face states. */
	movsd	0(%r8), %xmm0
	maxsd	%xmm13, %xmm0
	movsd	%xmm0, 0(%r8)
	movsd	32(%r8), %xmm0
	maxsd	%xmm14, %xmm0
	movsd	%xmm0, 32(%r8)

	movsd	0(%r9), %xmm0
	maxsd	%xmm13, %xmm0
	movsd	%xmm0, 0(%r9)
	movsd	32(%r9), %xmm0
	maxsd	%xmm14, %xmm0
	movsd	%xmm0, 32(%r9)

	incq	%rdi
	addq	$56, %rcx
	addq	$56, %r8
	addq	$56, %r9
	cmpq	L_N2(%r15), %rdi
	jne	.Lweno_cell_loop

	/* ------------------------------------------------------------------ */
	/* 3-4. Face fluxes and artificial viscosity.                        */
	/* ------------------------------------------------------------------ */

	movq	L_RIGHTP(%r15), %r8		/* L=right[f-1], index f */
	movq	L_LEFTP(%r15), %r9
	addq	$56, %r9			/* R=left[f], index f+1 */
	leaq	112(%r13), %r10			/* original q cell f-1 */
	xorl	%r11d, %r11d			/* face f */

.Lface_loop:
	/* Zero flux if min(rho_L,rho_R,p_L,p_R)<tiny. */
	movsd	0(%r8), %xmm0
	minsd	0(%r9), %xmm0
	minsd	32(%r8), %xmm0
	minsd	32(%r9), %xmm0
	ucomisd	%xmm12, %xmm0
	jb	.Lzero_flux

	/* Sound speeds and outer wave speeds. */
	movsd	40(%r8), %xmm0
	mulsd	32(%r8), %xmm0
	divsd	0(%r8), %xmm0
	sqrtsd	%xmm0, %xmm0			/* c_L */
	movsd	8(%r8), %xmm1
	movapd	%xmm1, %xmm2
	subsd	%xmm0, %xmm2			/* u_L-c_L */
	addsd	%xmm0, %xmm1			/* u_L+c_L */

	movsd	40(%r9), %xmm0
	mulsd	32(%r9), %xmm0
	divsd	0(%r9), %xmm0
	sqrtsd	%xmm0, %xmm0			/* c_R */
	movsd	8(%r9), %xmm3
	movapd	%xmm3, %xmm4
	subsd	%xmm0, %xmm4			/* u_R-c_R */
	minsd	%xmm4, %xmm2
	movsd	%xmm2, R_SL(%r15)
	addsd	%xmm0, %xmm3			/* u_R+c_R */
	maxsd	%xmm3, %xmm1
	movsd	%xmm1, R_SR(%r15)

	MAKE_UF	%r8, R_U_L, R_F_L
	MAKE_UF	%r9, R_U_R, R_F_R

	cmpq	$0, L_HYBRID(%r15)
	je	.Lnon_hybrid
	movq	(%r14,%r11,8), %rax
	orq	8(%r14,%r11,8), %rax
	je	.Lnon_hybrid

	/* Hybrid HLL flux near a marked shock. */
	movsd	R_SL(%r15), %xmm0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_flux_left		/* SL>0 */
	movsd	R_SR(%r15), %xmm0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_flux_right		/* SR<0 */
	jmp	.Lhll_flux

.Lnon_hybrid:
	movsd	R_SL(%r15), %xmm0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_flux_left		/* SL>=0 */
	movsd	R_SR(%r15), %xmm0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_flux_right		/* SR<0 */
	jmp	.Lhllc_flux

.Lzero_flux:
	pxor	%xmm0, %xmm0
	movupd	%xmm0, 0(%rbx)
	movupd	%xmm0, 16(%rbx)
	movsd	%xmm0, 32(%rbx)
	jmp	.Lface_viscosity

.Lcopy_flux_left:
	COPY_FLUX R_F_L
	jmp	.Lface_viscosity

.Lcopy_flux_right:
	COPY_FLUX R_F_R
	jmp	.Lface_viscosity

.Lhll_flux:
	/* F=(SR*F_L-SL*F_R+SR*SL*(U_R-U_L))/(SR-SL). */
	xorl	%eax, %eax
.Lhll_component_loop:
	movsd	R_SR(%r15), %xmm0
	mulsd	R_F_L(%r15,%rax), %xmm0
	movsd	R_SL(%r15), %xmm1
	mulsd	R_F_R(%r15,%rax), %xmm1
	subsd	%xmm1, %xmm0

	movsd	R_SR(%r15), %xmm1
	mulsd	R_SL(%r15), %xmm1
	movsd	R_U_R(%r15,%rax), %xmm2
	subsd	R_U_L(%r15,%rax), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	movsd	R_SR(%r15), %xmm2
	subsd	R_SL(%r15), %xmm2
	divsd	%xmm2, %xmm0
	movsd	%xmm0, (%rbx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lhll_component_loop
	jmp	.Lface_viscosity

.Lhllc_flux:
	/* Contact wave speed and star-region pressure. */
	movsd	R_SL(%r15), %xmm0
	subsd	8(%r8), %xmm0
	mulsd	0(%r8), %xmm0
	movsd	%xmm0, R_LM(%r15)		/* lm */

	movsd	R_SR(%r15), %xmm1
	subsd	8(%r9), %xmm1
	mulsd	0(%r9), %xmm1
	movsd	%xmm1, R_RM(%r15)		/* rm */

	movapd	%xmm1, %xmm2
	mulsd	8(%r9), %xmm2			/* rm*u_R */
	movsd	R_LM(%r15), %xmm3
	mulsd	8(%r8), %xmm3			/* lm*u_L */
	subsd	%xmm3, %xmm2
	addsd	32(%r8), %xmm2
	subsd	32(%r9), %xmm2
	subsd	R_LM(%r15), %xmm1		/* rm-lm */
	divsd	%xmm1, %xmm2
	movsd	%xmm2, R_QS(%r15)

	movapd	%xmm2, %xmm0
	subsd	8(%r8), %xmm0
	mulsd	R_LM(%r15), %xmm0
	addsd	32(%r8), %xmm0
	movsd	%xmm0, R_PS(%r15)

	/* Select the appropriate upwind star region. */
	movsd	R_QS(%r15), %xmm0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lhllc_use_left

	movq	%r9, %rdx			/* primitive state K=R */
	leaq	R_U_R(%r15), %rsi
	leaq	R_F_R(%r15), %rdi
	movsd	R_SR(%r15), %xmm0
	movsd	%xmm0, R_S(%r15)
	jmp	.Lhllc_selected

.Lhllc_use_left:
	movq	%r8, %rdx			/* primitive state K=L */
	leaq	R_U_L(%r15), %rsi
	leaq	R_F_L(%r15), %rdi
	movsd	R_SL(%r15), %xmm0
	movsd	%xmm0, R_S(%r15)

.Lhllc_selected:
	movsd	R_S(%r15), %xmm0
	subsd	8(%rdx), %xmm0
	movsd	%xmm0, R_NK(%r15)		/* nk=S-u_K */

	movsd	R_S(%r15), %xmm1
	subsd	R_QS(%r15), %xmm1
	movsd	%xmm1, R_DK(%r15)		/* dk=S-qs */

	/* xmm2 = nk/dk. */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	/* Us[0] = rho_K*nk/dk. */
	movsd	0(%rdx), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, R_US+0(%r15)

	/* Us[1] = Us[0]*qs. */
	mulsd	R_QS(%r15), %xmm3
	movsd	%xmm3, R_US+8(%r15)

	/* Tangential momentum components. */
	movsd	16(%rsi), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, R_US+16(%r15)
	movsd	24(%rsi), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, R_US+24(%r15)

	/* Us[4]=(U_K[4]*nk+ps*qs-p_K*u_K)/dk. */
	movsd	32(%rsi), %xmm3
	mulsd	R_NK(%r15), %xmm3
	movsd	R_PS(%r15), %xmm4
	mulsd	R_QS(%r15), %xmm4
	addsd	%xmm4, %xmm3
	movsd	32(%rdx), %xmm4
	mulsd	8(%rdx), %xmm4
	subsd	%xmm4, %xmm3
	divsd	R_DK(%r15), %xmm3
	movsd	%xmm3, R_US+32(%r15)

	/* F=F_K+S*(Us-U_K). */
	xorl	%eax, %eax
.Lhllc_component_loop:
	movsd	(%rdi,%rax), %xmm0
	movsd	R_US(%r15,%rax), %xmm1
	subsd	(%rsi,%rax), %xmm1
	mulsd	R_S(%r15), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rbx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lhllc_component_loop
	jmp	.Lface_viscosity

.Lface_viscosity:
	/* Skip artificial viscosity when cvisc == 0. */
	pxor	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm15
	je	.Lface_next

	/* nu=cvisc*max(u_A-u_B,0). */
	movsd	8(%r10), %xmm0
	subsd	64(%r10), %xmm0
	pxor	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, R_NU(%r15)

	/* Conserved states C_A and C_B from the original primitive arrays. */
	MAKE_UF	%r10, R_CA, R_TMP_FA
	leaq	56(%r10), %rdx
	MAKE_UF	%rdx, R_CB, R_TMP_FB

	/* F += nu*(C_A-C_B). */
	xorl	%eax, %eax
.Lvisc_component_loop:
	movsd	R_CA(%r15,%rax), %xmm0
	subsd	R_CB(%r15,%rax), %xmm0
	mulsd	R_NU(%r15), %xmm0
	addsd	(%rbx,%rax), %xmm0
	movsd	%xmm0, (%rbx,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lvisc_component_loop

.Lface_next:
	addq	$40, %rbx
	addq	$56, %r8
	addq	$56, %r9
	addq	$56, %r10
	incq	%r11
	cmpq	%r12, %r11
	jbe	.Lface_loop

	/* Restore the callee-saved registers and the dynamic stack frame. */
	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	ni_faceflux, .-ni_faceflux
	.section	.note.GNU-stack,"",@progbits
