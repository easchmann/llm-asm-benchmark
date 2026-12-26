/*
 * ni_faceflux - x86-64 System V implementation (GNU as, AT&T syntax)
 * Scalar SSE2 only. No calls to other functions. No stack arrays
 * scaled with n (fixed-size frame).
 */

	.text

/* ---------- frame layout (byte offsets from %rsp) ---------- */
	.equ TINY,    0
	.equ RHOMIN,  8
	.equ PMIN,   16
	.equ CVISC,  24
	.equ FSLOT,  32
	.equ ZFLAG,  40
	.equ USEH,   48
	.equ BET1,   56
	.equ BET2,   64
	.equ BET3,   72
	.equ TAUV,   80
	.equ AP1,    88
	.equ AP2,    96
	.equ AP3,   104
	.equ AM1,   112
	.equ AM2,   120
	.equ AM3,   128
	.equ ASUMP, 136
	.equ ASUMM, 144
	/* reconstructed states: VST..VST+55 = left (A), VST+56..VST+111 = right (B) */
	.equ VST,   160
	.equ RHOL,  160
	.equ XUL,   168
	.equ YVL,   176
	.equ ZWL,   184
	.equ PL,    192
	.equ GL,    200
	.equ EPSL,  208
	.equ RHOR,  216
	.equ XUR,   224
	.equ YVR,   232
	.equ ZWR,   240
	.equ PR,    248
	.equ GR,    256
	.equ EPSR,  264
	.equ CSL,   272
	.equ CSR,   280
	.equ SLS,   288
	.equ SRS,   296
	.equ ETOTL, 304
	.equ ETOTR, 312
	.equ QS,    320
	.equ PS,    328
	.equ NLS,   336
	.equ NRS,   344
	.equ DLS,   352
	.equ DRS,   360
	.equ KLS,   368
	.equ KRS,   376
	.equ CUL,   400      /* conserved left  (5 doubles) */
	.equ CUR,   440      /* conserved right (5 doubles) */
	.equ FLV,   480      /* F_L (5) */
	.equ FRV,   520      /* F_R (5) */
	.equ USL,   560      /* U*_L (5) */
	.equ USR,   600      /* U*_R (5) */
	.equ FF,    640      /* final F^R (5) */
	.equ WA,    680      /* W_A (5) */
	.equ WB,    720      /* W_B (5) */
	.equ NU,    760
	.equ FRAME, 776

/* ---------- reconstruction of one cell (both sides), for pass ---------- */
/* cdisp : byte displacement of cell C from r14 (cell A base)            */
/* plus  : 1 -> store Q+ (left state, pass A), 0 -> store Q- (right, B)  */
	.macro RECON cdisp, plus
	leaq \cdisp(%r14), %r9

	/* flattening f_C -> FSLOT */
	movsd 88(%r9), %xmm0            /* p_{C+1} */
	subsd -24(%r9), %xmm0           /* - p_{C-1} */
	andpd ABSM(%rip), %xmm0         /* Dp */
	movapd %xmm0, %xmm6
	movsd 144(%r9), %xmm1           /* p_{C+2} */
	subsd -80(%r9), %xmm1           /* - p_{C-2} */
	andpd ABSM(%rip), %xmm1
	maxsd ETA(%rip), %xmm1          /* max(eta, |..|) */
	divsd %xmm1, %xmm0             /* b */
	movsd 40(%r9), %xmm2           /* gamma_C */
	mulsd 32(%r9), %xmm2           /* gamma_C * p_C */
	divsd %xmm2, %xmm6             /* Z */
	movsd c_085(%rip), %xmm4
	subsd %xmm0, %xmm4             /* 0.85 - b */
	divsd K01(%rip), %xmm4
	minsd ONEC(%rip), %xmm4
	maxsd ZEROC(%rip), %xmm4       /* a */
	movsd c_075(%rip), %xmm5
	subsd %xmm6, %xmm5             /* 0.75 - Z */
	divsd K05(%rip), %xmm5
	minsd ONEC(%rip), %xmm5        /* min(1, ...) */
	maxsd %xmm5, %xmm4             /* f = max(a, g) */
	movsd 8(%r9), %xmm7            /* u_C */
	ucomisd 64(%r9), %xmm7         /* u_C > u_{C+1} ? */
	ja .Lfk\@
	movsd ONEC(%rip), %xmm4        /* otherwise f = 1 */
.Lfk\@:
	movsd %xmm4, FSLOT(%rsp)

	xorl %r11d, %r11d
