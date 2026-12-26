/* spark_faceflux -- flattened WENO reconstruction + HLLC / hybrid HLL face fluxes.
   GNU as, AT&T syntax, x86-64 System V. */
	.section .rodata
	.align 16
.Lc_abs:	.quad 0x7fffffffffffffff
		.quad 0x7fffffffffffffff
.Lc_eta:	.double 1e-99
.Lc_e36:	.double 1e-36
.Lc_one:	.quad 0x3ff0000000000000	/* 1.0        */
.Lc_half:	.quad 0x3fe0000000000000	/* 0.5        */
.Lc_c1312:	.quad 0x3ff1555555555555	/* 13/12      */
.Lc_quar:	.quad 0x3fd0000000000000	/* 1/4        */
.Lc_third:	.quad 0x3fd5555555555555	/* 1/3        */
.Lc_m16:	.quad 0xbfc5555555555555	/* -1/6       */
.Lc_f56:	.quad 0x3feaaaaaaaaaaaab	/* 5/6        */
.Lc_m76:	.quad 0xbff2aaaaaaaaaaab	/* -7/6       */
.Lc_e116:	.quad 0x3ffd555555555555	/* 11/6       */
.Lc_g1:		.quad 0x3fb999999999999a	/* 0.1        */
.Lc_g2:		.quad 0x3fe3333333333333	/* 0.6        */
.Lc_g3:		.quad 0x3fd3333333333333	/* 0.3        */
.Lc_p85:	.quad 0x3feb333333333333	/* 0.85       */
.Lc_p75:	.quad 0x3fe8000000000000	/* 0.75       */
.Lc_d85:	.quad 0x3fb9999999999998	/* 0.85-0.75  */

	.text
	.p2align 4
	.globl spark_faceflux
	.type spark_faceflux, @function

/* stack frame offsets (bytes from rbp) */
	.equ VL, 0			/* left state  (7 doubles)   */
	.equ VR, 56			/* right state (7 doubles)   */
	.equ FA, 112
	.equ FB, 120
	.equ FC, 128
	.equ QP, 136
	.equ QM, 144
	.equ S0, 152
	.equ S1, 160
	.equ S2, 168
	.equ S3, 176
	.equ S4, 184
	.equ SLP, 192			/* S_L           */
	.equ SRP, 200			/* S_R           */
	.equ QST, 208			/* q*            */
	.equ PST, 216			/* p*            */
	.equ DLP, 224			/* D_L           */
	.equ DRP, 232			/* D_R           */
	.equ NLP, 240			/* N_L           */
	.equ NRP, 248			/* N_R           */
	.equ ELP, 256			/* E_L           */
	.equ ERP, 264			/* E_R           */
	.equ FLB, 272			/* F_L  (5)      */
	.equ FRB, 312			/* F_R  (5)      */
	.equ DUL, 352			/* U*_L-U_L (5)  */
	.equ DUR, 392			/* U*_R-U_R (5)  */
	.equ FTV, 432			/* f~ storage(4) */
	.equ DUU, 464			/* U_R-U_L  (5)  */
	.equ SRSQ, 504			/* S_R*S_L       */
	.equ DENH, 512			/* S_R-S_L       */

spark_faceflux:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $528, %rsp
	mov %rsp, %rbp

	movsd %xmm0, %xmm12		/* tiny      */
	movsd %xmm1, %xmm13		/* smalldens */
	movsd %xmm2, %xmm14		/* smallpres */
	movsd %xmm3, %xmm15		/* cvisc     */

	mov %rsi, %r12			/* q base; ptA = &q[7*(f+3)], f=0 */
	lea 168(%r12), %r12
	mov %rcx, %rsi			/* hybrid */
	mov %rdx, %r14			/* shock  */
	mov %r8, %r15			/* flux   */
	lea 1(%rdi), %rdi		/* n+1 faces */

