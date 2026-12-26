/*
 * spark_faceflux: x86-64 System V, GNU as (AT&T), SSE2 scalar only.
 * No calls to external functions; no AVX-512.
 */
	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

# ---------------- frame layout (offsets from %rbp) ----------------
	.equ A_N,     -48
	.equ A_Q,     -56
	.equ A_SHOCK, -64
	.equ A_HYB,   -72
	.equ A_FLUX,  -80
	.equ A_TINY,  -88
	.equ A_SMD,   -96
	.equ A_SMP,  -104
	.equ A_CV,   -112
	.equ D1,     -120		# 0.85 - 0.75 (computed at run time)
	.equ HF,     -128		# H flag (nonzero = shock on A or B)
	.equ FA,     -136		# flattening f_A
	.equ FB,     -144		# flattening f_B
	.equ FT0,    -152
	.equ FT1,    -160
	.equ FT2,    -168
	.equ QM2,    -176
	.equ QM1,    -184
	.equ Q0S,    -192
	.equ QP1,    -200
	.equ QP2,    -208
	.equ B1,     -216
	.equ B2,     -224
	.equ B3,     -232
	.equ TAU5,   -240
	.equ W1,     -248
	.equ W2,     -256
	.equ W3,     -264
	.equ OP1,    -272
	.equ OP2,    -280
	.equ OP3,    -288
	.equ OM1,    -296
	.equ OM2,    -304
	.equ OM3,    -312

	.equ PS0,    -384		# 7 doubles: q+ of cell B (scratch)
	.equ MS0,    -440		# 7 doubles: q- of cell A (scratch)

	.equ LRHO,   -496		# left state  (7 doubles)
	.equ LU,     -488
	.equ LV,     -480
	.equ LW,     -472
	.equ LP,     -464
	.equ LG,     -456
	.equ LE,     -448

	.equ RRHO,   -552		# right state (7 doubles)
	.equ RU,     -544
	.equ RV,     -536
	.equ RW,     -528
	.equ RP,     -520
	.equ RG,     -512
	.equ RE,     -504

	.equ FLA0,   -608		# F_L (5)
	.equ FLA1,   -600
	.equ FLA2,   -592
	.equ FLA3,   -584
	.equ FLA4,   -576
	.equ FRA0,   -648		# F_R (5)
	.equ FRA1,   -640
	.equ FRA2,   -632
	.equ FRA3,   -624
	.equ FRA4,   -616
	.equ ULA0,   -688		# U_L (5)
	.equ ULA1,   -680
	.equ ULA2,   -672
	.equ ULA3,   -664
	.equ ULA4,   -656
	.equ URA0,   -728		# U_R (5)
	.equ URA1,   -720
	.equ URA2,   -712
	.equ URA3,   -704
	.equ URA4,   -696
	.equ USL0,   -768		# U*_L (5)
	.equ USL1,   -760
	.equ USL2,   -752
	.equ USL3,   -744
	.equ USL4,   -736
	.equ USR0,   -808		# U*_R (5)
	.equ USR1,   -800
	.equ USR2,   -792
	.equ USR3,   -784
	.equ USR4,   -776
	.equ FRES0,  -848		# F^R result (5)
	.equ FRES1,  -840
	.equ FRES2,  -832
	.equ FRES3,  -824
	.equ FRES4,  -816

	.equ CL,     -856
	.equ CR,     -864
	.equ SLs,    -872
	.equ SRs,    -880
	.equ QSTAR,  -888
	.equ PST,    -896
	.equ NLs,    -904
	.equ NRs,    -912
	.equ DLs,    -920
	.equ DRs,    -928
	.equ ELs,    -936
	.equ ERs,    -944
	.equ KLs,    -952
	.equ KRs,    -960
	.equ TMP1,   -968
	.equ NUV,    -976
	.equ VRA,    -984
	.equ VUA,    -992
	.equ VEA,   -1000
	.equ VRB,   -1008
	.equ VUB,   -1016
	.equ VEB,   -1024

# ---------------- macros ----------------

# rbx = pointer to cell (f + off).  cell C lives at q + 56*(C+4)
	.macro SETCELL off
	lea \off(%r12), %rbx
	imul $56, %rbx, %rbx
	add A_Q(%rbp), %rbx
	add $224, %rbx
	.endm

# x = max(x, floor)
	.macro FLOOR x, fl
	movsd \fl(%rbp), %xmm0
	maxsd \x(%rbp), %xmm0
	movsd %xmm0, \x(%rbp)
	.endm