.Lvl\@:
	movsd -112(%r9,%r11,8), %xmm0  /* qm2 */
	movsd -56(%r9,%r11,8), %xmm1   /* qm1 */
	movsd (%r9,%r11,8), %xmm2      /* q0  */
	movsd 56(%r9,%r11,8), %xmm3    /* qp1 */
	movsd 112(%r9,%r11,8), %xmm4   /* qp2 */

	/* beta1 */
	movapd %xmm1, %xmm5
	addsd %xmm1, %xmm5             /* 2 qm1 */
	movapd %xmm0, %xmm6
	subsd %xmm5, %xmm6
	addsd %xmm2, %xmm6             /* qm2 - 2qm1 + q0 */
	mulsd %xmm6, %xmm6
	mulsd C1312(%rip), %xmm6
	movapd %xmm1, %xmm7
	mulsd FOUR(%rip), %xmm7        /* 4 qm1 */
	movapd %xmm0, %xmm8
	subsd %xmm7, %xmm8             /* qm2 - 4qm1 */
	movapd %xmm2, %xmm9
	mulsd THREE(%rip), %xmm9       /* 3 q0 */
	addsd %xmm9, %xmm8
	mulsd %xmm8, %xmm8
	mulsd C14(%rip), %xmm8
	addsd %xmm8, %xmm6
	movsd %xmm6, BET1(%rsp)

	/* beta2 */
	movapd %xmm2, %xmm5
	addsd %xmm2, %xmm5             /* 2 q0 */
	movapd %xmm1, %xmm6
	subsd %xmm5, %xmm6
	addsd %xmm3, %xmm6             /* qm1 - 2q0 + qp1 */
	mulsd %xmm6, %xmm6
	mulsd C1312(%rip), %xmm6
	movapd %xmm1, %xmm7
	subsd %xmm3, %xmm7             /* qm1 - qp1 */
	mulsd %xmm7, %xmm7
	mulsd C14(%rip), %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, BET2(%rsp)

	/* beta3 */
	movapd %xmm3, %xmm5
	addsd %xmm3, %xmm5             /* 2 qp1 */
	movapd %xmm2, %xmm6
	subsd %xmm5, %xmm6
	addsd %xmm4, %xmm6             /* q0 - 2qp1 + qp2 */
	mulsd %xmm6, %xmm6
	mulsd C1312(%rip), %xmm6
	movapd %xmm2, %xmm7
	mulsd THREE(%rip), %xmm7       /* 3 q0 */
	movapd %xmm3, %xmm8
	mulsd FOUR(%rip), %xmm8        /* 4 qp1 */
	subsd %xmm8, %xmm7
	addsd %xmm4, %xmm7             /* 3q0 - 4qp1 + qp2 */
	mulsd %xmm7, %xmm7
	mulsd C14(%rip), %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, BET3(%rsp)

	/* tau5 = |beta1 - beta3| */
	movsd BET1(%rsp), %xmm5
	subsd BET3(%rsp), %xmm5
	andpd ABSM(%rip), %xmm5
	movsd %xmm5, TAUV(%rsp)

	/* alpha^+_k = g+_k (1 + tau/(beta_k+eps)), alpha^-_k = g-_k (...) */
	movsd TAUV(%rsp), %xmm5
	movsd BET1(%rsp), %xmm6
	addsd EPS36(%rip), %xmm6
	movapd %xmm5, %xmm7
	divsd %xmm6, %xmm7
	addsd ONEC(%rip), %xmm7
	movapd %xmm7, %xmm8
	mulsd GP1(%rip), %xmm8
	movsd %xmm8, AP1(%rsp)
	movapd %xmm7, %xmm8
	mulsd GM1(%rip), %xmm8
	movsd %xmm8, AM1(%rsp)

	movsd TAUV(%rsp), %xmm5
	movsd BET2(%rsp), %xmm6
	addsd EPS36(%rip), %xmm6
	movapd %xmm5, %xmm7
	divsd %xmm6, %xmm7
	addsd ONEC(%rip), %xmm7
	movapd %xmm7, %xmm8
	mulsd GP2(%rip), %xmm8
	movsd %xmm8, AP2(%rsp)
	movapd %xmm7, %xmm8
	mulsd GM2(%rip), %xmm8
	movsd %xmm8, AM2(%rsp)

	movsd TAUV(%rsp), %xmm5
	movsd BET3(%rsp), %xmm6
	addsd EPS36(%rip), %xmm6
	movapd %xmm5, %xmm7
	divsd %xmm6, %xmm7
	addsd ONEC(%rip), %xmm7
	movapd %xmm7, %xmm8
	mulsd GP3(%rip), %xmm8
	movsd %xmm8, AP3(%rsp)
	movapd %xmm7, %xmm8
	mulsd GM3(%rip), %xmm8
	movsd %xmm8, AM3(%rsp)

	/* sums of alphas */
	movsd AP1(%rsp), %xmm8
	addsd AP2(%rsp), %xmm8
	addsd AP3(%rsp), %xmm8
	movsd %xmm8, ASUMP(%rsp)
	movsd AM1(%rsp), %xmm8
	addsd AM2(%rsp), %xmm8
	addsd AM3(%rsp), %xmm8
	movsd %xmm8, ASUMM(%rsp)

	xorpd %xmm15, %xmm15           /* sum alpha^+_k P_k */
	xorpd %xmm14, %xmm14           /* sum alpha^-_k M_k */

	/* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
	movsd C13(%rip), %xmm6
	mulsd %xmm0, %xmm6
	movsd C76(%rip), %xmm7
	mulsd %xmm1, %xmm7
	subsd %xmm7, %xmm6
	movsd C116(%rip), %xmm7
	mulsd %xmm2, %xmm7
	addsd %xmm7, %xmm6
	mulsd AP1(%rsp), %xmm6
	addsd %xmm6, %xmm15

	/* P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1 */
	movsd C56(%rip), %xmm6
	mulsd %xmm2, %xmm6
	movsd C16(%rip), %xmm7
	mulsd %xmm1, %xmm7
	subsd %xmm7, %xmm6
	movsd C13(%rip), %xmm7
	mulsd %xmm3, %xmm7
	addsd %xmm7, %xmm6
	mulsd AP2(%rsp), %xmm6
	addsd %xmm6, %xmm15

	/* P3 = 1/3 q0 + 5/6 qp1 - 1/6 qp2 */
	movsd C13(%rip), %xmm6
	mulsd %xmm2, %xmm6
	movsd C56(%rip), %xmm7
	mulsd %xmm3, %xmm7
	addsd %xmm7, %xmm6
	movsd C16(%rip), %xmm7
	mulsd %xmm4, %xmm7
	subsd %xmm7, %xmm6
	mulsd AP3(%rsp), %xmm6
	addsd %xmm6, %xmm15

	/* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
	movsd C13(%rip), %xmm6
	mulsd %xmm2, %xmm6
	movsd C56(%rip), %xmm7
	mulsd %xmm1, %xmm7
	addsd %xmm7, %xmm6
	movsd C16(%rip), %xmm7
	mulsd %xmm0, %xmm7
	subsd %xmm7, %xmm6
	mulsd AM1(%rsp), %xmm6
	addsd %xmm6, %xmm14

	/* M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1 */
	movsd C13(%rip), %xmm6
	mulsd %xmm1, %xmm6
	movsd C56(%rip), %xmm7
	mulsd %xmm2, %xmm7
	addsd %xmm7, %xmm6
	movsd C16(%rip), %xmm7
	mulsd %xmm3, %xmm7
	subsd %xmm7, %xmm6
	mulsd AM2(%rsp), %xmm6
	addsd %xmm6, %xmm14

	/* M3 = 11/6 q0 - 7/6 qp1 + 1/3 qp2 */
	movsd C116(%rip), %xmm6
	mulsd %xmm2, %xmm6
	movsd C76(%rip), %xmm7
	mulsd %xmm3, %xmm7
	subsd %xmm7, %xmm6
	movsd C13(%rip), %xmm7
	mulsd %xmm4, %xmm7
	addsd %xmm7, %xmm6
	mulsd AM3(%rsp), %xmm6
	addsd %xmm6, %xmm14

	divsd ASUMP(%rsp), %xmm15      /* sum omega^+ P */
	divsd ASUMM(%rsp), %xmm14      /* sum omega^- M */

	/* q+ = f*sumP + (1-f) q0 ; q- = f*sumM + (1-f) q0 */
	movsd FSLOT(%rsp), %xmm5       /* f */
	movsd ONEC(%rip), %xmm6
	subsd %xmm5, %xmm6             /* 1 - f */
	movapd %xmm5, %xmm12
	mulsd %xmm15, %xmm12
	movapd %xmm6, %xmm7
	mulsd %xmm2, %xmm7
	addsd %xmm7, %xmm12            /* q+ */
	movapd %xmm5, %xmm13
	mulsd %xmm14, %xmm13
	movapd %xmm6, %xmm7
	mulsd %xmm2, %xmm7
	addsd %xmm7, %xmm13            /* q- */

	/* if (q+ - q0)(q0 - q-) <= 0 -> both q0 */
	movapd %xmm12, %xmm7
	subsd %xmm2, %xmm7
	movapd %xmm2, %xmm8
	subsd %xmm13, %xmm8
	mulsd %xmm8, %xmm7
	xorpd %xmm8, %xmm8
	ucomisd %xmm8, %xmm7
	ja .Lkp\@
	movapd %xmm2, %xmm12
	movapd %xmm2, %xmm13
