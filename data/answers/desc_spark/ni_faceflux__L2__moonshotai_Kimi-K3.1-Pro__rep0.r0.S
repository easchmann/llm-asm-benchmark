	.equ	L_TINY,       0
	.equ	L_SMALLDENS,  8
	.equ	L_SMALLPRES,  16
	.equ	L_CVISC,      24
	.equ	L_HYBRID,     32
	.equ	L_HFLAG,      40
	.equ	L_PTRA,       48
	.equ	L_PTRB,       56
	.equ	L_RECF,       64
	.equ	L_DP,         72
	.equ	L_AFLAT,      80
	.equ	L_QSTAR,      88
	.equ	L_PSTAR,      96
	.equ	L_SL,         104
	.equ	L_SR,         112
	.equ	L_CL,         120
	.equ	L_CR,         128
	.equ	L_NL,         136
	.equ	L_NR,         144
	.equ	L_DEN,        152
	.equ	L_NU,         160
	.equ	L_DSTAR,      168
	.equ	L_RSTAR,      176
	.equ	L_SCRATCH,    184

	.equ	L_VL,         192
	.equ	L_VR,         256
	.equ	L_QP,         320
	.equ	L_QM,         384
	.equ	L_UL,         448
	.equ	L_UR,         488
	.equ	L_FL,         528
	.equ	L_FR,         568
	.equ	L_RF,         608

	.equ	L_QM2,        648
	.equ	L_QM1,        656
	.equ	L_Q0,         664
	.equ	L_Q1,         672
	.equ	L_Q2,         680
	.equ	L_P1,         688
	.equ	L_P2,         696
	.equ	L_P3,         704
	.equ	L_M1,         712
	.equ	L_M2,         720
	.equ	L_M3,         728
	.equ	L_B1,         736
	.equ	L_B2,         744
	.equ	L_B3,         752
	.equ	L_TAU,        760
	.equ	L_A1,         768
	.equ	L_A2,         776
	.equ	L_A3,         784
	.equ	L_RAWP,       792
	.equ	L_RAWM,       800
	.equ	L_DENP,       808
	.equ	L_DENM,       816

	.equ	L_FRAME_SIZE, 896


/* Compute the flattening coefficient for the cell whose first value is at
   the address in the macro argument.  The result is stored in L_RECF. */
	.macro	FLATTEN base
	movsd	88(\base), %xmm0
	subsd	-24(\base), %xmm0
	andpd	C_ABS(%rip), %xmm0
	movsd	%xmm0, L_DP(%rsp)

	movsd	144(\base), %xmm1
	subsd	-80(\base), %xmm1
	andpd	C_ABS(%rip), %xmm1
	maxsd	C_ETA(%rip), %xmm1
	divsd	%xmm1, %xmm0

	movsd	C_085(%rip), %xmm2
	subsd	%xmm0, %xmm2
	divsd	C_01(%rip), %xmm2
	minsd	C_ONE(%rip), %xmm2
	maxsd	C_ZERO(%rip), %xmm2
	movsd	%xmm2, L_AFLAT(%rsp)

	movsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, L_RECF(%rsp)

	movsd	8(\base), %xmm0
	ucomisd	64(\base), %xmm0
	jbe	.Lflatten_done\@

	movsd	40(\base), %xmm0
	mulsd	32(\base), %xmm0
	movsd	L_DP(%rsp), %xmm1
	divsd	%xmm0, %xmm1

	movsd	C_075(%rip), %xmm2
	subsd	%xmm1, %xmm2
	divsd	C_HALF(%rip), %xmm2
	minsd	C_ONE(%rip), %xmm2
	maxsd	C_ZERO(%rip), %xmm2
	maxsd	L_AFLAT(%rsp), %xmm2
	movsd	%xmm2, L_RECF(%rsp)

.Lflatten_done\@:
	.endm


/* Reconstruct all seven variables at the cell addressed by r9.  Both
   unlimited-limiter results are formed because the limiter couples Q+ and
   Q-.  Results are stored in L_QP and L_QM. */
	.macro	RECON
	xorl	%r10d, %r10d
