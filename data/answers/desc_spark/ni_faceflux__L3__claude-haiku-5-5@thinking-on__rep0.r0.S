/* ni_faceflux: x86-64 SysV, GNU as (AT&T), SSE2 scalar.
 * Per face f: reconstruct cell f-1 (right face) and cell f (left face),
 * solve the Riemann problem (HLL/HLLC/hybrid), then add viscosity.
 */

	.equ TINY,      0
	.equ SMALLDENS, 8
	.equ SMALLPRES, 16
	.equ CVISC,     24
	.equ FLUXBASE,  32
	.equ SB0,       40
	.equ SB1,       48
	.equ SB2,       56
	.equ SB3,       64
	.equ SB4,       72
	.equ RV,        80
	.equ LV,        88
	.equ TB1,       96
	.equ TB2,       104
	.equ TB3,       112
	.equ TTAU,      120
	.equ TC1,       128
	.equ TC2,       136
	.equ TC3,       144
	.equ CURCOEF,   152
	.equ CELLR,     160          /* 14 doubles: side*7+v  (right face) */
	.equ CELLL,     272          /* 14 doubles: side*7+v  (left face)  */
	.equ RSL,       384          /* riemann struct, left  (17 doubles) */
	.equ RSR,       520          /* riemann struct, right (17 doubles) */
	.equ FO,        656          /* 5 doubles: output flux             */
	.equ SL,        696
	.equ SR,        704
	.equ SCH,       712
	.equ TSL,       720
	.equ DEN,       728
	.equ MLS,       736
	.equ MRS,       744
	.equ QS,        752
	.equ PS,        760
	.equ KK,        768
	.equ NU,        776
	.equ CA,        784          /* 5 doubles: conserved of cell f-1   */
	.equ CB,        824          /* 5 doubles: conserved of cell f     */

	.section .rodata
	.balign 16
.LABSMASK:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LK1312:
	.double 1.0833333333333333
.LK14:
	.double 0.25
.LK6:
	.double 6.0
.LK5:
	.double 5.0
.LK7:
	.double 7.0
.LK11:
	.double 11.0
.LK01:
	.double 0.1
.LK06:
	.double 0.6
.LK03:
	.double 0.3
.LEPS36:
	.double 1e-36
.LONE:
	.double 1.0
.LK1E99:
	.double 1e-99
.LK085:
	.double 0.85
.LK010:
	.double 0.10
.LK075:
	.double 0.75
.LK050:
	.double 0.50
.LHALF:
	.double 0.5

	.text

