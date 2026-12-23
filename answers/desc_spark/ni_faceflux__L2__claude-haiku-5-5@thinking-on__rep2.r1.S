/* ni_faceflux - x86-64 GNU as, AT&T syntax, System V ABI.
 * Not compiled or run; written from the specification only. */

	.text

/* ---------- stack frame layout (offsets from rsp) ---------- */
	.equ RL,0
	.equ UL,8
	.equ VL,16
	.equ WL,24
	.equ PL,32
	.equ GL,40
	.equ EL,48
	.equ RR,56
	.equ UR,64
	.equ VR,72
	.equ WR,80
	.equ PR,88
	.equ GR,96
	.equ ER,104
	.equ SNDL,112
	.equ SNDR,120
	.equ SLW,128
	.equ SRW,136
	.equ ENL,144
	.equ ENR,152
	.equ QST,160
	.equ PST,168
	.equ NLs,176
	.equ NRs,184
	.equ DLs,192
	.equ DRs,200
	.equ CL0,208		/* U_L[0..4] */
	.equ CR0,248		/* U_R[0..4] */
	.equ FL0,288		/* F_L[0..4] */
	.equ FR0,328		/* F_R[0..4] */
	.equ USL0,368		/* U*_L[0..4] */
	.equ USR0,408		/* U*_R[0..4] */
	.equ FX0,448		/* Riemann flux F^R[0..4] */
	.equ SRSL,488
	.equ DENH,496
	.equ NUs,504
	.equ A_TINY,512
	.equ A_RMIN,520
	.equ A_PMIN,528
	.equ A_CV,536
	.equ A_HYB,544
	.equ A_N,552
	.equ A_Q,560
	.equ A_SHK,568
	.equ A_FLX,576
	.equ A_QP,584
	.equ A_QM,592
	.equ A_TOT,600
	.equ HFLAG,608
	.equ LOCSZ,640

	/* phase-1 temporaries (overlap with face-phase slots; phases are sequential) */
	.equ FCSLOT,0
	.equ TB1,8
	.equ TB2,16
	.equ TB3,24
	.equ TW1,32
	.equ TW2,40
	.equ TW3,48