# jump to lab if 0 < x < tiny
	.macro TESTPOS x, lab
	movsd \x(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jbe 9f
	ucomisd A_TINY(%rbp), %xmm0
	jae 9f
	jmp \lab
9:
	.endm

# flattening f~_j for j = cell at rbx + d; result to dst
# cell j: p at +32, rho at +0, u at +8, gamma at +40
	.macro FTILDE d, dst
	lea \d(%rbx), %rcx
	movsd 88(%rcx), %xmm0		# p_{j+1}
	subsd -24(%rcx), %xmm0		# - p_{j-1}
	andpd ABSM(%rip), %xmm0		# dp = |..|
	movsd 144(%rcx), %xmm1		# p_{j+2}
	subsd -80(%rcx), %xmm1		# - p_{j-2}
	andpd ABSM(%rip), %xmm1
	maxsd ETA(%rip), %xmm1		# den = max(eta, |..|)
	movapd %xmm0, %xmm2
	divsd %xmm1, %xmm2		# b = dp/den
	movsd 40(%rcx), %xmm3		# gamma_j
	mulsd 32(%rcx), %xmm3		# gamma_j * p_j
	movapd %xmm0, %xmm4
	divsd %xmm3, %xmm4		# Z = dp/(gamma p)
	movsd C085(%rip), %xmm5
	subsd %xmm2, %xmm5		# 0.85 - b
	divsd D1(%rbp), %xmm5		# / (0.85-0.75)
	minsd ONE(%rip), %xmm5
	xorpd %xmm8, %xmm8
	maxsd %xmm8, %xmm5		# a
	movsd C075(%rip), %xmm6
	subsd %xmm4, %xmm6		# 0.75 - Z
	addsd %xmm6, %xmm6		# / (0.75-0.25) = *2
	minsd ONE(%rip), %xmm6
	maxsd %xmm5, %xmm6		# max(a, g)
	movsd 64(%rcx), %xmm7		# u_{j+1}
	ucomisd -48(%rcx), %xmm7	# vs u_{j-1}
	jb 12f				# u_{j+1} < u_{j-1}: keep
	movsd ONE(%rip), %xmm6
12:
	movsd %xmm6, \dst(%rbp)
	.endm

# f_C = min(f~_{C-1}, f~_C, f~_{C+1}) for cell at rbx
	.macro FLATTEN DST
	FTILDE -56, FT0
	FTILDE 0, FT1
	FTILDE 56, FT2
	movsd FT0(%rbp), %xmm0
	minsd FT1(%rbp), %xmm0
	minsd FT2(%rbp), %xmm0
	movsd %xmm0, \DST(%rbp)
	.endm

# WENO-Z reconstruction of all 7 variables for cell at rbx.
# F: flattening slot; PD: destination base for q+; MD: destination base for q-
	.macro RECON F, PD, MD
	xorl %r10d, %r10d
10:
	movsd -112(%rbx,%r10), %xmm0
	movsd %xmm0, QM2(%rbp)
	movsd -56(%rbx,%r10), %xmm0
	movsd %xmm0, QM1(%rbp)
	movsd (%rbx,%r10), %xmm0
	movsd %xmm0, Q0S(%rbp)
	movsd 56(%rbx,%r10), %xmm0
	movsd %xmm0, QP1(%rbp)
	movsd 112(%rbx,%r10), %xmm0
	movsd %xmm0, QP2(%rbp)

	# beta1 = 13/12 (qm2 - 2qm1 + q0)^2 + 1/4 (qm2 - 4qm1 + 3q0)^2
	movsd QM2(%rbp), %xmm0
	movsd QM1(%rbp), %xmm1
	addsd %xmm1, %xmm1
	subsd %xmm1, %xmm0
	addsd Q0S(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	mulsd C1312(%rip), %xmm0
	movsd QM1(%rbp), %xmm1
	mulsd C4(%rip), %xmm1
	movsd QM2(%rbp), %xmm2
	subsd %xmm1, %xmm2
	movsd Q0S(%rbp), %xmm3
	mulsd C3(%rip), %xmm3
	addsd %xmm3, %xmm2
	mulsd %xmm2, %xmm2
	mulsd C025(%rip), %xmm2
	addsd %xmm2, %xmm0
	movsd %xmm0, B1(%rbp)

	# beta2 = 13/12 (qm1 - 2q0 + qp1)^2 + 1/4 (qm1 - qp1)^2
	movsd QM1(%rbp), %xmm0
	movsd Q0S(%rbp), %xmm1
	addsd %xmm1, %xmm1
	subsd %xmm1, %xmm0
	addsd QP1(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	mulsd C1312(%rip), %xmm0
	movsd QM1(%rbp), %xmm2
	subsd QP1(%rbp), %xmm2
	mulsd %xmm2, %xmm2
	mulsd C025(%rip), %xmm2
	addsd %xmm2, %xmm0
	movsd %xmm0, B2(%rbp)

	# beta3 = 13/12 (q0 - 2qp1 + qp2)^2 + 1/4 (3q0 - 4qp1 + qp2)^2
	movsd Q0S(%rbp), %xmm0
	movsd QP1(%rbp), %xmm1
	addsd %xmm1, %xmm1
	subsd %xmm1, %xmm0
	addsd QP2(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	mulsd C1312(%rip), %xmm0
	movsd Q0S(%rbp), %xmm2
	mulsd C3(%rip), %xmm2
	movsd QP1(%rbp), %xmm3
	mulsd C4(%rip), %xmm3
	subsd %xmm3, %xmm2
	addsd QP2(%rbp), %xmm2
	mulsd %xmm2, %xmm2
	mulsd C025(%rip), %xmm2
	addsd %xmm2, %xmm0
	movsd %xmm0, B3(%rbp)

	# tau5 = |beta1 - beta3|
	movsd B1(%rbp), %xmm0
	subsd B3(%rbp), %xmm0
	andpd ABSM(%rip), %xmm0
	movsd %xmm0, TAU5(%rbp)

	# w_k = 1 + tau5/(beta_k + 1e-36)
	movsd TAU5(%rbp), %xmm0
	movsd B1(%rbp), %xmm1
	addsd EPS36(%rip), %xmm1
	divsd %xmm1, %xmm0
	addsd ONE(%rip), %xmm0
	movsd %xmm0, W1(%rbp)
	movsd TAU5(%rbp), %xmm0
	movsd B2(%rbp), %xmm1
	addsd EPS36(%rip), %xmm1
	divsd %xmm1, %xmm0
	addsd ONE(%rip), %xmm0
	movsd %xmm0, W2(%rbp)
	movsd TAU5(%rbp), %xmm0
	movsd B3(%rbp), %xmm1
	addsd EPS36(%rip), %xmm1
	divsd %xmm1, %xmm0
	addsd ONE(%rip), %xmm0
	movsd %xmm0, W3(%rbp)

	# plus weights: alpha = (0.1, 0.6, 0.3) * w, omega = alpha / sum
	movsd W1(%rbp), %xmm0
	mulsd C01(%rip), %xmm0
	movsd W2(%rbp), %xmm1
	mulsd C06(%rip), %xmm1
	movsd W3(%rbp), %xmm2
	mulsd C03(%rip), %xmm2
	movapd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm2, %xmm3
	divsd %xmm3, %xmm0
	divsd %xmm3, %xmm1
	divsd %xmm3, %xmm2
	movsd %xmm0, OP1(%rbp)
	movsd %xmm1, OP2(%rbp)
	movsd %xmm2, OP3(%rbp)

	# minus weights: alpha = (0.3, 0.6, 0.1) * w, omega = alpha / sum
	movsd W1(%rbp), %xmm0
	mulsd C03(%rip), %xmm0
	movsd W2(%rbp), %xmm1
	mulsd C06(%rip), %xmm1
	movsd W3(%rbp), %xmm2
	mulsd C01(%rip), %xmm2
	movapd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm2, %xmm3
	divsd %xmm3, %xmm0
	divsd %xmm3, %xmm1
	divsd %xmm3, %xmm2
	movsd %xmm0, OM1(%rbp)
	movsd %xmm1, OM2(%rbp)
	movsd %xmm2, OM3(%rbp)

	# q+ = f * sum omega^+ P_k + (1-f) q0
	xorpd %xmm12, %xmm12
	# P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0
	movsd QM2(%rbp), %xmm0
	mulsd C13(%rip), %xmm0
	movsd QM1(%rbp), %xmm1
	mulsd C76(%rip), %xmm1
	subsd %xmm1, %xmm0
	movsd Q0S(%rbp), %xmm1
	mulsd C116(%rip), %xmm1
	addsd %xmm1, %xmm0
	mulsd OP1(%rbp), %xmm0
	addsd %xmm0, %xmm12
	# P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1
	movsd Q0S(%rbp), %xmm0
	mulsd C56(%rip), %xmm0
	movsd QM1(%rbp), %xmm1
	mulsd C16(%rip), %xmm1
	subsd %xmm1, %xmm0
	movsd QP1(%rbp), %xmm1
	mulsd C13(%rip), %xmm1
	addsd %xmm1, %xmm0
	mulsd OP2(%rbp), %xmm0
	addsd %xmm0, %xmm12
	# P3 = 1/3 q0 + 5/6 qp1 - 1/6 qp2
	movsd Q0S(%rbp), %xmm0
	mulsd C13(%rip), %xmm0
	movsd QP1(%rbp), %xmm1
	mulsd C56(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd QP2(%rbp), %xmm1
	mulsd C16(%rip), %xmm1
	subsd %xmm1, %xmm0
	mulsd OP3(%rbp), %xmm0
	addsd %xmm0, %xmm12
	# f * sum + (1-f) q0
	mulsd \F(%rbp), %xmm12
	movsd ONE(%rip), %xmm0
	subsd \F(%rbp), %xmm0
	mulsd Q0S(%rbp), %xmm0
	addsd %xmm0, %xmm12
	movsd %xmm12, \PD(%rbp,%r10)

	# q- = f * sum omega^- M_k + (1-f) q0
	xorpd %xmm13, %xmm13
	# M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0
	movsd QM1(%rbp), %xmm0
	mulsd C56(%rip), %xmm0
	movsd QM2(%rbp), %xmm1
	mulsd C16(%rip), %xmm1
	subsd %xmm1, %xmm0
	movsd Q0S(%rbp), %xmm1
	mulsd C13(%rip), %xmm1
	addsd %xmm1, %xmm0
	mulsd OM1(%rbp), %xmm0
	addsd %xmm0, %xmm13
	# M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1
	movsd QM1(%rbp), %xmm0
	mulsd C13(%rip), %xmm0
	movsd Q0S(%rbp), %xmm1
	mulsd C56(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd QP1(%rbp), %xmm1
	mulsd C16(%rip), %xmm1
	subsd %xmm1, %xmm0
	mulsd OM2(%rbp), %xmm0
	addsd %xmm0, %xmm13
	# M3 = 11/6 q0 - 7/6 qp1 + 1/3 qp2
	movsd Q0S(%rbp), %xmm0
	mulsd C116(%rip), %xmm0
	movsd QP1(%rbp), %xmm1
	mulsd C76(%rip), %xmm1
	subsd %xmm1, %xmm0
	movsd QP2(%rbp), %xmm1
	mulsd C13(%rip), %xmm1
	addsd %xmm1, %xmm0
	mulsd OM3(%rbp), %xmm0
	addsd %xmm0, %xmm13
	mulsd \F(%rbp), %xmm13
	movsd ONE(%rip), %xmm0
	subsd \F(%rbp), %xmm0
	mulsd Q0S(%rbp), %xmm0
	addsd %xmm0, %xmm13
	movsd %xmm13, \MD(%rbp,%r10)

	# if (q+ - q0)(q0 - q-) <= 0 then q+ = q- = q0
	movsd \PD(%rbp,%r10), %xmm0
	subsd Q0S(%rbp), %xmm0
	movsd Q0S(%rbp), %xmm1
	subsd \MD(%rbp,%r10), %xmm1
	mulsd %xmm1, %xmm0
	xorpd %xmm2, %xmm2
	ucomisd %xmm2, %xmm0
	ja 11f
	movsd Q0S(%rbp), %xmm3
	movsd %xmm3, \PD(%rbp,%r10)
	movsd %xmm3, \MD(%rbp,%r10)
11:
	addq $8, %r10
	cmpq $56, %r10
	jne 10b
	.endm

# ---------------- function ----------------
spark_faceflux:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $1088, %rsp

	mov %rdi, A_N(%rbp)
	mov %rsi, A_Q(%rbp)
	mov %rdx, A_SHOCK(%rbp)
	mov %rcx, A_HYB(%rbp)
	mov %r8, A_FLUX(%rbp)
	movsd %xmm0, A_TINY(%rbp)
	movsd %xmm1, A_SMD(%rbp)
	movsd %xmm2, A_SMP(%rbp)
	movsd %xmm3, A_CV(%rbp)
	movsd C085(%rip), %xmm4
	subsd C075(%rip), %xmm4
	movsd %xmm4, D1(%rbp)

	mov A_N(%rbp), %r13		# n
	xorl %r12d, %r12d		# f = 0
	mov A_FLUX(%rbp), %r14		# flux + 5*f (bytes: 40*f)

.Lface_loop:
	# ---- left state: Q+ of cell A = f-1 ----
	SETCELL -1
	FLATTEN FA
	RECON FA, LRHO, MS0

	# ---- right state: Q- of cell B = f ----
	SETCELL 0
	FLATTEN FB
	RECON FB, PS0, RRHO

	# ---- shock flag H = shock[f] (cell A) or shock[f+1] (cell B) ----
	mov A_SHOCK(%rbp), %rax
	mov (%rax,%r12,8), %rcx
	or 8(%rax,%r12,8), %rcx
	mov %rcx, HF(%rbp)

	# ---- floors ----
	FLOOR LRHO, A_SMD
	FLOOR LP, A_SMP
	FLOOR RRHO, A_SMD
	FLOOR RP, A_SMP

	# ---- zero-flux test ----
	TESTPOS LRHO, .Lzflux
	TESTPOS LP, .Lzflux
	TESTPOS RRHO, .Lzflux
	TESTPOS RP, .Lzflux

	# ---- sound speeds ----
	movsd LG(%rbp), %xmm0
	mulsd LP(%rbp), %xmm0
	divsd LRHO(%rbp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, CL(%rbp)
	movsd RG(%rbp), %xmm0
	mulsd RP(%rbp), %xmm0
	divsd RRHO(%rbp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, CR(%rbp)

	# ---- S_L, S_R ----
	movsd LU(%rbp), %xmm0
	subsd CL(%rbp), %xmm0
	movsd RU(%rbp), %xmm1
	subsd CR(%rbp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SLs(%rbp)
	movsd LU(%rbp), %xmm0
	addsd CL(%rbp), %xmm0
	movsd RU(%rbp), %xmm1
	addsd CR(%rbp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SRs(%rbp)

	# ---- N_L = S_L - u_L, N_R = S_R - u_R ----
	movsd SLs(%rbp), %xmm0
	subsd LU(%rbp), %xmm0
	movsd %xmm0, NLs(%rbp)
	movsd SRs(%rbp), %xmm0
	subsd RU(%rbp), %xmm0
	movsd %xmm0, NRs(%rbp)

	# ---- q* numerator: rR uR NR - rL uL NL + pL - pR ----
	movsd RRHO(%rbp), %xmm0
	mulsd RU(%rbp), %xmm0
	mulsd NRs(%rbp), %xmm0
	movsd LRHO(%rbp), %xmm1
	mulsd LU(%rbp), %xmm1
	mulsd NLs(%rbp), %xmm1
	subsd %xmm1, %xmm0
	addsd LP(%rbp), %xmm0
	subsd RP(%rbp), %xmm0
	movsd %xmm0, TMP1(%rbp)
	# denominator: rR NR - rL NL
	movsd RRHO(%rbp), %xmm1
	mulsd NRs(%rbp), %xmm1
	movsd LRHO(%rbp), %xmm2
	mulsd NLs(%rbp), %xmm2
	subsd %xmm2, %xmm1
	movsd TMP1(%rbp), %xmm0
	divsd %xmm1, %xmm0
	movsd %xmm0, QSTAR(%rbp)

	# ---- p* = rL NL (q* - uL) + pL ----
	movsd QSTAR(%rbp), %xmm0
	subsd LU(%rbp), %xmm0
	mulsd NLs(%rbp), %xmm0
	mulsd LRHO(%rbp), %xmm0
	addsd LP(%rbp), %xmm0
	movsd %xmm0, PST(%rbp)

	# ---- D_L = S_L - q*, D_R = S_R - q* ----
	movsd SLs(%rbp), %xmm0
	subsd QSTAR(%rbp), %xmm0
	movsd %xmm0, DLs(%rbp)
	movsd SRs(%rbp), %xmm0
	subsd QSTAR(%rbp), %xmm0
	movsd %xmm0, DRs(%rbp)

	# ---- E_L = 1/2 rL |uL|^2 + eL ----
	movsd LU(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	movsd LV(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd LW(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd LRHO(%rbp), %xmm0
	mulsd C05(%rip), %xmm0
	addsd LE(%rbp), %xmm0
	movsd %xmm0, ELs(%rbp)

	# ---- E_R = 1/2 rR |uR|^2 + eR ----
	movsd RU(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	movsd RV(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd RW(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd RRHO(%rbp), %xmm0
	mulsd C05(%rip), %xmm0
	addsd RE(%rbp), %xmm0
	movsd %xmm0, ERs(%rbp)

	# ---- K_L = rL N_L / D_L, K_R = rR N_R / D_R ----
	movsd LRHO(%rbp), %xmm0
	mulsd NLs(%rbp), %xmm0
	divsd DLs(%rbp), %xmm0
	movsd %xmm0, KLs(%rbp)
	movsd RRHO(%rbp), %xmm0
	mulsd NRs(%rbp), %xmm0
	divsd DRs(%rbp), %xmm0
	movsd %xmm0, KRs(%rbp)

	# ---- U*_L ----
	movsd KLs(%rbp), %xmm0
	movsd %xmm0, USL0(%rbp)
	mulsd QSTAR(%rbp), %xmm0
	movsd %xmm0, USL1(%rbp)
	movsd KLs(%rbp), %xmm0
	mulsd LV(%rbp), %xmm0
	movsd %xmm0, USL2(%rbp)
	movsd KLs(%rbp), %xmm0
	mulsd LW(%rbp), %xmm0
	movsd %xmm0, USL3(%rbp)
	movsd ELs(%rbp), %xmm0
	mulsd NLs(%rbp), %xmm0
	movsd PST(%rbp), %xmm1
	mulsd QSTAR(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd LP(%rbp), %xmm1
	mulsd LU(%rbp), %xmm1
	subsd %xmm1, %xmm0
	divsd DLs(%rbp), %xmm0
	movsd %xmm0, USL4(%rbp)

	# ---- U*_R ----
	movsd KRs(%rbp), %xmm0
	movsd %xmm0, USR0(%rbp)
	mulsd QSTAR(%rbp), %xmm0
	movsd %xmm0, USR1(%rbp)
	movsd KRs(%rbp), %xmm0
	mulsd RV(%rbp), %xmm0
	movsd %xmm0, USR2(%rbp)
	movsd KRs(%rbp), %xmm0
	mulsd RW(%rbp), %xmm0
	movsd %xmm0, USR3(%rbp)
	movsd ERs(%rbp), %xmm0
	mulsd NRs(%rbp), %xmm0
	movsd PST(%rbp), %xmm1
	mulsd QSTAR(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd RP(%rbp), %xmm1
	mulsd RU(%rbp), %xmm1
	subsd %xmm1, %xmm0
	divsd DRs(%rbp), %xmm0
	movsd %xmm0, USR4(%rbp)

	# ---- F_L, U_L ----
	movsd LRHO(%rbp), %xmm0
	mulsd LU(%rbp), %xmm0		# m = rho u
	movsd %xmm0, FLA0(%rbp)
	movapd %xmm0, %xmm1
	mulsd LU(%rbp), %xmm1
	addsd LP(%rbp), %xmm1
	movsd %xmm1, FLA1(%rbp)
	movapd %xmm0, %xmm1
	mulsd LV(%rbp), %xmm1
	movsd %xmm1, FLA2(%rbp)
	movapd %xmm0, %xmm1
	mulsd LW(%rbp), %xmm1
	movsd %xmm1, FLA3(%rbp)
	movsd ELs(%rbp), %xmm1
	addsd LP(%rbp), %xmm1
	mulsd LU(%rbp), %xmm1
	movsd %xmm1, FLA4(%rbp)

	movsd LRHO(%rbp), %xmm0
	movsd %xmm0, ULA0(%rbp)
	mulsd LU(%rbp), %xmm0
	movsd %xmm0, ULA1(%rbp)
	movsd LRHO(%rbp), %xmm0
	mulsd LV(%rbp), %xmm0
	movsd %xmm0, ULA2(%rbp)
	movsd LRHO(%rbp), %xmm0
	mulsd LW(%rbp), %xmm0
	movsd %xmm0, ULA3(%rbp)
	movsd ELs(%rbp), %xmm0
	movsd %xmm0, ULA4(%rbp)

	# ---- F_R, U_R ----
	movsd RRHO(%rbp), %xmm0
	mulsd RU(%rbp), %xmm0		# m = rho u
	movsd %xmm0, FRA0(%rbp)
	movapd %xmm0, %xmm1
	mulsd RU(%rbp), %xmm1
	addsd RP(%rbp), %xmm1
	movsd %xmm1, FRA1(%rbp)
	movapd %xmm0, %xmm1
	mulsd RV(%rbp), %xmm1
	movsd %xmm1, FRA2(%rbp)
	movapd %xmm0, %xmm1
	mulsd RW(%rbp), %xmm1
	movsd %xmm1, FRA3(%rbp)
	movsd ERs(%rbp), %xmm1
	addsd RP(%rbp), %xmm1
	mulsd RU(%rbp), %xmm1
	movsd %xmm1, FRA4(%rbp)

	movsd RRHO(%rbp), %xmm0
	movsd %xmm0, URA0(%rbp)
	mulsd RU(%rbp), %xmm0
	movsd %xmm0, URA1(%rbp)
	movsd RRHO(%rbp), %xmm0
	mulsd RV(%rbp), %xmm0
	movsd %xmm0, URA2(%rbp)
	movsd RRHO(%rbp), %xmm0
	mulsd RW(%rbp), %xmm0
	movsd %xmm0, URA3(%rbp)
	movsd ERs(%rbp), %xmm0
	movsd %xmm0, URA4(%rbp)

	# ---- flux selection ----
	cmpq $0, A_HYB(%rbp)
	je .Lhllc
	cmpq $0, HF(%rbp)
	je .Lhllc
	# hybrid (HLL-type) branch
	xorpd %xmm1, %xmm1
	movsd SLs(%rbp), %xmm0
	ucomisd %xmm1, %xmm0
	ja .Lcopy_fl			# S_L > 0 : F_L
	movsd SRs(%rbp), %xmm0
	ucomisd %xmm1, %xmm0
	jb .Lcopy_fr			# S_L <= 0 and S_R < 0 : F_R
	jmp .Lhyb_hll

.Lhllc:
	xorpd %xmm1, %xmm1
	movsd SLs(%rbp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lcopy_fl			# S_L >= 0
	movsd QSTAR(%rbp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lcase_lstar		# q* >= 0
	movsd SRs(%rbp), %xmm0
	ucomisd %xmm1, %xmm0
	jae .Lcase_rstar		# S_R >= 0
	jmp .Lcopy_fr

# FRES = F_L
.Lcopy_fl:
	xorl %r11d, %r11d
.Lcfl_loop:
	movsd FLA0(%rbp,%r11), %xmm0
	movsd %xmm0, FRES0(%rbp,%r11)
	addq $8, %r11
	cmpq $40, %r11
	jne .Lcfl_loop
	jmp .Lvisc

# FRES = F_R
.Lcopy_fr:
	xorl %r11d, %r11d
.Lcfr_loop:
	movsd FRA0(%rbp,%r11), %xmm0
	movsd %xmm0, FRES0(%rbp,%r11)
	addq $8, %r11
	cmpq $40, %r11
	jne .Lcfr_loop
	jmp .Lvisc

# FRES = F_L + S_L (U*_L - U_L)
.Lcase_lstar:
	xorl %r11d, %r11d
.Lls_loop:
	movsd USL0(%rbp,%r11), %xmm0
	subsd ULA0(%rbp,%r11), %xmm0
	mulsd SLs(%rbp), %xmm0
	addsd FLA0(%rbp,%r11), %xmm0
	movsd %xmm0, FRES0(%rbp,%r11)
	addq $8, %r11
	cmpq $40, %r11
	jne .Lls_loop
	jmp .Lvisc

# FRES = F_R + S_R (U*_R - U_R)
.Lcase_rstar:
	xorl %r11d, %r11d
.Lrs_loop:
	movsd USR0(%rbp,%r11), %xmm0
	subsd URA0(%rbp,%r11), %xmm0
	mulsd SRs(%rbp), %xmm0
	addsd FRA0(%rbp,%r11), %xmm0
	movsd %xmm0, FRES0(%rbp,%r11)
	addq $8, %r11
	cmpq $40, %r11
	jne .Lrs_loop
	jmp .Lvisc

# FRES = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
.Lhyb_hll:
	xorl %r11d, %r11d
.Lhll_loop:
	movsd SRs(%rbp), %xmm0
	mulsd FLA0(%rbp,%r11), %xmm0
	movsd SLs(%rbp), %xmm1
	mulsd FRA0(%rbp,%r11), %xmm1
	subsd %xmm1, %xmm0
	movsd URA0(%rbp,%r11), %xmm2
	subsd ULA0(%rbp,%r11), %xmm2
	movsd SRs(%rbp), %xmm3
	mulsd SLs(%rbp), %xmm3
	mulsd %xmm2, %xmm3
	addsd %xmm3, %xmm0
	movsd SRs(%rbp), %xmm4
	subsd SLs(%rbp), %xmm4
	divsd %xmm4, %xmm0
	movsd %xmm0, FRES0(%rbp,%r11)
	addq $8, %r11
	cmpq $40, %r11
	jne .Lhll_loop
	jmp .Lvisc

# zero Riemann flux
.Lzflux:
	xorpd %xmm0, %xmm0
	xorl %r11d, %r11d
.Lz_loop:
	movsd %xmm0, FRES0(%rbp,%r11)
	addq $8, %r11
	cmpq $40, %r11
	jne .Lz_loop
	# fall through

# ---- artificial viscosity and store ----
.Lvisc:
	# cell A (unreconstructed)
	SETCELL -1
	movsd 0(%rbx), %xmm0
	movsd %xmm0, VRA(%rbp)
	movsd 8(%rbx), %xmm0
	movsd %xmm0, VUA(%rbp)
	movsd 8(%rbx), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%rbx), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rbx), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(%rbx), %xmm0
	mulsd C05(%rip), %xmm0
	addsd 48(%rbx), %xmm0
	movsd %xmm0, VEA(%rbp)

	# cell B (unreconstructed)
	SETCELL 0
	movsd 0(%rbx), %xmm0
	movsd %xmm0, VRB(%rbp)
	movsd 8(%rbx), %xmm0
	movsd %xmm0, VUB(%rbp)
	movsd 8(%rbx), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%rbx), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rbx), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(%rbx), %xmm0
	mulsd C05(%rip), %xmm0
	addsd 48(%rbx), %xmm0
	movsd %xmm0, VEB(%rbp)

	# nu = cvisc * max(u_A - u_B, 0)
	movsd VUA(%rbp), %xmm0
	subsd VUB(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd A_CV(%rbp), %xmm0
	movsd %xmm0, NUV(%rbp)

	# F^v = F^R + nu (W_A - W_B)   (mass, x-momentum, energy)
	movsd VRA(%rbp), %xmm0
	subsd VRB(%rbp), %xmm0
	mulsd NUV(%rbp), %xmm0
	addsd FRES0(%rbp), %xmm0
	movsd %xmm0, 0(%r14)

	movsd VRA(%rbp), %xmm0
	mulsd VUA(%rbp), %xmm0
	movsd VRB(%rbp), %xmm1
	mulsd VUB(%rbp), %xmm1
	subsd %xmm1, %xmm0
	mulsd NUV(%rbp), %xmm0
	addsd FRES1(%rbp), %xmm0
	movsd %xmm0, 8(%r14)

	movsd FRES2(%rbp), %xmm0
	movsd %xmm0, 16(%r14)
	movsd FRES3(%rbp), %xmm0
	movsd %xmm0, 24(%r14)

	movsd VEA(%rbp), %xmm0
	subsd VEB(%rbp), %xmm0
	mulsd NUV(%rbp), %xmm0
	addsd FRES4(%rbp), %xmm0
	movsd %xmm0, 32(%r14)

	# ---- next face ----
	add $40, %r14
	inc %r12
	cmp %r13, %r12
	jle .Lface_loop

	add $1088, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size	spark_faceflux, .-spark_faceflux

# ---------------- constants ----------------
	.section .rodata
	.p2align 4
ABSM:	.quad 0x7fffffffffffffff, 0
	.p2align 3
ONE:	.double 1.0
C075:	.double 0.75
C085:	.double 0.85
C05:	.double 0.5
C025:	.double 0.25
C3:	.double 3.0
C4:	.double 4.0
C1312:	.double 1.0833333333333333	# 13/12
C13:	.double 0.33333333333333331	# 1/3
C16:	.double 0.16666666666666666	# 1/6
C56:	.double 0.83333333333333337	# 5/6
C76:	.double 1.1666666666666667	# 7/6
C116:	.double 1.8333333333333333	# 11/6
C01:	.double 0.1
C03:	.double 0.3
C06:	.double 0.6
EPS36:	.double 1e-36
ETA:	.double 1e-99

	.section .note.GNU-stack,"",@progbits
