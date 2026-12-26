/* spark_faceflux: flattening + WENO5-style reconstruction + HLL/HLLC flux + artificial viscosity.
 * GNU as, AT&T syntax, x86-64 SysV. Scalar SSE2 only, no calls.
 * Stack frame holds all scalars and arrays. */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---- frame layout (byte offsets from %rsp) ---- */
	.equ S_TINY, 0
	.equ S_SDENS, 8
	.equ S_SPRES, 16
	.equ S_CVISC, 24
	.equ S_HYB, 32
	.equ S_FLUX, 40
	.equ S_DD, 48
	.equ S_FLAT, 56
	.equ S_HLL, 64
	.equ S_CL, 72
	.equ S_CR, 80
	.equ S_SL, 88
	.equ S_SR, 96
	.equ S_QS, 104
	.equ S_NL, 112
	.equ S_DL, 120
	.equ S_NR, 128
	.equ S_DR, 136
	.equ S_PS, 144
	.equ S_AV, 152
	.equ S_EA, 160
	.equ S_EB, 168
	.equ S_W1, 176
	.equ S_W2, 184
	.equ S_W3, 192
	.equ S_B1, 200
	.equ S_B2, 208
	.equ S_B3, 216
	.equ S_TAU, 224
	.equ S_UP, 232
	.equ S_U2L, 240
	.equ S_U2R, 248
	.equ L_R, 256		/* prevp: density */
	.equ L_U, 264		/* x-velocity */
	.equ L_V, 272
	.equ L_W, 280
	.equ L_P, 288		/* pressure */
	.equ L_G, 296		/* gamma */
	.equ L_E, 304		/* rho*e */
	.equ R_R, 312		/* qm */
	.equ R_U, 320
	.equ R_V, 328
	.equ R_W, 336
	.equ R_P, 344
	.equ R_G, 352
	.equ R_E, 360
	.equ QP_R, 368		/* qp */
	.equ QP_P, 400
	.equ AUL, 424
	.equ AUR, 464
	.equ AFL, 504
	.equ AFR, 544
	.equ AUS, 584
	.equ FRAME, 640

/* ---- macros ---- */

/* flattening body for ii = c+k; rax = &Q(c,0); xmm15 = running min */
	.macro FLATK k
	movsd (56*(\k+1)+32)(%rax), %xmm0
	subsd (56*(\k-1)+32)(%rax), %xmm0
	andpd ABSMASK(%rip), %xmm0		/* ad */
	movsd (56*(\k+2)+32)(%rax), %xmm1
	subsd (56*(\k-2)+32)(%rax), %xmm1
	andpd ABSMASK(%rip), %xmm1		/* ad2 */
	movsd C1EM99(%rip), %xmm2
	maxsd %xmm2, %xmm1			/* ad2>1e-99 ? ad2 : 1e-99 */
	movapd %xmm0, %xmm4
	divsd %xmm1, %xmm4			/* beta */
	movsd (56*(\k)+40)(%rax), %xmm5
	mulsd (56*(\k)+32)(%rax), %xmm5
	movapd %xmm0, %xmm6
	divsd %xmm5, %xmm6			/* z */
	movsd C085(%rip), %xmm7
	subsd %xmm4, %xmm7
	divsd S_DD(%rsp), %xmm7
	minsd C1(%rip), %xmm7
	maxsd C0(%rip), %xmm7			/* f */
	movsd (56*(\k-1)+8)(%rax), %xmm8	/* u(ii-1) */
	ucomisd (56*(\k+1)+8)(%rax), %xmm8	/* u(ii-1) > u(ii+1) */
	ja .Lft\@
	movsd C1(%rip), %xmm7
	jmp .Lfe\@
.Lft\@:
	movsd C075(%rip), %xmm9
	subsd %xmm6, %xmm9
	divsd C05(%rip), %xmm9
	minsd C1(%rip), %xmm9			/* fz */
	maxsd %xmm9, %xmm7
.Lfe\@:
	minsd %xmm7, %xmm15
	.endm

