/* spark_faceflux: WENO-style face reconstruction + HLLC / hybrid flux + artificial viscosity.
 * GNU as, AT&T syntax, x86-64 SysV. Scalar SSE2 only, no calls, no AVX-512.
 */

	.text
	.globl spark_faceflux
	.type  spark_faceflux, @function

/* ---- stack frame layout (offsets from rsp) ---- */
	.equ S_FLAT, 0          /* flattening coefficient of current cell        */
	.equ S_LB,   8          /* left[f]  state (7 doubles)                   */
	.equ S_RB,   64         /* right[f] state (7 doubles)                   */
	.equ S_PRB,  120        /* right[f-1] state (7 doubles)                 */
	.equ S_TINY, 176
	.equ S_SD,   184        /* smalldens */
	.equ S_SP,   192        /* smallpres */
	.equ S_CV,   200        /* cvisc     */
	.equ S_CL,   208        /* c_L       */
	.equ S_CR,   216        /* c_R       */
	.equ S_SL,   224
	.equ S_SR,   232
	.equ S_FL,   240        /* F_L[0..4] */
	.equ S_FR,   280        /* F_R[0..4] */
	.equ S_UL,   320        /* U_L[0..4] */
	.equ S_UR,   360        /* U_R[0..4] */
	.equ S_FF,   400        /* face flux before viscosity [0..4] */
	.equ S_DEN,  440
	.equ S_SRSL, 448
	.equ S_QS,   456
	.equ S_PS,   464
	.equ S_DD,   472
	.equ S_SSEL, 480
	.equ S_USC,  488        /* Us[0..4] */
	.equ S_NU,   536
	.equ S_CA,   544        /* C_A[0..4] */
	.equ S_CB,   584        /* C_B[0..4] */
	.equ FRAME,  648

/* ---- macros ---- */

/* Compute c, U_K[0..4], F_K[0..4] for a primitive state at SB (rsp-relative).
 * Writes sound speed to CS, U to UB, F to FB. Uses xmm0..xmm9. */
	.macro KFLUX SB, FB, UB, CS
	movsd \SB+40(%rsp), %xmm0          /* gamma */
	mulsd \SB+32(%rsp), %xmm0          /* gamma*p */
	divsd \SB+0(%rsp), %xmm0           /* gamma*p/rho */
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, \CS(%rsp)
	movsd \SB+8(%rsp), %xmm0           /* u */
	mulsd %xmm0, %xmm0
	movsd \SB+16(%rsp), %xmm1          /* v */
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd \SB+24(%rsp), %xmm1          /* w */
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0                 /* sumsq */
	movsd \SB+0(%rsp), %xmm1           /* rho */
	mulsd c_half(%rip), %xmm1          /* 0.5*rho */
	mulsd %xmm0, %xmm1                 /* 0.5*rho*sumsq */
	addsd \SB+48(%rsp), %xmm1          /* + re -> E */
	movsd %xmm1, \UB+32(%rsp)          /* U[4] = E */
	movsd \SB+0(%rsp), %xmm3           /* rho */
	movsd %xmm3, \UB+0(%rsp)           /* U[0] = rho */
	movsd \SB+8(%rsp), %xmm4           /* u */
	movsd \SB+16(%rsp), %xmm5          /* v */
	movsd \SB+24(%rsp), %xmm6          /* w */
	movsd \SB+32(%rsp), %xmm7          /* p */
	movapd %xmm3, %xmm8
	mulsd %xmm4, %xmm8                 /* rho*u */
	movsd %xmm8, \UB+8(%rsp)           /* U[1] */
	movapd %xmm3, %xmm9
	mulsd %xmm5, %xmm9                 /* rho*v */
	movsd %xmm9, \UB+16(%rsp)          /* U[2] */
	movapd %xmm3, %xmm9
	mulsd %xmm6, %xmm9                 /* rho*w */
	movsd %xmm9, \UB+24(%rsp)          /* U[3] */
	movsd %xmm8, \FB+0(%rsp)           /* F[0] = rho*u */
	movapd %xmm8, %xmm9
	mulsd %xmm4, %xmm9                 /* rho*u*u */
	addsd %xmm7, %xmm9                 /* + p */
	movsd %xmm9, \FB+8(%rsp)           /* F[1] */
	movapd %xmm8, %xmm9
	mulsd %xmm5, %xmm9                 /* rho*u*v */
	movsd %xmm9, \FB+16(%rsp)          /* F[2] */
	movapd %xmm8, %xmm9
	mulsd %xmm6, %xmm9                 /* rho*u*w */
	movsd %xmm9, \FB+24(%rsp)          /* F[3] */
	movsd \UB+32(%rsp), %xmm9          /* E */
	addsd %xmm7, %xmm9                 /* E + p */
	mulsd %xmm4, %xmm9                 /* (E+p)*u */
	movsd %xmm9, \FB+32(%rsp)          /* F[4] */
	.endm