.Lkp\@:

	.if \plus
	movsd %xmm12, VST(%rsp,%r11,8)
	.else
	movsd %xmm13, VST+56(%rsp,%r11,8)
	.endif

	incq %r11
	cmpq $7, %r11
	jb .Lvl\@
	.endm

/* ---------- viscosity helper: W = (rho, rho u, rho v, rho w, E^v) ---------- */
/* d : displacement of cell from r14 ; w : destination frame offset          */
	.macro WCALC d, w
	movsd \d(%r14), %xmm0
	movsd %xmm0, \w(%rsp)
	movsd 8+\d(%r14), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, 8+\w(%rsp)
	movsd 16+\d(%r14), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, 16+\w(%rsp)
	movsd 24+\d(%r14), %xmm3
	mulsd %xmm0, %xmm3
	movsd %xmm3, 24+\w(%rsp)
	movsd 8+\d(%r14), %xmm1
	mulsd %xmm1, %xmm1
	movsd 16+\d(%r14), %xmm2
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	movsd 24+\d(%r14), %xmm3
	mulsd %xmm3, %xmm3
	addsd %xmm3, %xmm1
	mulsd %xmm0, %xmm1
	mulsd HALF(%rip), %xmm1
	addsd 48+\d(%r14), %xmm1
	movsd %xmm1, 32+\w(%rsp)
	.endm