/* ---------------------------------------------------------------
 * RECON s0,s1,s2,s3,s4,dst
 * Weighted WENO-style face value for stencil s0..s4 (frame offsets).
 * Result written to dst (frame offset). Uses xmm0-xmm7, TB*/TC*/TTAU.
 * --------------------------------------------------------------- */
	.macro RECON s0, s1, s2, s3, s4, dst
	/* b1 */
	movsd \s1(%rsp), %xmm0
	addsd %xmm0, %xmm0                 /* 2 s1 */
	movsd \s0(%rsp), %xmm1
	subsd %xmm0, %xmm1                 /* s0 - 2 s1 */
	addsd \s2(%rsp), %xmm1             /* a1 */
	mulsd %xmm1, %xmm1                 /* a1^2 */
	movsd \s1(%rsp), %xmm2
	addsd %xmm2, %xmm2
	addsd %xmm2, %xmm2                 /* 4 s1 */
	movsd \s0(%rsp), %xmm3
	subsd %xmm2, %xmm3                 /* s0 - 4 s1 */
	movsd \s2(%rsp), %xmm4
	addsd %xmm4, %xmm4                 /* 2 s2 */
	addsd \s2(%rsp), %xmm4             /* 3 s2 */
	addsd %xmm4, %xmm3                 /* bq */
	mulsd %xmm3, %xmm3                 /* bq^2 */
	mulsd .LK1312(%rip), %xmm1
	mulsd .LK14(%rip), %xmm3
	addsd %xmm3, %xmm1
	movsd %xmm1, TB1(%rsp)

	/* b2 */
	movsd \s2(%rsp), %xmm1
	addsd %xmm1, %xmm1                 /* 2 s2 */
	movsd \s1(%rsp), %xmm2
	subsd %xmm1, %xmm2                 /* s1 - 2 s2 */
	addsd \s3(%rsp), %xmm2             /* a2 */
	mulsd %xmm2, %xmm2
	movsd \s1(%rsp), %xmm3
	subsd \s3(%rsp), %xmm3             /* s1 - s3 */
	mulsd %xmm3, %xmm3
	mulsd .LK1312(%rip), %xmm2
	mulsd .LK14(%rip), %xmm3
	addsd %xmm3, %xmm2
	movsd %xmm2, TB2(%rsp)

	/* b3 */
	movsd \s3(%rsp), %xmm1
	addsd %xmm1, %xmm1                 /* 2 s3 */
	movsd \s2(%rsp), %xmm2
	subsd %xmm1, %xmm2                 /* s2 - 2 s3 */
	addsd \s4(%rsp), %xmm2             /* a3 */
	mulsd %xmm2, %xmm2
	movsd \s2(%rsp), %xmm3
	addsd %xmm3, %xmm3                 /* 2 s2 */
	addsd \s2(%rsp), %xmm3             /* 3 s2 */
	movsd \s3(%rsp), %xmm4
	addsd %xmm4, %xmm4                 /* 2 s3 */
	addsd %xmm4, %xmm4                 /* 4 s3 */
	subsd %xmm4, %xmm3                 /* 3 s2 - 4 s3 */
	addsd \s4(%rsp), %xmm3             /* d3 */
	mulsd %xmm3, %xmm3
	mulsd .LK1312(%rip), %xmm2
	mulsd .LK14(%rip), %xmm3
	addsd %xmm3, %xmm2                 /* b3 in xmm2 */
	movsd %xmm2, TB3(%rsp)

	/* tau = |b1 - b3| */
	movsd TB1(%rsp), %xmm0
	subsd %xmm2, %xmm0
	andpd .LABSMASK(%rip), %xmm0
	movsd %xmm0, TTAU(%rsp)

	/* c1 = 1 + tau/(b1+eps) */
	movsd TB1(%rsp), %xmm5
	addsd .LEPS36(%rip), %xmm5
	movsd TTAU(%rsp), %xmm6
	divsd %xmm5, %xmm6
	addsd .LONE(%rip), %xmm6
	movsd %xmm6, TC1(%rsp)

	/* c2 */
	movsd TB2(%rsp), %xmm5
	addsd .LEPS36(%rip), %xmm5
	movsd TTAU(%rsp), %xmm6
	divsd %xmm5, %xmm6
	addsd .LONE(%rip), %xmm6
	movsd %xmm6, TC2(%rsp)

	/* c3 */
	movsd TB3(%rsp), %xmm5
	addsd .LEPS36(%rip), %xmm5
	movsd TTAU(%rsp), %xmm6
	divsd %xmm5, %xmm6
	addsd .LONE(%rip), %xmm6
	movsd %xmm6, TC3(%rsp)

	/* P1 = (2 s0 - 7 s1 + 11 s2)/6  -> xmm0 */
	movsd \s0(%rsp), %xmm0
	addsd %xmm0, %xmm0
	movsd \s1(%rsp), %xmm1
	mulsd .LK7(%rip), %xmm1
	subsd %xmm1, %xmm0
	movsd \s2(%rsp), %xmm1
	mulsd .LK11(%rip), %xmm1
	addsd %xmm1, %xmm0
	divsd .LK6(%rip), %xmm0

	/* P2 = (-s1 + 5 s2 + 2 s3)/6 -> xmm1 */
	movsd \s2(%rsp), %xmm1
	mulsd .LK5(%rip), %xmm1
	movsd \s3(%rsp), %xmm2
	addsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	subsd \s1(%rsp), %xmm1
	divsd .LK6(%rip), %xmm1

	/* P3 = (2 s2 + 5 s3 - s4)/6 -> xmm2 */
	movsd \s2(%rsp), %xmm2
	addsd %xmm2, %xmm2
	movsd \s3(%rsp), %xmm3
	mulsd .LK5(%rip), %xmm3
	addsd %xmm3, %xmm2
	subsd \s4(%rsp), %xmm2
	divsd .LK6(%rip), %xmm2

	/* weights: w1=0.1c1, w2=0.6c2, w3=0.3c3 */
	movsd TC1(%rsp), %xmm3
	mulsd .LK01(%rip), %xmm3
	movsd TC2(%rsp), %xmm4
	mulsd .LK06(%rip), %xmm4
	movsd TC3(%rsp), %xmm5
	mulsd .LK03(%rip), %xmm5

	movapd %xmm3, %xmm6
	mulsd %xmm0, %xmm6                 /* w1 P1 */
	movapd %xmm4, %xmm7
	mulsd %xmm1, %xmm7                 /* w2 P2 */
	addsd %xmm7, %xmm6
	movapd %xmm5, %xmm7
	mulsd %xmm2, %xmm7                 /* w3 P3 */
	addsd %xmm7, %xmm6
	addsd %xmm4, %xmm3
	addsd %xmm5, %xmm3                 /* sum of weights */
	divsd %xmm3, %xmm6
	movsd %xmm6, \dst(%rsp)
	.endm

