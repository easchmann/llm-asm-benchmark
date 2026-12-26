/* spark_riemann: HLLC / HLLE Riemann solver, x86-64 (AVX), System V ABI
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 */

	.section .rodata
	.align 8
.LC_half:
	.double 0.5

	.text
	.globl spark_riemann
	.type spark_riemann, @function

/* ---- stack layout (relative to %rbp) ----------------------------------
 * per-side block of 160 bytes:
 *    +0   rho   +8   u    +16  v    +24  w    +32  p    +40 gamma +48 re
 *    +56  c     +64  E    +72..+104 U[5]      +112..+144 F[5]
 * L block at LB = -336, R block at RB = -176
 * scalars: tiny -8, SL -344, SR -352, qs -360, ps -368, Fout -408..-376
 */
	.set LB,      -336
	.set RB,      -176
	.set O_RHO,     0
	.set O_U,       8
	.set O_V,      16
	.set O_W,      24
	.set O_P,      32
	.set O_G,      40
	.set O_RE,     48
	.set O_C,      56
	.set O_E,      64
	.set O_U0,     72
	.set O_F0,    112
	.set TINYo,    -8
	.set SLo,    -344
	.set SRo,    -352
	.set QSo,    -360
	.set PSo,    -368
	.set FOUT,   -408

/* check one value: if (x > 0 && x < tiny) -> zero flux
 * expects xmm6 = 0.0, xmm7 = tiny
 */
.macro CHKTINY off
	vmovsd	\off(%rbp), %xmm0
	vcomisd	%xmm6, %xmm0		/* x ? 0 */
	jbe	1f
	vcomisd	%xmm7, %xmm0		/* x ? tiny */
	jb	.Lzeroflux
1:
.endm

/* build E, U[5], F[5] for the side whose block base is \b */
.macro MKSTATE b
	vmovsd	\b+O_RHO(%rbp), %xmm0
	vmovsd	\b+O_U(%rbp), %xmm1
	vmovsd	\b+O_V(%rbp), %xmm2
	vmovsd	\b+O_W(%rbp), %xmm3
	vmovsd	\b+O_P(%rbp), %xmm4
	vmovsd	\b+O_RE(%rbp), %xmm5
	/* E = 0.5*rho*(u*u+v*v+w*w) + re */
	vmovsd	.LC_half(%rip), %xmm8
	vmulsd	%xmm0, %xmm8, %xmm8
	vmulsd	%xmm1, %xmm1, %xmm9
	vmulsd	%xmm2, %xmm2, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	%xmm3, %xmm3, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm5, %xmm8, %xmm8
	vmovsd	%xmm8, \b+O_E(%rbp)
	/* U */
	vmovsd	%xmm0, \b+O_U0+0(%rbp)
	vmulsd	%xmm1, %xmm0, %xmm10		/* rho*u */
	vmovsd	%xmm10, \b+O_U0+8(%rbp)
	vmulsd	%xmm2, %xmm0, %xmm11
	vmovsd	%xmm11, \b+O_U0+16(%rbp)
	vmulsd	%xmm3, %xmm0, %xmm11
	vmovsd	%xmm11, \b+O_U0+24(%rbp)
	vmovsd	%xmm8, \b+O_U0+32(%rbp)
	/* F */
	vmovsd	%xmm10, \b+O_F0+0(%rbp)
	vmulsd	%xmm1, %xmm10, %xmm13		/* rho*u*u */
	vaddsd	%xmm4, %xmm13, %xmm13
	vmovsd	%xmm13, \b+O_F0+8(%rbp)
	vmulsd	%xmm2, %xmm10, %xmm13
	vmovsd	%xmm13, \b+O_F0+16(%rbp)
	vmulsd	%xmm3, %xmm10, %xmm13
	vmovsd	%xmm13, \b+O_F0+24(%rbp)
	vaddsd	%xmm4, %xmm8, %xmm13		/* E+p */
	vmulsd	%xmm1, %xmm13, %xmm13
	vmovsd	%xmm13, \b+O_F0+32(%rbp)
.endm

spark_riemann:
	push	%rbp
	mov	%rsp, %rbp
	sub	$448, %rsp
	vmovsd	%xmm0, TINYo(%rbp)
	xor	%eax, %eax			/* f = 0 */