.Lrecon_loop\@:
	movsd	-112(%r9,%r10,1), %xmm0
	movsd	%xmm0, L_QM2(%rsp)
	movsd	-56(%r9,%r10,1), %xmm0
	movsd	%xmm0, L_QM1(%rsp)
	movsd	0(%r9,%r10,1), %xmm0
	movsd	%xmm0, L_Q0(%rsp)
	movsd	56(%r9,%r10,1), %xmm0
	movsd	%xmm0, L_Q1(%rsp)
	movsd	112(%r9,%r10,1), %xmm0
	movsd	%xmm0, L_Q2(%rsp)

	/* P1 = q_-2/3 - 7 q_-1/6 + 11 q_0/6. */
	movsd	L_QM2(%rsp), %xmm0
	mulsd	C_THIRD(%rip), %xmm0
	movsd	L_QM1(%rsp), %xmm1
	mulsd	C_SEVEN_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	L_Q0(%rsp), %xmm1
	mulsd	C_ELEVEN_SIXTH(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, L_P1(%rsp)

	/* P2 = -q_-1/6 + 5 q_0/6 + q_1/3. */
	movsd	L_Q0(%rsp), %xmm0
	mulsd	C_FIVE_SIXTH(%rip), %xmm0
	movsd	L_QM1(%rsp), %xmm1
	mulsd	C_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	L_Q1(%rsp), %xmm1
	mulsd	C_THIRD(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, L_P2(%rsp)

	/* P3 = q_0/3 + 5 q_1/6 - q_2/6. */
	movsd	L_Q0(%rsp), %xmm0
	mulsd	C_THIRD(%rip), %xmm0
	movsd	L_Q1(%rsp), %xmm1
	mulsd	C_FIVE_SIXTH(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	L_Q2(%rsp), %xmm1
	mulsd	C_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, L_P3(%rsp)

	/* M1 = -q_-2/6 + 5 q_-1/6 + q_0/3. */
	movsd	L_QM1(%rsp), %xmm0
	mulsd	C_FIVE_SIXTH(%rip), %xmm0
	movsd	L_Q0(%rsp), %xmm1
	mulsd	C_THIRD(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	L_QM2(%rsp), %xmm1
	mulsd	C_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, L_M1(%rsp)

	/* M2 = q_-1/3 + 5 q_0/6 - q_1/6. */
	movsd	L_QM1(%rsp), %xmm0
	mulsd	C_THIRD(%rip), %xmm0
	movsd	L_Q0(%rsp), %xmm1
	mulsd	C_FIVE_SIXTH(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	L_Q1(%rsp), %xmm1
	mulsd	C_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, L_M2(%rsp)

	/* M3 = 11 q_0/6 - 7 q_1/6 + q_2/3. */
	movsd	L_Q0(%rsp), %xmm0
	mulsd	C_ELEVEN_SIXTH(%rip), %xmm0
	movsd	L_Q1(%rsp), %xmm1
	mulsd	C_SEVEN_SIXTH(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	L_Q2(%rsp), %xmm1
	mulsd	C_THIRD(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, L_M3(%rsp)

	/* beta1. */
	movsd	L_QM1(%rsp), %xmm0
	addsd	%xmm0, %xmm0
	movsd	L_QM2(%rsp), %xmm1
	subsd	%xmm0, %xmm1
	addsd	L_Q0(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	C_13_12(%rip), %xmm1

	movsd	L_QM1(%rsp), %xmm0
	mulsd	C_FOUR(%rip), %xmm0
	movsd	L_QM2(%rsp), %xmm2
	subsd	%xmm0, %xmm2
	movsd	L_Q0(%rsp), %xmm0
	mulsd	C_THREE(%rip), %xmm0
	addsd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	C_QUARTER(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, L_B1(%rsp)

	/* beta2. */
	movsd	L_Q0(%rsp), %xmm0
	addsd	%xmm0, %xmm0
	movsd	L_QM1(%rsp), %xmm1
	subsd	%xmm0, %xmm1
	addsd	L_Q1(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	C_13_12(%rip), %xmm1

	movsd	L_QM1(%rsp), %xmm2
	subsd	L_Q1(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	C_QUARTER(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, L_B2(%rsp)

	/* beta3. */
	movsd	L_Q1(%rsp), %xmm0
	addsd	%xmm0, %xmm0
	movsd	L_Q0(%rsp), %xmm1
	subsd	%xmm0, %xmm1
	addsd	L_Q2(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	C_13_12(%rip), %xmm1

	movsd	L_Q0(%rsp), %xmm2
	mulsd	C_THREE(%rip), %xmm2
	movsd	L_Q1(%rsp), %xmm0
	mulsd	C_FOUR(%rip), %xmm0
	subsd	%xmm0, %xmm2
	addsd	L_Q2(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	C_QUARTER(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, L_B3(%rsp)

	/* tau5 and the three common nonlinear factors. */
	movsd	L_B1(%rsp), %xmm0
	subsd	L_B3(%rsp), %xmm0
	andpd	C_ABS(%rip), %xmm0
	movsd	%xmm0, L_TAU(%rsp)

	movsd	L_B1(%rsp), %xmm1
	addsd	C_EPS(%rip), %xmm1
	movsd	L_TAU(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	addsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, L_A1(%rsp)

	movsd	L_B2(%rsp), %xmm1
	addsd	C_EPS(%rip), %xmm1
	movsd	L_TAU(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	addsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, L_A2(%rsp)

	movsd	L_B3(%rsp), %xmm1
	addsd	C_EPS(%rip), %xmm1
	movsd	L_TAU(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	addsd	C_ONE(%rip), %xmm0
	movsd	%xmm0, L_A3(%rsp)

	/* Plus-state denominator. */
	movsd	L_A1(%rsp), %xmm0
	mulsd	C_01(%rip), %xmm0
	movsd	L_A2(%rsp), %xmm1
	mulsd	C_06(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	L_A3(%rsp), %xmm1
	mulsd	C_03(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, L_DENP(%rsp)

	/* Plus-state numerator and quotient. */
	movsd	L_A1(%rsp), %xmm0
	mulsd	C_01(%rip), %xmm0
	mulsd	L_P1(%rsp), %xmm0
	movsd	L_A2(%rsp), %xmm1
	mulsd	C_06(%rip), %xmm1
	mulsd	L_P2(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	L_A3(%rsp), %xmm1
	mulsd	C_03(%rip), %xmm1
	mulsd	L_P3(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	L_DENP(%rsp), %xmm0
	movsd	%xmm0, L_RAWP(%rsp)

	/* Minus-state denominator. */
	movsd	L_A1(%rsp), %xmm0
	mulsd	C_03(%rip), %xmm0
	movsd	L_A2(%rsp), %xmm1
	mulsd	C_06(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	L_A3(%rsp), %xmm1
	mulsd	C_01(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, L_DENM(%rsp)

	/* Minus-state numerator and quotient. */
	movsd	L_A1(%rsp), %xmm0
	mulsd	C_03(%rip), %xmm0
	mulsd	L_M1(%rsp), %xmm0
	movsd	L_A2(%rsp), %xmm1
	mulsd	C_06(%rip), %xmm1
	mulsd	L_M2(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	L_A3(%rsp), %xmm1
	mulsd	C_01(%rip), %xmm1
	mulsd	L_M3(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	L_DENM(%rsp), %xmm0
	movsd	%xmm0, L_RAWM(%rsp)

	/* Apply flattening. */
	movsd	L_RAWP(%rsp), %xmm0
	subsd	L_Q0(%rsp), %xmm0
	mulsd	L_RECF(%rsp), %xmm0
	addsd	L_Q0(%rsp), %xmm0
	movsd	%xmm0, L_QP(%rsp,%r10,1)

	movsd	L_RAWM(%rsp), %xmm0
	subsd	L_Q0(%rsp), %xmm0
	mulsd	L_RECF(%rsp), %xmm0
	addsd	L_Q0(%rsp), %xmm0
	movsd	%xmm0, L_QM(%rsp,%r10,1)

	/* Monotonicity limiter, independently for this variable. */
	movsd	L_QP(%rsp,%r10,1), %xmm0
	subsd	L_Q0(%rsp), %xmm0
	movsd	L_Q0(%rsp), %xmm1
	subsd	L_QM(%rsp,%r10,1), %xmm1
	mulsd	%xmm1, %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lrecon_keep\@
	movsd	L_Q0(%rsp), %xmm0
	movsd	%xmm0, L_QP(%rsp,%r10,1)
	movsd	%xmm0, L_QM(%rsp,%r10,1)

.Lrecon_keep\@:
	addq	$8, %r10
	cmpq	$56, %r10
	jne	.Lrecon_loop\@
	.endm


/* Form the five conserved variables and five physical fluxes for a side. */
	.macro	MAKE_STATE st, uu, ff
	movsd	\st+8(%rsp), %xmm0
	movsd	%xmm0, %xmm1
	mulsd	%xmm1, %xmm1
	movsd	\st+16(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	\st+24(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	\st(%rsp), %xmm1
	mulsd	C_HALF(%rip), %xmm1
	addsd	\st+48(%rsp), %xmm1
	movsd	%xmm1, \uu+32(%rsp)

	movsd	\st(%rsp), %xmm2
	movsd	%xmm2, \uu(%rsp)

	movsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, \uu+8(%rsp)
	movsd	%xmm3, L_SCRATCH(%rsp)

	movsd	%xmm2, %xmm4
	mulsd	\st+16(%rsp), %xmm4
	movsd	%xmm4, \uu+16(%rsp)

	mulsd	\st+24(%rsp), %xmm2
	movsd	%xmm2, \uu+24(%rsp)

	movsd	L_SCRATCH(%rsp), %xmm3
	movsd	%xmm3, \ff(%rsp)

	movsd	%xmm3, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	\st+32(%rsp), %xmm4
	movsd	%xmm4, \ff+8(%rsp)

	movsd	%xmm3, %xmm4
	mulsd	\st+16(%rsp), %xmm4
	movsd	%xmm4, \ff+16(%rsp)

	mulsd	\st+24(%rsp), %xmm3
	movsd	%xmm3, \ff+24(%rsp)

	movsd	\uu+32(%rsp), %xmm1
	addsd	\st+32(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, \ff+32(%rsp)
	.endm


	.macro	COPY5 src, dst
	movsd	\src(%rsp), %xmm0
	movsd	%xmm0, \dst(%rsp)
	movsd	\src+8(%rsp), %xmm0
	movsd	%xmm0, \dst+8(%rsp)
	movsd	\src+16(%rsp), %xmm0
	movsd	%xmm0, \dst+16(%rsp)
	movsd	\src+24(%rsp), %xmm0
	movsd	%xmm0, \dst+24(%rsp)
	movsd	\src+32(%rsp), %xmm0
	movsd	%xmm0, \dst+32(%rsp)
	.endm


/* Construct F_s + S_s (U*_s-U_s) in L_RF. */
	.macro	STAR_FLUX st, uu, ff, speed, nn
	movsd	\speed(%rsp), %xmm0
	subsd	L_QSTAR(%rsp), %xmm0
	movsd	%xmm0, L_DSTAR(%rsp)

	movsd	\st(%rsp), %xmm1
	mulsd	\nn(%rsp), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, L_RSTAR(%rsp)

	subsd	\uu(%rsp), %xmm1
	mulsd	\speed(%rsp), %xmm1
	addsd	\ff(%rsp), %xmm1
	movsd	%xmm1, L_RF(%rsp)

	movsd	L_RSTAR(%rsp), %xmm0
	mulsd	L_QSTAR(%rsp), %xmm0
	subsd	\uu+8(%rsp), %xmm0
	mulsd	\speed(%rsp), %xmm0
	addsd	\ff+8(%rsp), %xmm0
	movsd	%xmm0, L_RF+8(%rsp)

	movsd	\st(%rsp), %xmm0
	mulsd	\st+16(%rsp), %xmm0
	mulsd	\nn(%rsp), %xmm0
	divsd	L_DSTAR(%rsp), %xmm0
	subsd	\uu+16(%rsp), %xmm0
	mulsd	\speed(%rsp), %xmm0
	addsd	\ff+16(%rsp), %xmm0
	movsd	%xmm0, L_RF+16(%rsp)

	movsd	\st(%rsp), %xmm0
	mulsd	\st+24(%rsp), %xmm0
	mulsd	\nn(%rsp), %xmm0
	divsd	L_DSTAR(%rsp), %xmm0
	subsd	\uu+24(%rsp), %xmm0
	mulsd	\speed(%rsp), %xmm0
	addsd	\ff+24(%rsp), %xmm0
	movsd	%xmm0, L_RF+24(%rsp)

	movsd	\uu+32(%rsp), %xmm0
	mulsd	\nn(%rsp), %xmm0
	movsd	L_PSTAR(%rsp), %xmm1
	mulsd	L_QSTAR(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	\st+32(%rsp), %xmm1
	mulsd	\st+8(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	divsd	L_DSTAR(%rsp), %xmm0
	subsd	\uu+32(%rsp), %xmm0
	mulsd	\speed(%rsp), %xmm0
	addsd	\ff+32(%rsp), %xmm0
	movsd	%xmm0, L_RF+32(%rsp)
	.endm


/* Check (0 < rho < tiny) or (0 < p < tiny) for one side. */
	.macro	CHECK_SMALL st
	xorpd	%xmm0, %xmm0
	movsd	\st(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lcheck_pressure\@
	ucomisd	L_TINY(%rsp), %xmm1
	jb	.Lzero_riemann
.Lcheck_pressure\@:
	xorpd	%xmm0, %xmm0
	movsd	\st+32(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lcheck_done\@
	ucomisd	L_TINY(%rsp), %xmm1
	jb	.Lzero_riemann
.Lcheck_done\@:
	.endm


	.text
	.p2align	4
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$L_FRAME_SIZE, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%r8, %r15
	movq	%rcx, L_HYBRID(%rsp)
	movsd	%xmm0, L_TINY(%rsp)
	movsd	%xmm1, L_SMALLDENS(%rsp)
	movsd	%xmm2, L_SMALLPRES(%rsp)
	movsd	%xmm3, L_CVISC(%rsp)

	xorl	%ebx, %ebx

.Lface_loop:
	/* r9 = original cell A=f-1. */
	leaq	2(%rbx), %rax
	imulq	$56, %rax, %rax
	movq	%r13, %r9
	addq	%rax, %r9
	movq	%r9, L_PTRA(%rsp)
	leaq	56(%r9), %rax
	movq	%rax, L_PTRB(%rsp)

	/* Q+ at A. */
	FLATTEN	%r9
	RECON
	xorl	%r10d, %r10d
.Lcopy_left_state:
	movsd	L_QP(%rsp,%r10,1), %xmm0
	movsd	%xmm0, L_VL(%rsp,%r10,1)
	addq	$8, %r10
	cmpq	$56, %r10
	jne	.Lcopy_left_state

	/* Q- at B=A+1. */
	addq	$56, %r9
	FLATTEN	%r9
	RECON
	xorl	%r10d, %r10d
.Lcopy_right_state:
	movsd	L_QM(%rsp,%r10,1), %xmm0
	movsd	%xmm0, L_VR(%rsp,%r10,1)
	addq	$8, %r10
	cmpq	$56, %r10
	jne	.Lcopy_right_state

	/* Density and pressure floors on both reconstructed face states. */
	movsd	L_VL(%rsp), %xmm0
	maxsd	L_SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, L_VL(%rsp)
	movsd	L_VR(%rsp), %xmm0
	maxsd	L_SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, L_VR(%rsp)

	movsd	L_VL+32(%rsp), %xmm0
	maxsd	L_SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, L_VL+32(%rsp)
	movsd	L_VR+32(%rsp), %xmm0
	maxsd	L_SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, L_VR+32(%rsp)

	/* H = shock[A] OR shock[B]. */
	movq	(%r14,%rbx,8), %rax
	orq	8(%r14,%rbx,8), %rax
	movq	%rax, L_HFLAG(%rsp)

	CHECK_SMALL	L_VL
	CHECK_SMALL	L_VR

	/* Sound speeds. */
	movsd	L_VL+40(%rsp), %xmm0
	mulsd	L_VL+32(%rsp), %xmm0
	divsd	L_VL(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, L_CL(%rsp)

	movsd	L_VR+40(%rsp), %xmm0
	mulsd	L_VR+32(%rsp), %xmm0
	divsd	L_VR(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, L_CR(%rsp)

	/* Signal speeds. */
	movsd	L_VL+8(%rsp), %xmm0
	subsd	L_CL(%rsp), %xmm0
	movsd	L_VR+8(%rsp), %xmm1
	subsd	L_CR(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, L_SL(%rsp)

	movsd	L_VL+8(%rsp), %xmm0
	addsd	L_CL(%rsp), %xmm0
	movsd	L_VR+8(%rsp), %xmm1
	addsd	L_CR(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, L_SR(%rsp)

	MAKE_STATE	L_VL, L_UL, L_FL
	MAKE_STATE	L_VR, L_UR, L_FR

	cmpq	$0, L_HYBRID(%rsp)
	je	.Lhllc
	cmpq	$0, L_HFLAG(%rsp)
	jne	.Lhybrid_hll

.Lhllc:
	/* N_R and N_L. */
	movsd	L_SR(%rsp), %xmm0
	subsd	L_VR+8(%rsp), %xmm0
	movsd	%xmm0, L_NR(%rsp)
	movsd	L_SL(%rsp), %xmm2
	subsd	L_VL+8(%rsp), %xmm2
	movsd	%xmm2, L_NL(%rsp)

	/* q* numerator. */
	movsd	L_UR+8(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	L_UL+8(%rsp), %xmm3
	mulsd	%xmm2, %xmm3
	subsd	%xmm3, %xmm1
	addsd	L_VL+32(%rsp), %xmm1
	subsd	L_VR+32(%rsp), %xmm1

	/* q* denominator and quotient. */
	movsd	L_VR(%rsp), %xmm3
	mulsd	L_NR(%rsp), %xmm3
	movsd	L_VL(%rsp), %xmm4
	mulsd	L_NL(%rsp), %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm1
	movsd	%xmm1, L_QSTAR(%rsp)

	/* p*. */
	movsd	L_VL(%rsp), %xmm0
	mulsd	L_NL(%rsp), %xmm0
	movsd	L_QSTAR(%rsp), %xmm1
	subsd	L_VL+8(%rsp), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	L_VL+32(%rsp), %xmm0
	movsd	%xmm0, L_PSTAR(%rsp)

	xorpd	%xmm0, %xmm0
	movsd	L_SL(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jae	.Lflux_from_left

	movsd	L_QSTAR(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jae	.Lleft_star

	movsd	L_SR(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jae	.Lright_star
	jmp	.Lflux_from_right

.Lleft_star:
	STAR_FLUX	L_VL, L_UL, L_FL, L_SL, L_NL
	jmp	.Lviscosity

.Lright_star:
	STAR_FLUX	L_VR, L_UR, L_FR, L_SR, L_NR
	jmp	.Lviscosity

.Lhybrid_hll:
	xorpd	%xmm0, %xmm0
	movsd	L_SL(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	ja	.Lflux_from_left

	movsd	L_SR(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1
	jb	.Lflux_from_right

	movsd	L_SR(%rsp), %xmm0
	subsd	L_SL(%rsp), %xmm0
	movsd	%xmm0, L_DEN(%rsp)

	xorl	%r10d, %r10d
.Lhll_components:
	movsd	L_SR(%rsp), %xmm0
	mulsd	L_FL(%rsp,%r10,1), %xmm0
	movsd	L_SL(%rsp), %xmm1
	mulsd	L_FR(%rsp,%r10,1), %xmm1
	subsd	%xmm1, %xmm0

	movsd	L_SR(%rsp), %xmm1
	mulsd	L_SL(%rsp), %xmm1
	movsd	L_UR(%rsp,%r10,1), %xmm2
	subsd	L_UL(%rsp,%r10,1), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	L_DEN(%rsp), %xmm0
	movsd	%xmm0, L_RF(%rsp,%r10,1)

	addq	$8, %r10
	cmpq	$40, %r10
	jne	.Lhll_components
	jmp	.Lviscosity

.Lflux_from_left:
	COPY5	L_FL, L_RF
	jmp	.Lviscosity

.Lflux_from_right:
	COPY5	L_FR, L_RF
	jmp	.Lviscosity

.Lzero_riemann:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, L_RF(%rsp)
	movsd	%xmm0, L_RF+8(%rsp)
	movsd	%xmm0, L_RF+16(%rsp)
	movsd	%xmm0, L_RF+24(%rsp)
	movsd	%xmm0, L_RF+32(%rsp)

.Lviscosity:
	movq	L_PTRA(%rsp), %rsi
	movq	L_PTRB(%rsp), %rdx

	/* nu = cvisc * max(u_A-u_B, 0). */
	movsd	8(%rsi), %xmm0
	subsd	8(%rdx), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	L_CVISC(%rsp), %xmm0
	movsd	%xmm0, L_NU(%rsp)

	movq	%rbx, %rax
	imulq	$40, %rax, %rax
	leaq	(%r15,%rax), %rdi

	/* Mass. */
	movsd	0(%rsi), %xmm0
	subsd	0(%rdx), %xmm0
	mulsd	L_NU(%rsp), %xmm0
	addsd	L_RF(%rsp), %xmm0
	movsd	%xmm0, 0(%rdi)

	/* X momentum. */
	movsd	0(%rsi), %xmm0
	mulsd	8(%rsi), %xmm0
	movsd	0(%rdx), %xmm1
	mulsd	8(%rdx), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	L_NU(%rsp), %xmm0
	addsd	L_RF+8(%rsp), %xmm0
	movsd	%xmm0, 8(%rdi)

	/* Y momentum. */
	movsd	0(%rsi), %xmm0
	mulsd	16(%rsi), %xmm0
	movsd	0(%rdx), %xmm1
	mulsd	16(%rdx), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	L_NU(%rsp), %xmm0
	addsd	L_RF+16(%rsp), %xmm0
	movsd	%xmm0, 16(%rdi)

	/* Z momentum. */
	movsd	0(%rsi), %xmm0
	mulsd	24(%rsi), %xmm0
	movsd	0(%rdx), %xmm1
	mulsd	24(%rdx), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	L_NU(%rsp), %xmm0
	addsd	L_RF+24(%rsp), %xmm0
	movsd	%xmm0, 24(%rdi)

	/* Original-cell total energy at A. */
	movsd	8(%rsi), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%rsi), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%rsi), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	0(%rsi), %xmm0
	mulsd	C_HALF(%rip), %xmm0
	addsd	48(%rsi), %xmm0

	/* Original-cell total energy at B. */
	movsd	8(%rdx), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%rdx), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%rdx), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	0(%rdx), %xmm1
	mulsd	C_HALF(%rip), %xmm1
	addsd	48(%rdx), %xmm1

	subsd	%xmm1, %xmm0
	mulsd	L_NU(%rsp), %xmm0
	addsd	L_RF+32(%rsp), %xmm0
	movsd	%xmm0, 32(%rdi)

	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lface_loop

	addq	$L_FRAME_SIZE, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux


	.section	.rodata
	.p2align	4
C_ABS:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
C_ZERO:
	.double	0.0
C_ONE:
	.double	1.0
C_HALF:
	.double	0.5
C_QUARTER:
	.double	0.25
C_THREE:
	.double	3.0
C_FOUR:
	.double	4.0
C_075:
	.double	0.75
C_085:
	.double	0.85
C_01:
	.double	0.1
C_03:
	.double	0.3
C_06:
	.double	0.6
C_ETA:
	.double	1e-99
C_EPS:
	.double	1e-36
C_THIRD:
	.double	0.333333333333333333333333333333333333
C_SIXTH:
	.double	0.166666666666666666666666666666666667
C_FIVE_SIXTH:
	.double	0.833333333333333333333333333333333333
C_SEVEN_SIXTH:
	.double	1.166666666666666666666666666666666667
C_ELEVEN_SIXTH:
	.double	1.833333333333333333333333333333333333
C_13_12:
	.double	1.083333333333333333333333333333333333

	.section	.note.GNU-stack,"",@progbits