.Lfloop:
	/* ---------------- flattening: f~_j, j = f-2 .. f+1 ---------------- */
	lea -56(%r12), %r10
	lea FTV(%rbp), %r11
	mov $4, %ecx
.Lft:
	movsd 88(%r10), %xmm0		/* p_{j+1} */
	subsd -24(%r10), %xmm0		/* - p_{j-1} */
	andpd .Lc_abs(%rip), %xmm0	/* Dp_j */
	movsd 144(%r10), %xmm1		/* p_{j+2} */
	subsd -80(%r10), %xmm1		/* - p_{j-2} */
	andpd .Lc_abs(%rip), %xmm1
	maxsd .Lc_eta(%rip), %xmm1	/* max(eta, |dp2|) */
	movapd %xmm0, %xmm2
	divsd %xmm1, %xmm2		/* b_j */
	movsd 40(%r10), %xmm3		/* gamma_j */
	mulsd 32(%r10), %xmm3		/* gamma_j * p_j */
	divsd %xmm3, %xmm0		/* Z_j */
	movsd .Lc_p85(%rip), %xmm4
	subsd %xmm2, %xmm4		/* 0.85 - b */
	divsd .Lc_d85(%rip), %xmm4
	minsd .Lc_one(%rip), %xmm4
	pxor %xmm5, %xmm5
	maxsd %xmm5, %xmm4		/* a_j */
	movsd .Lc_p75(%rip), %xmm5
	subsd %xmm0, %xmm5		/* 0.75 - Z */
	addsd %xmm5, %xmm5		/* / 0.5 */
	minsd .Lc_one(%rip), %xmm5
	movsd 64(%r10), %xmm6		/* u_{j+1} */
	comisd -48(%r10), %xmm6		/* vs u_{j-1} */
	jnb .Lft1
	maxsd %xmm5, %xmm4
	jmp .Lft2
.Lft1:
	movsd .Lc_one(%rip), %xmm4
.Lft2:
	movsd %xmm4, (%r11)
	add $8, %r11
	add $56, %r10
	dec %ecx
	jnz .Lft

	movsd FTV(%rbp), %xmm0
	minsd FTV+8(%rbp), %xmm0
	minsd FTV+16(%rbp), %xmm0
	movsd %xmm0, FA(%rbp)		/* f_A = min(f~_{f-2},f~_{f-1},f~_f) */
	movsd FTV+8(%rbp), %xmm0
	minsd FTV+16(%rbp), %xmm0
	minsd FTV+24(%rbp), %xmm0
	movsd %xmm0, FB(%rbp)		/* f_B = min(f~_{f-1},f~_f,f~_{f+1}) */

	/* ------- reconstruction: cell A -> Q+ (VL), cell B -> Q- (VR) ------- */
	xor %ecx, %ecx
.Lcell:
	test %ecx, %ecx
	jnz .LcelB
	mov %r12, %r13
	movsd FA(%rbp), %xmm0
	movsd %xmm0, FC(%rbp)
	lea VL(%rbp), %r11
	jmp .Lcelgo
.LcelB:
	lea 56(%r12), %r13
	movsd FB(%rbp), %xmm0
	movsd %xmm0, FC(%rbp)
	lea VR(%rbp), %r11
.Lcelgo:
	xor %eax, %eax
.Lvar:
	xor %edx, %edx
.Ldir:
	mov %r13, %r9
	add %rax, %r9
	mov $-112, %r8
	mov $56, %r10
	test %edx, %edx
	jz .Ldfwd
	neg %r8
	neg %r10		/* dir=1: load mirrored (q-_C = WENO+(reversed)) */