/* ---------- zero test: 0 < x < tiny -> set ZFLAG ---------- */
	.macro ZT src
	movsd \src(%rsp), %xmm0
	ucomisd ZEROC(%rip), %xmm0
	jbe .Lzt\@
	movsd TINY(%rsp), %xmm1
	ucomisd %xmm0, %xmm1           /* tiny > x ? */
	jbe .Lzt\@
	movq $1, ZFLAG(%rsp)
.Lzt\@:
	.endm

/* ============================ entry point ============================ */
	.globl ni_faceflux
	.type ni_faceflux, @function
ni_faceflux:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $FRAME, %rsp

	movsd %xmm0, TINY(%rsp)
	movsd %xmm1, RHOMIN(%rsp)
	movsd %xmm2, PMIN(%rsp)
	movsd %xmm3, CVISC(%rsp)

	movq %rdi, %r13                /* n */
	leaq 112(%rsi), %r14           /* base of cell -1 (q + 56*2) */
	movq %rdx, %r15                /* shock; shock[f] at (%r15) */
	movq %rcx, %rbp                /* hybrid */
	movq %r8, %rbx                 /* flux; face f at 40*f */
	xorl %r12d, %r12d              /* f = 0 */

.Lface:
	cmpq %r13, %r12
	jg .Ldone

	/* reconstruct left state from cell A = f-1 (plus side), right from B = f (minus side) */
	RECON 0, 1
	RECON 56, 0

	/* clip densities and pressures */
	movsd RHOL(%rsp), %xmm0
	maxsd RHOMIN(%rsp), %xmm0
	movsd %xmm0, RHOL(%rsp)
	movsd RHOR(%rsp), %xmm0
	maxsd RHOMIN(%rsp), %xmm0
	movsd %xmm0, RHOR(%rsp)
	movsd PL(%rsp), %xmm0
	maxsd PMIN(%rsp), %xmm0
	movsd %xmm0, PL(%rsp)
	movsd PR(%rsp), %xmm0
	maxsd PMIN(%rsp), %xmm0
	movsd %xmm0, PR(%rsp)

	/* USEH = hybrid && (shock[f] || shock[f+1]) */
	movq $0, USEH(%rsp)
	testq %rbp, %rbp
	jz .Lnoh
	movq (%r15), %rax
	orq 8(%r15), %rax
	jz .Lnoh
	movq $1, USEH(%rsp)