/* ---------------------------------------------------------------
 * PREP base, dst : fill riemann struct at dst from state at base
 * struct: RHO0 U8 V16 W24 P32 C40 E48 U0_56 U1_64 U2_72 U3_80 U4_88
 *         F0_96 F1_104 F2_112 F3_120 F4_128
 * --------------------------------------------------------------- */
	.macro PREP base, dst
	movsd 0(\base), %xmm0              /* rho */
	movsd 8(\base), %xmm1              /* u */
	movsd 16(\base), %xmm2             /* v */
	movsd 24(\base), %xmm3             /* w */
	movsd 32(\base), %xmm4             /* p */
	movsd %xmm0, \dst+0(%rsp)
	movsd %xmm1, \dst+8(%rsp)
	movsd %xmm2, \dst+16(%rsp)
	movsd %xmm3, \dst+24(%rsp)
	movsd %xmm4, \dst+32(%rsp)
	/* sound speed */
	movsd 40(\base), %xmm5             /* gamma */
	mulsd %xmm4, %xmm5
	divsd %xmm0, %xmm5
	sqrtsd %xmm5, %xmm5
	movsd %xmm5, \dst+40(%rsp)
	/* kinetic + internal -> E */
	movapd %xmm1, %xmm5
	mulsd %xmm1, %xmm5                 /* u^2 */
	movapd %xmm2, %xmm6
	mulsd %xmm2, %xmm6
	addsd %xmm6, %xmm5
	movapd %xmm3, %xmm6
	mulsd %xmm3, %xmm6
	addsd %xmm6, %xmm5                 /* ke */
	mulsd %xmm0, %xmm5                 /* rho ke */
	mulsd .LHALF(%rip), %xmm5          /* 0.5 rho ke */
	addsd 48(\base), %xmm5             /* + e */
	movsd %xmm5, \dst+48(%rsp)         /* E */
	/* conserved U */
	movsd %xmm0, \dst+56(%rsp)
	movapd %xmm0, %xmm6
	mulsd %xmm1, %xmm6
	movsd %xmm6, \dst+64(%rsp)
	movapd %xmm0, %xmm6
	mulsd %xmm2, %xmm6
	movsd %xmm6, \dst+72(%rsp)
	movapd %xmm0, %xmm6
	mulsd %xmm3, %xmm6
	movsd %xmm6, \dst+80(%rsp)
	movsd %xmm5, \dst+88(%rsp)
	/* physical flux F */
	movapd %xmm0, %xmm6
	mulsd %xmm1, %xmm6
	movsd %xmm6, \dst+96(%rsp)         /* F0 = rho u */
	movapd %xmm0, %xmm6
	mulsd %xmm1, %xmm6
	mulsd %xmm1, %xmm6
	addsd %xmm4, %xmm6
	movsd %xmm6, \dst+104(%rsp)        /* F1 = rho u u + p */
	movapd %xmm0, %xmm6
	mulsd %xmm2, %xmm6
	mulsd %xmm1, %xmm6
	movsd %xmm6, \dst+112(%rsp)        /* F2 */
	movapd %xmm0, %xmm6
	mulsd %xmm3, %xmm6
	mulsd %xmm1, %xmm6
	movsd %xmm6, \dst+120(%rsp)        /* F3 */
	movapd %xmm5, %xmm6
	addsd %xmm4, %xmm6
	mulsd %xmm1, %xmm6
	movsd %xmm6, \dst+128(%rsp)        /* F4 = (E+p) u */
	.endm