/* Conserved vector C_X for primitive state at pointer P (heap), stored at DST. */
	.macro CVEC P, DST
	movsd 0(\P), %xmm0                 /* rho */
	movsd %xmm0, \DST+0(%rsp)
	movsd 8(\P), %xmm1                 /* u */
	movapd %xmm0, %xmm2
	mulsd %xmm1, %xmm2
	movsd %xmm2, \DST+8(%rsp)          /* rho*u */
	movsd 16(\P), %xmm3                /* v */
	movapd %xmm0, %xmm2
	mulsd %xmm3, %xmm2
	movsd %xmm2, \DST+16(%rsp)         /* rho*v */
	movsd 24(\P), %xmm4                /* w */
	movapd %xmm0, %xmm2
	mulsd %xmm4, %xmm2
	movsd %xmm2, \DST+24(%rsp)         /* rho*w */
	movapd %xmm1, %xmm5
	mulsd %xmm1, %xmm5                 /* u^2 */
	movapd %xmm3, %xmm6
	mulsd %xmm3, %xmm6                 /* v^2 */
	addsd %xmm6, %xmm5
	movapd %xmm4, %xmm6
	mulsd %xmm4, %xmm6                 /* w^2 */
	addsd %xmm6, %xmm5                 /* sumsq */
	mulsd c_half(%rip), %xmm0          /* rho*0.5 */
	mulsd %xmm5, %xmm0                 /* rho*0.5*sumsq */
	addsd 48(\P), %xmm0                /* + re */
	movsd %xmm0, \DST+32(%rsp)
	.endm

/* copy 5 doubles SRC -> DST (rsp-relative) */
	.macro COPY5 SRC, DST
	movsd \SRC+0(%rsp), %xmm0
	movsd %xmm0, \DST+0(%rsp)
	movsd \SRC+8(%rsp), %xmm0
	movsd %xmm0, \DST+8(%rsp)
	movsd \SRC+16(%rsp), %xmm0
	movsd %xmm0, \DST+16(%rsp)
	movsd \SRC+24(%rsp), %xmm0
	movsd %xmm0, \DST+24(%rsp)
	movsd \SRC+32(%rsp), %xmm0
	movsd %xmm0, \DST+32(%rsp)
	.endm

/* hybrid blended flux component OFF */
	.macro HCOMB OFF
	movsd S_SR(%rsp), %xmm0
	mulsd S_FL+\OFF(%rsp), %xmm0       /* SR*F_L */
	movsd S_SL(%rsp), %xmm1
	mulsd S_FR+\OFF(%rsp), %xmm1       /* SL*F_R */
	subsd %xmm1, %xmm0
	movsd S_UR+\OFF(%rsp), %xmm2
	subsd S_UL+\OFF(%rsp), %xmm2       /* U_R - U_L */
	mulsd S_SRSL(%rsp), %xmm2          /* SR*SL*(U_R-U_L) */
	addsd %xmm2, %xmm0
	divsd S_DEN(%rsp), %xmm0           /* / (SR-SL) */
	movsd %xmm0, S_FF+\OFF(%rsp)
	.endm

/* HLLC: F = F_K + S*(Us - U_K), component OFF; K pointers in r10 (F_K), r11 (U_K) */
	.macro HLLCF OFF
	movsd S_USC+\OFF(%rsp), %xmm0
	subsd \OFF(%r11), %xmm0
	mulsd S_SSEL(%rsp), %xmm0
	addsd \OFF(%r10), %xmm0
	movsd %xmm0, S_FF+\OFF(%rsp)
	.endm