.Lnoh:

	/* zero-flux test */
	movq $0, ZFLAG(%rsp)
	ZT RHOL
	ZT PL
	ZT RHOR
	ZT PR
	cmpq $0, ZFLAG(%rsp)
	jne .Lzero

	/* ---- sound speeds ---- */
	movsd GL(%rsp), %xmm0
	mulsd PL(%rsp), %xmm0
	divsd RHOL(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, CSL(%rsp)
	movsd GR(%rsp), %xmm0
	mulsd PR(%rsp), %xmm0
	divsd RHOR(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, CSR(%rsp)

	/* ---- S_L, S_R ---- */
	movsd XUL(%rsp), %xmm0
	subsd CSL(%rsp), %xmm0
	movsd XUR(%rsp), %xmm1
	subsd CSR(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SLS(%rsp)
	movsd XUL(%rsp), %xmm0
	addsd CSL(%rsp), %xmm0
	movsd XUR(%rsp), %xmm1
	addsd CSR(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SRS(%rsp)

	/* ---- total energies E = 1/2 rho |u|^2 + eps ---- */
	movsd XUL(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd YVL(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd ZWL(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd RHOL(%rsp), %xmm0
	mulsd HALF(%rip), %xmm0
	addsd EPSL(%rsp), %xmm0
	movsd %xmm0, ETOTL(%rsp)

	movsd XUR(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd YVR(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd ZWR(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd RHOR(%rsp), %xmm0
	mulsd HALF(%rip), %xmm0
	addsd EPSR(%rsp), %xmm0
	movsd %xmm0, ETOTR(%rsp)

	/* ---- N_L, N_R, q*, D_L, D_R, p* ---- */
	movsd SLS(%rsp), %xmm0
	subsd XUL(%rsp), %xmm0
	movsd %xmm0, NLS(%rsp)
	movsd SRS(%rsp), %xmm0
	subsd XUR(%rsp), %xmm0
	movsd %xmm0, NRS(%rsp)

	movsd RHOR(%rsp), %xmm0
	mulsd NRS(%rsp), %xmm0
	movsd RHOL(%rsp), %xmm1
	mulsd NLS(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd %xmm0, DLS(%rsp)         /* denominator (temporary) */

	movsd RHOR(%rsp), %xmm0
	mulsd XUR(%rsp), %xmm0
	mulsd NRS(%rsp), %xmm0
	movsd RHOL(%rsp), %xmm1
	mulsd XUL(%rsp), %xmm1
	mulsd NLS(%rsp), %xmm1
	subsd %xmm1, %xmm0
	addsd PL(%rsp), %xmm0
	subsd PR(%rsp), %xmm0
	divsd DLS(%rsp), %xmm0
	movsd %xmm0, QS(%rsp)

	movsd SLS(%rsp), %xmm0
	subsd QS(%rsp), %xmm0
	movsd %xmm0, DLS(%rsp)
	movsd SRS(%rsp), %xmm0
	subsd QS(%rsp), %xmm0
	movsd %xmm0, DRS(%rsp)

	movsd QS(%rsp), %xmm0
	subsd XUL(%rsp), %xmm0
	mulsd NLS(%rsp), %xmm0
	mulsd RHOL(%rsp), %xmm0
	addsd PL(%rsp), %xmm0
	movsd %xmm0, PS(%rsp)

	/* ---- conserved and physical fluxes, left ---- */
	movsd RHOL(%rsp), %xmm0
	movsd %xmm0, CUL+0(%rsp)
	movsd XUL(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, CUL+8(%rsp)
	movsd YVL(%rsp), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, CUL+16(%rsp)
	movsd ZWL(%rsp), %xmm3
	mulsd %xmm0, %xmm3
	movsd %xmm3, CUL+24(%rsp)
	movsd ETOTL(%rsp), %xmm4
	movsd %xmm4, CUL+32(%rsp)

	movsd %xmm1, FLV+0(%rsp)
	movapd %xmm1, %xmm5
	mulsd XUL(%rsp), %xmm5
	addsd PL(%rsp), %xmm5
	movsd %xmm5, FLV+8(%rsp)
	movapd %xmm1, %xmm5
	mulsd YVL(%rsp), %xmm5
	movsd %xmm5, FLV+16(%rsp)
	movapd %xmm1, %xmm5
	mulsd ZWL(%rsp), %xmm5
	movsd %xmm5, FLV+24(%rsp)
	movsd ETOTL(%rsp), %xmm5
	addsd PL(%rsp), %xmm5
	mulsd XUL(%rsp), %xmm5
	movsd %xmm5, FLV+32(%rsp)

	/* ---- conserved and physical fluxes, right ---- */
	movsd RHOR(%rsp), %xmm0
	movsd %xmm0, CUR+0(%rsp)
	movsd XUR(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, CUR+8(%rsp)
	movsd YVR(%rsp), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, CUR+16(%rsp)
	movsd ZWR(%rsp), %xmm3
	mulsd %xmm0, %xmm3
	movsd %xmm3, CUR+24(%rsp)
	movsd ETOTR(%rsp), %xmm4
	movsd %xmm4, CUR+32(%rsp)

	movsd %xmm1, FRV+0(%rsp)
	movapd %xmm1, %xmm5
	mulsd XUR(%rsp), %xmm5
	addsd PR(%rsp), %xmm5
	movsd %xmm5, FRV+8(%rsp)
	movapd %xmm1, %xmm5
	mulsd YVR(%rsp), %xmm5
	movsd %xmm5, FRV+16(%rsp)
	movapd %xmm1, %xmm5
	mulsd ZWR(%rsp), %xmm5
	movsd %xmm5, FRV+24(%rsp)
	movsd ETOTR(%rsp), %xmm5
	addsd PR(%rsp), %xmm5
	mulsd XUR(%rsp), %xmm5
	movsd %xmm5, FRV+32(%rsp)

	/* ---- star states, left: K_L = rho_L N_L / D_L ---- */
	movsd RHOL(%rsp), %xmm0
	mulsd NLS(%rsp), %xmm0
	divsd DLS(%rsp), %xmm0
	movsd %xmm0, KLS(%rsp)
	movsd %xmm0, USL+0(%rsp)
	movapd %xmm0, %xmm1
	mulsd QS(%rsp), %xmm1
	movsd %xmm1, USL+8(%rsp)
	movapd %xmm0, %xmm1
	mulsd YVL(%rsp), %xmm1
	movsd %xmm1, USL+16(%rsp)
	movapd %xmm0, %xmm1
	mulsd ZWL(%rsp), %xmm1
	movsd %xmm1, USL+24(%rsp)
	movsd ETOTL(%rsp), %xmm0
	mulsd NLS(%rsp), %xmm0
	movsd PS(%rsp), %xmm1
	mulsd QS(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd PL(%rsp), %xmm1
	mulsd XUL(%rsp), %xmm1
	subsd %xmm1, %xmm0
	divsd DLS(%rsp), %xmm0
	movsd %xmm0, USL+32(%rsp)

	/* ---- star states, right: K_R = rho_R N_R / D_R ---- */
	movsd RHOR(%rsp), %xmm0
	mulsd NRS(%rsp), %xmm0
	divsd DRS(%rsp), %xmm0
	movsd %xmm0, KRS(%rsp)
	movsd %xmm0, USR+0(%rsp)
	movapd %xmm0, %xmm1
	mulsd QS(%rsp), %xmm1
	movsd %xmm1, USR+8(%rsp)
	movapd %xmm0, %xmm1
	mulsd YVR(%rsp), %xmm1
	movsd %xmm1, USR+16(%rsp)
	movapd %xmm0, %xmm1
	mulsd ZWR(%rsp), %xmm1
	movsd %xmm1, USR+24(%rsp)
	movsd ETOTR(%rsp), %xmm0
	mulsd NRS(%rsp), %xmm0
	movsd PS(%rsp), %xmm1
	mulsd QS(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd PR(%rsp), %xmm1
	mulsd XUR(%rsp), %xmm1
	subsd %xmm1, %xmm0
	divsd DRS(%rsp), %xmm0
	movsd %xmm0, USR+32(%rsp)

	/* ---- select the Riemann flux ---- */
	cmpq $0, USEH(%rsp)
	jne .Lhyb

	/* HLLC */
	movsd SLS(%rsp), %xmm0
	ucomisd ZEROC(%rip), %xmm0
	jae .LFL                       /* S_L >= 0 */
	movsd QS(%rsp), %xmm0
	ucomisd ZEROC(%rip), %xmm0
	jae .LSL                       /* q* >= 0 */
	movsd SRS(%rsp), %xmm0
	ucomisd ZEROC(%rip), %xmm0
	jae .LSR                       /* S_R >= 0 */
	jmp .LFR

	/* hybrid (HLL where shock) */
.Lhyb:
	movsd SLS(%rsp), %xmm0
	ucomisd ZEROC(%rip), %xmm0
	ja .LFL                        /* S_L > 0 */
	movsd SRS(%rsp), %xmm0
	ucomisd ZEROC(%rip), %xmm0
	jb .LFR                        /* S_L <= 0 and S_R < 0 */

	/* HLL: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
	movsd SRS(%rsp), %xmm0
	mulsd FLV+0(%rsp), %xmm0
	movsd SLS(%rsp), %xmm1
	mulsd FRV+0(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd CUR+0(%rsp), %xmm1
	subsd CUL+0(%rsp), %xmm1
	movsd SRS(%rsp), %xmm2
	mulsd SLS(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd SRS(%rsp), %xmm1
	subsd SLS(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, FF+0(%rsp)

	movsd SRS(%rsp), %xmm0
	mulsd FLV+8(%rsp), %xmm0
	movsd SLS(%rsp), %xmm1
	mulsd FRV+8(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd CUR+8(%rsp), %xmm1
	subsd CUL+8(%rsp), %xmm1
	movsd SRS(%rsp), %xmm2
	mulsd SLS(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd SRS(%rsp), %xmm1
	subsd SLS(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, FF+8(%rsp)

	movsd SRS(%rsp), %xmm0
	mulsd FLV+16(%rsp), %xmm0
	movsd SLS(%rsp), %xmm1
	mulsd FRV+16(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd CUR+16(%rsp), %xmm1
	subsd CUL+16(%rsp), %xmm1
	movsd SRS(%rsp), %xmm2
	mulsd SLS(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd SRS(%rsp), %xmm1
	subsd SLS(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, FF+16(%rsp)

	movsd SRS(%rsp), %xmm0
	mulsd FLV+24(%rsp), %xmm0
	movsd SLS(%rsp), %xmm1
	mulsd FRV+24(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd CUR+24(%rsp), %xmm1
	subsd CUL+24(%rsp), %xmm1
	movsd SRS(%rsp), %xmm2
	mulsd SLS(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd SRS(%rsp), %xmm1
	subsd SLS(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, FF+24(%rsp)

	movsd SRS(%rsp), %xmm0
	mulsd FLV+32(%rsp), %xmm0
	movsd SLS(%rsp), %xmm1
	mulsd FRV+32(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd CUR+32(%rsp), %xmm1
	subsd CUL+32(%rsp), %xmm1
	movsd SRS(%rsp), %xmm2
	mulsd SLS(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd SRS(%rsp), %xmm1
	subsd SLS(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, FF+32(%rsp)
	jmp .Lvisc

.LFL:	/* F^R = F_L */
	movsd FLV+0(%rsp), %xmm0
	movsd %xmm0, FF+0(%rsp)
	movsd FLV+8(%rsp), %xmm0
	movsd %xmm0, FF+8(%rsp)
	movsd FLV+16(%rsp), %xmm0
	movsd %xmm0, FF+16(%rsp)
	movsd FLV+24(%rsp), %xmm0
	movsd %xmm0, FF+24(%rsp)
	movsd FLV+32(%rsp), %xmm0
	movsd %xmm0, FF+32(%rsp)
	jmp .Lvisc

.LSL:	/* F^R = F_L + S_L (U*_L - U_L) */
	movsd USL+0(%rsp), %xmm0
	subsd CUL+0(%rsp), %xmm0
	mulsd SLS(%rsp), %xmm0
	addsd FLV+0(%rsp), %xmm0
	movsd %xmm0, FF+0(%rsp)
	movsd USL+8(%rsp), %xmm0
	subsd CUL+8(%rsp), %xmm0
	mulsd SLS(%rsp), %xmm0
	addsd FLV+8(%rsp), %xmm0
	movsd %xmm0, FF+8(%rsp)
	movsd USL+16(%rsp), %xmm0
	subsd CUL+16(%rsp), %xmm0
	mulsd SLS(%rsp), %xmm0
	addsd FLV+16(%rsp), %xmm0
	movsd %xmm0, FF+16(%rsp)
	movsd USL+24(%rsp), %xmm0
	subsd CUL+24(%rsp), %xmm0
	mulsd SLS(%rsp), %xmm0
	addsd FLV+24(%rsp), %xmm0
	movsd %xmm0, FF+24(%rsp)
	movsd USL+32(%rsp), %xmm0
	subsd CUL+32(%rsp), %xmm0
	mulsd SLS(%rsp), %xmm0
	addsd FLV+32(%rsp), %xmm0
	movsd %xmm0, FF+32(%rsp)
	jmp .Lvisc

.LSR:	/* F^R = F_R + S_R (U*_R - U_R) */
	movsd USR+0(%rsp), %xmm0
	subsd CUR+0(%rsp), %xmm0
	mulsd SRS(%rsp), %xmm0
	addsd FRV+0(%rsp), %xmm0
	movsd %xmm0, FF+0(%rsp)
	movsd USR+8(%rsp), %xmm0
	subsd CUR+8(%rsp), %xmm0
	mulsd SRS(%rsp), %xmm0
	addsd FRV+8(%rsp), %xmm0
	movsd %xmm0, FF+8(%rsp)
	movsd USR+16(%rsp), %xmm0
	subsd CUR+16(%rsp), %xmm0
	mulsd SRS(%rsp), %xmm0
	addsd FRV+16(%rsp), %xmm0
	movsd %xmm0, FF+16(%rsp)
	movsd USR+24(%rsp), %xmm0
	subsd CUR+24(%rsp), %xmm0
	mulsd SRS(%rsp), %xmm0
	addsd FRV+24(%rsp), %xmm0
	movsd %xmm0, FF+24(%rsp)
	movsd USR+32(%rsp), %xmm0
	subsd CUR+32(%rsp), %xmm0
	mulsd SRS(%rsp), %xmm0
	addsd FRV+32(%rsp), %xmm0
	movsd %xmm0, FF+32(%rsp)
	jmp .Lvisc

.LFR:	/* F^R = F_R */
	movsd FRV+0(%rsp), %xmm0
	movsd %xmm0, FF+0(%rsp)
	movsd FRV+8(%rsp), %xmm0
	movsd %xmm0, FF+8(%rsp)
	movsd FRV+16(%rsp), %xmm0
	movsd %xmm0, FF+16(%rsp)
	movsd FRV+24(%rsp), %xmm0
	movsd %xmm0, FF+24(%rsp)
	movsd FRV+32(%rsp), %xmm0
	movsd %xmm0, FF+32(%rsp)
	jmp .Lvisc

.Lzero:	/* zero Riemann flux */
	movq $0, FF+0(%rsp)
	movq $0, FF+8(%rsp)
	movq $0, FF+16(%rsp)
	movq $0, FF+24(%rsp)
	movq $0, FF+32(%rsp)

.Lvisc:
	/* W_A (raw cell A = r14), W_B (raw cell B = r14+56) */
	WCALC 0, 680
	WCALC 56, 720

	/* nu = C_v * max(u_A - u_B, 0) */
	movsd 8(%r14), %xmm0
	subsd 64(%r14), %xmm0
	maxsd ZEROC(%rip), %xmm0
	mulsd CVISC(%rsp), %xmm0
	movsd %xmm0, NU(%rsp)

	/* F^v = F^R + nu (W_A - W_B) */
	movsd WA+0(%rsp), %xmm0
	subsd WB+0(%rsp), %xmm0
	mulsd NU(%rsp), %xmm0
	addsd FF+0(%rsp), %xmm0
	movsd %xmm0, 0(%rbx)

	movsd WA+8(%rsp), %xmm0
	subsd WB+8(%rsp), %xmm0
	mulsd NU(%rsp), %xmm0
	addsd FF+8(%rsp), %xmm0
	movsd %xmm0, 8(%rbx)

	movsd WA+16(%rsp), %xmm0
	subsd WB+16(%rsp), %xmm0
	mulsd NU(%rsp), %xmm0
	addsd FF+16(%rsp), %xmm0
	movsd %xmm0, 16(%rbx)

	movsd WA+24(%rsp), %xmm0
	subsd WB+24(%rsp), %xmm0
	mulsd NU(%rsp), %xmm0
	addsd FF+24(%rsp), %xmm0
	movsd %xmm0, 24(%rbx)

	movsd WA+32(%rsp), %xmm0
	subsd WB+32(%rsp), %xmm0
	mulsd NU(%rsp), %xmm0
	addsd FF+32(%rsp), %xmm0
	movsd %xmm0, 32(%rbx)

	/* next face */
	addq $56, %r14
	addq $8, %r15
	addq $40, %rbx
	incq %r12
	jmp .Lface

.Ldone:
	addq $FRAME, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size ni_faceflux, .-ni_faceflux

/* ---------- constants ---------- */
	.section .rodata
	.balign 16
ABSM:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
ETA:	.double 1e-99
c_085:	.double 0.85
c_075:	.double 0.75
K01:	.double 0.09999999999999997780   /* 0.85 - 0.75 */
K05:	.double 0.5                     /* 0.75 - 0.25 */
ONEC:	.double 1.0
ZEROC:	.double 0.0
FOUR:	.double 4.0
THREE:	.double 3.0
C1312:	.double 1.0833333333333333       /* 13/12 */
C14:	.double 0.25
C13:	.double 0.3333333333333333      /* 1/3 */
C16:	.double 0.16666666666666666     /* 1/6 */
C56:	.double 0.8333333333333334      /* 5/6 */
C76:	.double 1.1666666666666667      /* 7/6 */
C116:	.double 1.8333333333333333      /* 11/6 */
GP1:	.double 0.1
GP2:	.double 0.6
GP3:	.double 0.3
GM1:	.double 0.3
GM2:	.double 0.6
GM3:	.double 0.1
EPS36:	.double 1e-36
HALF:	.double 0.5

	.section .note.GNU-stack,"",@progbits