/* ---------- macros ---------- */

	/* load 7 state values from ptr p into locals at offset o, clamping rho and p */
	.macro LOADSIDE p, o
	movsd 0(\p), %xmm0
	maxsd A_RMIN(%rsp), %xmm0
	movsd %xmm0, (\o+0)(%rsp)
	movsd 8(\p), %xmm0
	movsd %xmm0, (\o+8)(%rsp)
	movsd 16(\p), %xmm0
	movsd %xmm0, (\o+16)(%rsp)
	movsd 24(\p), %xmm0
	movsd %xmm0, (\o+24)(%rsp)
	movsd 32(\p), %xmm0
	maxsd A_PMIN(%rsp), %xmm0
	movsd %xmm0, (\o+32)(%rsp)
	movsd 40(\p), %xmm0
	movsd %xmm0, (\o+40)(%rsp)
	movsd 48(\p), %xmm0
	movsd %xmm0, (\o+48)(%rsp)
	.endm

	/* jump to tgt if 0 < slot < tiny */
	.macro ZTEST slot, tgt
	movsd \slot(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jbe zt\@
	ucomisd A_TINY(%rsp), %xmm0
	jb \tgt
zt\@:
	.endm

	/* conserved U and flux F for one side */
	.macro BUILD rho, u, v, w, p, en, c, f
	movsd \rho(%rsp), %xmm2
	movsd %xmm2, (\c+0)(%rsp)          /* U0 = rho */
	mulsd \u(%rsp), %xmm2              /* rho u */
	movsd %xmm2, (\c+8)(%rsp)          /* U1 = rho u */
	movsd %xmm2, (\f+0)(%rsp)          /* F0 = rho u */
	movsd %xmm2, %xmm3
	mulsd \u(%rsp), %xmm3              /* rho u u */
	addsd \p(%rsp), %xmm3
	movsd %xmm3, (\f+8)(%rsp)          /* F1 */
	movsd %xmm2, %xmm3
	mulsd \v(%rsp), %xmm3              /* rho u v */
	movsd %xmm3, (\f+16)(%rsp)         /* F2 */
	movsd %xmm2, %xmm3
	mulsd \w(%rsp), %xmm3              /* rho u w */
	movsd %xmm3, (\f+24)(%rsp)         /* F3 */
	movsd \rho(%rsp), %xmm3
	mulsd \v(%rsp), %xmm3              /* rho v */
	movsd %xmm3, (\c+16)(%rsp)         /* U2 */
	movsd \rho(%rsp), %xmm3
	mulsd \w(%rsp), %xmm3              /* rho w */
	movsd %xmm3, (\c+24)(%rsp)         /* U3 */
	movsd \en(%rsp), %xmm3
	movsd %xmm3, (\c+32)(%rsp)         /* U4 = E */
	addsd \p(%rsp), %xmm3              /* E + p */
	mulsd \u(%rsp), %xmm3              /* (E+p) u */
	movsd %xmm3, (\f+32)(%rsp)         /* F4 */
	.endm

	/* U*_s components; nn = N_s slot, dd = D_s slot, out = output base */
	.macro USTAR rho, u, v, w, en, p, nn, dd, out
	movsd \rho(%rsp), %xmm0
	mulsd \nn(%rsp), %xmm0
	divsd \dd(%rsp), %xmm0             /* k = rho N / D */
	movsd %xmm0, (\out+0)(%rsp)
	movapd %xmm0, %xmm1
	mulsd QST(%rsp), %xmm1
	movsd %xmm1, (\out+8)(%rsp)        /* k q* */
	movapd %xmm0, %xmm1
	mulsd \v(%rsp), %xmm1
	movsd %xmm1, (\out+16)(%rsp)       /* k v */
	movapd %xmm0, %xmm1
	mulsd \w(%rsp), %xmm1
	movsd %xmm1, (\out+24)(%rsp)       /* k w */
	movsd \en(%rsp), %xmm1
	mulsd \nn(%rsp), %xmm1             /* E N */
	movsd PST(%rsp), %xmm2
	mulsd QST(%rsp), %xmm2             /* p* q* */
	addsd %xmm2, %xmm1
	movsd \p(%rsp), %xmm2
	mulsd \u(%rsp), %xmm2              /* p u */
	subsd %xmm2, %xmm1
	divsd \dd(%rsp), %xmm1
	movsd %xmm1, (\out+32)(%rsp)       /* energy */
	.endm

	/* viscous energy E^v for raw cell at pointer p; result in d */
	.macro EVCALC p, d
	movsd 8(\p), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(\p), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(\p), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(\p), %xmm0
	mulsd K05(%rip), %xmm0
	addsd 48(\p), %xmm0
	movapd %xmm0, \d
	.endm

	/* WENO helper: w_k = 1 + tau/(beta_k + 1e-36), tau in xmm5 */
	.macro WCALC bslot, wslot
	movsd \bslot(%rsp), %xmm6
	addsd K1E36(%rip), %xmm6
	movapd %xmm5, %xmm7
	divsd %xmm6, %xmm7
	addsd K1(%rip), %xmm7
	movsd %xmm7, \wslot(%rsp)
	.endm

	/* polynomial helpers: dst = c*src  /  dst += or -= c*src (uses xmm14) */
	.macro INIT dst, src, coef
	movapd \src, \dst
	mulsd \coef(%rip), \dst
	.endm

	.macro TERM dst, src, coef, op
	movapd \src, %xmm14
	mulsd \coef(%rip), %xmm14
	\op %xmm14, \dst
	.endm

/* ---------- entry ---------- */
	.globl ni_faceflux
	.type ni_faceflux, @function
ni_faceflux:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	/* frame = LOCSZ + 112*(n+2) bytes */
	leaq 2(%rdi), %rax
	imulq $112, %rax, %rax
	addq $LOCSZ, %rax
	subq %rax, %rsp
	movq %rax, A_TOT(%rsp)

	movq %rdi, A_N(%rsp)
	movq %rsi, A_Q(%rsp)
	movq %rdx, A_SHK(%rsp)
	movq %rcx, A_HYB(%rsp)
	movq %r8,  A_FLX(%rsp)
	movsd %xmm0, A_TINY(%rsp)
	movsd %xmm1, A_RMIN(%rsp)
	movsd %xmm2, A_PMIN(%rsp)
	movsd %xmm3, A_CV(%rsp)

	/* QP at rsp+LOCSZ, QM right after it */
	leaq LOCSZ(%rsp), %rax
	movq %rax, A_QP(%rsp)
	leaq 2(%rdi), %rcx
	imulq $56, %rcx, %rcx
	addq %rax, %rcx
	movq %rcx, A_QM(%rsp)

/* ================= Phase 1: flattening + WENO reconstruction ================= */
	movq A_QP(%rsp), %r12
	subq A_Q(%rsp), %r12               /* r12 = QP - Q */
	movq A_QM(%rsp), %r13
	subq A_Q(%rsp), %r13               /* r13 = QM - Q */
	movq A_N(%rsp), %r14
	addq $2, %r14                      /* n+2 cells: j = 0..n+1 */
	xorl %r15d, %r15d
	movq A_Q(%rsp), %r11               /* r11 = Q + 56 j  (cell C-2) */
	movabsq $0x7fffffffffffffff, %rax
	movq %rax, %xmm15                  /* abs mask */

p1_outer:
	/* ---- flattening factor f_C, C = j-1 ---- */
	movsd 200(%r11), %xmm0            /* p_{C+1} */
	subsd 88(%r11), %xmm0             /* - p_{C-1} */
	andpd %xmm15, %xmm0               /* dp */
	movapd %xmm0, %xmm3               /* keep dp */
	movsd 256(%r11), %xmm1            /* p_{C+2} */
	subsd 32(%r11), %xmm1             /* - p_{C-2} */
	andpd %xmm15, %xmm1
	movsd KETA(%rip), %xmm2
	maxsd %xmm1, %xmm2                /* den */
	divsd %xmm2, %xmm0                /* b */
	movsd 144(%r11), %xmm4            /* p_C */
	mulsd 152(%r11), %xmm4            /* p_C gamma_C */
	movapd %xmm3, %xmm5
	divsd %xmm4, %xmm5                /* Z */
	movsd K085(%rip), %xmm6
	subsd %xmm0, %xmm6                /* 0.85 - b */
	movsd K085(%rip), %xmm7
	subsd K075(%rip), %xmm7           /* 0.85 - 0.75 */
	divsd %xmm7, %xmm6
	movsd K1(%rip), %xmm7
	minsd %xmm7, %xmm6                /* min(1, t) */
	xorpd %xmm8, %xmm8
	maxsd %xmm8, %xmm6                /* a_C */
	movsd K075(%rip), %xmm9
	subsd %xmm5, %xmm9                /* 0.75 - Z */
	addsd %xmm9, %xmm9                /* / (0.75-0.25) = /0.5 */
	minsd %xmm7, %xmm9                /* min(1, .) */
	maxsd %xmm6, %xmm9                /* max(a, g) */
	movsd 120(%r11), %xmm10           /* u_C */
	ucomisd 176(%r11), %xmm10         /* u_C > u_{C+1} <=> u_{C+1} < u_C */
	ja fl_use
	movsd K1(%rip), %xmm9             /* f = 1 */
fl_use:
	movsd %xmm9, FCSLOT(%rsp)

	/* ---- reconstruction for the 7 variables ---- */
	movq %r11, %rbx
	xorl %ebp, %ebp
rc_v:
	movsd 0(%rbx), %xmm0              /* q_{-2} */
	movsd 56(%rbx), %xmm1             /* q_{-1} */
	movsd 112(%rbx), %xmm2            /* q_0 */
	movsd 168(%rbx), %xmm3            /* q_1 */
	movsd 224(%rbx), %xmm4            /* q_2 */

	/* beta1 = 13/12 (x0-2x1+x2)^2 + 1/4 (x0-4x1+3x2)^2 */
	movapd %xmm0, %xmm5
	movapd %xmm1, %xmm6
	addsd %xmm1, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm2, %xmm5
	movapd %xmm0, %xmm6
	movapd %xmm1, %xmm7
	mulsd K4(%rip), %xmm7
	subsd %xmm7, %xmm6
	movapd %xmm2, %xmm7
	mulsd K3(%rip), %xmm7
	addsd %xmm7, %xmm6
	mulsd %xmm5, %xmm5
	mulsd K1312(%rip), %xmm5
	mulsd %xmm6, %xmm6
	mulsd K025(%rip), %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, TB1(%rsp)

	/* beta2 = 13/12 (x1-2x2+x3)^2 + 1/4 (x1-x3)^2 */
	movapd %xmm1, %xmm5
	movapd %xmm2, %xmm6
	addsd %xmm2, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm3, %xmm5
	movapd %xmm1, %xmm6
	subsd %xmm3, %xmm6
	mulsd %xmm5, %xmm5
	mulsd K1312(%rip), %xmm5
	mulsd %xmm6, %xmm6
	mulsd K025(%rip), %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, TB2(%rsp)

	/* beta3 = 13/12 (x2-2x3+x4)^2 + 1/4 (3x2-4x3+x4)^2 */
	movapd %xmm2, %xmm5
	movapd %xmm3, %xmm6
	addsd %xmm3, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm4, %xmm5
	movapd %xmm2, %xmm6
	mulsd K3(%rip), %xmm6
	movapd %xmm3, %xmm7
	mulsd K4(%rip), %xmm7
	subsd %xmm7, %xmm6
	addsd %xmm4, %xmm6
	mulsd %xmm5, %xmm5
	mulsd K1312(%rip), %xmm5
	mulsd %xmm6, %xmm6
	mulsd K025(%rip), %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, TB3(%rsp)

	/* tau5 = |beta1 - beta3| */
	movsd TB1(%rsp), %xmm5
	subsd TB3(%rsp), %xmm5
	andpd %xmm15, %xmm5

	WCALC TB1, TW1
	WCALC TB2, TW2
	WCALC TB3, TW3

	/* stencil polynomials: P1..P3 -> xmm5..7, M1..M3 -> xmm8..10 */
	INIT %xmm5, %xmm0, KTHIRD
	TERM %xmm5, %xmm1, KSEV6, subsd
	TERM %xmm5, %xmm2, KELEV6, addsd          /* P1 */
	INIT %xmm6, %xmm2, KFIVE6
	TERM %xmm6, %xmm3, KTHIRD, addsd
	TERM %xmm6, %xmm1, KSIX, subsd            /* P2 */
	INIT %xmm7, %xmm2, KTHIRD
	TERM %xmm7, %xmm3, KFIVE6, addsd
	TERM %xmm7, %xmm4, KSIX, subsd            /* P3 */
	INIT %xmm8, %xmm2, KTHIRD
	TERM %xmm8, %xmm1, KFIVE6, addsd
	TERM %xmm8, %xmm0, KSIX, subsd            /* M1 */
	INIT %xmm9, %xmm2, KFIVE6
	TERM %xmm9, %xmm1, KTHIRD, addsd
	TERM %xmm9, %xmm3, KSIX, subsd            /* M2 */
	INIT %xmm10, %xmm2, KELEV6
	TERM %xmm10, %xmm3, KSEV6, subsd
	TERM %xmm10, %xmm4, KTHIRD, addsd         /* M3 */

	/* omega+ (weights 0.1, 0.6, 0.3) */
	movsd TW1(%rsp), %xmm0
	mulsd K01(%rip), %xmm0
	movsd TW2(%rsp), %xmm1
	mulsd K06(%rip), %xmm1
	movsd TW3(%rsp), %xmm2
	mulsd K03(%rip), %xmm2
	movapd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm2, %xmm3
	divsd %xmm3, %xmm0
	divsd %xmm3, %xmm1
	divsd %xmm3, %xmm2
	movapd %xmm0, %xmm11
	mulsd %xmm5, %xmm11
	movapd %xmm1, %xmm14
	mulsd %xmm6, %xmm14
	addsd %xmm14, %xmm11
	movapd %xmm2, %xmm14
	mulsd %xmm7, %xmm14
	addsd %xmm14, %xmm11                      /* S+ */

	/* omega- (weights 0.3, 0.6, 0.1) */
	movsd TW1(%rsp), %xmm0
	mulsd K03(%rip), %xmm0
	movsd TW2(%rsp), %xmm1
	mulsd K06(%rip), %xmm1
	movsd TW3(%rsp), %xmm2
	mulsd K01(%rip), %xmm2
	movapd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm2, %xmm3
	divsd %xmm3, %xmm0
	divsd %xmm3, %xmm1
	divsd %xmm3, %xmm2
	movapd %xmm0, %xmm12
	mulsd %xmm8, %xmm12
	movapd %xmm1, %xmm14
	mulsd %xmm9, %xmm14
	addsd %xmm14, %xmm12
	movapd %xmm2, %xmm14
	mulsd %xmm10, %xmm14
	addsd %xmm14, %xmm12                      /* S- */

	/* q+ = f S+ + (1-f) q0 ; q- = f S- + (1-f) q0 */
	movsd FCSLOT(%rsp), %xmm13                /* f */
	movsd 112(%rbx), %xmm4                    /* q0 */
	movsd K1(%rip), %xmm14
	subsd %xmm13, %xmm14
	mulsd %xmm4, %xmm14
	mulsd %xmm13, %xmm11
	addsd %xmm14, %xmm11                      /* q+ */
	movsd K1(%rip), %xmm14
	subsd %xmm13, %xmm14
	mulsd %xmm4, %xmm14
	mulsd %xmm13, %xmm12
	addsd %xmm14, %xmm12                      /* q- */

	/* if (q+ - q0)(q0 - q-) <= 0 then both = q0 */
	movapd %xmm11, %xmm13
	subsd %xmm4, %xmm13
	movapd %xmm4, %xmm14
	subsd %xmm12, %xmm14
	mulsd %xmm14, %xmm13
	xorpd %xmm14, %xmm14
	ucomisd %xmm13, %xmm14                    /* 0 < prod ? keep */
	jb rc_store
	movapd %xmm4, %xmm11
	movapd %xmm4, %xmm12
rc_store:
	movsd %xmm11, (%rbx,%r12)                 /* QP[j*7+v] */
	movsd %xmm12, (%rbx,%r13)                 /* QM[j*7+v] */

	addq $8, %rbx
	incq %rbp
	cmpq $7, %rbp
	jl rc_v

	addq $56, %r11
	incq %r15
	cmpq %r14, %r15
	jl p1_outer

/* ================= Phase 2: face fluxes ================= */
	movq A_N(%rsp), %r14
	addq $1, %r14                             /* faces f = 0..n */
	xorl %r15d, %r15d

p2_face:
	movq %r15, %rax
	imulq $56, %rax, %rax
	movq A_QP(%rsp), %r10
	addq %rax, %r10                           /* left state  = QP[f] */
	movq A_QM(%rsp), %r9
	addq %rax, %r9
	addq $56, %r9                             /* right state = QM[f+1] */

	/* H = shock[f] | shock[f+1] */
	movq A_SHK(%rsp), %rdx
	movq (%rdx,%r15,8), %rax
	orq 8(%rdx,%r15,8), %rax
	setne %al
	movzbq %al, %rax
	movq %rax, HFLAG(%rsp)

	LOADSIDE %r10, 0
	LOADSIDE %r9, 56

	ZTEST RL, Lzero
	ZTEST PL, Lzero
	ZTEST RR, Lzero
	ZTEST PR, Lzero

	/* sound speeds */
	movsd GL(%rsp), %xmm0
	mulsd PL(%rsp), %xmm0
	divsd RL(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, SNDL(%rsp)
	movsd GR(%rsp), %xmm0
	mulsd PR(%rsp), %xmm0
	divsd RR(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, SNDR(%rsp)

	/* wave speeds */
	movsd UL(%rsp), %xmm0
	subsd SNDL(%rsp), %xmm0
	movsd UR(%rsp), %xmm1
	subsd SNDR(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SLW(%rsp)
	movsd UL(%rsp), %xmm0
	addsd SNDL(%rsp), %xmm0
	movsd UR(%rsp), %xmm1
	addsd SNDR(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SRW(%rsp)

	/* total energies E_L, E_R */
	movsd UL(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd VL(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd WL(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd RL(%rsp), %xmm0
	mulsd K05(%rip), %xmm0
	addsd EL(%rsp), %xmm0
	movsd %xmm0, ENL(%rsp)

	movsd UR(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd VR(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd WR(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd RR(%rsp), %xmm0
	mulsd K05(%rip), %xmm0
	addsd ER(%rsp), %xmm0
	movsd %xmm0, ENR(%rsp)

	/* conserved and flux vectors */
	BUILD RL, UL, VL, WL, PL, ENL, CL0, FL0
	BUILD RR, UR, VR, WR, PR, ENR, CR0, FR0

	/* N_s = S_s - u_s */
	movsd SLW(%rsp), %xmm0
	subsd UL(%rsp), %xmm0
	movsd %xmm0, NLs(%rsp)
	movsd SRW(%rsp), %xmm0
	subsd UR(%rsp), %xmm0
	movsd %xmm0, NRs(%rsp)

	/* q* */
	movsd RR(%rsp), %xmm0
	mulsd UR(%rsp), %xmm0
	mulsd NRs(%rsp), %xmm0            /* rR uR NR */
	movsd RL(%rsp), %xmm1
	mulsd UL(%rsp), %xmm1
	mulsd NLs(%rsp), %xmm1            /* rL uL NL */
	subsd %xmm1, %xmm0
	addsd PL(%rsp), %xmm0
	subsd PR(%rsp), %xmm0
	movsd RR(%rsp), %xmm2
	mulsd NRs(%rsp), %xmm2
	movsd RL(%rsp), %xmm3
	mulsd NLs(%rsp), %xmm3
	subsd %xmm3, %xmm2
	divsd %xmm2, %xmm0
	movsd %xmm0, QST(%rsp)

	/* p* = rL NL (q* - uL) + pL */
	movsd QST(%rsp), %xmm0
	subsd UL(%rsp), %xmm0
	movsd RL(%rsp), %xmm1
	mulsd NLs(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	addsd PL(%rsp), %xmm0
	movsd %xmm0, PST(%rsp)

	/* D_s = S_s - q* */
	movsd SLW(%rsp), %xmm0
	subsd QST(%rsp), %xmm0
	movsd %xmm0, DLs(%rsp)
	movsd SRW(%rsp), %xmm0
	subsd QST(%rsp), %xmm0
	movsd %xmm0, DRs(%rsp)

	/* U*_L, U*_R */
	USTAR RL, UL, VL, WL, ENL, PL, NLs, DLs, USL0
	USTAR RR, UR, VR, WR, ENR, PR, NRs, DRs, USR0

	/* Riemann flux selection */
	xorpd %xmm1, %xmm1
	movsd SLW(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae case_a                        /* S_L >= 0 */
	movsd QST(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae case_b                        /* q* >= 0 */
	movsd SRW(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae case_c                        /* S_R >= 0 */
	jmp case_d

case_a:
	xorl %ecx, %ecx
ca_l:
	movsd FL0(%rsp,%rcx,8), %xmm0
	movsd %xmm0, FX0(%rsp,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jl ca_l
	jmp riem_done

case_b:
	xorl %ecx, %ecx
cb_l:
	movsd USL0(%rsp,%rcx,8), %xmm0
	subsd CL0(%rsp,%rcx,8), %xmm0
	mulsd SLW(%rsp), %xmm0
	addsd FL0(%rsp,%rcx,8), %xmm0
	movsd %xmm0, FX0(%rsp,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jl cb_l
	jmp riem_done

case_c:
	xorl %ecx, %ecx
cc_l:
	movsd USR0(%rsp,%rcx,8), %xmm0
	subsd CR0(%rsp,%rcx,8), %xmm0
	mulsd SRW(%rsp), %xmm0
	addsd FR0(%rsp,%rcx,8), %xmm0
	movsd %xmm0, FX0(%rsp,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jl cc_l
	jmp riem_done

case_d:
	xorl %ecx, %ecx
cd_l:
	movsd FR0(%rsp,%rcx,8), %xmm0
	movsd %xmm0, FX0(%rsp,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jl cd_l

riem_done:
	/* hybrid override when hybrid != 0 and H */
	cmpq $0, A_HYB(%rsp)
	je fin_fx
	cmpq $0, HFLAG(%rsp)
	je fin_fx
	xorpd %xmm1, %xmm1
	movsd SLW(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	ja hy_fl                          /* S_L > 0 */
	movsd SRW(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jb hy_fr                          /* S_R < 0 */

	/* HLL-type average */
	movsd SRW(%rsp), %xmm0
	mulsd SLW(%rsp), %xmm0
	movsd %xmm0, SRSL(%rsp)
	movsd SRW(%rsp), %xmm0
	subsd SLW(%rsp), %xmm0
	movsd %xmm0, DENH(%rsp)
	xorl %ecx, %ecx
hg_l:
	movsd SRW(%rsp), %xmm0
	mulsd FL0(%rsp,%rcx,8), %xmm0     /* SR FL */
	movsd SLW(%rsp), %xmm1
	mulsd FR0(%rsp,%rcx,8), %xmm1     /* SL FR */
	subsd %xmm1, %xmm0
	movsd CR0(%rsp,%rcx,8), %xmm2
	subsd CL0(%rsp,%rcx,8), %xmm2     /* UR - UL */
	mulsd SRSL(%rsp), %xmm2
	addsd %xmm2, %xmm0
	divsd DENH(%rsp), %xmm0
	movsd %xmm0, FX0(%rsp,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jl hg_l
	jmp fin_fx

hy_fl:
	xorl %ecx, %ecx
hfl_l:
	movsd FL0(%rsp,%rcx,8), %xmm0
	movsd %xmm0, FX0(%rsp,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jl hfl_l
	jmp fin_fx

hy_fr:
	xorl %ecx, %ecx
hfr_l:
	movsd FR0(%rsp,%rcx,8), %xmm0
	movsd %xmm0, FX0(%rsp,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jl hfr_l

fin_fx:
	jmp Lvisc

Lzero:
	xorpd %xmm0, %xmm0
	movsd %xmm0, FX0(%rsp)
	movsd %xmm0, FX0+8(%rsp)
	movsd %xmm0, FX0+16(%rsp)
	movsd %xmm0, FX0+24(%rsp)
	movsd %xmm0, FX0+32(%rsp)

Lvisc:
	/* viscosity from unreconstructed cells A = f-1 and B = f */
	movq %r15, %rax
	imulq $56, %rax, %rax
	movq A_Q(%rsp), %rdx
	addq %rax, %rdx
	leaq 112(%rdx), %r8               /* raw A */
	leaq 168(%rdx), %rdi              /* raw B */

	movsd 8(%r8), %xmm0
	subsd 8(%rdi), %xmm0              /* uA - uB */
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd A_CV(%rsp), %xmm0
	movsd %xmm0, NUs(%rsp)            /* nu */

	movq A_FLX(%rsp), %r9
	leaq (%r15,%r15,4), %r10          /* 5f */

	/* component 0: mass */
	movsd 0(%r8), %xmm0
	subsd 0(%rdi), %xmm0
	mulsd NUs(%rsp), %xmm0
	addsd FX0(%rsp), %xmm0
	movsd %xmm0, 0(%r9,%r10,8)

	/* component 1: x-momentum */
	movsd 0(%r8), %xmm0
	mulsd 8(%r8), %xmm0               /* rhoA uA */
	movsd 0(%rdi), %xmm1
	mulsd 8(%rdi), %xmm1              /* rhoB uB */
	subsd %xmm1, %xmm0
	mulsd NUs(%rsp), %xmm0
	addsd FX0+8(%rsp), %xmm0
	movsd %xmm0, 8(%r9,%r10,8)

	/* component 2, 3: no viscous term */
	movsd FX0+16(%rsp), %xmm0
	movsd %xmm0, 16(%r9,%r10,8)
	movsd FX0+24(%rsp), %xmm0
	movsd %xmm0, 24(%r9,%r10,8)

	/* component 4: energy */
	EVCALC %r8, %xmm5
	EVCALC %rdi, %xmm6
	subsd %xmm6, %xmm5
	mulsd NUs(%rsp), %xmm5
	addsd FX0+32(%rsp), %xmm5
	movsd %xmm5, 32(%r9,%r10,8)

p2_next:
	incq %r15
	cmpq %r14, %r15
	jl p2_face

	movq A_TOT(%rsp), %rax
	addq %rax, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size ni_faceflux, .-ni_faceflux

/* ---------- constants ---------- */
	.section .rodata
	.align 8
K05:	.double 0.5
K1:	.double 1.0
K3:	.double 3.0
K4:	.double 4.0
K025:	.double 0.25
K1312:	.double 1.0833333333333333
K1E36:	.double 1e-36
KETA:	.double 1e-99
K085:	.double 0.85
K075:	.double 0.75
KTHIRD:	.double 0.3333333333333333
KFIVE6:	.double 0.8333333333333334
KSIX:	.double 0.16666666666666666
KSEV6:	.double 1.1666666666666667
KELEV6:	.double 1.8333333333333333
K01:	.double 0.1
K06:	.double 0.6
K03:	.double 0.3

	.section .note.GNU-stack,"",@progbits
