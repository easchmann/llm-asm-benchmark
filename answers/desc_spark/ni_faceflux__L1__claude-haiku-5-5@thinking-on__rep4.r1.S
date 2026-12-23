/*
 * ni_faceflux - WENO-style face reconstruction, HLLC/HLL Riemann fluxes and
 * artificial viscosity.  x86-64 System V, GNU as (AT&T syntax).
 * Scalar SSE2 only; no calls to other functions; stack frame only.
 */

	.set N, -8
	.set Q, -16
	.set SH, -24
	.set HY, -32
	.set TINY, -40
	.set SDEN, -48
	.set SPRES, -56
	.set CVIS, -64
	.set FX, -72
	.set F, -80
	.set J, -88
	.set K, -96
	.set C, -104
	.set FLAT, -112
	.set JOFF, -120
	.set SV0, -128
	.set SV1, -136
	.set SV2, -144
	.set SV3, -152
	.set SV4, -160
	.set RC0, -168
	.set RC1, -176
	.set RC2, -184
	.set LC0, -192
	.set LC1, -200
	.set LC2, -208
	.set BT0, -216
	.set BT1, -224
	.set BT2, -232
	.set CW0, -240
	.set CW1, -248
	.set CW2, -256
	.set TAU, -264
	.set QTMP, -272
	.set LV, -280
	.set RV, -288
	.set LSB, -400
	.set RSB, -512
	.set UL, -560
	.set UR, -600
	.set FL, -640
	.set FR, -680
	.set FO, -720
	.set US, -760
	.set SLS, -768
	.set SRS, -776
	.set LM, -784
	.set RM, -792
	.set QS, -800
	.set PS, -808
	.set SK, -816
	.set NK, -824
	.set DK, -832
	.set CL, -848
	.set CR, -856
	.set AK, -864