/* CONS base, dst : conserved vector of primitive cell at base -> dst */
	.macro CONS base, dst
	movsd 8(\base), %xmm1
	mulsd %xmm1, %xmm1
	movsd 16(\base), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	movsd 24(\base), %xmm3
	mulsd %xmm3, %xmm3
	addsd %xmm3, %xmm1                 /* ke */
	movsd 0(\base), %xmm0              /* rho */
	mulsd %xmm0, %xmm1
	mulsd .LHALF(%rip), %xmm1
	addsd 48(\base), %xmm1             /* E */
	movsd %xmm0, \dst+0(%rsp)
	movsd 8(\base), %xmm4
	mulsd %xmm0, %xmm4
	movsd %xmm4, \dst+8(%rsp)
	movsd 16(\base), %xmm4
	mulsd %xmm0, %xmm4
	movsd %xmm4, \dst+16(%rsp)
	movsd 24(\base), %xmm4
	mulsd %xmm0, %xmm4
	movsd %xmm4, \dst+24(%rsp)
	movsd %xmm1, \dst+32(%rsp)
	.endm

/* COPYF src, v8 : FO[v] = src.F[v] */
	.macro COPYF src, v8
	movsd \src+96+\v8(%rsp), %xmm0
	movsd %xmm0, FO+\v8(%rsp)
	.endm