/* flux[5f+OFF] = FF[OFF] + nu*(C_A - C_B), rax = &flux[5f] */
	.macro VOUT OFF
	movsd S_CA+\OFF(%rsp), %xmm0
	subsd S_CB+\OFF(%rsp), %xmm0
	mulsd S_NU(%rsp), %xmm0
	addsd S_FF+\OFF(%rsp), %xmm0
	movsd %xmm0, \OFF(%rax)
	.endm

/* ---- entry ---- */
spark_faceflux:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub  $FRAME, %rsp

	mov %rdi, %r15                     /* n */
	mov %rsi, %r12                     /* q */
	mov %rdx, %r13                     /* shock */
	mov %rcx, %rbp                     /* hybrid */
	mov %r8,  %r14                     /* flux */
	movsd %xmm0, S_TINY(%rsp)
	movsd %xmm1, S_SD(%rsp)
	movsd %xmm2, S_SP(%rsp)
	movsd %xmm3, S_CV(%rsp)

	mov $-1, %rbx                      /* rbx = c (cell index), from -1 to n */

/* ================= main loop over c = -1 .. n ================= */
.Lmain:
	/* ---- flattening coefficient for cell c = rbx -> S_FLAT ---- */
	imul $56, %rbx, %rax
	lea 224(%r12,%rax), %r9            /* base of cell c (q + 56*(c+4)) */
	sub $56, %r9                       /* base of cell c-1 */
	movsd c_one(%rip), %xmm9           /* m = 1 */
	mov $3, %r10d
.Lfl:
	movsd 88(%r9), %xmm0               /* p[j+1] */
	subsd -24(%r9), %xmm0              /* p[j+1]-p[j-1] */
	xorpd %xmm1, %xmm1
	subsd %xmm0, %xmm1
	maxsd %xmm0, %xmm1
	movapd %xmm1, %xmm8                /* d1 = |.| */
	movsd 144(%r9), %xmm2              /* p[j+2] */
	subsd -80(%r9), %xmm2              /* p[j+2]-p[j-2] */
	xorpd %xmm3, %xmm3
	subsd %xmm2, %xmm3
	maxsd %xmm2, %xmm3                 /* d2 = |.| */
	movsd c_1e99(%rip), %xmm4
	maxsd %xmm3, %xmm4                 /* max(d2, 1e-99) */
	movapd %xmm8, %xmm5
	divsd %xmm4, %xmm5                 /* beta */
	movsd 40(%r9), %xmm6               /* gamma[j] */
	mulsd 32(%r9), %xmm6               /* gamma*p */
	movapd %xmm8, %xmm7
	divsd %xmm6, %xmm7                 /* z */
	movsd c_085(%rip), %xmm6
	subsd %xmm5, %xmm6                 /* 0.85 - beta */
	movsd c_085(%rip), %xmm5
	subsd c_075(%rip), %xmm5           /* 0.85 - 0.75 */
	divsd %xmm5, %xmm6
	minsd c_one(%rip), %xmm6
	xorpd %xmm5, %xmm5
	maxsd %xmm5, %xmm6                 /* g */
	movsd 64(%r9), %xmm5               /* u[j+1] */
	comisd -48(%r9), %xmm5             /* vs u[j-1] */
	jae .Lflb                          /* not (u[j+1] < u[j-1]) -> g = 1 */
	movsd c_075(%rip), %xmm5
	subsd %xmm7, %xmm5                 /* 0.75 - z */
	divsd c_half(%rip), %xmm5          /* / (0.75-0.25) */
	minsd c_one(%rip), %xmm5
	maxsd %xmm5, %xmm6                 /* g = max(g, ...) */
	jmp .Lfl_min
.Lflb:
	movsd c_one(%rip), %xmm6
.Lfl_min:
	minsd %xmm6, %xmm9                 /* m = min(m, g) */
	add $56, %r9
	dec %r10
	jnz .Lfl
	movsd %xmm9, S_FLAT(%rsp)

	/* ---- WENO reconstruction for all 7 variables of cell c ---- */
	imul $56, %rbx, %rax
	lea 112(%r12,%rax), %r11           /* cell c-2, variable 0 */
	xor %ecx, %ecx