.Ldfwd:
	movsd (%r9,%r8), %xmm0
	add %r10, %r8
	movsd (%r9,%r8), %xmm1
	add %r10, %r8
	movsd (%r9,%r8), %xmm2
	add %r10, %r8
	movsd (%r9,%r8), %xmm3
	add %r10, %r8
	movsd (%r9,%r8), %xmm4
	/* WENO+ on s_{-2..2} = xmm0..4 ; result -> xmm6 */
	movsd %xmm0, S0(%rbp)
	movsd %xmm1, S1(%rbp)
	movsd %xmm2, S2(%rbp)
	movsd %xmm3, S3(%rbp)
	movsd %xmm4, S4(%rbp)

	movapd %xmm0, %xmm5
	movapd %xmm1, %xmm6
	addsd %xmm6, %xmm6
	subsd %xmm6, %xmm5		/* d1 */
	movapd %xmm1, %xmm6
	addsd %xmm6, %xmm6
	addsd %xmm6, %xmm6		/* 4 s_{-1} */
	movapd %xmm0, %xmm7
	subsd %xmm6, %xmm7		/* s_{-2} - 4 s_{-1} */
	movapd %xmm2, %xmm8
	addsd %xmm8, %xmm8
	addsd %xmm2, %xmm8		/* 3 s_0 */
	addsd %xmm8, %xmm7		/* c1 */
	mulsd %xmm5, %xmm5
	mulsd .Lc_c1312(%rip), %xmm5
	mulsd %xmm7, %xmm7
	mulsd .Lc_quar(%rip), %xmm7
	addsd %xmm7, %xmm5		/* beta1 */
	movapd %xmm5, %xmm8

	movapd %xmm1, %xmm5
	movapd %xmm2, %xmm6
	addsd %xmm6, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm3, %xmm5		/* d2 */
	subsd %xmm3, %xmm1		/* c2 */
	mulsd %xmm5, %xmm5
	mulsd .Lc_c1312(%rip), %xmm5
	mulsd %xmm1, %xmm1
	mulsd .Lc_quar(%rip), %xmm1
	addsd %xmm1, %xmm5		/* beta2 */
	movapd %xmm5, %xmm9

	movapd %xmm2, %xmm5
	movapd %xmm3, %xmm6
	addsd %xmm6, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm4, %xmm5		/* d3 */
	movapd %xmm2, %xmm6
	addsd %xmm6, %xmm6
	addsd %xmm2, %xmm6		/* 3 s_0 */
	movapd %xmm3, %xmm7
	addsd %xmm7, %xmm7
	addsd %xmm7, %xmm7		/* 4 s_1 */
	subsd %xmm7, %xmm6
	addsd %xmm4, %xmm6		/* c3 */
	mulsd %xmm5, %xmm5
	mulsd .Lc_c1312(%rip), %xmm5
	mulsd %xmm6, %xmm6
	mulsd .Lc_quar(%rip), %xmm6
	addsd %xmm6, %xmm5		/* beta3 */
	movapd %xmm5, %xmm10

	movapd %xmm8, %xmm5
	subsd %xmm10, %xmm5
	andpd .Lc_abs(%rip), %xmm5	/* tau5 */
	movapd %xmm5, %xmm11

	movapd %xmm8, %xmm5
	addsd .Lc_e36(%rip), %xmm5
	movapd %xmm11, %xmm0
	divsd %xmm5, %xmm0
	movapd %xmm9, %xmm5
	addsd .Lc_e36(%rip), %xmm5
	movapd %xmm11, %xmm1
	divsd %xmm5, %xmm1
	movapd %xmm10, %xmm5
	addsd .Lc_e36(%rip), %xmm5
	movapd %xmm11, %xmm2
	divsd %xmm5, %xmm2
	addsd .Lc_one(%rip), %xmm0
	mulsd .Lc_g1(%rip), %xmm0	/* a1 */
	addsd .Lc_one(%rip), %xmm1
	mulsd .Lc_g2(%rip), %xmm1	/* a2 */
	addsd .Lc_one(%rip), %xmm2
	mulsd .Lc_g3(%rip), %xmm2	/* a3 */
	movapd %xmm0, %xmm5
	addsd %xmm1, %xmm5
	addsd %xmm2, %xmm5
	divsd %xmm5, %xmm0		/* w1 */
	divsd %xmm5, %xmm1		/* w2 */
	divsd %xmm5, %xmm2		/* w3 */

	movsd S0(%rbp), %xmm3
	mulsd .Lc_third(%rip), %xmm3
	movsd S1(%rbp), %xmm4
	mulsd .Lc_m76(%rip), %xmm4
	addsd %xmm4, %xmm3
	movsd S2(%rbp), %xmm4
	mulsd .Lc_e116(%rip), %xmm4
	addsd %xmm4, %xmm3		/* P1 */
	movapd %xmm3, %xmm5

	movsd S1(%rbp), %xmm3
	mulsd .Lc_m16(%rip), %xmm3
	movsd S2(%rbp), %xmm4
	mulsd .Lc_f56(%rip), %xmm4
	addsd %xmm4, %xmm3
	movsd S3(%rbp), %xmm4
	mulsd .Lc_third(%rip), %xmm4
	addsd %xmm4, %xmm3		/* P2 */
	movapd %xmm3, %xmm6

	movsd S2(%rbp), %xmm3
	mulsd .Lc_third(%rip), %xmm3
	movsd S3(%rbp), %xmm4
	mulsd .Lc_f56(%rip), %xmm4
	addsd %xmm4, %xmm3
	movsd S4(%rbp), %xmm4
	mulsd .Lc_m16(%rip), %xmm4
	addsd %xmm4, %xmm3		/* P3 */

	mulsd %xmm0, %xmm5		/* w1*P1 */
	mulsd %xmm1, %xmm6		/* w2*P2 */
	mulsd %xmm2, %xmm3		/* w3*P3 */
	addsd %xmm6, %xmm5
	addsd %xmm3, %xmm5		/* raw */

	movsd FC(%rbp), %xmm6
	movsd S2(%rbp), %xmm3
	movsd .Lc_one(%rip), %xmm4
	subsd %xmm6, %xmm4		/* 1 - f_C */
	mulsd %xmm4, %xmm3
	mulsd %xmm5, %xmm6
	addsd %xmm3, %xmm6		/* result */

	test %edx, %edx
	jnz .Ldq
	movsd %xmm6, QP(%rbp)
	jmp .Ldn