/* copy 3-state side: U array, F array, u2 slot; base = state block */
	.macro SIDE base, U, F, U2
	movsd (\base+8)(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd (\base+16)(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd (\base+24)(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, (\U2)(%rsp)		/* u2 */
	movsd (\base)(%rsp), %xmm1		/* rho */
	movsd %xmm1, (\U+0)(%rsp)
	movapd %xmm1, %xmm2
	mulsd (\base+8)(%rsp), %xmm2
	movsd %xmm2, (\U+8)(%rsp)
	movapd %xmm1, %xmm2
	mulsd (\base+16)(%rsp), %xmm2
	movsd %xmm2, (\U+16)(%rsp)
	movapd %xmm1, %xmm2
	mulsd (\base+24)(%rsp), %xmm2
	movsd %xmm2, (\U+24)(%rsp)
	movsd C05(%rip), %xmm2
	mulsd %xmm1, %xmm2
	mulsd (\U2)(%rsp), %xmm2
	addsd (\base+48)(%rsp), %xmm2
	movsd %xmm2, (\U+32)(%rsp)
	movapd %xmm1, %xmm3
	mulsd (\base+8)(%rsp), %xmm3		/* F0 */
	movsd %xmm3, (\F+0)(%rsp)
	movapd %xmm3, %xmm4
	mulsd (\base+8)(%rsp), %xmm4
	addsd (\base+32)(%rsp), %xmm4
	movsd %xmm4, (\F+8)(%rsp)
	movapd %xmm3, %xmm4
	mulsd (\base+16)(%rsp), %xmm4
	movsd %xmm4, (\F+16)(%rsp)
	movapd %xmm3, %xmm4
	mulsd (\base+24)(%rsp), %xmm4
	movsd %xmm4, (\F+24)(%rsp)
	movsd (\U+32)(%rsp), %xmm4
	addsd (\base+32)(%rsp), %xmm4
	mulsd (\base+8)(%rsp), %xmm4
	movsd %xmm4, (\F+32)(%rsp)
	.endm

/* degenerate-state test: if (x < tiny && x > 0) goto zl */
	.macro DEG src, zl
	movsd \src, %xmm0
	movsd S_TINY(%rsp), %xmm1
	ucomisd %xmm0, %xmm1
	jbe .Ldg\@
	xorpd %xmm2, %xmm2
	ucomisd %xmm2, %xmm0
	jbe .Ldg\@
	jmp \zl
.Ldg\@:
	.endm

/* if (x < lim) x = lim */
	.macro CLAMP addr, lim
	movsd \addr, %xmm0
	movsd \lim, %xmm1
	ucomisd %xmm0, %xmm1
	jbe .Lcl\@
	movsd %xmm1, \addr
.Lcl\@:
	.endm

/* copy F from array src (5 doubles) into flux slot, then jump to riemann end */
	.macro COPYF src
	xorl %r9d, %r9d
.Lcp\@:
	movsd (\src)(%rsp,%r9,1), %xmm0
	movsd %xmm0, (%rbx,%r9,1)
	addq $8, %r9
	cmpq $40, %r9
	jne .Lcp\@
	jmp .Lriem_done
	.endm

/* HLLC star-state flux on one side: U array, F array, S slot, n slot, d slot, p slot, u slot */
	.macro HSIDE U, Fa, S, N, D, P, UV
	movsd (\U+0)(%rsp), %xmm0
	mulsd \N(%rsp), %xmm0
	divsd \D(%rsp), %xmm0
	movsd %xmm0, (AUS+0)(%rsp)
	mulsd S_QS(%rsp), %xmm0
	movsd %xmm0, (AUS+8)(%rsp)
	movsd (\U+16)(%rsp), %xmm0
	mulsd \N(%rsp), %xmm0
	divsd \D(%rsp), %xmm0
	movsd %xmm0, (AUS+16)(%rsp)
	movsd (\U+24)(%rsp), %xmm0
	mulsd \N(%rsp), %xmm0
	divsd \D(%rsp), %xmm0
	movsd %xmm0, (AUS+24)(%rsp)
	movsd (\U+32)(%rsp), %xmm0
	mulsd \N(%rsp), %xmm0
	divsd \D(%rsp), %xmm0
	movsd S_PS(%rsp), %xmm1
	mulsd S_QS(%rsp), %xmm1
	movsd \P(%rsp), %xmm2
	mulsd \UV(%rsp), %xmm2
	subsd %xmm2, %xmm1
	divsd \D(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, (AUS+32)(%rsp)
	xorl %r9d, %r9d
.Lhs\@:
	movsd (AUS)(%rsp,%r9,1), %xmm0
	subsd (\U)(%rsp,%r9,1), %xmm0
	mulsd \S(%rsp), %xmm0
	addsd (\Fa)(%rsp,%r9,1), %xmm0
	movsd %xmm0, (%rbx,%r9,1)
	addq $8, %r9
	cmpq $40, %r9
	jne .Lhs\@
	jmp .Lriem_done
	.endm

/* ---- entry ---- */
spark_faceflux:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $FRAME, %rsp

	movq %rdi, %r12			/* n */
	movq %rsi, %r13			/* q */
	movq %rdx, %r14			/* shock */
	movq %rcx, S_HYB(%rsp)
	movq %r8, S_FLUX(%rsp)
	movsd %xmm0, S_TINY(%rsp)
	movsd %xmm1, S_SDENS(%rsp)
	movsd %xmm2, S_SPRES(%rsp)
	movsd %xmm3, S_CVISC(%rsp)
	movsd C085(%rip), %xmm4
	subsd C075(%rip), %xmm4
	movsd %xmm4, S_DD(%rsp)		/* 0.85 - 0.75 */
	movq $-1, %rbp			/* c */

/* ---- per-cell loop, c = -1 .. n ---- */
.Lcell:
	leaq 224(%r13), %rax		/* &Q(c,0) = q + 56*(c+4) */
	movq %rbp, %rcx
	imulq $56, %rcx, %rcx
	addq %rcx, %rax

	/* flattening */
	movsd C1(%rip), %xmm15
	FLATK -1
	FLATK 0
	FLATK 1
	movsd %xmm15, S_FLAT(%rsp)

	/* reconstruction, one pass per variable v (r9 = 8*v) */
	xorl %r9d, %r9d
.Lrv:
	movsd -112(%rax,%r9,1), %xmm0	/* s0 */
	movsd -56(%rax,%r9,1), %xmm1	/* s1 */
	movsd (%rax,%r9,1), %xmm2	/* s2 */
	movsd 56(%rax,%r9,1), %xmm3	/* s3 */
	movsd 112(%rax,%r9,1), %xmm4	/* s4 */

	/* b1 */
	movapd %xmm1, %xmm6
	addsd %xmm6, %xmm6
	movapd %xmm0, %xmm5
	subsd %xmm6, %xmm5
	addsd %xmm2, %xmm5
	mulsd %xmm5, %xmm5
	mulsd C13_12(%rip), %xmm5
	movapd %xmm1, %xmm6
	mulsd C4(%rip), %xmm6
	movapd %xmm0, %xmm7
	subsd %xmm6, %xmm7
	movapd %xmm2, %xmm6
	mulsd C3(%rip), %xmm6
	addsd %xmm6, %xmm7
	mulsd %xmm7, %xmm7
	mulsd C025(%rip), %xmm7
	addsd %xmm7, %xmm5
	movsd %xmm5, S_B1(%rsp)

	/* b2 */
	movapd %xmm2, %xmm6
	addsd %xmm6, %xmm6
	movapd %xmm1, %xmm5
	subsd %xmm6, %xmm5
	addsd %xmm3, %xmm5
	mulsd %xmm5, %xmm5
	mulsd C13_12(%rip), %xmm5
	movapd %xmm1, %xmm7
	subsd %xmm3, %xmm7
	mulsd %xmm7, %xmm7
	mulsd C025(%rip), %xmm7
	addsd %xmm7, %xmm5
	movsd %xmm5, S_B2(%rsp)

	/* b3 */
	movapd %xmm3, %xmm6
	addsd %xmm6, %xmm6
	movapd %xmm2, %xmm5
	subsd %xmm6, %xmm5
	addsd %xmm4, %xmm5
	mulsd %xmm5, %xmm5
	mulsd C13_12(%rip), %xmm5
	movapd %xmm2, %xmm7
	mulsd C3(%rip), %xmm7
	movapd %xmm3, %xmm6
	mulsd C4(%rip), %xmm6
	subsd %xmm6, %xmm7
	addsd %xmm4, %xmm7
	mulsd %xmm7, %xmm7
	mulsd C025(%rip), %xmm7
	addsd %xmm7, %xmm5
	movsd %xmm5, S_B3(%rsp)

	/* tau = |b1 - b3| */
	movsd S_B1(%rsp), %xmm5
	subsd S_B3(%rsp), %xmm5
	andpd ABSMASK(%rip), %xmm5
	movsd %xmm5, S_TAU(%rsp)

	/* w_k = 1 + tau/(b_k + 1e-36) */
	movsd S_B1(%rsp), %xmm5
	addsd C1EM36(%rip), %xmm5
	movsd S_TAU(%rsp), %xmm6
	divsd %xmm5, %xmm6
	addsd C1(%rip), %xmm6
	movsd %xmm6, S_W1(%rsp)

	movsd S_B2(%rsp), %xmm5
	addsd C1EM36(%rip), %xmm5
	movsd S_TAU(%rsp), %xmm6
	divsd %xmm5, %xmm6
	addsd C1(%rip), %xmm6
	movsd %xmm6, S_W2(%rsp)

	movsd S_B3(%rsp), %xmm5
	addsd C1EM36(%rip), %xmm5
	movsd S_TAU(%rsp), %xmm6
	divsd %xmm5, %xmm6
	addsd C1(%rip), %xmm6
	movsd %xmm6, S_W3(%rsp)

	/* up: weights 0.1, 0.6, 0.3 */
	movsd S_W1(%rsp), %xmm5
	mulsd C01(%rip), %xmm5
	movsd S_W2(%rsp), %xmm6
	mulsd C06(%rip), %xmm6
	movsd S_W3(%rsp), %xmm7
	mulsd C03(%rip), %xmm7
	movapd %xmm5, %xmm8
	addsd %xmm6, %xmm8
	addsd %xmm7, %xmm8
	movsd C1(%rip), %xmm9
	divsd %xmm8, %xmm9			/* inv */
	mulsd %xmm9, %xmm5
	mulsd %xmm9, %xmm6
	mulsd %xmm9, %xmm7
	/* P1 -> xmm8 */
	movapd %xmm0, %xmm8
	mulsd C13(%rip), %xmm8
	movapd %xmm1, %xmm10
	mulsd C76(%rip), %xmm10
	subsd %xmm10, %xmm8
	movapd %xmm2, %xmm10
	mulsd C116(%rip), %xmm10
	addsd %xmm10, %xmm8
	mulsd %xmm5, %xmm8
	/* P2 -> xmm9 */
	movapd %xmm2, %xmm9
	mulsd C56(%rip), %xmm9
	movapd %xmm1, %xmm10
	mulsd C16(%rip), %xmm10
	subsd %xmm10, %xmm9
	movapd %xmm3, %xmm10
	mulsd C13(%rip), %xmm10
	addsd %xmm10, %xmm9
	mulsd %xmm6, %xmm9
	/* P3 -> xmm10 */
	movapd %xmm2, %xmm10
	mulsd C13(%rip), %xmm10
	movapd %xmm3, %xmm11
	mulsd C56(%rip), %xmm11
	addsd %xmm11, %xmm10
	movapd %xmm4, %xmm11
	mulsd C16(%rip), %xmm11
	subsd %xmm11, %xmm10
	mulsd %xmm7, %xmm10
	addsd %xmm9, %xmm8
	addsd %xmm10, %xmm8
	/* up = f*up + (1-f)*s2 */
	movsd S_FLAT(%rsp), %xmm9
	mulsd %xmm8, %xmm9
	movsd C1(%rip), %xmm10
	subsd S_FLAT(%rsp), %xmm10
	mulsd %xmm2, %xmm10
	addsd %xmm10, %xmm9
	movsd %xmm9, S_UP(%rsp)

	/* um: weights 0.3, 0.6, 0.1 */
	movsd S_W1(%rsp), %xmm5
	mulsd C03(%rip), %xmm5
	movsd S_W2(%rsp), %xmm6
	mulsd C06(%rip), %xmm6
	movsd S_W3(%rsp), %xmm7
	mulsd C01(%rip), %xmm7
	movapd %xmm5, %xmm8
	addsd %xmm6, %xmm8
	addsd %xmm7, %xmm8
	movsd C1(%rip), %xmm11
	divsd %xmm8, %xmm11			/* inv */
	mulsd %xmm11, %xmm5
	mulsd %xmm11, %xmm6
	mulsd %xmm11, %xmm7
	/* Q1 -> xmm8 */
	movapd %xmm1, %xmm8
	mulsd C56(%rip), %xmm8
	movapd %xmm0, %xmm10
	mulsd C16(%rip), %xmm10
	subsd %xmm10, %xmm8
	movapd %xmm2, %xmm10
	mulsd C13(%rip), %xmm10
	addsd %xmm10, %xmm8
	mulsd %xmm5, %xmm8
	/* Q2 -> xmm9 */
	movapd %xmm1, %xmm9
	mulsd C13(%rip), %xmm9
	movapd %xmm2, %xmm10
	mulsd C56(%rip), %xmm10
	addsd %xmm10, %xmm9
	movapd %xmm3, %xmm10
	mulsd C16(%rip), %xmm10
	subsd %xmm10, %xmm9
	mulsd %xmm6, %xmm9
	/* Q3 -> xmm10 */
	movapd %xmm2, %xmm10
	mulsd C116(%rip), %xmm10
	movapd %xmm3, %xmm11
	mulsd C76(%rip), %xmm11
	subsd %xmm11, %xmm10
	movapd %xmm4, %xmm11
	mulsd C13(%rip), %xmm11
	addsd %xmm11, %xmm10
	mulsd %xmm7, %xmm10
	addsd %xmm9, %xmm8
	addsd %xmm10, %xmm8
	/* um = f*um + (1-f)*s2 */
	movsd S_FLAT(%rsp), %xmm9
	mulsd %xmm8, %xmm9
	movsd C1(%rip), %xmm10
	subsd S_FLAT(%rsp), %xmm10
	mulsd %xmm2, %xmm10
	addsd %xmm10, %xmm9			/* um in xmm9 */

	/* monotonicity: if ((up-s2)*(s2-um) <= 0) up = um = s2 */
	movsd S_UP(%rsp), %xmm8
	movapd %xmm8, %xmm10
	subsd %xmm2, %xmm10
	movapd %xmm2, %xmm11
	subsd %xmm9, %xmm11
	mulsd %xmm11, %xmm10
	xorpd %xmm11, %xmm11
	ucomisd %xmm10, %xmm11
	jb .Lnc
	movapd %xmm2, %xmm8
	movapd %xmm2, %xmm9
.Lnc:
	movsd %xmm8, QP_R(%rsp,%r9,1)
	movsd %xmm9, R_R(%rsp,%r9,1)

	addq $8, %r9
	cmpq $56, %r9
	jne .Lrv

	CLAMP QP_R(%rsp), S_SDENS(%rsp)
	CLAMP QP_P(%rsp), S_SPRES(%rsp)
	CLAMP R_R(%rsp), S_SDENS(%rsp)
	CLAMP R_P(%rsp), S_SPRES(%rsp)

	/* ---- face flux for c >= 0 ---- */
	cmpq $0, %rbp
	jl .Lnoface
	movq S_FLUX(%rsp), %rbx
	leaq (%rbp,%rbp,4), %rcx
	leaq (%rbx,%rcx,8), %rbx		/* F = flux + 40*c */

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	movq $0, S_HLL(%rsp)
	cmpq $0, S_HYB(%rsp)
	je .Lh0
	cmpq $0, (%r14,%rbp,8)
	jne .Lh1
	cmpq $0, 8(%r14,%rbp,8)
	je .Lh0
.Lh1:
	movq $1, S_HLL(%rsp)
.Lh0:

	/* degenerate states */
	DEG L_R(%rsp), .Lzero
	DEG L_P(%rsp), .Lzero
	DEG R_R(%rsp), .Lzero
	DEG R_P(%rsp), .Lzero

	/* sound speeds */
	movsd L_G(%rsp), %xmm0
	mulsd L_P(%rsp), %xmm0
	divsd L_R(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, S_CL(%rsp)
	movsd R_G(%rsp), %xmm0
	mulsd R_P(%rsp), %xmm0
	divsd R_R(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, S_CR(%rsp)

	/* SL, SR */
	movsd L_U(%rsp), %xmm0
	subsd S_CL(%rsp), %xmm0
	movsd R_U(%rsp), %xmm1
	subsd S_CR(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, S_SL(%rsp)
	movsd L_U(%rsp), %xmm2
	addsd S_CL(%rsp), %xmm2
	movsd R_U(%rsp), %xmm3
	addsd S_CR(%rsp), %xmm3
	maxsd %xmm3, %xmm2
	movsd %xmm2, S_SR(%rsp)

	/* conserved and flux arrays for both sides */
	SIDE L_R, AUL, AFL, S_U2L
	SIDE R_R, AUR, AFR, S_U2R

	cmpq $0, S_HLL(%rsp)
	jne .Lhll

	/* ---- HLLC ---- */
	movsd S_SL(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jae .Lcopyfl				/* SL >= 0: F = FL */

	/* qs */
	movsd R_R(%rsp), %xmm0
	mulsd R_U(%rsp), %xmm0			/* rR*uR */
	movsd S_SR(%rsp), %xmm1
	subsd R_U(%rsp), %xmm1			/* SR-uR */
	mulsd %xmm1, %xmm0
	movsd L_R(%rsp), %xmm2
	mulsd L_U(%rsp), %xmm2			/* rL*uL */
	movsd S_SL(%rsp), %xmm3
	subsd L_U(%rsp), %xmm3			/* SL-uL */
	mulsd %xmm3, %xmm2
	subsd %xmm2, %xmm0
	addsd L_P(%rsp), %xmm0
	subsd R_P(%rsp), %xmm0			/* numerator */
	movsd R_R(%rsp), %xmm4
	mulsd %xmm1, %xmm4			/* rR*(SR-uR) */
	movsd L_R(%rsp), %xmm5
	mulsd %xmm3, %xmm5			/* rL*(SL-uL) */
	subsd %xmm5, %xmm4
	divsd %xmm4, %xmm0			/* qs */
	movsd %xmm0, S_QS(%rsp)

	/* nL, dL, nR, dR, ps */
	movsd S_SL(%rsp), %xmm0
	subsd L_U(%rsp), %xmm0
	movsd %xmm0, S_NL(%rsp)
	movsd S_SL(%rsp), %xmm1
	subsd S_QS(%rsp), %xmm1
	movsd %xmm1, S_DL(%rsp)
	movsd S_SR(%rsp), %xmm2
	subsd R_U(%rsp), %xmm2
	movsd %xmm2, S_NR(%rsp)
	movsd S_SR(%rsp), %xmm3
	subsd S_QS(%rsp), %xmm3
	movsd %xmm3, S_DR(%rsp)
	movsd L_R(%rsp), %xmm4
	mulsd %xmm0, %xmm4			/* rL*nL */
	movsd S_QS(%rsp), %xmm5
	subsd L_U(%rsp), %xmm5			/* qs-uL */
	mulsd %xmm5, %xmm4
	addsd L_P(%rsp), %xmm4
	movsd %xmm4, S_PS(%rsp)

	movsd S_QS(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jae .Lhl				/* qs >= 0 */
	movsd S_SR(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lhr				/* SR >= 0 */
	/* else F = FR */
.Lcopyfr:
	COPYF AFR
.Lcopyfl:
	COPYF AFL
.Lhl:
	HSIDE AUL, AFL, S_SL, S_NL, S_DL, L_P, L_U
.Lhr:
	HSIDE AUR, AFR, S_SR, S_NR, S_DR, R_P, R_U

/* ---- HLL ---- */
.Lhll:
	movsd S_SL(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jbe .Lhll2
	COPYF AFL
.Lhll2:
	movsd S_SR(%rsp), %xmm0
	ucomisd %xmm0, %xmm1
	jbe .Lhll3
	COPYF AFR
.Lhll3:
	movsd S_SR(%rsp), %xmm10
	subsd S_SL(%rsp), %xmm10		/* SR-SL */
	xorl %r9d, %r9d
.Lhllloop:
	movsd S_SR(%rsp), %xmm0
	mulsd (AFL)(%rsp,%r9,1), %xmm0
	movsd S_SL(%rsp), %xmm1
	mulsd (AFR)(%rsp,%r9,1), %xmm1
	subsd %xmm1, %xmm0
	movsd S_SR(%rsp), %xmm2
	mulsd S_SL(%rsp), %xmm2
	movsd (AUR)(%rsp,%r9,1), %xmm3
	subsd (AUL)(%rsp,%r9,1), %xmm3
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm0
	divsd %xmm10, %xmm0
	movsd %xmm0, (%rbx,%r9,1)
	addq $8, %r9
	cmpq $40, %r9
	jne .Lhllloop
	jmp .Lriem_done

/* ---- degenerate: F = 0 ---- */
.Lzero:
	movq $0, (%rbx)
	movq $0, 8(%rbx)
	movq $0, 16(%rbx)
	movq $0, 24(%rbx)
	movq $0, 32(%rbx)

/* ---- artificial viscosity (applies to every face c >= 0) ---- */
.Lriem_done:
	/* d = -(vx(c) - vx(c-1)) ; avisc = cvisc * max(d,0) */
	movsd -48(%rax), %xmm0			/* vx(c-1) */
	subsd 8(%rax), %xmm0			/* vx(c-1) - vx(c) */
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd S_CVISC(%rsp), %xmm0
	movsd %xmm0, S_AV(%rsp)

	/* ea = a0*0.5*u2a + a_rhoe */
	movsd -56(%rax), %xmm0
	mulsd C05(%rip), %xmm0
	movsd -48(%rax), %xmm1
	mulsd %xmm1, %xmm1
	movsd -40(%rax), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	movsd -32(%rax), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	mulsd %xmm1, %xmm0
	addsd -8(%rax), %xmm0
	movsd %xmm0, S_EA(%rsp)

	/* eb = b0*0.5*u2b + b_rhoe */
	movsd (%rax), %xmm0
	mulsd C05(%rip), %xmm0
	movsd 8(%rax), %xmm1
	mulsd %xmm1, %xmm1
	movsd 16(%rax), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	movsd 24(%rax), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	mulsd %xmm1, %xmm0
	addsd 48(%rax), %xmm0
	movsd %xmm0, S_EB(%rsp)

	/* F0 += av*(a0-b0) */
	movsd -56(%rax), %xmm0
	subsd (%rax), %xmm0
	mulsd S_AV(%rsp), %xmm0
	addsd (%rbx), %xmm0
	movsd %xmm0, (%rbx)
	/* F1 += av*(a0*ax - b0*bx) */
	movsd -56(%rax), %xmm0
	mulsd -48(%rax), %xmm0
	movsd (%rax), %xmm1
	mulsd 8(%rax), %xmm1
	subsd %xmm1, %xmm0
	mulsd S_AV(%rsp), %xmm0
	addsd 8(%rbx), %xmm0
	movsd %xmm0, 8(%rbx)
	/* F2 */
	movsd -56(%rax), %xmm0
	mulsd -40(%rax), %xmm0
	movsd (%rax), %xmm1
	mulsd 16(%rax), %xmm1
	subsd %xmm1, %xmm0
	mulsd S_AV(%rsp), %xmm0
	addsd 16(%rbx), %xmm0
	movsd %xmm0, 16(%rbx)
	/* F3 */
	movsd -56(%rax), %xmm0
	mulsd -32(%rax), %xmm0
	movsd (%rax), %xmm1
	mulsd 24(%rax), %xmm1
	subsd %xmm1, %xmm0
	mulsd S_AV(%rsp), %xmm0
	addsd 24(%rbx), %xmm0
	movsd %xmm0, 24(%rbx)
	/* F4 += av*(ea - eb) */
	movsd S_EA(%rsp), %xmm0
	subsd S_EB(%rsp), %xmm0
	mulsd S_AV(%rsp), %xmm0
	addsd 32(%rbx), %xmm0
	movsd %xmm0, 32(%rbx)

/* ---- prevp = qp ---- */
.Lnoface:
	xorl %r9d, %r9d
.Lpc:
	movsd QP_R(%rsp,%r9,1), %xmm0
	movsd %xmm0, L_R(%rsp,%r9,1)
	addq $8, %r9
	cmpq $56, %r9
	jne .Lpc

	cmpq %r12, %rbp
	je .Ldone
	incq %rbp
	jmp .Lcell

.Ldone:
	addq $FRAME, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size spark_faceflux, .-spark_faceflux

/* ---- constants ---- */
	.section .rodata
	.align 16
ABSMASK:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
C0:	.double 0.0
C1:	.double 1.0
C1EM99:	.double 1e-99
C1EM36:	.double 1e-36
C085:	.double 0.85
C075:	.double 0.75
C05:	.double 0.5
C025:	.double 0.25
C13_12:	.double 1.0833333333333333
C01:	.double 0.1
C06:	.double 0.6
C03:	.double 0.3
C13:	.double 0.33333333333333331
C16:	.double 0.16666666666666666
C56:	.double 0.83333333333333337
C76:	.double 1.1666666666666667
C116:	.double 1.8333333333333335
C3:	.double 3.0
C4:	.double 4.0

	.section .note.GNU-stack,"",@progbits