.Lwk:
	movsd (%r11),   %xmm0              /* s0 */
	movsd 56(%r11), %xmm1              /* s1 */
	movsd 112(%r11),%xmm2              /* s2 */
	movsd 168(%r11),%xmm3              /* s3 */
	movsd 224(%r11),%xmm4              /* s4 */

	/* b1 */
	movsd %xmm1, %xmm5
	addsd %xmm5, %xmm5                 /* 2 s1 */
	movsd %xmm0, %xmm6
	subsd %xmm5, %xmm6
	addsd %xmm2, %xmm6                 /* t1 = s0-2s1+s2 */
	movsd %xmm1, %xmm5
	mulsd c_four(%rip), %xmm5          /* 4 s1 */
	movsd %xmm0, %xmm7
	subsd %xmm5, %xmm7                 /* s0-4s1 */
	movsd %xmm2, %xmm5
	mulsd c_three(%rip), %xmm5         /* 3 s2 */
	addsd %xmm5, %xmm7                 /* t1b = s0-4s1+3s2 */
	mulsd %xmm6, %xmm6
	mulsd c_1312(%rip), %xmm6
	mulsd %xmm7, %xmm7
	mulsd c_025(%rip), %xmm7
	addsd %xmm7, %xmm6                 /* b1 */
	movapd %xmm6, %xmm8

	/* b2 */
	movsd %xmm2, %xmm5
	addsd %xmm5, %xmm5                 /* 2 s2 */
	movsd %xmm1, %xmm6
	subsd %xmm5, %xmm6
	addsd %xmm3, %xmm6                 /* t2 = s1-2s2+s3 */
	movsd %xmm1, %xmm7
	subsd %xmm3, %xmm7                 /* t2b = s1-s3 */
	mulsd %xmm6, %xmm6
	mulsd c_1312(%rip), %xmm6
	mulsd %xmm7, %xmm7
	mulsd c_025(%rip), %xmm7
	addsd %xmm7, %xmm6                 /* b2 */
	movapd %xmm6, %xmm9

	/* b3 */
	movsd %xmm3, %xmm5
	addsd %xmm5, %xmm5                 /* 2 s3 */
	movsd %xmm2, %xmm6
	subsd %xmm5, %xmm6
	addsd %xmm4, %xmm6                 /* t3 = s2-2s3+s4 */
	movsd %xmm3, %xmm5
	mulsd c_four(%rip), %xmm5          /* 4 s3 */
	movsd %xmm2, %xmm7
	mulsd c_three(%rip), %xmm7         /* 3 s2 */
	subsd %xmm5, %xmm7
	addsd %xmm4, %xmm7                 /* t3b = 3s2-4s3+s4 */
	mulsd %xmm6, %xmm6
	mulsd c_1312(%rip), %xmm6
	mulsd %xmm7, %xmm7
	mulsd c_025(%rip), %xmm7
	addsd %xmm7, %xmm6                 /* b3 */
	movapd %xmm6, %xmm10

	/* tau = |b1 - b3| -> xmm12 */
	movapd %xmm8, %xmm11
	subsd %xmm10, %xmm11
	xorpd %xmm12, %xmm12
	subsd %xmm11, %xmm12
	maxsd %xmm11, %xmm12

	/* c1 -> xmm14 */
	movapd %xmm8, %xmm13
	addsd c_eps(%rip), %xmm13
	movapd %xmm12, %xmm14
	divsd %xmm13, %xmm14
	addsd c_one(%rip), %xmm14
	/* c2 -> xmm15 */
	movapd %xmm9, %xmm13
	addsd c_eps(%rip), %xmm13
	movapd %xmm12, %xmm15
	divsd %xmm13, %xmm15
	addsd c_one(%rip), %xmm15
	/* c3 -> xmm11 */
	movapd %xmm10, %xmm13
	addsd c_eps(%rip), %xmm13
	movapd %xmm12, %xmm11
	divsd %xmm13, %xmm11
	addsd c_one(%rip), %xmm11

	/* right weights: a = (0.1c1, 0.6c2, 0.3c3) -> w in xmm13, xmm5, xmm6 */
	movapd %xmm14, %xmm13
	mulsd c_01(%rip), %xmm13
	movapd %xmm15, %xmm5
	mulsd c_06(%rip), %xmm5
	movapd %xmm11, %xmm6
	mulsd c_03(%rip), %xmm6
	movapd %xmm13, %xmm7
	addsd %xmm5, %xmm7
	addsd %xmm6, %xmm7                 /* S */
	divsd %xmm7, %xmm13
	divsd %xmm7, %xmm5
	divsd %xmm7, %xmm6

	/* r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
	movapd %xmm0, %xmm7
	addsd %xmm7, %xmm7                 /* 2 s0 */
	movapd %xmm1, %xmm8
	mulsd c_seven(%rip), %xmm8         /* 7 s1 */
	subsd %xmm8, %xmm7
	movapd %xmm2, %xmm8
	mulsd c_eleven(%rip), %xmm8        /* 11 s2 */
	addsd %xmm8, %xmm7                 /* P1 */
	mulsd %xmm13, %xmm7
	divsd c_six(%rip), %xmm7           /* term1 */
	movapd %xmm2, %xmm8
	mulsd c_five(%rip), %xmm8          /* 5 s2 */
	subsd %xmm1, %xmm8                 /* 5s2 - s1 */
	movapd %xmm3, %xmm9
	addsd %xmm9, %xmm9                 /* 2 s3 */
	addsd %xmm9, %xmm8                 /* P2 */
	mulsd %xmm5, %xmm8
	divsd c_six(%rip), %xmm8           /* term2 */
	addsd %xmm8, %xmm7
	movapd %xmm2, %xmm8
	addsd %xmm8, %xmm8                 /* 2 s2 */
	movapd %xmm3, %xmm9
	mulsd c_five(%rip), %xmm9          /* 5 s3 */
	addsd %xmm9, %xmm8                 /* 2s2+5s3 */
	subsd %xmm4, %xmm8                 /* P3 */
	mulsd %xmm6, %xmm8
	divsd c_six(%rip), %xmm8           /* term3 */
	addsd %xmm8, %xmm7                 /* r */

	/* left weights: a = (0.3c1, 0.6c2, 0.1c3) */
	movapd %xmm14, %xmm13
	mulsd c_03(%rip), %xmm13
	movapd %xmm15, %xmm5
	mulsd c_06(%rip), %xmm5
	movapd %xmm11, %xmm6
	mulsd c_01(%rip), %xmm6
	movapd %xmm13, %xmm9
	addsd %xmm5, %xmm9
	addsd %xmm6, %xmm9                 /* S_L */
	divsd %xmm9, %xmm13
	divsd %xmm9, %xmm5
	divsd %xmm9, %xmm6

	/* l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
	movapd %xmm1, %xmm8
	mulsd c_five(%rip), %xmm8          /* 5 s1 */
	subsd %xmm0, %xmm8                 /* 5s1 - s0 */
	movapd %xmm2, %xmm9
	addsd %xmm9, %xmm9                 /* 2 s2 */
	addsd %xmm9, %xmm8                 /* Q1 */
	mulsd %xmm13, %xmm8
	divsd c_six(%rip), %xmm8           /* termL1 */
	movapd %xmm1, %xmm9
	addsd %xmm9, %xmm9                 /* 2 s1 */
	movapd %xmm2, %xmm10
	mulsd c_five(%rip), %xmm10         /* 5 s2 */
	addsd %xmm10, %xmm9               /* 2s1+5s2 */
	subsd %xmm3, %xmm9                 /* Q2 */
	mulsd %xmm5, %xmm9
	divsd c_six(%rip), %xmm9           /* termL2 */
	addsd %xmm9, %xmm8
	movapd %xmm2, %xmm10
	mulsd c_eleven(%rip), %xmm10       /* 11 s2 */
	movapd %xmm3, %xmm9
	mulsd c_seven(%rip), %xmm9         /* 7 s3 */
	subsd %xmm9, %xmm10                /* 11s2 - 7s3 */
	movapd %xmm4, %xmm9
	addsd %xmm9, %xmm9                 /* 2 s4 */
	addsd %xmm9, %xmm10                /* Q3 */
	mulsd %xmm6, %xmm10
	divsd c_six(%rip), %xmm10          /* termL3 */
	addsd %xmm10, %xmm8                /* l */

	/* flattening: r = flat*r + (1-flat)*s2 ; l likewise */
	movsd S_FLAT(%rsp), %xmm10         /* flat */
	movsd c_one(%rip), %xmm9
	subsd %xmm10, %xmm9                /* 1 - flat */
	mulsd %xmm10, %xmm7
	movapd %xmm2, %xmm11
	mulsd %xmm9, %xmm11
	addsd %xmm11, %xmm7                /* r */
	mulsd %xmm10, %xmm8
	movapd %xmm2, %xmm11
	mulsd %xmm9, %xmm11
	addsd %xmm11, %xmm8                /* l */

	/* monotonicity: if (r-s2)*(s2-l) <= 0 then r = l = s2 */
	movapd %xmm7, %xmm9
	subsd %xmm2, %xmm9                 /* r - s2 */
	movapd %xmm2, %xmm10
	subsd %xmm8, %xmm10                /* s2 - l */
	mulsd %xmm10, %xmm9
	xorpd %xmm12, %xmm12
	comisd %xmm12, %xmm9
	ja .Lmono_ok
	movapd %xmm2, %xmm7
	movapd %xmm2, %xmm8