/* ---------- macros ---------- */

	.macro DOT5 tab
	movsd \tab+0(%rip), %xmm0
	mulsd SV0(%rbp), %xmm0
	movsd \tab+8(%rip), %xmm1
	mulsd SV1(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd \tab+16(%rip), %xmm1
	mulsd SV2(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd \tab+24(%rip), %xmm1
	mulsd SV3(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd \tab+32(%rip), %xmm1
	mulsd SV4(%rbp), %xmm1
	addsd %xmm1, %xmm0
	.endm

	.macro LIN tab, dst
	DOT5 \tab
	divsd C6(%rip), %xmm0
	movsd %xmm0, \dst(%rbp)
	.endm

	.macro QUAD ca, cb, dst
	DOT5 \ca
	mulsd %xmm0, %xmm0
	mulsd C1312(%rip), %xmm0
	movsd %xmm0, QTMP(%rbp)
	DOT5 \cb
	mulsd %xmm0, %xmm0
	mulsd C025(%rip), %xmm0
	addsd QTMP(%rbp), %xmm0
	movsd %xmm0, \dst(%rbp)
	.endm

	/* build conserved vector (UB[0..4]) and flux (FB[0..4]) from state at P */
	.macro BUILD_STATE P, UB, FB
	movsd 0(\P), %xmm0
	movsd 8(\P), %xmm1
	movsd 16(\P), %xmm2
	movsd 24(\P), %xmm3
	movsd 32(\P), %xmm4
	movsd 48(\P), %xmm5
	movsd %xmm0, \UB+0(%rbp)
	movapd %xmm0, %xmm6
	mulsd %xmm1, %xmm6
	movsd %xmm6, \UB+8(%rbp)
	movapd %xmm0, %xmm7
	mulsd %xmm2, %xmm7
	movsd %xmm7, \UB+16(%rbp)
	movapd %xmm0, %xmm8
	mulsd %xmm3, %xmm8
	movsd %xmm8, \UB+24(%rbp)
	movapd %xmm1, %xmm9
	mulsd %xmm1, %xmm9
	movapd %xmm2, %xmm10
	mulsd %xmm2, %xmm10
	addsd %xmm10, %xmm9
	movapd %xmm3, %xmm10
	mulsd %xmm3, %xmm10
	addsd %xmm10, %xmm9
	mulsd %xmm0, %xmm9
	mulsd HALF(%rip), %xmm9
	addsd %xmm5, %xmm9
	movsd %xmm9, \UB+32(%rbp)
	movsd %xmm6, \FB+0(%rbp)
	movapd %xmm6, %xmm10
	mulsd %xmm1, %xmm10
	addsd %xmm4, %xmm10
	movsd %xmm10, \FB+8(%rbp)
	movapd %xmm7, %xmm10
	mulsd %xmm1, %xmm10
	movsd %xmm10, \FB+16(%rbp)
	movapd %xmm8, %xmm10
	mulsd %xmm1, %xmm10
	movsd %xmm10, \FB+24(%rbp)
	movsd \UB+32(%rbp), %xmm10
	addsd %xmm4, %xmm10
	mulsd %xmm1, %xmm10
	movsd %xmm10, \FB+32(%rbp)
	.endm

	.macro COPYF src, dst
	movsd \src+0(%rbp), %xmm0
	movsd %xmm0, \dst+0(%rbp)
	movsd \src+8(%rbp), %xmm0
	movsd %xmm0, \dst+8(%rbp)
	movsd \src+16(%rbp), %xmm0
	movsd %xmm0, \dst+16(%rbp)
	movsd \src+24(%rbp), %xmm0
	movsd %xmm0, \dst+24(%rbp)
	movsd \src+32(%rbp), %xmm0
	movsd %xmm0, \dst+32(%rbp)
	.endm

	.macro ZEROF dst
	xorpd %xmm0, %xmm0
	movsd %xmm0, \dst+0(%rbp)
	movsd %xmm0, \dst+8(%rbp)
	movsd %xmm0, \dst+16(%rbp)
	movsd %xmm0, \dst+24(%rbp)
	movsd %xmm0, \dst+32(%rbp)
	.endm

	/* HLL flux component at offset \off; expects xmm0=SR*SL, xmm1=SR-SL */
	.macro HLLV off
	movsd SRS(%rbp), %xmm2
	mulsd FL+\off(%rbp), %xmm2
	movsd SLS(%rbp), %xmm3
	mulsd FR+\off(%rbp), %xmm3
	subsd %xmm3, %xmm2
	movsd UR+\off(%rbp), %xmm4
	subsd UL+\off(%rbp), %xmm4
	mulsd %xmm0, %xmm4
	addsd %xmm4, %xmm2
	divsd %xmm1, %xmm2
	movsd %xmm2, FO+\off(%rbp)
	.endm

	/* HLLC flux component; expects xmm10=S, r15=U_K base, rbx=F_K base */
	.macro HLLCF off
	movsd US+\off(%rbp), %xmm8
	subsd \off(%r15), %xmm8
	mulsd %xmm10, %xmm8
	addsd \off(%rbx), %xmm8
	movsd %xmm8, FO+\off(%rbp)
	.endm

	/* viscosity component; expects xmm0 = nu */
	.macro VISC off
	movsd UL+\off(%rbp), %xmm1
	subsd UR+\off(%rbp), %xmm1
	mulsd %xmm0, %xmm1
	addsd FO+\off(%rbp), %xmm1
	movsd %xmm1, FO+\off(%rbp)
	.endm

	.macro STOREF off
	movsd FO+\off(%rbp), %xmm0
	movsd %xmm0, \off(%rdx,%rax,8)
	.endm

/* ---------- rodata ---------- */

	.section .rodata
	.align 16
ABSM:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
C1:	.double 1.0
C6:	.double 6.0
C085:	.double 0.85
C010:	.double 0.10
C075:	.double 0.75
C050:	.double 0.50
C1E99:	.double 1e-99
C1E36:	.double 1e-36
C1312:	.double 1.0833333333333333
C025:	.double 0.25
HALF:	.double 0.5
WR0:	.double 0.1
WR1:	.double 0.6
WR2:	.double 0.3
WL0:	.double 0.3
WL1:	.double 0.6
WL2:	.double 0.1
tabR1:	.double 2.0, -7.0, 11.0, 0.0, 0.0
tabR2:	.double 0.0, -1.0, 5.0, 2.0, 0.0
tabR3:	.double 0.0, 0.0, 2.0, 5.0, -1.0
tabL1:	.double -1.0, 5.0, 2.0, 0.0, 0.0
tabL2:	.double 0.0, 2.0, 5.0, -1.0, 0.0
tabL3:	.double 0.0, 0.0, 11.0, -7.0, 2.0
ca1:	.double 1.0, -2.0, 1.0, 0.0, 0.0
cb1:	.double 1.0, -4.0, 3.0, 0.0, 0.0
ca2:	.double 0.0, 1.0, -2.0, 1.0, 0.0
cb2:	.double 0.0, 1.0, 0.0, -1.0, 0.0
ca3:	.double 0.0, 0.0, 1.0, -2.0, 1.0
cb3:	.double 0.0, 0.0, 3.0, -4.0, 1.0

/* ---------- code ---------- */

	.text
	.globl ni_faceflux
	.type ni_faceflux, @function
ni_faceflux:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbp
	mov %rsp, %rbp
	sub $896, %rsp

	mov %rdi, N(%rbp)
	mov %rsi, Q(%rbp)
	mov %rdx, SH(%rbp)
	mov %rcx, HY(%rbp)
	movsd %xmm0, TINY(%rbp)
	movsd %xmm1, SDEN(%rbp)
	movsd %xmm2, SPRES(%rbp)
	movsd %xmm3, CVIS(%rbp)
	mov %r8, FX(%rbp)
	movq $0, F(%rbp)

face_loop:
	mov F(%rbp), %rax
	cmp N(%rbp), %rax
	jg face_done

	/* ---- reconstruct cell F-1 (J=0, right states) and cell F (J=1, left states) ---- */
	movq $0, J(%rbp)
cell_loop:
	mov F(%rbp), %rax
	add J(%rbp), %rax
	sub $1, %rax
	mov %rax, C(%rbp)
	add $3, %rax
	imul $56, %rax
	add Q(%rbp), %rax
	mov %rax, %rbx                 /* rbx = &q[cell c][0] */
	mov J(%rbp), %rax
	imul $56, %rax
	mov %rax, JOFF(%rbp)

	/* flattening coefficient */
	movsd 88(%rbx), %xmm0          /* p(c+1) */
	subsd -24(%rbx), %xmm0         /* - p(c-1) */
	andpd ABSM(%rip), %xmm0        /* d1 */
	movsd 144(%rbx), %xmm1         /* p(c+2) */
	subsd -80(%rbx), %xmm1         /* - p(c-2) */
	andpd ABSM(%rip), %xmm1        /* d2 */
	maxsd C1E99(%rip), %xmm1
	movapd %xmm0, %xmm2
	divsd %xmm1, %xmm2             /* b */
	movsd 40(%rbx), %xmm3          /* gamma */
	mulsd 32(%rbx), %xmm3          /* gamma*p */
	movapd %xmm0, %xmm4
	divsd %xmm3, %xmm4             /* z */
	movsd C085(%rip), %xmm5
	subsd %xmm2, %xmm5
	divsd C010(%rip), %xmm5
	minsd C1(%rip), %xmm5
	xorpd %xmm6, %xmm6
	maxsd %xmm6, %xmm5             /* a */
	movsd C1(%rip), %xmm6          /* g = 1 */
	movsd 64(%rbx), %xmm7          /* u(c+1) */
	ucomisd 8(%rbx), %xmm7         /* compare with u(c) */
	jae flat_nog
	movsd C075(%rip), %xmm6
	subsd %xmm4, %xmm6
	divsd C050(%rip), %xmm6
	minsd C1(%rip), %xmm6
	maxsd %xmm5, %xmm6             /* g */
flat_nog:
	minsd C1(%rip), %xmm6
	movsd %xmm6, FLAT(%rbp)

	/* ---- reconstruct all 7 variables ---- */
	movq $0, K(%rbp)
var_loop:
	mov K(%rbp), %rax
	lea (%rbx,%rax,8), %r8         /* &q[c][k] */
	mov K(%rbp), %rax
	shl $3, %rax
	add JOFF(%rbp), %rax
	mov %rax, %r10                 /* byte offset of (J,K) in LSB/RSB */

	movsd -112(%r8), %xmm0
	movsd %xmm0, SV0(%rbp)
	movsd -56(%r8), %xmm0
	movsd %xmm0, SV1(%rbp)
	movsd (%r8), %xmm0
	movsd %xmm0, SV2(%rbp)
	movsd 56(%r8), %xmm0
	movsd %xmm0, SV3(%rbp)
	movsd 112(%r8), %xmm0
	movsd %xmm0, SV4(%rbp)

	LIN tabR1, RC0
	LIN tabR2, RC1
	LIN tabR3, RC2
	LIN tabL1, LC0
	LIN tabL2, LC1
	LIN tabL3, LC2

	QUAD ca1, cb1, BT0
	QUAD ca2, cb2, BT1
	QUAD ca3, cb3, BT2

	/* tau = |b1 - b3| */
	movsd BT0(%rbp), %xmm0
	subsd BT2(%rbp), %xmm0
	andpd ABSM(%rip), %xmm0
	movsd %xmm0, TAU(%rbp)

	/* c_k = 1 + tau/(b_k + 1e-36) */
	movsd BT0(%rbp), %xmm1
	addsd C1E36(%rip), %xmm1
	movsd TAU(%rbp), %xmm0
	divsd %xmm1, %xmm0
	addsd C1(%rip), %xmm0
	movsd %xmm0, CW0(%rbp)

	movsd BT1(%rbp), %xmm1
	addsd C1E36(%rip), %xmm1
	movsd TAU(%rbp), %xmm0
	divsd %xmm1, %xmm0
	addsd C1(%rip), %xmm0
	movsd %xmm0, CW1(%rbp)

	movsd BT2(%rbp), %xmm1
	addsd C1E36(%rip), %xmm1
	movsd TAU(%rbp), %xmm0
	divsd %xmm1, %xmm0
	addsd C1(%rip), %xmm0
	movsd %xmm0, CW2(%rbp)

	/* right reconstruction r = sum(wR_k c_k R_k) / sum(wR_k c_k) */
	movsd CW0(%rbp), %xmm2
	mulsd WR0(%rip), %xmm2
	movsd CW1(%rbp), %xmm3
	mulsd WR1(%rip), %xmm3
	movsd CW2(%rbp), %xmm4
	mulsd WR2(%rip), %xmm4
	movapd %xmm2, %xmm5
	addsd %xmm3, %xmm5
	addsd %xmm4, %xmm5
	movsd RC0(%rbp), %xmm6
	mulsd %xmm2, %xmm6
	movsd RC1(%rbp), %xmm7
	mulsd %xmm3, %xmm7
	addsd %xmm7, %xmm6
	movsd RC2(%rbp), %xmm7
	mulsd %xmm4, %xmm7
	addsd %xmm7, %xmm6
	divsd %xmm5, %xmm6
	movsd %xmm6, RV(%rbp)

	/* left reconstruction l */
	movsd CW0(%rbp), %xmm2
	mulsd WL0(%rip), %xmm2
	movsd CW1(%rbp), %xmm3
	mulsd WL1(%rip), %xmm3
	movsd CW2(%rbp), %xmm4
	mulsd WL2(%rip), %xmm4
	movapd %xmm2, %xmm5
	addsd %xmm3, %xmm5
	addsd %xmm4, %xmm5
	movsd LC0(%rbp), %xmm6
	mulsd %xmm2, %xmm6
	movsd LC1(%rbp), %xmm7
	mulsd %xmm3, %xmm7
	addsd %xmm7, %xmm6
	movsd LC2(%rbp), %xmm7
	mulsd %xmm4, %xmm7
	addsd %xmm7, %xmm6
	divsd %xmm5, %xmm6
	movsd %xmm6, LV(%rbp)

	/* flattening blend: l = flat*l + (1-flat)*s2, same for r */
	movsd FLAT(%rbp), %xmm7
	movsd C1(%rip), %xmm8
	subsd %xmm7, %xmm8
	movsd SV2(%rbp), %xmm9
	mulsd %xmm9, %xmm8
	movsd LV(%rbp), %xmm0
	mulsd %xmm7, %xmm0
	addsd %xmm8, %xmm0             /* l */
	movsd RV(%rbp), %xmm1
	mulsd %xmm7, %xmm1
	addsd %xmm8, %xmm1             /* r */

	/* if (r - s2)*(s2 - l) <= 0 then l = r = s2 */
	movapd %xmm1, %xmm2
	subsd %xmm9, %xmm2
	movapd %xmm9, %xmm3
	subsd %xmm0, %xmm3
	mulsd %xmm3, %xmm2
	xorpd %xmm4, %xmm4
	ucomisd %xmm4, %xmm2
	ja keep_lr
	movapd %xmm9, %xmm0
	movapd %xmm9, %xmm1
keep_lr:
	movsd %xmm0, LSB(%rbp,%r10,1)
	movsd %xmm1, RSB(%rbp,%r10,1)

	addq $1, K(%rbp)
	cmpq $7, K(%rbp)
	jl var_loop

	/* density and pressure floors on both sides */
	mov JOFF(%rbp), %r10
	movsd LSB(%rbp,%r10,1), %xmm0
	maxsd SDEN(%rbp), %xmm0
	movsd %xmm0, LSB(%rbp,%r10,1)
	movsd RSB(%rbp,%r10,1), %xmm0
	maxsd SDEN(%rbp), %xmm0
	movsd %xmm0, RSB(%rbp,%r10,1)
	movsd LSB+32(%rbp,%r10,1), %xmm0
	maxsd SPRES(%rbp), %xmm0
	movsd %xmm0, LSB+32(%rbp,%r10,1)
	movsd RSB+32(%rbp,%r10,1), %xmm0
	maxsd SPRES(%rbp), %xmm0
	movsd %xmm0, RSB+32(%rbp,%r10,1)

	addq $1, J(%rbp)
	cmpq $2, J(%rbp)
	jl cell_loop

	/* ---- Riemann flux at face F: L = RS[0] (cell F-1), R = LS[1] (cell F) ---- */
	leaq RSB(%rbp), %r12
	leaq LSB+56(%rbp), %r13

	movsd 0(%r12), %xmm0
	minsd 0(%r13), %xmm0
	minsd 32(%r12), %xmm0
	minsd 32(%r13), %xmm0
	ucomisd TINY(%rbp), %xmm0
	jb zero_flux

	/* sound speeds */
	movsd 40(%r12), %xmm0
	mulsd 32(%r12), %xmm0
	divsd 0(%r12), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, CL(%rbp)
	movsd 40(%r13), %xmm0
	mulsd 32(%r13), %xmm0
	divsd 0(%r13), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, CR(%rbp)

	/* SL = min(uL - cL, uR - cR) */
	movsd 8(%r12), %xmm0
	subsd CL(%rbp), %xmm0
	movsd 8(%r13), %xmm1
	subsd CR(%rbp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SLS(%rbp)

	/* SR = max(uL + cL, uR + cR) */
	movsd 8(%r12), %xmm0
	addsd CL(%rbp), %xmm0
	movsd 8(%r13), %xmm1
	addsd CR(%rbp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SRS(%rbp)

	BUILD_STATE %r12, UL, FL
	BUILD_STATE %r13, UR, FR

	xorpd %xmm15, %xmm15
	cmpq $0, HY(%rbp)
	je normal_sel
	movq SH(%rbp), %rax
	movq F(%rbp), %rcx
	cmpq $0, (%rax,%rcx,8)
	jne hybrid_sel
	cmpq $0, 8(%rax,%rcx,8)
	jne hybrid_sel

normal_sel:
	movsd SLS(%rbp), %xmm0
	ucomisd %xmm15, %xmm0
	jae use_L
	movsd SRS(%rbp), %xmm0
	ucomisd %xmm15, %xmm0
	jb use_R
	jmp hllc

hybrid_sel:
	movsd SLS(%rbp), %xmm0
	ucomisd %xmm15, %xmm0
	ja use_L
	movsd SRS(%rbp), %xmm0
	ucomisd %xmm15, %xmm0
	jb use_R
	movsd SRS(%rbp), %xmm0
	mulsd SLS(%rbp), %xmm0         /* SR*SL */
	movsd SRS(%rbp), %xmm1
	subsd SLS(%rbp), %xmm1         /* SR-SL */
	HLLV 0
	HLLV 8
	HLLV 16
	HLLV 24
	HLLV 32
	jmp after_flux

use_L:
	COPYF FL, FO
	jmp after_flux

use_R:
	COPYF FR, FO
	jmp after_flux

zero_flux:
	ZEROF FO
	jmp after_flux

hllc:
	/* lm = rhoL*(SL-uL), rm = rhoR*(SR-uR) */
	movsd SLS(%rbp), %xmm0
	subsd 8(%r12), %xmm0
	mulsd 0(%r12), %xmm0
	movsd %xmm0, LM(%rbp)
	movsd SRS(%rbp), %xmm0
	subsd 8(%r13), %xmm0
	mulsd 0(%r13), %xmm0
	movsd %xmm0, RM(%rbp)

	/* qs = (rm*uR - lm*uL + pL - pR)/(rm - lm) */
	movsd RM(%rbp), %xmm2
	mulsd 8(%r13), %xmm2
	movsd LM(%rbp), %xmm3
	mulsd 8(%r12), %xmm3
	subsd %xmm3, %xmm2
	addsd 32(%r12), %xmm2
	subsd 32(%r13), %xmm2
	movsd RM(%rbp), %xmm4
	subsd LM(%rbp), %xmm4
	divsd %xmm4, %xmm2
	movsd %xmm2, QS(%rbp)

	/* ps = lm*(qs-uL) + pL */
	movapd %xmm2, %xmm5
	subsd 8(%r12), %xmm5
	mulsd LM(%rbp), %xmm5
	addsd 32(%r12), %xmm5
	movsd %xmm5, PS(%rbp)

	/* choose K */
	xorpd %xmm15, %xmm15
	ucomisd %xmm15, %xmm2
	jae hllc_L
	movq %r13, %r14
	movsd SRS(%rbp), %xmm6
	leaq UR(%rbp), %r15
	leaq FR(%rbp), %rbx
	jmp hllc_cont
hllc_L:
	movq %r12, %r14
	movsd SLS(%rbp), %xmm6
	leaq UL(%rbp), %r15
	leaq FL(%rbp), %rbx
hllc_cont:
	movsd %xmm6, SK(%rbp)

	/* nk = S - uK, dk = S - qs, a = nk/dk */
	movapd %xmm6, %xmm0
	subsd 8(%r14), %xmm0
	movsd %xmm0, NK(%rbp)
	movapd %xmm6, %xmm1
	subsd QS(%rbp), %xmm1
	movsd %xmm1, DK(%rbp)
	movapd %xmm0, %xmm7
	divsd %xmm1, %xmm7
	movsd %xmm7, AK(%rbp)

	/* Us[0] = rhoK*a */
	movsd 0(%r14), %xmm8
	mulsd %xmm7, %xmm8
	movsd %xmm8, US+0(%rbp)
	/* Us[1] = Us[0]*qs */
	movapd %xmm8, %xmm9
	mulsd QS(%rbp), %xmm9
	movsd %xmm9, US+8(%rbp)
	/* Us[2] = UK[2]*a */
	movsd 16(%r15), %xmm8
	mulsd %xmm7, %xmm8
	movsd %xmm8, US+16(%rbp)
	/* Us[3] = UK[3]*a */
	movsd 24(%r15), %xmm8
	mulsd %xmm7, %xmm8
	movsd %xmm8, US+24(%rbp)
	/* Us[4] = (UK[4]*nk + ps*qs - pK*uK)/dk */
	movsd 32(%r15), %xmm8
	mulsd NK(%rbp), %xmm8
	movsd PS(%rbp), %xmm9
	mulsd QS(%rbp), %xmm9
	addsd %xmm9, %xmm8
	movsd 32(%r14), %xmm9
	mulsd 8(%r14), %xmm9
	subsd %xmm9, %xmm8
	divsd DK(%rbp), %xmm8
	movsd %xmm8, US+32(%rbp)

	/* F = F_K + S*(Us - UK) */
	movsd SK(%rbp), %xmm10
	HLLCF 0
	HLLCF 8
	HLLCF 16
	HLLCF 24
	HLLCF 32
	jmp after_flux

after_flux:
	/* artificial viscosity */
	xorpd %xmm1, %xmm1
	movsd CVIS(%rbp), %xmm0
	ucomisd %xmm1, %xmm0
	je store_flux
	mov F(%rbp), %rax
	add $2, %rax
	imul $56, %rax
	add Q(%rbp), %rax
	mov %rax, %r14                 /* A = cell F-1 of q */
	mov F(%rbp), %rax
	add $3, %rax
	imul $56, %rax
	add Q(%rbp), %rax
	mov %rax, %r15                 /* B = cell F of q */
	BUILD_STATE %r14, UL, FL
	BUILD_STATE %r15, UR, FR
	movsd 8(%r14), %xmm0
	subsd 8(%r15), %xmm0
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd CVIS(%rbp), %xmm0        /* nu */
	VISC 0
	VISC 8
	VISC 16
	VISC 24
	VISC 32

store_flux:
	mov F(%rbp), %rax
	lea (%rax,%rax,4), %rax        /* 5*F */
	mov FX(%rbp), %rdx
	STOREF 0
	STOREF 8
	STOREF 16
	STOREF 24
	STOREF 32
	addq $1, F(%rbp)
	jmp face_loop

face_done:
	mov %rbp, %rsp
	pop %rbp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size ni_faceflux, .-ni_faceflux

	.section .note.GNU-stack,"",@progbits
