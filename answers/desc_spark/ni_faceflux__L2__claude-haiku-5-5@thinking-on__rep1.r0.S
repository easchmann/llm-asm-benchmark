# ni_faceflux - x86-64 System V, GNU as (AT&T syntax)
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
#   n        -> %rdi
#   q        -> %rsi
#   shock    -> %rdx
#   hybrid   -> %rcx
#   tiny     -> %xmm0
#   smalldens-> %xmm1
#   smallpres-> %xmm2
#   cvisc    -> %xmm3
#   flux     -> %r8
#
# Register use: %rbx=n, %r12=q, %r13=shock, %r14=flux, %r15=face index f,
#               %rbp=locals base. No calls are made.

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

# ---------------- frame layout (byte offsets from %rbp) ----------------
	.set TINY,   -8
	.set SDEN,   -16
	.set SPRS,   -24
	.set CVIS,   -32
	.set KAD,    -40
	.set KTD,    -48
	.set HYB,    -56
	.set HF,     -64
	.set CBA,    -72
	.set CBB,    -80
	.set FA,     -88
	.set FB,     -96
	.set BT1,    -104
	.set BT2,    -112
	.set BT3,    -120
	.set TAU,    -128
	.set W1,     -136
	.set W2,     -144
	.set W3,     -152
	.set PP1,    -160
	.set PP2,    -168
	.set PP3,    -176
	.set MM1,    -184
	.set MM2,    -192
	.set MM3,    -200
	.set AP1,    -208
	.set AP2,    -216
	.set AP3,    -224
	.set AM1,    -232
	.set AM2,    -240
	.set AM3,    -248
	.set SUMP,   -256
	.set SUMM,   -264
	.set DUM,    -320      # 7 doubles
	.set STL,    -376      # 7 doubles: left reconstructed state
	.set STR,    -432      # 7 doubles: right reconstructed state
	.set CL,     -440
	.set CR,     -448
	.set SLV,    -456
	.set SRV,    -464
	.set EL,     -472
	.set ER,     -480
	.set FLV,    -520      # 5 doubles: F_L
	.set FRV,    -560      # 5 doubles: F_R
	.set ULV,    -600      # 5 doubles: U_L
	.set URV,    -640      # 5 doubles: U_R
	.set USL,    -680      # 5 doubles: U*_L
	.set USR,    -720      # 5 doubles: U*_R
	.set FRES,   -760      # 5 doubles: F^R
	.set WAS,    -800      # 5 doubles: W_A
	.set WBS,    -840      # 5 doubles: W_B
	.set DSL,    -848
	.set PST,    -856
	.set QS,     -864
	.set NLV,    -872
	.set NRV,    -880
	.set DLV,    -888
	.set DRV,    -896
	.set NU,     -920

# ---------------- helper macros ----------------

# x = |x| (clobbers %r11)
	.macro ABS x
	movq	\x, %r11
	btrq	$63, %r11
	movq	%r11, \x
	.endm