.Lface:
	cmp	%rdi, %rax
	jg	.Ldone

	/* source pointers: L = qp + 56*f, R = qm + 56*(f+1) */
	mov	%rax, %r10
	imul	$56, %r10, %r10
	lea	(%rdx,%r10), %r11
	lea	56(%rsi,%r10), %r10

	/* copy the two 7-double states into the stack blocks */
	vmovupd	(%r11), %ymm0
	vmovupd	%ymm0, LB+0(%rbp)
	vmovupd	32(%r11), %xmm0
	vmovupd	%xmm0, LB+32(%rbp)
	vmovsd	48(%r11), %xmm0
	vmovsd	%xmm0, LB+48(%rbp)

	vmovupd	(%r10), %ymm0
	vmovupd	%ymm0, RB+0(%rbp)
	vmovupd	32(%r10), %xmm0
	vmovupd	%xmm0, RB+32(%rbp)
	vmovsd	48(%r10), %xmm0
	vmovsd	%xmm0, RB+48(%rbp)

	/* --- tiny test --- */
	vxorpd	%xmm6, %xmm6, %xmm6
	vmovsd	TINYo(%rbp), %xmm7
	CHKTINY	LB+O_RHO
	CHKTINY	LB+O_P
	CHKTINY	RB+O_RHO
	CHKTINY	RB+O_P

	/* --- sound speeds --- */
	vmovsd	LB+O_G(%rbp), %xmm0
	vmulsd	LB+O_P(%rbp), %xmm0, %xmm0
	vdivsd	LB+O_RHO(%rbp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, LB+O_C(%rbp)

	vmovsd	RB+O_G(%rbp), %xmm0
	vmulsd	RB+O_P(%rbp), %xmm0, %xmm0
	vdivsd	RB+O_RHO(%rbp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, RB+O_C(%rbp)

	/* SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR) */
	vmovsd	LB+O_U(%rbp), %xmm0
	vsubsd	LB+O_C(%rbp), %xmm0, %xmm0
	vmovsd	RB+O_U(%rbp), %xmm1
	vsubsd	RB+O_C(%rbp), %xmm1, %xmm1
	vminsd	%xmm1, %xmm0, %xmm2
	vmovsd	%xmm2, SLo(%rbp)

	vmovsd	LB+O_U(%rbp), %xmm0
	vaddsd	LB+O_C(%rbp), %xmm0, %xmm0
	vmovsd	RB+O_U(%rbp), %xmm1
	vaddsd	RB+O_C(%rbp), %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm2
	vmovsd	%xmm2, SRo(%rbp)

	/* --- conserved states and physical fluxes --- */
	MKSTATE	LB
	MKSTATE	RB

	/* --- solver selection --- */
	test	%r8, %r8
	jz	.Lhllc
	mov	(%rcx,%rax,8), %r10		/* shock of cell f-1 */
	or	8(%rcx,%rax,8), %r10		/* shock of cell f   */
	jz	.Lhllc

/* ======================= HLLE ======================= */
	vxorpd	%xmm6, %xmm6, %xmm6
	vmovsd	SLo(%rbp), %xmm0
	vcomisd	%xmm6, %xmm0
	ja	.LFL				/* SL > 0 */
	vmovsd	SRo(%rbp), %xmm1
	vcomisd	%xmm6, %xmm1
	jb	.LFR				/* SR < 0 */

	vmovsd	SRo(%rbp), %xmm1		/* SR */
	vmovsd	SLo(%rbp), %xmm0		/* SL */
	vsubsd	%xmm0, %xmm1, %xmm2		/* SR - SL */
	vmulsd	%xmm0, %xmm1, %xmm3		/* SR * SL */
	xor	%r11d, %r11d
.Lhlle_loop:
	vmovsd	LB+O_F0(%rbp,%r11,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4		/* SR*F_L */
	vmovsd	RB+O_F0(%rbp,%r11,8), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5		/* SL*F_R */
	vsubsd	%xmm5, %xmm4, %xmm4
	vmovsd	RB+O_U0(%rbp,%r11,8), %xmm5
	vsubsd	LB+O_U0(%rbp,%r11,8), %xmm5, %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vdivsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, FOUT(%rbp,%r11,8)
	inc	%r11
	cmp	$5, %r11
	jl	.Lhlle_loop
	lea	FOUT(%rbp), %r10
	jmp	.Lstore

/* ======================= HLLC ======================= */
.Lhllc:
	vxorpd	%xmm6, %xmm6, %xmm6
	vmovsd	SLo(%rbp), %xmm0
	vcomisd	%xmm6, %xmm0
	jae	.LFL				/* SL >= 0 */

	/* qs */
	vmovsd	SRo(%rbp), %xmm1		/* SR */
	vmovsd	RB+O_U(%rbp), %xmm2		/* u_R */
	vsubsd	%xmm2, %xmm1, %xmm3		/* SR - u_R */
	vmovsd	SLo(%rbp), %xmm4		/* SL */
	vmovsd	LB+O_U(%rbp), %xmm5		/* u_L */
	vsubsd	%xmm5, %xmm4, %xmm7		/* SL - u_L */

	vmovsd	RB+O_RHO(%rbp), %xmm8		/* rho_R */
	vmulsd	%xmm2, %xmm8, %xmm9
	vmulsd	%xmm3, %xmm9, %xmm9		/* rho_R*u_R*(SR-u_R) */
	vmovsd	LB+O_RHO(%rbp), %xmm10		/* rho_L */
	vmulsd	%xmm5, %xmm10, %xmm11
	vmulsd	%xmm7, %xmm11, %xmm11		/* rho_L*u_L*(SL-u_L) */
	vsubsd	%xmm11, %xmm9, %xmm9
	vaddsd	LB+O_P(%rbp), %xmm9, %xmm9
	vsubsd	RB+O_P(%rbp), %xmm9, %xmm9	/* numerator */

	vmulsd	%xmm3, %xmm8, %xmm12		/* rho_R*(SR-u_R) */
	vmulsd	%xmm7, %xmm10, %xmm13		/* rho_L*(SL-u_L) */
	vsubsd	%xmm13, %xmm12, %xmm12		/* denominator */
	vdivsd	%xmm12, %xmm9, %xmm9		/* qs */
	vmovsd	%xmm9, QSo(%rbp)

	/* ps = rho_L*(SL-u_L)*(qs-u_L) + p_L */
	vmulsd	%xmm7, %xmm10, %xmm13
	vsubsd	%xmm5, %xmm9, %xmm14
	vmulsd	%xmm14, %xmm13, %xmm13
	vaddsd	LB+O_P(%rbp), %xmm13, %xmm13
	vmovsd	%xmm13, PSo(%rbp)

	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm9
	jae	.Lhllc_L			/* qs >= 0 */
	vmovsd	SRo(%rbp), %xmm0
	vcomisd	%xmm6, %xmm0
	jae	.Lhllc_R			/* SR >= 0 */
	lea	RB+O_F0(%rbp), %r10
	jmp	.Lstore

.Lhllc_L:
	lea	LB(%rbp), %r10
	vmovsd	SLo(%rbp), %xmm15		/* S */
	jmp	.Lhllc_common
.Lhllc_R:
	lea	RB(%rbp), %r10
	vmovsd	SRo(%rbp), %xmm15		/* S */

.Lhllc_common:
	vmovsd	QSo(%rbp), %xmm9		/* qs */
	vsubsd	%xmm9, %xmm15, %xmm2		/* d = S - qs */
	vmovsd	O_U(%r10), %xmm3		/* u_K */
	vsubsd	%xmm3, %xmm15, %xmm4		/* S - u_K */
	vmovsd	O_RHO(%r10), %xmm5		/* rho_K */

	/* component 0 : t = rho_K*(S-u_K)/d */
	vmulsd	%xmm4, %xmm5, %xmm6
	vdivsd	%xmm2, %xmm6, %xmm6		/* t */
	vmovsd	O_F0+0(%r10), %xmm0
	vsubsd	O_U0+0(%r10), %xmm6, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, FOUT+0(%rbp)

	/* component 1 : t*qs */
	vmulsd	%xmm9, %xmm6, %xmm7
	vmovsd	O_F0+8(%r10), %xmm0
	vsubsd	O_U0+8(%r10), %xmm7, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, FOUT+8(%rbp)

	/* component 2 : rho_K*v_K*(S-u_K)/d */
	vmovsd	O_V(%r10), %xmm7
	vmulsd	%xmm5, %xmm7, %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vdivsd	%xmm2, %xmm7, %xmm7
	vmovsd	O_F0+16(%r10), %xmm0
	vsubsd	O_U0+16(%r10), %xmm7, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, FOUT+16(%rbp)

	/* component 3 : rho_K*w_K*(S-u_K)/d */
	vmovsd	O_W(%r10), %xmm7
	vmulsd	%xmm5, %xmm7, %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vdivsd	%xmm2, %xmm7, %xmm7
	vmovsd	O_F0+24(%r10), %xmm0
	vsubsd	O_U0+24(%r10), %xmm7, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, FOUT+24(%rbp)

	/* component 4 : E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
	vmovsd	O_E(%r10), %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vdivsd	%xmm2, %xmm7, %xmm7
	vmovsd	PSo(%rbp), %xmm8
	vmulsd	%xmm9, %xmm8, %xmm8		/* ps*qs */
	vmovsd	O_P(%r10), %xmm11
	vmulsd	%xmm3, %xmm11, %xmm11		/* p_K*u_K */
	vsubsd	%xmm11, %xmm8, %xmm8
	vdivsd	%xmm2, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmovsd	O_F0+32(%r10), %xmm0
	vsubsd	O_U0+32(%r10), %xmm7, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, FOUT+32(%rbp)

	lea	FOUT(%rbp), %r10
	jmp	.Lstore

/* ---- result selectors ---- */
.LFL:
	lea	LB+O_F0(%rbp), %r10
	jmp	.Lstore
.LFR:
	lea	RB+O_F0(%rbp), %r10
	jmp	.Lstore

/* ---- zero flux ---- */
.Lzeroflux:
	mov	%rax, %r11
	imul	$40, %r11, %r11
	add	%r9, %r11
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovupd	%xmm0, 0(%r11)
	vmovupd	%xmm0, 16(%r11)
	vmovsd	%xmm0, 32(%r11)
	jmp	.Lnext

/* ---- store 5 doubles from (%r10) into flux[5*f] ---- */
.Lstore:
	mov	%rax, %r11
	imul	$40, %r11, %r11
	add	%r9, %r11
	vmovupd	(%r10), %ymm0
	vmovupd	%ymm0, (%r11)
	vmovsd	32(%r10), %xmm0
	vmovsd	%xmm0, 32(%r11)

.Lnext:
	inc	%rax
	jmp	.Lface

.Ldone:
	vzeroupper
	mov	%rbp, %rsp
	pop	%rbp
	ret
	.size spark_riemann, .-spark_riemann
	.section .note.GNU-stack,"",@progbits