.Lmono_ok:
	movsd %xmm8, S_LB(%rsp,%rcx,8)     /* left[c][k]  */
	movsd %xmm7, S_RB(%rsp,%rcx,8)     /* right[c][k] */

	add $8, %r11
	inc %rcx
	cmp $7, %rcx
	jl .Lwk

	/* floors: rho >= smalldens, p >= smallpres for left and right states */
	movsd S_LB+0(%rsp), %xmm0
	maxsd S_SD(%rsp), %xmm0
	movsd %xmm0, S_LB+0(%rsp)
	movsd S_LB+32(%rsp), %xmm0
	maxsd S_SP(%rsp), %xmm0
	movsd %xmm0, S_LB+32(%rsp)
	movsd S_RB+0(%rsp), %xmm0
	maxsd S_SD(%rsp), %xmm0
	movsd %xmm0, S_RB+0(%rsp)
	movsd S_RB+32(%rsp), %xmm0
	maxsd S_SP(%rsp), %xmm0
	movsd %xmm0, S_RB+32(%rsp)

	/* ================= face f = rbx (only when f >= 0) ================= */
	cmp $0, %rbx
	jl .Lskipface

	/* zero flux if any density/pressure of L or R is in (0, tiny) */
	movsd S_PRB+0(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe .Lnz1
	comisd S_TINY(%rsp), %xmm0
	jb .Lzero
.Lnz1:
	movsd S_LB+0(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe .Lnz2
	comisd S_TINY(%rsp), %xmm0
	jb .Lzero
.Lnz2:
	movsd S_PRB+32(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe .Lnz3
	comisd S_TINY(%rsp), %xmm0
	jb .Lzero
.Lnz3:
	movsd S_LB+32(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe .Lnz4
	comisd S_TINY(%rsp), %xmm0
	jb .Lzero
.Lnz4:

.Lcompute:
	KFLUX S_PRB, S_FL, S_UL, S_CL      /* L = right[f-1] */
	KFLUX S_LB,  S_FR, S_UR, S_CR      /* R = left[f]    */

	/* SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR) */
	movsd S_PRB+8(%rsp), %xmm0
	subsd S_CL(%rsp), %xmm0
	movsd S_LB+8(%rsp), %xmm1
	subsd S_CR(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, S_SL(%rsp)
	movsd S_PRB+8(%rsp), %xmm0
	addsd S_CL(%rsp), %xmm0
	movsd S_LB+8(%rsp), %xmm1
	addsd S_CR(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, S_SR(%rsp)

	/* hybrid branch if hybrid != 0 and (shock[f] or shock[f+1]) */
	test %rbp, %rbp
	jz .Lpure
	cmpq $0, (%r13,%rbx,8)
	jne .Lhyb
	cmpq $0, 8(%r13,%rbx,8)
	je .Lpure

.Lhyb:
	movsd S_SL(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	ja .Lcopy_FL
	movsd S_SR(%rsp), %xmm0
	comisd %xmm1, %xmm0
	jb .Lcopy_FR
	movsd S_SR(%rsp), %xmm0
	subsd S_SL(%rsp), %xmm0
	movsd %xmm0, S_DEN(%rsp)           /* SR-SL */
	movsd S_SR(%rsp), %xmm0
	mulsd S_SL(%rsp), %xmm0
	movsd %xmm0, S_SRSL(%rsp)          /* SR*SL */
	HCOMB 0
	HCOMB 8
	HCOMB 16
	HCOMB 24
	HCOMB 32
	jmp .Lvisc

.Lpure:
	movsd S_SL(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jae .Lcopy_FL                      /* SL >= 0 -> F_L */

	/* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL)) */
	movsd S_LB+0(%rsp), %xmm0
	mulsd S_LB+8(%rsp), %xmm0          /* rR*uR */
	movsd S_SR(%rsp), %xmm1
	subsd S_LB+8(%rsp), %xmm1          /* SR-uR */
	mulsd %xmm1, %xmm0                 /* X1 */
	movsd S_PRB+0(%rsp), %xmm2
	mulsd S_PRB+8(%rsp), %xmm2         /* rL*uL */
	movsd S_SL(%rsp), %xmm3
	subsd S_PRB+8(%rsp), %xmm3         /* SL-uL */
	mulsd %xmm3, %xmm2                 /* X2 */
	subsd %xmm2, %xmm0                 /* X1-X2 */
	addsd S_PRB+32(%rsp), %xmm0        /* + pL */
	subsd S_LB+32(%rsp), %xmm0         /* - pR */
	movsd S_LB+0(%rsp), %xmm4
	mulsd %xmm1, %xmm4                 /* rR*(SR-uR) */
	movsd S_PRB+0(%rsp), %xmm5
	mulsd %xmm3, %xmm5                 /* rL*(SL-uL) */
	subsd %xmm5, %xmm4                 /* denominator */
	divsd %xmm4, %xmm0                 /* qs */
	movsd %xmm0, S_QS(%rsp)

	/* ps = rL*(SL-uL)*(qs-uL) + pL */
	movsd S_PRB+0(%rsp), %xmm6
	mulsd %xmm3, %xmm6                 /* rL*(SL-uL) */
	movapd %xmm0, %xmm7
	subsd S_PRB+8(%rsp), %xmm7         /* qs-uL */
	mulsd %xmm7, %xmm6
	addsd S_PRB+32(%rsp), %xmm6
	movsd %xmm6, S_PS(%rsp)

	xorpd %xmm1, %xmm1
	movsd S_QS(%rsp), %xmm0
	comisd %xmm1, %xmm0
	jb .Lqs_neg
	/* K = L, S = SL */
	lea S_PRB(%rsp), %r9
	lea S_FL(%rsp), %r10
	lea S_UL(%rsp), %r11
	movsd S_SL(%rsp), %xmm0
	movsd %xmm0, S_SSEL(%rsp)
	jmp .Lhllc

.Lqs_neg:
	movsd S_SR(%rsp), %xmm0
	comisd %xmm1, %xmm0
	jb .Lcopy_FR                       /* SR < 0 -> F_R */
	/* K = R, S = SR */
	lea S_LB(%rsp), %r9
	lea S_FR(%rsp), %r10
	lea S_UR(%rsp), %r11
	movsd S_SR(%rsp), %xmm0
	movsd %xmm0, S_SSEL(%rsp)

.Lhllc:
	/* d = S - qs */
	movsd S_SSEL(%rsp), %xmm0
	subsd S_QS(%rsp), %xmm0
	movsd %xmm0, S_DD(%rsp)
	/* A = S - uK */
	movsd S_SSEL(%rsp), %xmm1
	subsd 8(%r9), %xmm1
	/* Us0 = rK*A/d */
	movsd 0(%r9), %xmm2
	mulsd %xmm1, %xmm2
	divsd S_DD(%rsp), %xmm2
	movsd %xmm2, S_USC+0(%rsp)
	/* Us1 = Us0*qs */
	movapd %xmm2, %xmm3
	mulsd S_QS(%rsp), %xmm3
	movsd %xmm3, S_USC+8(%rsp)
	/* Us2 = rK*vK*A/d */
	movsd 0(%r9), %xmm2
	mulsd 16(%r9), %xmm2
	mulsd %xmm1, %xmm2
	divsd S_DD(%rsp), %xmm2
	movsd %xmm2, S_USC+16(%rsp)
	/* Us3 = rK*wK*A/d */
	movsd 0(%r9), %xmm2
	mulsd 24(%r9), %xmm2
	mulsd %xmm1, %xmm2
	divsd S_DD(%rsp), %xmm2
	movsd %xmm2, S_USC+24(%rsp)
	/* Us4 = EK*A/d + (ps*qs - pK*uK)/d */
	movsd 32(%r11), %xmm3              /* E_K */
	mulsd %xmm1, %xmm3
	divsd S_DD(%rsp), %xmm3
	movsd S_PS(%rsp), %xmm4
	mulsd S_QS(%rsp), %xmm4            /* ps*qs */
	movsd 32(%r9), %xmm5
	mulsd 8(%r9), %xmm5                /* pK*uK */
	subsd %xmm5, %xmm4
	divsd S_DD(%rsp), %xmm4
	addsd %xmm4, %xmm3
	movsd %xmm3, S_USC+32(%rsp)
	/* F = F_K + S*(Us - U_K) */
	HLLCF 0
	HLLCF 8
	HLLCF 16
	HLLCF 24
	HLLCF 32
	jmp .Lvisc

.Lcopy_FL:
	COPY5 S_FL, S_FF
	jmp .Lvisc

.Lcopy_FR:
	COPY5 S_FR, S_FF
	jmp .Lvisc

.Lzero:
	xorpd %xmm0, %xmm0
	movsd %xmm0, S_FF+0(%rsp)
	movsd %xmm0, S_FF+8(%rsp)
	movsd %xmm0, S_FF+16(%rsp)
	movsd %xmm0, S_FF+24(%rsp)
	movsd %xmm0, S_FF+32(%rsp)
	/* fall through */

/* ---- artificial viscosity; A = cell f-1, B = cell f ---- */
.Lvisc:
	imul $56, %rbx, %rax
	lea 168(%r12,%rax), %r9            /* A: q + 56*(f+3) */
	lea 224(%r12,%rax), %r10           /* B: q + 56*(f+4) */
	movsd 8(%r9), %xmm0                /* uA */
	subsd 8(%r10), %xmm0               /* uA - uB = -(uB-uA) */
	xorpd %xmm1, %xmm1
	maxsd %xmm0, %xmm1                 /* max(., 0) */
	mulsd S_CV(%rsp), %xmm1            /* nu */
	movsd %xmm1, S_NU(%rsp)
	CVEC %r9, S_CA
	CVEC %r10, S_CB
	imul $40, %rbx, %rax
	add %r14, %rax                     /* &flux[5f] */
	VOUT 0
	VOUT 8
	VOUT 16
	VOUT 24
	VOUT 32

.Lskipface:
	/* right[c] -> right[c-1] for the next face */
	xor %ecx, %ecx
.Lcp:
	movsd S_RB(%rsp,%rcx,8), %xmm0
	movsd %xmm0, S_PRB(%rsp,%rcx,8)
	inc %rcx
	cmp $7, %rcx
	jl .Lcp

	inc %rbx
	cmp %r15, %rbx
	jle .Lmain

.Lend:
	add  $FRAME, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

.size spark_faceflux, .-spark_faceflux

/* ---- constants ---- */
	.section .rodata
	.p2align 3
c_one:    .double 1.0
c_three:  .double 3.0
c_four:   .double 4.0
c_five:   .double 5.0
c_six:    .double 6.0
c_seven:  .double 7.0
c_eleven: .double 11.0
c_half:   .double 0.5
c_1312:   .double 1.0833333333333333   /* 13/12 */
c_025:    .double 0.25
c_01:     .double 0.1
c_03:     .double 0.3
c_06:     .double 0.6
c_eps:    .double 1e-36
c_1e99:   .double 1e-99
c_085:    .double 0.85
c_075:    .double 0.75

	.section .note.GNU-stack,"",@progbits