/* HLLV v8 : FO[v] = (SR FL - SL FR + SR SL (UR-UL)) / (SR-SL) */
	.macro HLLV v8
	movsd SR(%rsp), %xmm0
	mulsd RSL+96+\v8(%rsp), %xmm0
	movsd SL(%rsp), %xmm1
	mulsd RSR+96+\v8(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd RSR+56+\v8(%rsp), %xmm2
	subsd RSL+56+\v8(%rsp), %xmm2
	mulsd TSL(%rsp), %xmm2
	addsd %xmm2, %xmm0
	divsd DEN(%rsp), %xmm0
	movsd %xmm0, FO+\v8(%rsp)
	.endm

/* VISCV v8 : flux[v] = FO[v] + nu*(CA[v]-CB[v]) */
	.macro VISCV v8
	movsd CA+\v8(%rsp), %xmm2
	subsd CB+\v8(%rsp), %xmm2
	mulsd NU(%rsp), %xmm2
	addsd FO+\v8(%rsp), %xmm2
	movsd %xmm2, \v8(%rbp)
	.endm

/* NOVF v8 : flux[v] = FO[v] */
	.macro NOVF v8
	movsd FO+\v8(%rsp), %xmm0
	movsd %xmm0, \v8(%rbp)
	.endm

/* ===================================================================== */

	.globl ni_faceflux
	.type ni_faceflux, @function
ni_faceflux:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $872, %rsp

	movsd %xmm0, TINY(%rsp)
	movsd %xmm1, SMALLDENS(%rsp)
	movsd %xmm2, SMALLPRES(%rsp)
	movsd %xmm3, CVISC(%rsp)
	movq  %r8, FLUXBASE(%rsp)
	movq  %rdi, %r13                   /* n */
	movq  %rsi, %r14                   /* q */
	movq  %rdx, %r15                   /* shock */
	movq  %rcx, %rbx                   /* hybrid */
	xorq  %r12, %r12                   /* f = 0 */

.Lface_loop:
	xorq %rsi, %rsi                    /* side = 0 */
.Lside_loop:
	/* r11 = pointer to cell c = f-1+side : q + 56*(c+3) */
	leaq 2(%r12,%rsi), %rax
	imulq $56, %rax, %rax
	leaq (%r14,%rax), %r11
	imulq $56, %rsi, %r8              /* r8 = 56*side */

	/* ---- flattening coefficient for cell c ---- */
	movsd 88(%r11), %xmm0              /* p(c+1) */
	subsd -24(%r11), %xmm0             /* - p(c-1) */
	andpd .LABSMASK(%rip), %xmm0       /* d */
	movapd %xmm0, %xmm2                /* keep d */
	movsd 144(%r11), %xmm1             /* p(c+2) */
	subsd -80(%r11), %xmm1             /* - p(c-2) */
	andpd .LABSMASK(%rip), %xmm1
	maxsd .LK1E99(%rip), %xmm1
	divsd %xmm1, %xmm0                 /* b */
	movsd 40(%r11), %xmm3             /* gamma_c */
	mulsd 32(%r11), %xmm3              /* gamma_c p_c */
	divsd %xmm3, %xmm2                 /* z */
	movsd 64(%r11), %xmm4              /* u(c+1) */
	ucomisd 8(%r11), %xmm4             /* vs u(c) */
	jb .Lcoef_flat
	movsd .LONE(%rip), %xmm6
	movsd %xmm6, CURCOEF(%rsp)
	jmp .Lcoef_done
.Lcoef_flat:
	movsd .LK085(%rip), %xmm5
	subsd %xmm0, %xmm5
	divsd .LK010(%rip), %xmm5          /* x = (0.85-b)/0.10 */
	xorpd %xmm8, %xmm8
	maxsd %xmm8, %xmm5
	minsd .LONE(%rip), %xmm5           /* a = clamp(x,0,1) */
	movsd .LK075(%rip), %xmm6
	subsd %xmm2, %xmm6
	divsd .LK050(%rip), %xmm6          /* y = (0.75-z)/0.50 */
	minsd .LONE(%rip), %xmm6           /* min(y,1) */
	maxsd %xmm5, %xmm6                 /* max(a,y) */
	minsd .LONE(%rip), %xmm6
	movsd %xmm6, CURCOEF(%rsp)
.Lcoef_done:

	/* ---- reconstruction for all 7 variables ---- */
	xorq %r10, %r10                    /* var offset 8v */
.Lvar_loop:
	movsd -112(%r11,%r10), %xmm0
	movsd %xmm0, SB0(%rsp)
	movsd -56(%r11,%r10), %xmm0
	movsd %xmm0, SB1(%rsp)
	movsd (%r11,%r10), %xmm0
	movsd %xmm0, SB2(%rsp)
	movsd 56(%r11,%r10), %xmm0
	movsd %xmm0, SB3(%rsp)
	movsd 112(%r11,%r10), %xmm0
	movsd %xmm0, SB4(%rsp)

	RECON SB0, SB1, SB2, SB3, SB4, RV
	RECON SB4, SB3, SB2, SB1, SB0, LV

	/* mixing with cell value */
	movsd CURCOEF(%rsp), %xmm0
	movsd .LONE(%rip), %xmm1
	subsd %xmm0, %xmm1                 /* 1 - coef */
	movsd SB2(%rsp), %xmm2             /* s2 */
	movsd RV(%rsp), %xmm3
	mulsd %xmm0, %xmm3
	movapd %xmm2, %xmm4
	mulsd %xmm1, %xmm4
	addsd %xmm4, %xmm3                 /* R' */
	movsd LV(%rsp), %xmm5
	mulsd %xmm0, %xmm5
	movapd %xmm2, %xmm4
	mulsd %xmm1, %xmm4
	addsd %xmm4, %xmm5                 /* L' */

	/* monotonicity: if (R'-s2)(s2-L') <= 0 both become s2 */
	movapd %xmm3, %xmm6
	subsd %xmm2, %xmm6
	movapd %xmm2, %xmm7
	subsd %xmm5, %xmm7
	mulsd %xmm7, %xmm6
	xorpd %xmm8, %xmm8
	ucomisd %xmm8, %xmm6
	ja .Lmono_ok
	movapd %xmm2, %xmm3
	movapd %xmm2, %xmm5
.Lmono_ok:

	/* floors: density (v=0) and pressure (v=4) */
	testq %r10, %r10
	jnz .Lnotrho
	maxsd SMALLDENS(%rsp), %xmm3
	maxsd SMALLDENS(%rsp), %xmm5
	jmp .Lfloor_done
.Lnotrho:
	cmpq $32, %r10
	jne .Lfloor_done
	maxsd SMALLPRES(%rsp), %xmm3
	maxsd SMALLPRES(%rsp), %xmm5
.Lfloor_done:
	leaq (%r8,%r10), %r9
	movsd %xmm3, CELLR(%rsp,%r9,1)
	movsd %xmm5, CELLL(%rsp,%r9,1)

	addq $8, %r10
	cmpq $56, %r10
	jl .Lvar_loop

	incq %rsi
	cmpq $2, %rsi
	jl .Lside_loop

	/* ---- Riemann solver at face f ---- */
	movsd CELLR(%rsp), %xmm0           /* rhoL */
	minsd CELLL+56(%rsp), %xmm0        /* rhoR */
	minsd CELLR+32(%rsp), %xmm0        /* pL   */
	minsd CELLL+88(%rsp), %xmm0        /* pR   */
	ucomisd TINY(%rsp), %xmm0
	jb .Lzero_flux

	leaq CELLR(%rsp), %rax
	PREP %rax, RSL
	leaq CELLL+56(%rsp), %rax
	PREP %rax, RSR

	/* SL, SR */
	movsd RSL+8(%rsp), %xmm0
	subsd RSL+40(%rsp), %xmm0          /* uL - cL */
	movsd RSR+8(%rsp), %xmm1
	subsd RSR+40(%rsp), %xmm1          /* uR - cR */
	minsd %xmm1, %xmm0
	movsd %xmm0, SL(%rsp)
	movsd RSL+8(%rsp), %xmm2
	addsd RSL+40(%rsp), %xmm2          /* uL + cL */
	movsd RSR+8(%rsp), %xmm3
	addsd RSR+40(%rsp), %xmm3          /* uR + cR */
	maxsd %xmm3, %xmm2
	movsd %xmm2, SR(%rsp)

	testq %rbx, %rbx
	jz .Lnonhyb
	cmpq $0, (%r15,%r12,8)             /* shock[f]   = cell f-1 */
	jne .Lhyb
	cmpq $0, 8(%r15,%r12,8)            /* shock[f+1] = cell f   */
	jne .Lhyb

.Lnonhyb:
	movsd SL(%rsp), %xmm0
	xorpd %xmm15, %xmm15
	ucomisd %xmm15, %xmm0
	jae .Lcopy_L                       /* SL >= 0 */
	movsd SR(%rsp), %xmm1
	ucomisd %xmm15, %xmm1
	jb .Lcopy_R                        /* SR < 0 */
	jmp .Lhllc

.Lhyb:
	movsd SL(%rsp), %xmm0
	xorpd %xmm15, %xmm15
	ucomisd %xmm15, %xmm0
	ja .Lcopy_L                        /* SL > 0 */
	movsd SR(%rsp), %xmm1
	ucomisd %xmm15, %xmm1
	jb .Lcopy_R                        /* SR < 0 */
	jmp .Lhll

.Lcopy_L:
	COPYF RSL, 0
	COPYF RSL, 8
	COPYF RSL, 16
	COPYF RSL, 24
	COPYF RSL, 32
	jmp .Lfluxdone

.Lcopy_R:
	COPYF RSR, 0
	COPYF RSR, 8
	COPYF RSR, 16
	COPYF RSR, 24
	COPYF RSR, 32
	jmp .Lfluxdone

.Lzero_flux:
	xorpd %xmm15, %xmm15
	movsd %xmm15, FO+0(%rsp)
	movsd %xmm15, FO+8(%rsp)
	movsd %xmm15, FO+16(%rsp)
	movsd %xmm15, FO+24(%rsp)
	movsd %xmm15, FO+32(%rsp)
	jmp .Lfluxdone

.Lhll:
	movsd SR(%rsp), %xmm0
	mulsd SL(%rsp), %xmm0
	movsd %xmm0, TSL(%rsp)             /* SR*SL */
	movsd SR(%rsp), %xmm0
	subsd SL(%rsp), %xmm0
	movsd %xmm0, DEN(%rsp)             /* SR-SL */
	HLLV 0
	HLLV 8
	HLLV 16
	HLLV 24
	HLLV 32
	jmp .Lfluxdone

.Lhllc:
	xorpd %xmm15, %xmm15
	/* mL = rhoL (SL-uL), mR = rhoR (SR-uR) */
	movsd SL(%rsp), %xmm0
	subsd RSL+8(%rsp), %xmm0
	mulsd RSL+0(%rsp), %xmm0
	movsd %xmm0, MLS(%rsp)
	movsd SR(%rsp), %xmm1
	subsd RSR+8(%rsp), %xmm1
	mulsd RSR+0(%rsp), %xmm1
	movsd %xmm1, MRS(%rsp)
	/* qs = (mR uR - mL uL + pL - pR)/(mR - mL) */
	movsd MRS(%rsp), %xmm2
	mulsd RSR+8(%rsp), %xmm2
	movsd MLS(%rsp), %xmm3
	mulsd RSL+8(%rsp), %xmm3
	subsd %xmm3, %xmm2
	addsd RSL+32(%rsp), %xmm2
	subsd RSR+32(%rsp), %xmm2
	movsd MRS(%rsp), %xmm4
	subsd MLS(%rsp), %xmm4
	divsd %xmm4, %xmm2
	movsd %xmm2, QS(%rsp)
	/* ps = mL (qs-uL) + pL */
	movsd QS(%rsp), %xmm5
	subsd RSL+8(%rsp), %xmm5
	mulsd MLS(%rsp), %xmm5
	addsd RSL+32(%rsp), %xmm5
	movsd %xmm5, PS(%rsp)
	/* choose side */
	ucomisd %xmm15, %xmm2
	jb .Lhllc_right
	leaq RSL(%rsp), %rdx
	movsd SL(%rsp), %xmm0
	movsd %xmm0, SCH(%rsp)
	jmp .Lstar
.Lhllc_right:
	leaq RSR(%rsp), %rdx
	movsd SR(%rsp), %xmm0
	movsd %xmm0, SCH(%rsp)
	jmp .Lstar

/* rdx = chosen side struct, SCH = S, QS, PS set */
.Lstar:
	movsd SCH(%rsp), %xmm0
	subsd 8(%rdx), %xmm0               /* k = S - u */
	movsd %xmm0, KK(%rsp)
	movsd SCH(%rsp), %xmm1
	subsd QS(%rsp), %xmm1              /* d = S - qs */
	divsd %xmm1, %xmm0                 /* kd = k/d */
	movsd 0(%rdx), %xmm2
	mulsd %xmm0, %xmm2                 /* star0 = rho kd */
	movapd %xmm2, %xmm3
	mulsd QS(%rsp), %xmm3              /* star1 = star0 qs */
	movsd 72(%rdx), %xmm4
	mulsd %xmm0, %xmm4                 /* star2 = (rho v) kd */
	movsd 80(%rdx), %xmm5
	mulsd %xmm0, %xmm5                 /* star3 = (rho w) kd */
	movsd 48(%rdx), %xmm6
	mulsd KK(%rsp), %xmm6              /* E k */
	movsd PS(%rsp), %xmm7
	mulsd QS(%rsp), %xmm7              /* ps qs */
	addsd %xmm7, %xmm6
	movsd 32(%rdx), %xmm7
	mulsd 8(%rdx), %xmm7               /* p u */
	subsd %xmm7, %xmm6
	divsd %xmm1, %xmm6                 /* star4 */
	movsd SCH(%rsp), %xmm7             /* S */
	/* FO_v = F_v + S (star_v - U_v) */
	subsd 56(%rdx), %xmm2
	mulsd %xmm7, %xmm2
	addsd 96(%rdx), %xmm2
	movsd %xmm2, FO+0(%rsp)
	subsd 64(%rdx), %xmm3
	mulsd %xmm7, %xmm3
	addsd 104(%rdx), %xmm3
	movsd %xmm3, FO+8(%rsp)
	subsd 72(%rdx), %xmm4
	mulsd %xmm7, %xmm4
	addsd 112(%rdx), %xmm4
	movsd %xmm4, FO+16(%rsp)
	subsd 80(%rdx), %xmm5
	mulsd %xmm7, %xmm5
	addsd 120(%rdx), %xmm5
	movsd %xmm5, FO+24(%rsp)
	subsd 88(%rdx), %xmm6
	mulsd %xmm7, %xmm6
	addsd 128(%rdx), %xmm6
	movsd %xmm6, FO+32(%rsp)
	jmp .Lfluxdone

/* ---- write flux (with optional viscosity) ---- */
.Lfluxdone:
	movq FLUXBASE(%rsp), %rbp
	leaq (%r12,%r12,4), %rax           /* 5f */
	leaq (%rbp,%rax,8), %rbp           /* flux + 40 f */
	movsd CVISC(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	je .Lnovisc

	/* A = cell f-1 (r9), B = cell f (r8) */
	leaq 2(%r12), %rax
	imulq $56, %rax, %rax
	leaq (%r14,%rax), %r9
	leaq 56(%r9), %r8
	/* nu = cvisc * max(uA - uB, 0) */
	movsd 8(%r9), %xmm2
	subsd 8(%r8), %xmm2
	maxsd %xmm1, %xmm2
	mulsd CVISC(%rsp), %xmm2
	movsd %xmm2, NU(%rsp)
	CONS %r9, CA
	CONS %r8, CB
	VISCV 0
	VISCV 8
	VISCV 16
	VISCV 24
	VISCV 32
	jmp .Ldone

.Lnovisc:
	NOVF 0
	NOVF 8
	NOVF 16
	NOVF 24
	NOVF 32

.Ldone:
	incq %r12
	cmpq %r13, %r12
	jle .Lface_loop

	addq $872, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size ni_faceflux, .-ni_faceflux

	.section .note.GNU-stack,"",@progbits