# Flattening coefficient for the cell whose pointer is \cb; result -> \out
	.macro FLAT cb, out
	movsd	88(\cb), %xmm0            # p(+1)
	subsd	-24(\cb), %xmm0           # p(+1)-p(-1)
	ABS	%xmm0                     # dp
	movsd	144(\cb), %xmm1           # p(+2)
	subsd	-80(\cb), %xmm1           # p(+2)-p(-2)
	ABS	%xmm1
	maxsd	C_ETA(%rip), %xmm1        # den
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2              # b = dp/den
	movsd	40(\cb), %xmm3            # gamma
	mulsd	32(\cb), %xmm3            # gamma*p
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4              # Z = dp/(gamma p)
	movsd	C_085(%rip), %xmm5
	subsd	%xmm2, %xmm5              # 0.85-b
	divsd	KAD(%rbp), %xmm5
	minsd	C_ONE(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm5, %xmm6              # a = max(0,min(1,...))
	movsd	64(\cb), %xmm7            # u(+1)
	movsd	8(\cb), %xmm8             # u(0)
	ucomisd	%xmm7, %xmm8              # ja iff u(0) > u(+1)
	ja	.Lfa_c\@
	movsd	C_ONE(%rip), %xmm6        # f = 1
	jmp	.Lfa_d\@
.Lfa_c\@:
	movsd	C_075(%rip), %xmm9
	subsd	%xmm4, %xmm9              # 0.75-Z
	divsd	KTD(%rbp), %xmm9
	minsd	C_ONE(%rip), %xmm9
	maxsd	%xmm9, %xmm6              # f = max(a, t)
.Lfa_d\@:
	movsd	%xmm6, \out(%rbp)
	.endm

# WENO-Z style reconstruction for all 7 variables of the cell whose pointer
# is \cb. Writes q+ into array \outp and q- into array \outm (7 doubles each).
# \fslot is the flattening coefficient slot for this cell.
	.macro RECON cb, fslot, outp, outm
	xorl	%r9d, %r9d
.Lrv\@:
	movsd	-112(\cb,%r9,1), %xmm0    # a = q(-2)
	movsd	-56(\cb,%r9,1), %xmm1     # b = q(-1)
	movsd	(\cb,%r9,1), %xmm2        # c = q(0)
	movsd	56(\cb,%r9,1), %xmm3      # d = q(+1)
	movsd	112(\cb,%r9,1), %xmm4     # e = q(+2)

	# beta1: 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5              # 2b
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6              # a-2b
	addsd	%xmm2, %xmm6              # t1
	addsd	%xmm5, %xmm5              # 4b
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7              # a-4b
	movapd	%xmm2, %xmm8
	addsd	%xmm2, %xmm8
	addsd	%xmm2, %xmm8              # 3c
	addsd	%xmm8, %xmm7              # s1
	mulsd	%xmm6, %xmm6
	mulsd	C_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	C_QUART(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, BT1(%rbp)

	# beta2: 13/12 (b-2c+d)^2 + 1/4 (b-d)^2
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5              # 2c
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6              # b-2c
	addsd	%xmm3, %xmm6              # t2
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7              # s2 = b-d
	mulsd	%xmm6, %xmm6
	mulsd	C_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	C_QUART(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, BT2(%rbp)

	# beta3: 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5              # 2d
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6              # c-2d
	addsd	%xmm4, %xmm6              # t3
	addsd	%xmm5, %xmm5              # 4d
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7              # 3c
	subsd	%xmm5, %xmm7              # 3c-4d
	addsd	%xmm4, %xmm7              # s3
	mulsd	%xmm6, %xmm6
	mulsd	C_1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	C_QUART(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, BT3(%rbp)

	# tau5 = |beta1 - beta3|
	movsd	BT1(%rbp), %xmm5
	subsd	BT3(%rbp), %xmm5
	ABS	%xmm5
	movsd	%xmm5, TAU(%rbp)

	# w_k = 1 + tau/(beta_k + 1e-36)
	movsd	BT1(%rbp), %xmm6
	addsd	C_EPSB(%rip), %xmm6
	movsd	TAU(%rbp), %xmm7
	divsd	%xmm6, %xmm7
	addsd	C_ONE(%rip), %xmm7
	movsd	%xmm7, W1(%rbp)

	movsd	BT2(%rbp), %xmm6
	addsd	C_EPSB(%rip), %xmm6
	movsd	TAU(%rbp), %xmm7
	divsd	%xmm6, %xmm7
	addsd	C_ONE(%rip), %xmm7
	movsd	%xmm7, W2(%rbp)

	movsd	BT3(%rbp), %xmm6
	addsd	C_EPSB(%rip), %xmm6
	movsd	TAU(%rbp), %xmm7
	divsd	%xmm6, %xmm7
	addsd	C_ONE(%rip), %xmm7
	movsd	%xmm7, W3(%rbp)

	# plus-side unnormalised alphas: g+ = (0.1, 0.6, 0.3)
	movsd	W1(%rbp), %xmm6
	mulsd	C_P1(%rip), %xmm6
	movsd	%xmm6, AP1(%rbp)
	movsd	W2(%rbp), %xmm6
	mulsd	C_P2(%rip), %xmm6
	movsd	%xmm6, AP2(%rbp)
	movsd	W3(%rbp), %xmm6
	mulsd	C_P3(%rip), %xmm6
	movsd	%xmm6, AP3(%rbp)
	# minus-side unnormalised alphas: g- = (0.3, 0.6, 0.1)
	movsd	W1(%rbp), %xmm6
	mulsd	C_P3(%rip), %xmm6
	movsd	%xmm6, AM1(%rbp)
	movsd	W2(%rbp), %xmm6
	mulsd	C_P2(%rip), %xmm6
	movsd	%xmm6, AM2(%rbp)
	movsd	W3(%rbp), %xmm6
	mulsd	C_P1(%rip), %xmm6
	movsd	%xmm6, AM3(%rbp)

	movsd	AP1(%rbp), %xmm6
	addsd	AP2(%rbp), %xmm6
	addsd	AP3(%rbp), %xmm6
	movsd	%xmm6, SUMP(%rbp)
	movsd	AM1(%rbp), %xmm6
	addsd	AM2(%rbp), %xmm6
	addsd	AM3(%rbp), %xmm6
	movsd	%xmm6, SUMM(%rbp)

	# P1 = a/3 - 7b/6 + 11c/6
	movsd	%xmm0, %xmm6
	mulsd	C_THIRD(%rip), %xmm6
	movsd	%xmm1, %xmm7
	mulsd	C_T76(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	C_T116(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, PP1(%rbp)
	# P2 = -b/6 + 5c/6 + d/3
	movsd	%xmm2, %xmm6
	mulsd	C_T56(%rip), %xmm6
	movsd	%xmm1, %xmm7
	mulsd	C_T16(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	C_THIRD(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, PP2(%rbp)
	# P3 = c/3 + 5d/6 - e/6
	movsd	%xmm2, %xmm6
	mulsd	C_THIRD(%rip), %xmm6
	movsd	%xmm3, %xmm7
	mulsd	C_T56(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm4, %xmm7
	mulsd	C_T16(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm6, PP3(%rbp)
	# M1 = -a/6 + 5b/6 + c/3
	movsd	%xmm1, %xmm6
	mulsd	C_T56(%rip), %xmm6
	movsd	%xmm0, %xmm7
	mulsd	C_T16(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	C_THIRD(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, MM1(%rbp)
	# M2 = b/3 + 5c/6 - d/6
	movsd	%xmm1, %xmm6
	mulsd	C_THIRD(%rip), %xmm6
	movsd	%xmm2, %xmm7
	mulsd	C_T56(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	C_T16(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm6, MM2(%rbp)
	# M3 = 11c/6 - 7d/6 + e/3
	movsd	%xmm2, %xmm6
	mulsd	C_T116(%rip), %xmm6
	movsd	%xmm3, %xmm7
	mulsd	C_T76(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm4, %xmm7
	mulsd	C_THIRD(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, MM3(%rbp)

	# qP = sum_k omega+_k P_k
	movsd	AP1(%rbp), %xmm6
	divsd	SUMP(%rbp), %xmm6
	mulsd	PP1(%rbp), %xmm6
	movsd	AP2(%rbp), %xmm7
	divsd	SUMP(%rbp), %xmm7
	mulsd	PP2(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	AP3(%rbp), %xmm7
	divsd	SUMP(%rbp), %xmm7
	mulsd	PP3(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	# qM = sum_k omega-_k M_k
	movsd	AM1(%rbp), %xmm10
	divsd	SUMM(%rbp), %xmm10
	mulsd	MM1(%rbp), %xmm10
	movsd	AM2(%rbp), %xmm11
	divsd	SUMM(%rbp), %xmm11
	mulsd	MM2(%rbp), %xmm11
	addsd	%xmm11, %xmm10
	movsd	AM3(%rbp), %xmm11
	divsd	SUMM(%rbp), %xmm11
	mulsd	MM3(%rbp), %xmm11
	addsd	%xmm11, %xmm10

	# blend with the flattening coefficient f
	movsd	\fslot(%rbp), %xmm8
	movsd	C_ONE(%rip), %xmm9
	subsd	%xmm8, %xmm9
	mulsd	%xmm2, %xmm9              # (1-f) c
	mulsd	%xmm8, %xmm6
	addsd	%xmm9, %xmm6              # q+
	mulsd	%xmm8, %xmm10
	addsd	%xmm9, %xmm10             # q-

	# if (q+ - c)(c - q-) <= 0, both become c
	movapd	%xmm6, %xmm12
	subsd	%xmm2, %xmm12
	movapd	%xmm2, %xmm13
	subsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm12
	xorpd	%xmm14, %xmm14
	ucomisd	%xmm14, %xmm12            # ja iff x > 0
	ja	.Lrl\@
	jp	.Lrl\@                    # NaN: keep values
	movapd	%xmm2, %xmm6
	movapd	%xmm2, %xmm10
.Lrl\@:
	movsd	%xmm6, \outp(%rbp,%r9,1)
	movsd	%xmm10, \outm(%rbp,%r9,1)

	addq	$8, %r9
	cmpq	$56, %r9
	jb	.Lrv\@
	.endm

# Energy: E = 0.5 * rho * (u^2+v^2+w^2) + eps
	.macro ENERGY rho, u, v, w, eps, dst
	movsd	\u, %xmm0
	mulsd	%xmm0, %xmm0
	movsd	\v, %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	\w, %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	\rho, %xmm0
	mulsd	C_HALF(%rip), %xmm0
	addsd	\eps, %xmm0
	movsd	%xmm0, \dst
	.endm

# Physical flux (5 comps) and conserved state (5 comps) for one side
	.macro FLUXV rho, u, v, w, p, E, FV, UV
	movsd	\rho, %xmm0               # rho
	movsd	%xmm0, \UV+0(%rbp)        # U0 = rho
	movsd	\u, %xmm1
	mulsd	%xmm0, %xmm1              # rho u
	movsd	%xmm1, \UV+8(%rbp)        # U1
	movsd	\v, %xmm2
	mulsd	%xmm0, %xmm2              # rho v
	movsd	%xmm2, \UV+16(%rbp)       # U2
	movsd	\w, %xmm3
	mulsd	%xmm0, %xmm3              # rho w
	movsd	%xmm3, \UV+24(%rbp)       # U3
	movsd	\E, %xmm4
	movsd	%xmm4, \UV+32(%rbp)       # U4 = E
	movsd	%xmm1, \FV+0(%rbp)        # F0 = rho u
	movsd	\p, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	\u, %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, \FV+8(%rbp)        # F1 = rho u u + p
	movapd	%xmm1, %xmm6
	mulsd	\v, %xmm6
	movsd	%xmm6, \FV+16(%rbp)       # F2 = rho u v
	movapd	%xmm1, %xmm6
	mulsd	\w, %xmm6
	movsd	%xmm6, \FV+24(%rbp)       # F3 = rho u w
	movapd	%xmm4, %xmm6
	addsd	%xmm5, %xmm6
	mulsd	\u, %xmm6
	movsd	%xmm6, \FV+32(%rbp)       # F4 = (E+p) u
	.endm

# Copy 5 doubles from \src into FRES
	.macro COPY5 src
	xorl	%r9d, %r9d
.Lcp\@:
	movsd	\src(%rbp,%r9,1), %xmm0
	movsd	%xmm0, FRES(%rbp,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lcp\@
	.endm

# Zero-flux test: if 0 < x < tiny, jump to tgt. Needs %xmm13=tiny, %xmm14=0.
	.macro ZCHK x, tgt
	movsd	\x, %xmm0
	ucomisd	%xmm14, %xmm0             # ja iff x > 0
	jbe	.Lzc\@
	ucomisd	%xmm0, %xmm13             # ja iff tiny > x
	ja	\tgt
.Lzc\@:
	.endm

# Viscous-flux conserved vector for raw cell at offset \off from %r10
	.macro WVEC off, dst
	movsd	\off(%r10), %xmm0         # rho
	movsd	%xmm0, \dst(%rbp)
	movsd	\off+8(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, \dst+8(%rbp)       # rho u
	movsd	\off+16(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, \dst+16(%rbp)      # rho v
	movsd	\off+24(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, \dst+24(%rbp)      # rho w
	ENERGY	\off+0(%r10), \off+8(%r10), \off+16(%r10), \off+24(%r10), \off+48(%r10), \dst+32(%rbp)
	.endm

# ---------------- entry ----------------
ni_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$928, %rsp
	leaq	928(%rsp), %rbp

	movq	%rdi, %rbx                # n
	movq	%rsi, %r12                # q
	movq	%rdx, %r13                # shock
	movq	%r8, %r14                 # flux
	movq	%rcx, HYB(%rbp)           # hybrid
	movsd	%xmm0, TINY(%rbp)
	movsd	%xmm1, SDEN(%rbp)
	movsd	%xmm2, SPRS(%rbp)
	movsd	%xmm3, CVIS(%rbp)
	movsd	C_085(%rip), %xmm4
	subsd	C_075(%rip), %xmm4
	movsd	%xmm4, KAD(%rbp)          # 0.85-0.75
	movsd	C_075(%rip), %xmm4
	subsd	C_025(%rip), %xmm4
	movsd	%xmm4, KTD(%rbp)          # 0.75-0.25

	xorl	%r15d, %r15d              # f = 0
.Lface:
	cmpq	%rbx, %r15
	ja	.Ldone

	# cell pointers: A = f-1, B = f;  cb = q + 56*(C+3)
	movq	%r15, %rax
	imulq	$56, %rax, %rax
	leaq	112(%r12,%rax,1), %r10    # cbA = q + 56f + 112
	movq	%r10, CBA(%rbp)
	addq	$56, %r10
	movq	%r10, CBB(%rbp)

	# flattening coefficients
	movq	CBA(%rbp), %r10
	FLAT	%r10, FA
	movq	CBB(%rbp), %r10
	FLAT	%r10, FB

	# reconstructions: Q+ of A, Q- of B
	movq	CBA(%rbp), %r10
	RECON	%r10, FA, STL, DUM
	movq	CBB(%rbp), %r10
	RECON	%r10, FB, DUM, STR

	# clamp density and pressure
	movsd	STL+0(%rbp), %xmm0
	maxsd	SDEN(%rbp), %xmm0
	movsd	%xmm0, STL+0(%rbp)
	movsd	STL+32(%rbp), %xmm0
	maxsd	SPRS(%rbp), %xmm0
	movsd	%xmm0, STL+32(%rbp)
	movsd	STR+0(%rbp), %xmm0
	maxsd	SDEN(%rbp), %xmm0
	movsd	%xmm0, STR+0(%rbp)
	movsd	STR+32(%rbp), %xmm0
	maxsd	SPRS(%rbp), %xmm0
	movsd	%xmm0, STR+32(%rbp)

	# H = shock[f] != 0 || shock[f+1] != 0
	movq	(%r13,%r15,8), %rax
	movq	8(%r13,%r15,8), %rcx
	orq	%rcx, %rax
	setne	%al
	movzbq	%al, %rax
	movq	%rax, HF(%rbp)

	# zero-flux test
	xorpd	%xmm14, %xmm14
	movsd	TINY(%rbp), %xmm13
	ZCHK	STL+0(%rbp), .Lzero
	ZCHK	STL+32(%rbp), .Lzero
	ZCHK	STR+0(%rbp), .Lzero
	ZCHK	STR+32(%rbp), .Lzero
	jmp	.Lnz
.Lzero:
	COPY_ZERO_FRES:
	xorpd	%xmm0, %xmm0
	xorl	%r9d, %r9d
.Lzl:
	movsd	%xmm0, FRES(%rbp,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lzl
	jmp	.Lvisc

.Lnz:
	# sound speeds
	movsd	STL+40(%rbp), %xmm0
	mulsd	STL+32(%rbp), %xmm0
	divsd	STL+0(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, CL(%rbp)
	movsd	STR+40(%rbp), %xmm0
	mulsd	STR+32(%rbp), %xmm0
	divsd	STR+0(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, CR(%rbp)

	# S_L and S_R
	movsd	STL+8(%rbp), %xmm0
	subsd	CL(%rbp), %xmm0
	movsd	STR+8(%rbp), %xmm1
	subsd	CR(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, SLV(%rbp)
	movsd	STL+8(%rbp), %xmm0
	addsd	CL(%rbp), %xmm0
	movsd	STR+8(%rbp), %xmm1
	addsd	CR(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, SRV(%rbp)

	# total energies
	ENERGY	STL+0(%rbp), STL+8(%rbp), STL+16(%rbp), STL+24(%rbp), STL+48(%rbp), EL(%rbp)
	ENERGY	STR+0(%rbp), STR+8(%rbp), STR+16(%rbp), STR+24(%rbp), STR+48(%rbp), ER(%rbp)

	# fluxes and conserved states
	FLUXV	STL+0(%rbp), STL+8(%rbp), STL+16(%rbp), STL+24(%rbp), STL+32(%rbp), EL(%rbp), FLV, ULV
	FLUXV	STR+0(%rbp), STR+8(%rbp), STR+16(%rbp), STR+24(%rbp), STR+32(%rbp), ER(%rbp), FRV, URV

	# q* = (rhoR uR NR - rhoL uL NL + pL - pR) / (rhoR NR - rhoL NL)
	movsd	STR+0(%rbp), %xmm2        # rhoR
	movsd	SRV(%rbp), %xmm1
	subsd	STR+8(%rbp), %xmm1        # NR = SR - uR
	movsd	%xmm1, NRV(%rbp)
	movapd	%xmm2, %xmm0
	mulsd	STR+8(%rbp), %xmm0        # rhoR uR
	mulsd	%xmm1, %xmm0              # rhoR uR NR
	mulsd	%xmm1, %xmm2              # rhoR NR
	movsd	STL+0(%rbp), %xmm3        # rhoL
	movsd	SLV(%rbp), %xmm4
	subsd	STL+8(%rbp), %xmm4        # NL = SL - uL
	movsd	%xmm4, NLV(%rbp)
	movapd	%xmm3, %xmm5
	mulsd	STL+8(%rbp), %xmm5        # rhoL uL
	mulsd	%xmm4, %xmm5              # rhoL uL NL
	mulsd	%xmm4, %xmm3              # rhoL NL
	subsd	%xmm5, %xmm0
	addsd	STL+32(%rbp), %xmm0       # + pL
	subsd	STR+32(%rbp), %xmm0       # - pR   (numerator)
	subsd	%xmm3, %xmm2              # denominator
	divsd	%xmm2, %xmm0              # q*
	movsd	%xmm0, QS(%rbp)

	# D_L = SL - q*, D_R = SR - q*
	movsd	SLV(%rbp), %xmm6
	subsd	%xmm0, %xmm6
	movsd	%xmm6, DLV(%rbp)
	movsd	SRV(%rbp), %xmm7
	subsd	%xmm0, %xmm7
	movsd	%xmm7, DRV(%rbp)

	# p* = rhoL NL (q* - uL) + pL
	movsd	QS(%rbp), %xmm1
	subsd	STL+8(%rbp), %xmm1
	movsd	STL+0(%rbp), %xmm5
	mulsd	NLV(%rbp), %xmm5
	mulsd	%xmm1, %xmm5
	addsd	STL+32(%rbp), %xmm5
	movsd	%xmm5, PST(%rbp)

	# U*_L
	movsd	STL+0(%rbp), %xmm8
	mulsd	NLV(%rbp), %xmm8
	divsd	DLV(%rbp), %xmm8          # fL = rhoL NL / DL
	movsd	%xmm8, USL+0(%rbp)
	movapd	%xmm8, %xmm9
	mulsd	QS(%rbp), %xmm9
	movsd	%xmm9, USL+8(%rbp)
	movapd	%xmm8, %xmm9
	mulsd	STL+16(%rbp), %xmm9
	movsd	%xmm9, USL+16(%rbp)
	movapd	%xmm8, %xmm9
	mulsd	STL+24(%rbp), %xmm9
	movsd	%xmm9, USL+24(%rbp)
	movsd	EL(%rbp), %xmm9
	mulsd	NLV(%rbp), %xmm9          # EL NL
	movsd	PST(%rbp), %xmm10
	mulsd	QS(%rbp), %xmm10          # p* q*
	addsd	%xmm10, %xmm9
	movsd	STL+32(%rbp), %xmm10
	mulsd	STL+8(%rbp), %xmm10       # pL uL
	subsd	%xmm10, %xmm9
	divsd	DLV(%rbp), %xmm9
	movsd	%xmm9, USL+32(%rbp)

	# U*_R
	movsd	STR+0(%rbp), %xmm8
	mulsd	NRV(%rbp), %xmm8
	divsd	DRV(%rbp), %xmm8          # fR = rhoR NR / DR
	movsd	%xmm8, USR+0(%rbp)
	movapd	%xmm8, %xmm9
	mulsd	QS(%rbp), %xmm9
	movsd	%xmm9, USR+8(%rbp)
	movapd	%xmm8, %xmm9
	mulsd	STR+16(%rbp), %xmm9
	movsd	%xmm9, USR+16(%rbp)
	movapd	%xmm8, %xmm9
	mulsd	STR+24(%rbp), %xmm9
	movsd	%xmm9, USR+24(%rbp)
	movsd	ER(%rbp), %xmm9
	mulsd	NRV(%rbp), %xmm9          # ER NR
	movsd	PST(%rbp), %xmm10
	mulsd	QS(%rbp), %xmm10          # p* q*
	addsd	%xmm10, %xmm9
	movsd	STR+32(%rbp), %xmm10
	mulsd	STR+8(%rbp), %xmm10       # pR uR
	subsd	%xmm10, %xmm9
	divsd	DRV(%rbp), %xmm9
	movsd	%xmm9, USR+32(%rbp)

	# choose F^R
	xorpd	%xmm14, %xmm14
	cmpq	$0, HYB(%rbp)
	je	.Lstd
	cmpq	$0, HF(%rbp)
	je	.Lstd

	# hybrid branch (shock present)
	movsd	SLV(%rbp), %xmm0
	ucomisd	%xmm14, %xmm0             # ja iff SL > 0
	ja	.Lhy_fl
	movsd	SRV(%rbp), %xmm1
	ucomisd	%xmm1, %xmm14             # ja iff SR < 0
	ja	.Lhy_fr
	# HLL: (SR F_L - SL F_R + SR SL (U_R - U_L)) / (SR - SL)
	movsd	SRV(%rbp), %xmm15
	subsd	SLV(%rbp), %xmm15
	movsd	SRV(%rbp), %xmm0
	mulsd	SLV(%rbp), %xmm0
	movsd	%xmm0, DSL(%rbp)
	xorl	%r9d, %r9d
.Lhl:
	movsd	SRV(%rbp), %xmm4
	mulsd	FLV(%rbp,%r9,1), %xmm4
	movsd	SLV(%rbp), %xmm5
	mulsd	FRV(%rbp,%r9,1), %xmm5
	subsd	%xmm5, %xmm4
	movsd	URV(%rbp,%r9,1), %xmm6
	subsd	ULV(%rbp,%r9,1), %xmm6
	mulsd	DSL(%rbp), %xmm6
	addsd	%xmm6, %xmm4
	divsd	%xmm15, %xmm4
	movsd	%xmm4, FRES(%rbp,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lhl
	jmp	.Lvisc
.Lhy_fl:
	COPY5	FLV
	jmp	.Lvisc
.Lhy_fr:
	COPY5	FRV
	jmp	.Lvisc

	# standard HLLC branch
.Lstd:
	movsd	SLV(%rbp), %xmm0
	ucomisd	%xmm14, %xmm0
	jae	.Lc1                      # SL >= 0 -> F_L
	movsd	QS(%rbp), %xmm1
	ucomisd	%xmm14, %xmm1
	jae	.Lc2                      # q* >= 0
	movsd	SRV(%rbp), %xmm2
	ucomisd	%xmm14, %xmm2
	jae	.Lc3                      # SR >= 0
	COPY5	FRV                       # F_R
	jmp	.Lvisc
.Lc1:
	COPY5	FLV
	jmp	.Lvisc
.Lc2:
	movsd	SLV(%rbp), %xmm0
	xorl	%r9d, %r9d
.Lc2l:
	movsd	USL(%rbp,%r9,1), %xmm1
	subsd	ULV(%rbp,%r9,1), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	FLV(%rbp,%r9,1), %xmm1
	movsd	%xmm1, FRES(%rbp,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lc2l
	jmp	.Lvisc
.Lc3:
	movsd	SRV(%rbp), %xmm0
	xorl	%r9d, %r9d
.Lc3l:
	movsd	USR(%rbp,%r9,1), %xmm1
	subsd	URV(%rbp,%r9,1), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	FRV(%rbp,%r9,1), %xmm1
	movsd	%xmm1, FRES(%rbp,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lc3l
	jmp	.Lvisc

# ---------------- artificial viscosity and store ----------------
.Lvisc:
	movq	CBA(%rbp), %r10
	# nu = cvisc * max(uA - uB, 0)
	movsd	8(%r10), %xmm0
	subsd	64(%r10), %xmm0           # uA - uB  (cell B = A + 56 bytes)
	xorpd	%xmm1, %xmm1
	maxsd	%xmm0, %xmm1
	mulsd	CVIS(%rbp), %xmm1
	movsd	%xmm1, NU(%rbp)

	WVEC	0, WAS                    # W_A from raw cell A
	WVEC	56, WBS                   # W_B from raw cell B

	# flux base = flux + 5f doubles
	movq	%r15, %rax
	imulq	$40, %rax, %rax
	addq	%r14, %rax
	xorl	%r9d, %r9d
.Lvl:
	movsd	WAS(%rbp,%r9,1), %xmm0
	subsd	WBS(%rbp,%r9,1), %xmm0
	mulsd	NU(%rbp), %xmm0
	addsd	FRES(%rbp,%r9,1), %xmm0
	movsd	%xmm0, (%rax,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	.Lvl

	incq	%r15
	jmp	.Lface

.Ldone:
	addq	$928, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	ni_faceflux, .-ni_faceflux

# ---------------- constants ----------------
	.section .rodata
	.p2align 3
C_ONE:	.double 1.0
C_HALF:	.double 0.5
C_THIRD:	.double 0.33333333333333331
C_T16:	.double 0.16666666666666666
C_T56:	.double 0.83333333333333337
C_T76:	.double 1.1666666666666667
C_T116:	.double 1.8333333333333333
C_1312:	.double 1.0833333333333333
C_QUART:	.double 0.25
C_EPSB:	.double 1e-36
C_ETA:	.double 1e-99
C_085:	.double 0.85
C_075:	.double 0.75
C_025:	.double 0.25
C_P1:	.double 0.1
C_P2:	.double 0.6
C_P3:	.double 0.3

	.section .note.GNU-stack,"",@progbits
