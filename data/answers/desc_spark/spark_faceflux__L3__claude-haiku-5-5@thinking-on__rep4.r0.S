/*
 * spark_faceflux - x86-64 System V, GNU as (AT&T syntax)
 *
 * Per face f (0..n) it recomputes the flattening coefficient and the WENO-Z
 * reconstruction of cells f-1 and f on the fly (no O(n) scratch), then runs
 * the Riemann solver (HLL-type / HLLC-type, or hybrid with shock flags) and
 * adds the artificial viscosity contribution.
 *
 * Register use (callee-saved, preserved):
 *   rbx = f (current face)       r12 = n
 *   r13 = q + 224 (cell 0)       r14 = flux pointer for face f
 *   r15 = shock + 8 (cell 0)
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

	/* ---- frame layout (rsp-relative) ---- */
	.equ	F_TINY,   0
	.equ	F_SDENS,  8
	.equ	F_SPRES, 16
	.equ	F_CVISC, 24
	.equ	F_HYB,   32
	.equ	F_T,     40
	.equ	F_CMIN,  48
	.equ	F_COEF,  56
	.equ	F_RW,    64
	.equ	F_QS,    72
	.equ	F_PS,    80
	.equ	F_SL,    88
	.equ	F_SR,    96
	.equ	F_CL,   104
	.equ	F_CR,   112
	.equ	F_EL,   120
	.equ	F_ER,   128
	.equ	F_SLU,  136
	.equ	F_SRU,  144
	.equ	F_DEN,  152
	.equ	F_SRSL, 160
	.equ	F_BUF,  192	/* 2 cells x (7 R + 7 L) doubles = 224 bytes */
	.equ	F_STA,  416	/* left state  (7 doubles) */
	.equ	F_STB,  480	/* right state (7 doubles) */
	.equ	F_UL,   544	/* conserved left  (5) */
	.equ	F_UR,   584	/* conserved right (5) */
	.equ	F_FL,   624	/* physical flux left  (5) */
	.equ	F_FR,   664	/* physical flux right (5) */
	.equ	F_FO,   704	/* face flux (5) */
	.equ	FRAME,  776

	/* ---- macros ---- */

	/* Zero flux test: fail (jump) if 0 < x < tiny */
	.macro CHKT src
	movsd	\src(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	1f
	movsd	F_TINY(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	1f
	jmp	.Lzero_flux
1:
	.endm

	/* Copy 5 doubles from src to dst */
	.macro CPY src, dst
	.irp o, 0, 8, 16, 24, 32
	movsd	\src+\o(%rsp), %xmm0
	movsd	%xmm0, \dst+\o(%rsp)
	.endr
	.endm

	/* Sound speed, conserved vector, physical flux of one side.
	 * s = state base, uo = U base, fo = F base, co = c slot, eo = E slot */
	.macro SIDE s, uo, fo, co, eo
	movsd	\s+40(%rsp), %xmm0		/* gamma */
	mulsd	\s+32(%rsp), %xmm0		/* gamma*p */
	divsd	\s+0(%rsp), %xmm0		/* /rho */
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, \co(%rsp)
	movsd	\s+8(%rsp), %xmm1		/* u */
	movsd	\s+16(%rsp), %xmm2		/* v */
	movsd	\s+24(%rsp), %xmm3		/* w */
	movsd	\s+0(%rsp), %xmm6		/* rho */
	movapd	%xmm1, %xmm4
	mulsd	%xmm1, %xmm4
	movapd	%xmm2, %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	movapd	%xmm3, %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4			/* u^2+v^2+w^2 */
	mulsd	%xmm6, %xmm4			/* rho*(...) */
	mulsd	HALF(%rip), %xmm4		/* *0.5 */
	addsd	\s+48(%rsp), %xmm4		/* + e */
	movsd	%xmm4, \eo(%rsp)		/* E */
	movsd	%xmm6, \uo+0(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, \uo+8(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, \uo+16(%rsp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, \uo+24(%rsp)
	movsd	%xmm4, \uo+32(%rsp)
	/* physical flux */
	movsd	\s+32(%rsp), %xmm5		/* p */
	movsd	\uo+8(%rsp), %xmm7		/* rho u */
	movsd	%xmm7, \fo+0(%rsp)
	mulsd	%xmm1, %xmm7			/* rho u^2 */
	addsd	%xmm5, %xmm7
	movsd	%xmm7, \fo+8(%rsp)
	movsd	\uo+8(%rsp), %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, \fo+16(%rsp)
	movsd	\uo+8(%rsp), %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, \fo+24(%rsp)
	movsd	\uo+32(%rsp), %xmm7		/* E */
	addsd	%xmm5, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, \fo+32(%rsp)
	.endm

	/* Star-state flux:  FO = F_K + S*(star_K - U_K) */
	.macro STARF s, uu, ff, ee, ss
	movsd	\ss(%rsp), %xmm0		/* S */
	movsd	F_QS(%rsp), %xmm1		/* qs */
	movsd	\s+8(%rsp), %xmm2		/* u */
	movapd	%xmm0, %xmm3
	subsd	%xmm2, %xmm3			/* S-u */
	movapd	%xmm0, %xmm4
	subsd	%xmm1, %xmm4			/* S-qs */
	divsd	%xmm4, %xmm3			/* r */
	movsd	F_PS(%rsp), %xmm5
	mulsd	%xmm1, %xmm5			/* ps*qs */
	movsd	\s+32(%rsp), %xmm6
	mulsd	%xmm2, %xmm6			/* p*u */
	subsd	%xmm6, %xmm5
	divsd	%xmm4, %xmm5			/* (ps qs - p u)/(S-qs) */
	movsd	\ee(%rsp), %xmm6
	mulsd	%xmm3, %xmm6			/* E r */
	addsd	%xmm5, %xmm6			/* star4 */
	movsd	\s+0(%rsp), %xmm7
	mulsd	%xmm3, %xmm7			/* star0 = rho r */
	movapd	%xmm7, %xmm8
	mulsd	%xmm1, %xmm8			/* star1 = rho r qs */
	movapd	%xmm7, %xmm9
	mulsd	\s+16(%rsp), %xmm9		/* star2 = rho r v */
	movapd	%xmm7, %xmm10
	mulsd	\s+24(%rsp), %xmm10		/* star3 = rho r w */

	movapd	%xmm7, %xmm11
	subsd	\uu+0(%rsp), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	\ff+0(%rsp), %xmm11
	movsd	%xmm11, F_FO+0(%rsp)

	movapd	%xmm8, %xmm11
	subsd	\uu+8(%rsp), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	\ff+8(%rsp), %xmm11
	movsd	%xmm11, F_FO+8(%rsp)

	movapd	%xmm9, %xmm11
	subsd	\uu+16(%rsp), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	\ff+16(%rsp), %xmm11
	movsd	%xmm11, F_FO+16(%rsp)

	movapd	%xmm10, %xmm11
	subsd	\uu+24(%rsp), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	\ff+24(%rsp), %xmm11
	movsd	%xmm11, F_FO+24(%rsp)

	movapd	%xmm6, %xmm11
	subsd	\uu+32(%rsp), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	\ff+32(%rsp), %xmm11
	movsd	%xmm11, F_FO+32(%rsp)
	.endm

	/* ---- constants ---- */
	.section .rodata
	.p2align 3
ONE:	.double 1.0
HALF:	.double 0.5
C1E99:	.double 1e-99
C1E36:	.double 1e-36
C085:	.double 0.85
C075:	.double 0.75
D1:	.double 0.09999999999999997779553950749686919152736663818359375	/* 0.85-0.75 exactly */
C1312:	.double 1.0833333333333333	/* 13/12 */
C025:	.double 0.25
C01:	.double 0.1
C03:	.double 0.3
C06:	.double 0.6
C5:	.double 5.0
C6:	.double 6.0
C7:	.double 7.0
C11:	.double 11.0

	.text
spark_faceflux:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$FRAME, %rsp

	mov	%rdi, %r12			/* n */
	lea	224(%rsi), %r13			/* cell 0 of q */
	lea	8(%rdx), %r15			/* cell 0 of shock */
	mov	%r8, %r14			/* flux */
	mov	%rcx, F_HYB(%rsp)
	movsd	%xmm0, F_TINY(%rsp)
	movsd	%xmm1, F_SDENS(%rsp)
	movsd	%xmm2, F_SPRES(%rsp)
	movsd	%xmm3, F_CVISC(%rsp)
	xor	%ebx, %ebx

.Lface:
	cmp	%r12, %rbx
	jg	.Ldone

	/* ---- steps 1+2 for cells A=f-1 (t=0) and B=f (t=1) ---- */
	movq	$0, F_T(%rsp)
.Lt_loop:
	lea	-1(%rbx), %rax
	add	F_T(%rsp), %rax
	imul	$56, %rax, %rax
	lea	(%r13,%rax), %r11		/* r11 = base of cell c */

	/* flattening coefficient of cell c -> F_COEF */
	movsd	ONE(%rip), %xmm0
	movsd	%xmm0, F_CMIN(%rsp)
	lea	-56(%r11), %r9			/* j = c-1 */
	mov	$3, %r10d
.Lcoef_loop:
	movsd	88(%r9), %xmm2			/* p_{j+1} */
	subsd	-24(%r9), %xmm2			/* - p_{j-1} */
	movq	%xmm2, %rax
	btr	$63, %rax
	movq	%rax, %xmm2			/* d */
	movsd	144(%r9), %xmm3			/* p_{j+2} */
	subsd	-80(%r9), %xmm3			/* - p_{j-2} */
	movq	%xmm3, %rax
	btr	$63, %rax
	movq	%rax, %xmm3
	maxsd	C1E99(%rip), %xmm3		/* denom */
	movapd	%xmm2, %xmm4			/* d */
	divsd	%xmm3, %xmm2			/* beta */
	movsd	40(%r9), %xmm5			/* gamma_j */
	mulsd	32(%r9), %xmm5			/* gamma_j p_j */
	divsd	%xmm5, %xmm4			/* z */
	movsd	64(%r9), %xmm6			/* u_{j+1} */
	ucomisd	-48(%r9), %xmm6			/* vs u_{j-1} */
	jae	.Lcoef_next
	movsd	C085(%rip), %xmm7
	subsd	%xmm2, %xmm7
	divsd	D1(%rip), %xmm7
	xorpd	%xmm8, %xmm8
	maxsd	%xmm8, %xmm7
	minsd	ONE(%rip), %xmm7		/* a1 clamped 0..1 */
	movsd	C075(%rip), %xmm9
	subsd	%xmm4, %xmm9
	addsd	%xmm9, %xmm9			/* /0.5 */
	minsd	ONE(%rip), %xmm9		/* a2 capped at 1 */
	maxsd	%xmm9, %xmm7			/* val */
	movsd	F_CMIN(%rsp), %xmm10
	minsd	%xmm7, %xmm10
	movsd	%xmm10, F_CMIN(%rsp)
.Lcoef_next:
	add	$56, %r9
	dec	%r10
	jnz	.Lcoef_loop

	movsd	F_CMIN(%rsp), %xmm0
	movsd	%xmm0, F_COEF(%rsp)

	/* reconstruction of cell c: R -> buf[t][0..6], L -> buf[t][7..13] */
	mov	F_T(%rsp), %rax
	imul	$112, %rax, %r8
	lea	F_BUF(%rsp,%r8,1), %r8
	lea	-112(%r11), %r9			/* s0 base (cell c-2), var 0 */
	xor	%r10d, %r10d
.Lrec_loop:
	movsd	0(%r9), %xmm0			/* s0 */
	movsd	56(%r9), %xmm1			/* s1 */
	movsd	112(%r9), %xmm2			/* s2 */
	movsd	168(%r9), %xmm3			/* s3 */
	movsd	224(%r9), %xmm4			/* s4 */

	/* b1 -> xmm5 */
	movapd	%xmm1, %xmm6
	addsd	%xmm1, %xmm6			/* 2s1 */
	movapd	%xmm0, %xmm5
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5			/* a */
	movapd	%xmm6, %xmm7
	addsd	%xmm6, %xmm7			/* 4s1 */
	movapd	%xmm0, %xmm8
	subsd	%xmm7, %xmm8			/* s0-4s1 */
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7			/* 3s2 */
	addsd	%xmm8, %xmm7			/* bb */
	mulsd	%xmm5, %xmm5
	mulsd	C1312(%rip), %xmm5
	mulsd	%xmm7, %xmm7
	mulsd	C025(%rip), %xmm7
	addsd	%xmm7, %xmm5			/* b1 */

	/* b2 -> xmm8 */
	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6			/* 2s2 */
	movapd	%xmm1, %xmm8
	subsd	%xmm6, %xmm8
	addsd	%xmm3, %xmm8			/* g */
	mulsd	%xmm8, %xmm8
	mulsd	C1312(%rip), %xmm8
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7			/* h */
	mulsd	%xmm7, %xmm7
	mulsd	C025(%rip), %xmm7
	addsd	%xmm7, %xmm8			/* b2 */

	/* b3 -> xmm9 */
	movapd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6			/* 2s3 */
	movapd	%xmm2, %xmm9
	subsd	%xmm6, %xmm9
	addsd	%xmm4, %xmm9			/* k */
	mulsd	%xmm9, %xmm9
	mulsd	C1312(%rip), %xmm9
	movapd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6			/* 4s3 */
	movapd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10			/* 3s2 */
	subsd	%xmm6, %xmm10
	addsd	%xmm4, %xmm10			/* m */
	mulsd	%xmm10, %xmm10
	mulsd	C025(%rip), %xmm10
	addsd	%xmm10, %xmm9			/* b3 */

	/* tau = |b1-b3| -> xmm10 */
	movapd	%xmm5, %xmm10
	subsd	%xmm9, %xmm10
	movq	%xmm10, %rax
	btr	$63, %rax
	movq	%rax, %xmm10

	/* c1,c2,c3 -> xmm12,xmm13,xmm14 */
	movapd	%xmm5, %xmm11
	addsd	C1E36(%rip), %xmm11
	movapd	%xmm10, %xmm12
	divsd	%xmm11, %xmm12
	addsd	ONE(%rip), %xmm12
	movapd	%xmm8, %xmm11
	addsd	C1E36(%rip), %xmm11
	movapd	%xmm10, %xmm13
	divsd	%xmm11, %xmm13
	addsd	ONE(%rip), %xmm13
	movapd	%xmm9, %xmm11
	addsd	C1E36(%rip), %xmm11
	movapd	%xmm10, %xmm14
	divsd	%xmm11, %xmm14
	addsd	ONE(%rip), %xmm14

	/* right-face value -> xmm5 */
	movapd	%xmm12, %xmm5
	mulsd	C01(%rip), %xmm5
	movapd	%xmm13, %xmm6
	mulsd	C06(%rip), %xmm6
	movapd	%xmm14, %xmm7
	mulsd	C03(%rip), %xmm7
	movapd	%xmm5, %xmm15
	addsd	%xmm6, %xmm15
	addsd	%xmm7, %xmm15			/* weight sum */
	movapd	%xmm0, %xmm8
	addsd	%xmm0, %xmm8			/* 2s0 */
	movapd	%xmm1, %xmm9
	mulsd	C7(%rip), %xmm9
	subsd	%xmm9, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	C11(%rip), %xmm9
	addsd	%xmm9, %xmm8
	divsd	C6(%rip), %xmm8			/* r0 */
	movapd	%xmm2, %xmm9
	mulsd	C5(%rip), %xmm9
	subsd	%xmm1, %xmm9
	movapd	%xmm3, %xmm10
	addsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	divsd	C6(%rip), %xmm9			/* r1 */
	movapd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10
	movapd	%xmm3, %xmm11
	mulsd	C5(%rip), %xmm11
	addsd	%xmm11, %xmm10
	subsd	%xmm4, %xmm10
	divsd	C6(%rip), %xmm10		/* r2 */
	mulsd	%xmm8, %xmm5
	mulsd	%xmm9, %xmm6
	mulsd	%xmm10, %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	divsd	%xmm15, %xmm5			/* Rw */
	movsd	%xmm5, F_RW(%rsp)

	/* left-face value -> xmm5 */
	movapd	%xmm12, %xmm5
	mulsd	C03(%rip), %xmm5
	movapd	%xmm13, %xmm6
	mulsd	C06(%rip), %xmm6
	movapd	%xmm14, %xmm7
	mulsd	C01(%rip), %xmm7
	movapd	%xmm5, %xmm15
	addsd	%xmm6, %xmm15
	addsd	%xmm7, %xmm15			/* weight sum */
	movapd	%xmm1, %xmm8
	mulsd	C5(%rip), %xmm8
	subsd	%xmm0, %xmm8
	movapd	%xmm2, %xmm9
	addsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm8
	divsd	C6(%rip), %xmm8			/* l0 */
	movapd	%xmm1, %xmm9
	addsd	%xmm1, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	C5(%rip), %xmm10
	addsd	%xmm10, %xmm9
	subsd	%xmm3, %xmm9
	divsd	C6(%rip), %xmm9			/* l1 */
	movapd	%xmm2, %xmm10
	mulsd	C11(%rip), %xmm10
	movapd	%xmm3, %xmm11
	mulsd	C7(%rip), %xmm11
	subsd	%xmm11, %xmm10
	movapd	%xmm4, %xmm11
	addsd	%xmm4, %xmm11
	addsd	%xmm11, %xmm10
	divsd	C6(%rip), %xmm10		/* l2 */
	mulsd	%xmm8, %xmm5
	mulsd	%xmm9, %xmm6
	mulsd	%xmm10, %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	divsd	%xmm15, %xmm5			/* Lw */

	/* mix with cell value: coef*w + (1-coef)*s2 */
	movsd	F_COEF(%rsp), %xmm6
	movsd	ONE(%rip), %xmm7
	subsd	%xmm6, %xmm7
	mulsd	%xmm2, %xmm7			/* (1-coef) s2 */
	movsd	F_RW(%rsp), %xmm8
	mulsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8			/* R */
	mulsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5			/* L */

	/* monotonicity: if (R-s2)*(s2-L) <= 0 then both = s2 */
	movapd	%xmm8, %xmm9
	subsd	%xmm2, %xmm9
	movapd	%xmm2, %xmm10
	subsd	%xmm5, %xmm10
	mulsd	%xmm10, %xmm9
	xorpd	%xmm10, %xmm10
	ucomisd	%xmm10, %xmm9
	ja	.Lrec_keep
	movapd	%xmm2, %xmm8
	movapd	%xmm2, %xmm5
.Lrec_keep:
	movsd	%xmm8, (%r8,%r10,8)
	movsd	%xmm5, 56(%r8,%r10,8)

	add	$8, %r9
	inc	%r10
	cmp	$7, %r10
	jne	.Lrec_loop

	incq	F_T(%rsp)
	cmpq	$2, F_T(%rsp)
	jne	.Lt_loop

	/* ---- build face states: left = buf0 R (floored), right = buf1 L (floored) ---- */
	xor	%eax, %eax
.Lcpy1:
	movsd	F_BUF(%rsp,%rax,8), %xmm0
	movsd	%xmm0, F_STA(%rsp,%rax,8)
	inc	%rax
	cmp	$7, %rax
	jne	.Lcpy1
	xor	%eax, %eax
.Lcpy2:
	movsd	F_BUF+168(%rsp,%rax,8), %xmm0
	movsd	%xmm0, F_STB(%rsp,%rax,8)
	inc	%rax
	cmp	$7, %rax
	jne	.Lcpy2

	movsd	F_SDENS(%rsp), %xmm0
	maxsd	F_STA+0(%rsp), %xmm0
	movsd	%xmm0, F_STA+0(%rsp)
	movsd	F_SPRES(%rsp), %xmm0
	maxsd	F_STA+32(%rsp), %xmm0
	movsd	%xmm0, F_STA+32(%rsp)
	movsd	F_SDENS(%rsp), %xmm0
	maxsd	F_STB+0(%rsp), %xmm0
	movsd	%xmm0, F_STB+0(%rsp)
	movsd	F_SPRES(%rsp), %xmm0
	maxsd	F_STB+32(%rsp), %xmm0
	movsd	%xmm0, F_STB+32(%rsp)

	/* ---- step 3: Riemann solver ---- */
	CHKT	F_STA+0
	CHKT	F_STA+32
	CHKT	F_STB+0
	CHKT	F_STB+32

	SIDE	F_STA, F_UL, F_FL, F_CL, F_EL
	SIDE	F_STB, F_UR, F_FR, F_CR, F_ER

	/* SL, SR */
	movsd	F_STA+8(%rsp), %xmm0
	subsd	F_CL(%rsp), %xmm0
	movsd	F_STB+8(%rsp), %xmm1
	subsd	F_CR(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, F_SL(%rsp)
	movsd	F_STA+8(%rsp), %xmm0
	addsd	F_CL(%rsp), %xmm0
	movsd	F_STB+8(%rsp), %xmm1
	addsd	F_CR(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, F_SR(%rsp)
	movsd	F_SL(%rsp), %xmm0
	subsd	F_STA+8(%rsp), %xmm0
	movsd	%xmm0, F_SLU(%rsp)
	movsd	F_SR(%rsp), %xmm0
	subsd	F_STB+8(%rsp), %xmm0
	movsd	%xmm0, F_SRU(%rsp)

	/* hybrid selection: hybrid != 0 and shock flag of cell f-1 or f */
	mov	F_HYB(%rsp), %rax
	test	%rax, %rax
	jz	.Lnonhyb
	mov	-8(%r15,%rbx,8), %rax		/* shock of cell f-1 */
	test	%rax, %rax
	jnz	.Lhyb
	mov	(%r15,%rbx,8), %rax		/* shock of cell f */
	test	%rax, %rax
	jnz	.Lhyb
	jmp	.Lnonhyb

.Lhyb:
	xorpd	%xmm1, %xmm1
	movsd	F_SL(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jbe	.Lhyb_c2
	CPY	F_FL, F_FO
	jmp	.Lvisc
.Lhyb_c2:
	movsd	F_SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lhyb_mix
	CPY	F_FR, F_FO
	jmp	.Lvisc
.Lhyb_mix:
	movsd	F_SR(%rsp), %xmm0
	subsd	F_SL(%rsp), %xmm0
	movsd	%xmm0, F_DEN(%rsp)
	movsd	F_SR(%rsp), %xmm0
	mulsd	F_SL(%rsp), %xmm0
	movsd	%xmm0, F_SRSL(%rsp)
	.irp o, 0, 8, 16, 24, 32
	movsd	F_SR(%rsp), %xmm0
	mulsd	F_FL+\o(%rsp), %xmm0		/* SR*FL */
	movsd	F_SL(%rsp), %xmm1
	mulsd	F_FR+\o(%rsp), %xmm1		/* SL*FR */
	subsd	%xmm1, %xmm0
	movsd	F_UR+\o(%rsp), %xmm2
	subsd	F_UL+\o(%rsp), %xmm2
	mulsd	F_SRSL(%rsp), %xmm2
	addsd	%xmm2, %xmm0
	divsd	F_DEN(%rsp), %xmm0
	movsd	%xmm0, F_FO+\o(%rsp)
	.endr
	jmp	.Lvisc

.Lnonhyb:
	xorpd	%xmm1, %xmm1
	movsd	F_SL(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lnh_FL				/* SL >= 0 */

	/* num = rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR */
	movsd	F_STB+0(%rsp), %xmm0
	mulsd	F_STB+8(%rsp), %xmm0
	mulsd	F_SRU(%rsp), %xmm0
	movsd	F_STA+0(%rsp), %xmm1
	mulsd	F_STA+8(%rsp), %xmm1
	mulsd	F_SLU(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	addsd	F_STA+32(%rsp), %xmm0
	subsd	F_STB+32(%rsp), %xmm0
	/* den = rhoR (SR-uR) - rhoL (SL-uL) */
	movsd	F_STB+0(%rsp), %xmm2
	mulsd	F_SRU(%rsp), %xmm2
	movsd	F_STA+0(%rsp), %xmm3
	mulsd	F_SLU(%rsp), %xmm3
	subsd	%xmm3, %xmm2
	divsd	%xmm2, %xmm0			/* qs */
	movsd	%xmm0, F_QS(%rsp)
	/* ps = rhoL (SL-uL)(qs-uL) + pL */
	movsd	F_STA+0(%rsp), %xmm4
	mulsd	F_SLU(%rsp), %xmm4
	movapd	%xmm0, %xmm5
	subsd	F_STA+8(%rsp), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	F_STA+32(%rsp), %xmm4
	movsd	%xmm4, F_PS(%rsp)

	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lnh_qsneg
	STARF	F_STA, F_UL, F_FL, F_EL, F_SL
	jmp	.Lvisc
.Lnh_qsneg:
	movsd	F_SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lnh_FR				/* SR < 0 */
	STARF	F_STB, F_UR, F_FR, F_ER, F_SR
	jmp	.Lvisc
.Lnh_FR:
	CPY	F_FR, F_FO
	jmp	.Lvisc
.Lnh_FL:
	CPY	F_FL, F_FO
	jmp	.Lvisc

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	.irp o, 0, 8, 16, 24, 32
	movsd	%xmm0, F_FO+\o(%rsp)
	.endr
	/* fall through */

	/* ---- step 4: viscosity, added to every face ---- */
.Lvisc:
	imul	$56, %rbx, %rax
	lea	(%r13,%rax), %r11		/* cell B = f */
	movsd	8(%r11), %xmm0			/* uB */
	movsd	-48(%r11), %xmm1		/* uA */
	subsd	%xmm0, %xmm1			/* uA - uB */
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm1
	mulsd	F_CVISC(%rsp), %xmm1		/* nu */

	/* density */
	movsd	-56(%r11), %xmm2
	subsd	0(%r11), %xmm2
	movapd	%xmm1, %xmm3
	mulsd	%xmm2, %xmm3
	addsd	F_FO+0(%rsp), %xmm3
	movsd	%xmm3, 0(%r14)

	/* x-momentum */
	movsd	-56(%r11), %xmm2
	mulsd	-48(%r11), %xmm2
	movsd	0(%r11), %xmm4
	mulsd	8(%r11), %xmm4
	subsd	%xmm4, %xmm2
	movapd	%xmm1, %xmm3
	mulsd	%xmm2, %xmm3
	addsd	F_FO+8(%rsp), %xmm3
	movsd	%xmm3, 8(%r14)

	/* y-momentum */
	movsd	-56(%r11), %xmm2
	mulsd	-40(%r11), %xmm2
	movsd	0(%r11), %xmm4
	mulsd	16(%r11), %xmm4
	subsd	%xmm4, %xmm2
	movapd	%xmm1, %xmm3
	mulsd	%xmm2, %xmm3
	addsd	F_FO+16(%rsp), %xmm3
	movsd	%xmm3, 16(%r14)

	/* z-momentum */
	movsd	-56(%r11), %xmm2
	mulsd	-32(%r11), %xmm2
	movsd	0(%r11), %xmm4
	mulsd	24(%r11), %xmm4
	subsd	%xmm4, %xmm2
	movapd	%xmm1, %xmm3
	mulsd	%xmm2, %xmm3
	addsd	F_FO+24(%rsp), %xmm3
	movsd	%xmm3, 24(%r14)

	/* energy: rho*(u^2+v^2+w^2)/2 + e */
	movsd	-48(%r11), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	-40(%r11), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	-32(%r11), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	HALF(%rip), %xmm2
	mulsd	-56(%r11), %xmm2
	addsd	-8(%r11), %xmm2
	movsd	8(%r11), %xmm4
	mulsd	%xmm4, %xmm4
	movsd	16(%r11), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4
	movsd	24(%r11), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4
	mulsd	HALF(%rip), %xmm4
	mulsd	0(%r11), %xmm4
	addsd	48(%r11), %xmm4
	subsd	%xmm4, %xmm2
	movapd	%xmm1, %xmm3
	mulsd	%xmm2, %xmm3
	addsd	F_FO+32(%rsp), %xmm3
	movsd	%xmm3, 32(%r14)

.Lnext:
	add	$40, %r14
	inc	%rbx
	jmp	.Lface

.Ldone:
	add	$FRAME, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	spark_faceflux, .-spark_faceflux

	.section .note.GNU-stack,"",@progbits