.Ldq:
	movsd %xmm6, QM(%rbp)
.Ldn:
	inc %edx
	cmp $2, %edx
	jb .Ldir

	/* limiter: (qp-q0)*(q0-qm) <= 0 -> q0 */
	movsd QP(%rbp), %xmm0
	movsd QM(%rbp), %xmm1
	movsd S2(%rbp), %xmm2
	movsd %xmm2, %xmm3
	subsd %xmm2, %xmm0		/* qp - q0 */
	subsd %xmm1, %xmm2		/* q0 - qm */
	mulsd %xmm2, %xmm0
	pxor %xmm4, %xmm4
	comisd %xmm4, %xmm0
	ja .Lnolim
	movsd %xmm3, %xmm6
	jmp .Lstv
.Lnolim:
	test %ecx, %ecx
	jnz .Lstm
	movsd QP(%rbp), %xmm6		/* cell A uses q+ */
	jmp .Lstv
.Lstm:
	movsd QM(%rbp), %xmm6		/* cell B uses q- */
.Lstv:
	movsd %xmm6, (%r11,%rax)
	add $8, %rax
	cmp $56, %rax
	jb .Lvar
	inc %ecx
	cmp $2, %ecx
	jb .Lcell

	/* ---------------- face states with floors ---------------- */
	movsd VL(%rbp), %xmm0
	maxsd %xmm13, %xmm0
	movsd %xmm0, VL(%rbp)
	movsd VL+32(%rbp), %xmm0
	maxsd %xmm14, %xmm0
	movsd %xmm0, VL+32(%rbp)
	movsd VR(%rbp), %xmm0
	maxsd %xmm13, %xmm0
	movsd %xmm0, VR(%rbp)
	movsd VR+32(%rbp), %xmm0
	maxsd %xmm14, %xmm0
	movsd %xmm0, VR+32(%rbp)

	/* -------- tau guard: zero flux if 0 < rho_s or p_s < tiny -------- */
	movsd VL(%rbp), %xmm0
	movsd VL+32(%rbp), %xmm1
	unpcklpd %xmm1, %xmm0
	movsd VR(%rbp), %xmm1
	movsd VR+32(%rbp), %xmm2
	unpcklpd %xmm2, %xmm1
	punpcklqdq %xmm1, %xmm0		/* [rhoL,pL,rhoR,pR] */
	pxor %xmm6, %xmm6
	movapd %xmm12, %xmm5
	shufpd $0, %xmm5, %xmm5
	movapd %xmm0, %xmm1
	cmpltpd %xmm5, %xmm1		/* x < tau */
	movapd %xmm0, %xmm2
	cmpgtpd %xmm6, %xmm2		/* x > 0 */
	andpd %xmm2, %xmm1
	movmskpd %xmm1, %eax
	test %eax, %eax
	jne .Lzflux

	/* ---------------- energies ---------------- */
	movsd VL+8(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	movsd VL+16(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd VL+24(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd VL(%rbp), %xmm0
	mulsd .Lc_half(%rip), %xmm0
	addsd VL+48(%rbp), %xmm0
	movsd %xmm0, ELP(%rbp)

	movsd VR+8(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	movsd VR+16(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd VR+24(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd VR(%rbp), %xmm0
	mulsd .Lc_half(%rip), %xmm0
	addsd VR+48(%rbp), %xmm0
	movsd %xmm0, ERP(%rbp)

	/* ---------------- sound speeds, S_L, S_R ---------------- */
	movsd VL+40(%rbp), %xmm0
	mulsd VL+32(%rbp), %xmm0
	divsd VL(%rbp), %xmm0
	sqrtsd %xmm0, %xmm0
	movapd %xmm0, %xmm5		/* cL */
	movsd VR+40(%rbp), %xmm1
	mulsd VR+32(%rbp), %xmm1
	divsd VR(%rbp), %xmm1
	sqrtsd %xmm1, %xmm1		/* cR */
	movsd VL+8(%rbp), %xmm2
	subsd %xmm5, %xmm2
	movsd VR+8(%rbp), %xmm3
	subsd %xmm1, %xmm3
	minsd %xmm3, %xmm2
	movsd %xmm2, SLP(%rbp)
	movsd VL+8(%rbp), %xmm2
	addsd %xmm5, %xmm2
	movsd VR+8(%rbp), %xmm3
	addsd %xmm1, %xmm3
	maxsd %xmm3, %xmm2
	movsd %xmm2, SRP(%rbp)

	/* ---------------- physical fluxes F_L, F_R ---------------- */
	movsd VL(%rbp), %xmm0
	mulsd VL+8(%rbp), %xmm0
	movsd %xmm0, FLB(%rbp)
	movsd VL+8(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	mulsd VL(%rbp), %xmm1
	addsd VL+32(%rbp), %xmm1
	movsd %xmm1, FLB+8(%rbp)
	movsd VL(%rbp), %xmm2
	mulsd VL+8(%rbp), %xmm2
	mulsd VL+16(%rbp), %xmm2
	movsd %xmm2, FLB+16(%rbp)
	movsd VL(%rbp), %xmm2
	mulsd VL+8(%rbp), %xmm2
	mulsd VL+24(%rbp), %xmm2
	movsd %xmm2, FLB+24(%rbp)
	movsd ELP(%rbp), %xmm3
	addsd VL+32(%rbp), %xmm3
	mulsd VL+8(%rbp), %xmm3
	movsd %xmm3, FLB+32(%rbp)

	movsd VR(%rbp), %xmm0
	mulsd VR+8(%rbp), %xmm0
	movsd %xmm0, FRB(%rbp)
	movsd VR+8(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	mulsd VR(%rbp), %xmm1
	addsd VR+32(%rbp), %xmm1
	movsd %xmm1, FRB+8(%rbp)
	movsd VR(%rbp), %xmm2
	mulsd VR+8(%rbp), %xmm2
	mulsd VR+16(%rbp), %xmm2
	movsd %xmm2, FRB+16(%rbp)
	movsd VR(%rbp), %xmm2
	mulsd VR+8(%rbp), %xmm2
	mulsd VR+24(%rbp), %xmm2
	movsd %xmm2, FRB+24(%rbp)
	movsd ERP(%rbp), %xmm3
	addsd VR+32(%rbp), %xmm3
	mulsd VR+8(%rbp), %xmm3
	movsd %xmm3, FRB+32(%rbp)

	/* ---------------- hybrid & shock? -> HLL, else HLLC ---------------- */
	test %rsi, %rsi
	jz .Lhllc
	mov (%r14), %rax
	or 8(%r14), %rax
	jz .Lhllc

	/* hybrid: local Lax-Friedrichs */
	pxor %xmm1, %xmm1
	movsd SLP(%rbp), %xmm0
	comisd %xmm1, %xmm0
	ja .LmdFL
	movsd SRP(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jb .LmdFR

	movsd VR(%rbp), %xmm0
	subsd VL(%rbp), %xmm0
	movsd %xmm0, DUU(%rbp)
	movsd VR(%rbp), %xmm0
	mulsd VR+8(%rbp), %xmm0
	movsd VL(%rbp), %xmm1
	mulsd VL+8(%rbp), %xmm1
	subsd %xmm1, %xmm0
	movsd %xmm0, DUU+8(%rbp)
	movsd VR(%rbp), %xmm0
	mulsd VR+16(%rbp), %xmm0
	movsd VL(%rbp), %xmm1
	mulsd VL+16(%rbp), %xmm1
	subsd %xmm1, %xmm0
	movsd %xmm0, DUU+16(%rbp)
	movsd VR(%rbp), %xmm0
	mulsd VR+24(%rbp), %xmm0
	movsd VL(%rbp), %xmm1
	mulsd VL+24(%rbp), %xmm1
	subsd %xmm1, %xmm0
	movsd %xmm0, DUU+24(%rbp)
	movsd ERP(%rbp), %xmm0
	subsd ELP(%rbp), %xmm0
	movsd %xmm0, DUU+32(%rbp)

	movsd SRP(%rbp), %xmm0
	mulsd SLP(%rbp), %xmm0
	movsd %xmm0, SRSQ(%rbp)
	movsd SRP(%rbp), %xmm1
	subsd SLP(%rbp), %xmm1
	movsd %xmm1, DENH(%rbp)
	xor %ecx, %ecx
.Lhl:
	movsd FLB(%rbp,%rcx), %xmm1
	mulsd SRP(%rbp), %xmm1
	movsd FRB(%rbp,%rcx), %xmm2
	mulsd SLP(%rbp), %xmm2
	subsd %xmm2, %xmm1
	movsd DUU(%rbp,%rcx), %xmm2
	mulsd SRSQ(%rbp), %xmm2
	addsd %xmm2, %xmm1
	divsd DENH(%rbp), %xmm1
	movsd %xmm1, (%r15,%rcx)
	add $8, %rcx
	cmp $40, %rcx
	jb .Lhl
	jmp .Lvisco

.Lhllc:
	movsd SLP(%rbp), %xmm0
	subsd VL+8(%rbp), %xmm0
	movsd %xmm0, NLP(%rbp)
	movsd SRP(%rbp), %xmm1
	subsd VR+8(%rbp), %xmm1
	movsd %xmm1, NRP(%rbp)
	movsd VR(%rbp), %xmm2
	mulsd NRP(%rbp), %xmm2
	movsd VL(%rbp), %xmm3
	mulsd NLP(%rbp), %xmm3
	movsd VR+8(%rbp), %xmm4
	mulsd %xmm2, %xmm4
	movsd VL+8(%rbp), %xmm5
	mulsd %xmm3, %xmm5
	subsd %xmm5, %xmm4
	addsd VL+32(%rbp), %xmm4
	subsd VR+32(%rbp), %xmm4
	movsd %xmm2, %xmm6
	subsd %xmm3, %xmm6
	divsd %xmm6, %xmm4		/* q* */
	movsd %xmm4, QST(%rbp)
	movsd SLP(%rbp), %xmm0
	subsd %xmm4, %xmm0
	movsd %xmm0, DLP(%rbp)
	movsd SRP(%rbp), %xmm1
	subsd %xmm4, %xmm1
	movsd %xmm1, DRP(%rbp)
	movsd %xmm4, %xmm2
	subsd VL+8(%rbp), %xmm2
	movsd VL(%rbp), %xmm3
	mulsd NLP(%rbp), %xmm3
	mulsd %xmm3, %xmm2
	addsd VL+32(%rbp), %xmm2
	movsd %xmm2, PST(%rbp)		/* p* */

	/* U*_L - U_L */
	movsd VL(%rbp), %xmm3
	mulsd NLP(%rbp), %xmm3
	divsd DLP(%rbp), %xmm3		/* rhoL*N_L/D_L */
	movsd %xmm3, %xmm4
	subsd VL(%rbp), %xmm4
	movsd %xmm4, DUL(%rbp)
	movsd %xmm3, %xmm4
	mulsd QST(%rbp), %xmm4
	movsd VL(%rbp), %xmm5
	mulsd VL+8(%rbp), %xmm5
	subsd %xmm5, %xmm4
	movsd %xmm4, DUL+8(%rbp)
	movsd VL+16(%rbp), %xmm4
	mulsd DUL(%rbp), %xmm4
	movsd %xmm4, DUL+16(%rbp)
	movsd VL+24(%rbp), %xmm4
	mulsd DUL(%rbp), %xmm4
	movsd %xmm4, DUL+24(%rbp)
	movsd ELP(%rbp), %xmm4
	mulsd NLP(%rbp), %xmm4
	movsd PST(%rbp), %xmm5
	mulsd QST(%rbp), %xmm5
	addsd %xmm5, %xmm4
	movsd VL+32(%rbp), %xmm5
	mulsd VL+8(%rbp), %xmm5
	subsd %xmm5, %xmm4
	divsd DLP(%rbp), %xmm4
	subsd ELP(%rbp), %xmm4
	movsd %xmm4, DUL+32(%rbp)

	/* U*_R - U_R */
	movsd VR(%rbp), %xmm3
	mulsd NRP(%rbp), %xmm3
	divsd DRP(%rbp), %xmm3
	movsd %xmm3, %xmm4
	subsd VR(%rbp), %xmm4
	movsd %xmm4, DUR(%rbp)
	movsd %xmm3, %xmm4
	mulsd QST(%rbp), %xmm4
	movsd VR(%rbp), %xmm5
	mulsd VR+8(%rbp), %xmm5
	subsd %xmm5, %xmm4
	movsd %xmm4, DUR+8(%rbp)
	movsd VR+16(%rbp), %xmm4
	mulsd DUR(%rbp), %xmm4
	movsd %xmm4, DUR+16(%rbp)
	movsd VR+24(%rbp), %xmm4
	mulsd DUR(%rbp), %xmm4
	movsd %xmm4, DUR+24(%rbp)
	movsd ERP(%rbp), %xmm4
	mulsd NRP(%rbp), %xmm4
	movsd PST(%rbp), %xmm5
	mulsd QST(%rbp), %xmm5
	addsd %xmm5, %xmm4
	movsd VR+32(%rbp), %xmm5
	mulsd VR+8(%rbp), %xmm5
	subsd %xmm5, %xmm4
	divsd DRP(%rbp), %xmm4
	subsd ERP(%rbp), %xmm4
	movsd %xmm4, DUR+32(%rbp)

	/* mode selection */
	pxor %xmm1, %xmm1
	movsd SLP(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jae .LmdFL
	movsd QST(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jae .LmdSLx
	movsd SRP(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jae .LmdSRx
.LmdFR:
	xor %ecx, %ecx
.Lcp1:
	movsd FRB(%rbp,%rcx), %xmm1
	movsd %xmm1, (%r15,%rcx)
	add $8, %rcx
	cmp $40, %rcx
	jb .Lcp1
	jmp .Lvisco
.LmdFL:
	xor %ecx, %ecx
.Lcp2:
	movsd FLB(%rbp,%rcx), %xmm1
	movsd %xmm1, (%r15,%rcx)
	add $8, %rcx
	cmp $40, %rcx
	jb .Lcp2
	jmp .Lvisco
.LmdSLx:
	movsd SLP(%rbp), %xmm0
	xor %ecx, %ecx
.Lcp3:
	movsd FLB(%rbp,%rcx), %xmm1
	movsd DUL(%rbp,%rcx), %xmm2
	mulsd %xmm0, %xmm2
	addsd %xmm2, %xmm1
	movsd %xmm1, (%r15,%rcx)
	add $8, %rcx
	cmp $40, %rcx
	jb .Lcp3
	jmp .Lvisco
.LmdSRx:
	movsd SRP(%rbp), %xmm0
	xor %ecx, %ecx
.Lcp4:
	movsd FRB(%rbp,%rcx), %xmm1
	movsd DUR(%rbp,%rcx), %xmm2
	mulsd %xmm0, %xmm2
	addsd %xmm2, %xmm1
	movsd %xmm1, (%r15,%rcx)
	add $8, %rcx
	cmp $40, %rcx
	jb .Lcp4

.Lvisco:
	/* artificial viscosity: nu = cvisc*max(uA-uB,0) */
	movsd 8(%r12), %xmm0
	subsd 64(%r12), %xmm0
	pxor %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd %xmm15, %xmm0
	/* mass */
	movsd (%r12), %xmm1
	subsd 56(%r12), %xmm1
	mulsd %xmm0, %xmm1
	movsd (%r15), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, (%r15)
	/* x-momentum */
	movsd (%r12), %xmm1
	mulsd 8(%r12), %xmm1
	movsd 56(%r12), %xmm2
	mulsd 64(%r12), %xmm2
	subsd %xmm2, %xmm1
	mulsd %xmm0, %xmm1
	movsd 8(%r15), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, 8(%r15)
	/* energy */
	movsd 8(%r12), %xmm1
	mulsd %xmm1, %xmm1
	movsd 16(%r12), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	movsd 24(%r12), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	mulsd (%r12), %xmm1
	mulsd .Lc_half(%rip), %xmm1
	addsd 48(%r12), %xmm1		/* E_A */
	movsd 64(%r12), %xmm2
	mulsd %xmm2, %xmm2
	movsd 72(%r12), %xmm3
	mulsd %xmm3, %xmm3
	addsd %xmm3, %xmm2
	movsd 80(%r12), %xmm3
	mulsd %xmm3, %xmm3
	addsd %xmm3, %xmm2
	mulsd 56(%r12), %xmm2
	mulsd .Lc_half(%rip), %xmm2
	addsd 104(%r12), %xmm2		/* E_B */
	subsd %xmm2, %xmm1
	mulsd %xmm0, %xmm1
	movsd 32(%r15), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, 32(%r15)

	add $56, %r12
	add $8, %r14
	add $40, %r15
	dec %rdi
	jnz .Lfloop

	add $528, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

.Lzflux:
	pxor %xmm0, %xmm0
	movups %xmm0, (%r15)
	movups %xmm0, 16(%r15)
	movsd %xmm0, 32(%r15)
	jmp .Lvisco

	.size spark_faceflux, .-spark_faceflux
	.section .note.GNU-stack,"",@progbits
