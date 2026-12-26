	.equ P_TINY,       -48
	.equ P_SMALLDENS,  -56
	.equ P_SMALLPRES,  -64
	.equ P_CVISC,      -72
	.equ P_HYBRID,     -80

	.equ T_P1,         -96
	.equ T_P2,        -104
	.equ T_P3,        -112
	.equ T_M1,        -120
	.equ T_M2,        -128
	.equ T_M3,        -136
	.equ T_B1,        -144
	.equ T_B2,        -152
	.equ T_B3,        -160
	.equ T_TAU,       -168
	.equ T_H1,        -176
	.equ T_H2,        -184
	.equ T_H3,        -192
	.equ T_SUM,       -200
	.equ T_RECPLUS,   -208
	.equ T_RECMINUS,  -216
	.equ T_Q0,        -224
	.equ T_F,         -232
	.equ T_A1,        -240
	.equ T_A2,        -248
	.equ T_A3,        -256
	.equ T_COUNT,     -272

	/* Five-double vectors, with components at positive offsets from base. */
	.equ R_UR,        -400
	.equ R_UL,        -360
	.equ R_FL,        -448
	.equ R_FR,        -496
	.equ R_FINAL,     -544
	.equ R_USTARL,    -592
	.equ R_USTARR,    -640
	.equ R_SL,        -648
	.equ R_SR,        -656
	.equ R_QSTAR,     -664
	.equ R_PSTAR,     -672
	.equ R_CL,        -680
	.equ R_CR,        -688
	.equ R_NL,        -696
	.equ R_NR,        -704
	.equ R_DL,        -712
	.equ R_DR,        -720
	.equ R_DEN,       -728
	.equ R_HFLAG,     -736
	.equ R_NU,        -744
	.equ R_TMP0,      -752

	.text
	.globl spark_faceflux
	.type spark_faceflux, @function
spark_faceflux:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $1000, %rsp

	movq %rdi, %r12                 /* n */
	movq %rsi, %r13                 /* q */
	movq %rdx, %r14                 /* shock */
	movq %r8,  %r15                 /* flux */
	movq %rcx, P_HYBRID(%rbp)
	movsd %xmm0, P_TINY(%rbp)
	movsd %xmm1, P_SMALLDENS(%rbp)
	movsd %xmm2, P_SMALLPRES(%rbp)
	movsd %xmm3, P_CVISC(%rbp)

	/*
	 * Scratch layout, with m = n+2:
	 *   [ 0,   8*m): flattening factors, cells -1..n
	 *   [ 8*m, 64*m): Q+ states, seven doubles per cell
	 *   [64*m,120*m): Q- states, seven doubles per cell
	 */
	leaq 2(%r12), %rax
	imulq $120, %rax, %rdx
	addq $15, %rdx
	andq $-16, %rdx
	subq %rdx, %rsp
	movq %rsp, %rbx

	/* ------------------------- Flattening ------------------------- */

	movq %rbx, %rdi                 /* flattening-factor output */
	movq %rax, %rcx                 /* m cells */
	movq $-1, %r9                   /* C */

.Lflatten_cell:
	leaq -1(%r9), %r11              /* j = C-1 */
	movl $3, %r10d
	movsd .Lone(%rip), %xmm15       /* running minimum */

.Lflatten_j:
	leaq 4(%r11), %rax
	imulq $56, %rax, %rax
	leaq (%r13,%rax), %rsi          /* cell j */

	/* Delta p_j */
	movsd 88(%rsi), %xmm0           /* p_{j+1} */
	subsd -24(%rsi), %xmm0          /* p_{j-1} */
	andpd .Labsmask(%rip), %xmm0

	/* b_j */
	movsd 144(%rsi), %xmm1          /* p_{j+2} */
	subsd -80(%rsi), %xmm1          /* p_{j-2} */
	andpd .Labsmask(%rip), %xmm1
	maxsd .Leta(%rip), %xmm1
	movapd %xmm0, %xmm2
	divsd %xmm1, %xmm2              /* b_j */

	/* Z_j */
	movsd 32(%rsi), %xmm3
	mulsd 40(%rsi), %xmm3           /* gamma_j*p_j */
	movapd %xmm0, %xmm4
	divsd %xmm3, %xmm4              /* Z_j */

	/* a_j = max(0,min(1,(0.85-b_j)/0.1)) */
	movsd .L85(%rip), %xmm5
	subsd %xmm2, %xmm5
	divsd .Lpoint1(%rip), %xmm5
	minsd .Lone(%rip), %xmm5
	maxsd .Lzero(%rip), %xmm5

	/* min(1,(0.75-Z_j)/0.5), followed by max with a_j */
	movsd .L75(%rip), %xmm6
	subsd %xmm4, %xmm6
	divsd .Lhalf(%rip), %xmm6
	minsd .Lone(%rip), %xmm6
	maxsd %xmm5, %xmm6

	/* The pressure/Z limiter applies only under compression. */
	movsd 64(%rsi), %xmm0           /* u_{j+1} */
	comisd -48(%rsi), %xmm0         /* compare with u_{j-1} */
	jb .Lflatten_have_ftilde
	movsd .Lone(%rip), %xmm6

.Lflatten_have_ftilde:
	minsd %xmm6, %xmm15
	incq %r11
	decl %r10d
	jnz .Lflatten_j

	movsd %xmm15, (%rdi)
	addq $8, %rdi
	incq %r9
	decq %rcx
	jnz .Lflatten_cell

	/* ------------------------ Reconstruction ---------------------- */

	leaq 2(%r12), %rax
	leaq (%rbx,%rax,8), %r8         /* Q+ base */
	movq %rax, %rdx
	shlq $6, %rdx
	leaq (%rbx,%rdx), %r9           /* Q- base */
	leaq 168(%r13), %r11            /* cell -1 */
	movq %rbx, %rcx                 /* flattening factor */
	movq %rax, T_COUNT(%rbp)

.Lrecon_cell:
	movsd (%rcx), %xmm0
	movsd %xmm0, T_F(%rbp)
	xorl %r10d, %r10d               /* variable byte offset */

.Lrecon_variable:
	leaq (%r11,%r10), %rdi          /* current variable in cell C */
	movsd 0(%rdi), %xmm0
	movsd %xmm0, T_Q0(%rbp)

	/* P1 = (1/3)q_-2 - (7/6)q_-1 + (11/6)q_0 */
	movsd -112(%rdi), %xmm0
	mulsd .Lc_third(%rip), %xmm0
	movsd -56(%rdi), %xmm1
	mulsd .Lc_m7sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd 0(%rdi), %xmm1
	mulsd .Lc_11sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, T_P1(%rbp)

	/* P2 = -(1/6)q_-1 + (5/6)q_0 + (1/3)q_1 */
	movsd -56(%rdi), %xmm0
	mulsd .Lc_m1sixth(%rip), %xmm0
	movsd 0(%rdi), %xmm1
	mulsd .Lc_5sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd 56(%rdi), %xmm1
	mulsd .Lc_third(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, T_P2(%rbp)

	/* P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2 */
	movsd 0(%rdi), %xmm0
	mulsd .Lc_third(%rip), %xmm0
	movsd 56(%rdi), %xmm1
	mulsd .Lc_5sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd 112(%rdi), %xmm1
	mulsd .Lc_m1sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, T_P3(%rbp)

	/* M1 = -(1/6)q_-2 + (5/6)q_-1 + (1/3)q_0 */
	movsd -112(%rdi), %xmm0
	mulsd .Lc_m1sixth(%rip), %xmm0
	movsd -56(%rdi), %xmm1
	mulsd .Lc_5sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd 0(%rdi), %xmm1
	mulsd .Lc_third(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, T_M1(%rbp)

	/* M2 = (1/3)q_-1 + (5/6)q_0 - (1/6)q_1 */
	movsd -56(%rdi), %xmm0
	mulsd .Lc_third(%rip), %xmm0
	movsd 0(%rdi), %xmm1
	mulsd .Lc_5sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd 56(%rdi), %xmm1
	mulsd .Lc_m1sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, T_M2(%rbp)

	/* M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2 */
	movsd 0(%rdi), %xmm0
	mulsd .Lc_11sixth(%rip), %xmm0
	movsd 56(%rdi), %xmm1
	mulsd .Lc_m7sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd 112(%rdi), %xmm1
	mulsd .Lc_third(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, T_M3(%rbp)

	/* beta1 */
	movsd -112(%rdi), %xmm0
	movsd -56(%rdi), %xmm1
	mulsd .Ltwo(%rip), %xmm1
	subsd %xmm1, %xmm0
	addsd 0(%rdi), %xmm0
	movapd %xmm0, %xmm2
	mulsd %xmm2, %xmm2
	mulsd .Lc_13twelfth(%rip), %xmm2

	movsd -112(%rdi), %xmm1
	movsd -56(%rdi), %xmm3
	mulsd .Lfour(%rip), %xmm3
	subsd %xmm3, %xmm1
	movsd 0(%rdi), %xmm3
	mulsd .Lthree(%rip), %xmm3
	addsd %xmm3, %xmm1
	mulsd %xmm1, %xmm1
	mulsd .Lquarter(%rip), %xmm1
	addsd %xmm1, %xmm2
	movsd %xmm2, T_B1(%rbp)

	/* beta2 */
	movsd -56(%rdi), %xmm0
	movsd 0(%rdi), %xmm1
	mulsd .Ltwo(%rip), %xmm1
	subsd %xmm1, %xmm0
	addsd 56(%rdi), %xmm0
	movapd %xmm0, %xmm2
	mulsd %xmm2, %xmm2
	mulsd .Lc_13twelfth(%rip), %xmm2

	movsd -56(%rdi), %xmm1
	subsd 56(%rdi), %xmm1
	mulsd %xmm1, %xmm1
	mulsd .Lquarter(%rip), %xmm1
	addsd %xmm1, %xmm2
	movsd %xmm2, T_B2(%rbp)

	/* beta3 */
	movsd 0(%rdi), %xmm0
	movsd 56(%rdi), %xmm1
	mulsd .Ltwo(%rip), %xmm1
	subsd %xmm1, %xmm0
	addsd 112(%rdi), %xmm0
	movapd %xmm0, %xmm2
	mulsd %xmm2, %xmm2
	mulsd .Lc_13twelfth(%rip), %xmm2

	movsd 0(%rdi), %xmm1
	mulsd .Lthree(%rip), %xmm1
	movsd 56(%rdi), %xmm3
	mulsd .Lfour(%rip), %xmm3
	subsd %xmm3, %xmm1
	addsd 112(%rdi), %xmm1
	mulsd %xmm1, %xmm1
	mulsd .Lquarter(%rip), %xmm1
	addsd %xmm1, %xmm2
	movsd %xmm2, T_B3(%rbp)

	movsd T_B1(%rbp), %xmm0
	subsd T_B3(%rbp), %xmm0
	andpd .Labsmask(%rip), %xmm0
	movsd %xmm0, T_TAU(%rbp)

	/* h_k = 1 + tau5/(beta_k+1e-36) */
	movsd T_TAU(%rbp), %xmm0
	movsd T_B1(%rbp), %xmm1
	addsd .Lweneps(%rip), %xmm1
	divsd %xmm1, %xmm0
	addsd .Lone(%rip), %xmm0
	movsd %xmm0, T_H1(%rbp)

	movsd T_TAU(%rbp), %xmm0
	movsd T_B2(%rbp), %xmm1
	addsd .Lweneps(%rip), %xmm1
	divsd %xmm1, %xmm0
	addsd .Lone(%rip), %xmm0
	movsd %xmm0, T_H2(%rbp)

	movsd T_TAU(%rbp), %xmm0
	movsd T_B3(%rbp), %xmm1
	addsd .Lweneps(%rip), %xmm1
	divsd %xmm1, %xmm0
	addsd .Lone(%rip), %xmm0
	movsd %xmm0, T_H3(%rbp)

	/* Positive-side alpha weights: (0.1,0.6,0.3)*h_k. */
	movsd T_H1(%rbp), %xmm0
	mulsd .Lpoint1(%rip), %xmm0
	movsd %xmm0, T_A1(%rbp)
	movsd T_H2(%rbp), %xmm0
	mulsd .Lpoint6(%rip), %xmm0
	movsd %xmm0, T_A2(%rbp)
	movsd T_H3(%rbp), %xmm0
	mulsd .Lpoint3(%rip), %xmm0
	movsd %xmm0, T_A3(%rbp)

	movsd T_A1(%rbp), %xmm0
	addsd T_A2(%rbp), %xmm0
	addsd T_A3(%rbp), %xmm0
	movsd %xmm0, T_SUM(%rbp)

	/* Normalize the weights and form sum omega_k P_k. */
	movsd T_A1(%rbp), %xmm0
	divsd T_SUM(%rbp), %xmm0
	mulsd T_P1(%rbp), %xmm0
	movsd T_A2(%rbp), %xmm1
	divsd T_SUM(%rbp), %xmm1
	mulsd T_P2(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd T_A3(%rbp), %xmm1
	divsd T_SUM(%rbp), %xmm1
	mulsd T_P3(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, T_RECPLUS(%rbp)

	/* Negative-side alpha weights: (0.3,0.6,0.1)*h_k. */
	movsd T_H1(%rbp), %xmm0
	mulsd .Lpoint3(%rip), %xmm0
	movsd %xmm0, T_A1(%rbp)
	movsd T_H3(%rbp), %xmm0
	mulsd .Lpoint1(%rip), %xmm0
	movsd %xmm0, T_A3(%rbp)
	/* T_A2 is unchanged. */

	movsd T_A1(%rbp), %xmm0
	addsd T_A2(%rbp), %xmm0
	addsd T_A3(%rbp), %xmm0
	movsd %xmm0, T_SUM(%rbp)

	movsd T_A1(%rbp), %xmm0
	divsd T_SUM(%rbp), %xmm0
	mulsd T_M1(%rbp), %xmm0
	movsd T_A2(%rbp), %xmm1
	divsd T_SUM(%rbp), %xmm1
	mulsd T_M2(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd T_A3(%rbp), %xmm1
	divsd T_SUM(%rbp), %xmm1
	mulsd T_M3(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, T_RECMINUS(%rbp)

	/* Flattened Q+ and Q-. */
	movsd T_RECPLUS(%rbp), %xmm0
	mulsd T_F(%rbp), %xmm0
	movsd .Lone(%rip), %xmm1
	subsd T_F(%rbp), %xmm1
	mulsd T_Q0(%rbp), %xmm1
	addsd %xmm1, %xmm0              /* Q+ */

	movsd T_RECMINUS(%rbp), %xmm1
	mulsd T_F(%rbp), %xmm1
	movsd .Lone(%rip), %xmm2
	subsd T_F(%rbp), %xmm2
	mulsd T_Q0(%rbp), %xmm2
	addsd %xmm2, %xmm1              /* Q- */

	/* Monotonicity safeguard. */
	movapd %xmm0, %xmm2
	subsd T_Q0(%rbp), %xmm2         /* Q+ - q0 */
	movsd T_Q0(%rbp), %xmm3
	subsd %xmm1, %xmm3              /* q0 - Q- */
	mulsd %xmm3, %xmm2
	xorpd %xmm3, %xmm3
	comisd %xmm3, %xmm2
	jbe .Lrecon_use_q0
	jmp .Lrecon_store

.Lrecon_use_q0:
	movsd T_Q0(%rbp), %xmm0
	movapd %xmm0, %xmm1

.Lrecon_store:
	movsd %xmm0, (%r8,%r10)
	movsd %xmm1, (%r9,%r10)

	addq $8, %r10
	cmpq $56, %r10
	jne .Lrecon_variable

	addq $56, %r11
	addq $56, %r8
	addq $56, %r9
	addq $8, %rcx
	decq T_COUNT(%rbp)
	jnz .Lrecon_cell

	/* --------------------------- Face loop ------------------------ */

	leaq 2(%r12), %rax
	leaq (%rbx,%rax,8), %r8         /* Q+ of cell -1 */
	movq %rax, %rdx
	shlq $6, %rdx
	leaq (%rbx,%rdx), %r9
	addq $56, %r9                   /* Q- of cell 0 */
	leaq 168(%r13), %r10            /* unreconstructed cell A=-1 */
	leaq 224(%r13), %r11            /* unreconstructed cell B=0 */
	movq %r14, %rcx                 /* &shock[f] */
	movq %r15, %rdi                 /* output face */
	leaq 1(%r12), %rax
	movq %rax, T_COUNT(%rbp)

.Lface_loop:
	/* Density and pressure floors on both reconstructed states. */
	movsd P_SMALLDENS(%rbp), %xmm0
	maxsd 0(%r8), %xmm0
	movsd %xmm0, 0(%r8)
	movsd P_SMALLPRES(%rbp), %xmm0
	maxsd 32(%r8), %xmm0
	movsd %xmm0, 32(%r8)

	movsd P_SMALLDENS(%rbp), %xmm0
	maxsd 0(%r9), %xmm0
	movsd %xmm0, 0(%r9)
	movsd P_SMALLPRES(%rbp), %xmm0
	maxsd 32(%r9), %xmm0
	movsd %xmm0, 32(%r9)

	/*
	 * The floors make density and pressure strictly positive.  Thus the
	 * zero-flux test reduces to comparing them with tiny.
	 */
	movsd P_TINY(%rbp), %xmm0
	movsd 0(%r8), %xmm1
	comisd %xmm0, %xmm1
	jb .Lface_zero
	movsd 32(%r8), %xmm1
	comisd %xmm0, %xmm1
	jb .Lface_zero
	movsd 0(%r9), %xmm1
	comisd %xmm0, %xmm1
	jb .Lface_zero
	movsd 32(%r9), %xmm1
	comisd %xmm0, %xmm1
	jb .Lface_zero

	movq (%rcx), %rax
	orq 8(%rcx), %rax
	movq %rax, R_HFLAG(%rbp)

	/* Sound speeds. */
	movsd 40(%r8), %xmm0
	mulsd 32(%r8), %xmm0
	divsd 0(%r8), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, R_CL(%rbp)

	movsd 40(%r9), %xmm0
	mulsd 32(%r9), %xmm0
	divsd 0(%r9), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, R_CR(%rbp)

	/* S_L and S_R. */
	movsd 8(%r8), %xmm0
	subsd R_CL(%rbp), %xmm0
	movsd 8(%r9), %xmm1
	subsd R_CR(%rbp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, R_SL(%rbp)

	movsd 8(%r8), %xmm0
	addsd R_CL(%rbp), %xmm0
	movsd 8(%r9), %xmm1
	addsd R_CR(%rbp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, R_SR(%rbp)

	/* Left conserved state U_L and physical flux F_L. */
	movsd 0(%r8), %xmm0             /* rho */
	movsd 8(%r8), %xmm1             /* u */
	movsd 16(%r8), %xmm2            /* v */
	movsd 24(%r8), %xmm3            /* w */
	movsd %xmm0, R_UL(%rbp)

	movapd %xmm0, %xmm4
	mulsd %xmm1, %xmm4              /* rho*u */
	movsd %xmm4, R_UL+8(%rbp)
	movsd %xmm4, R_FL(%rbp)

	movapd %xmm0, %xmm5
	mulsd %xmm2, %xmm5
	movsd %xmm5, R_UL+16(%rbp)      /* rho*v */
	movapd %xmm0, %xmm6
	mulsd %xmm3, %xmm6
	movsd %xmm6, R_UL+24(%rbp)      /* rho*w */

	movapd %xmm1, %xmm7
	mulsd %xmm1, %xmm7
	movapd %xmm2, %xmm8
	mulsd %xmm2, %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm3, %xmm8
	mulsd %xmm3, %xmm8
	addsd %xmm8, %xmm7
	mulsd %xmm0, %xmm7
	mulsd .Lhalf(%rip), %xmm7
	addsd 48(%r8), %xmm7
	movsd %xmm7, R_UL+32(%rbp)      /* E_L */

	movapd %xmm4, %xmm8
	mulsd %xmm1, %xmm8
	addsd 32(%r8), %xmm8
	movsd %xmm8, R_FL+8(%rbp)
	movapd %xmm4, %xmm8
	mulsd %xmm2, %xmm8
	movsd %xmm8, R_FL+16(%rbp)
	movapd %xmm4, %xmm8
	mulsd %xmm3, %xmm8
	movsd %xmm8, R_FL+24(%rbp)
	addsd 32(%r8), %xmm7
	mulsd %xmm1, %xmm7
	movsd %xmm7, R_FL+32(%rbp)

	/* Right conserved state U_R and physical flux F_R. */
	movsd 0(%r9), %xmm0
	movsd 8(%r9), %xmm1
	movsd 16(%r9), %xmm2
	movsd 24(%r9), %xmm3
	movsd %xmm0, R_UR(%rbp)

	movapd %xmm0, %xmm4
	mulsd %xmm1, %xmm4
	movsd %xmm4, R_UR+8(%rbp)
	movsd %xmm4, R_FR(%rbp)

	movapd %xmm0, %xmm5
	mulsd %xmm2, %xmm5
	movsd %xmm5, R_UR+16(%rbp)
	movapd %xmm0, %xmm6
	mulsd %xmm3, %xmm6
	movsd %xmm6, R_UR+24(%rbp)

	movapd %xmm1, %xmm7
	mulsd %xmm1, %xmm7
	movapd %xmm2, %xmm8
	mulsd %xmm2, %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm3, %xmm8
	mulsd %xmm3, %xmm8
	addsd %xmm8, %xmm7
	mulsd %xmm0, %xmm7
	mulsd .Lhalf(%rip), %xmm7
	addsd 48(%r9), %xmm7
	movsd %xmm7, R_UR+32(%rbp)

	movapd %xmm4, %xmm8
	mulsd %xmm1, %xmm8
	addsd 32(%r9), %xmm8
	movsd %xmm8, R_FR+8(%rbp)
	movapd %xmm4, %xmm8
	mulsd %xmm2, %xmm8
	movsd %xmm8, R_FR+16(%rbp)
	movapd %xmm4, %xmm8
	mulsd %xmm3, %xmm8
	movsd %xmm8, R_FR+24(%rbp)
	addsd 32(%r9), %xmm7
	mulsd %xmm1, %xmm7
	movsd %xmm7, R_FR+32(%rbp)

	/* Hybrid shocked faces use HLL instead of HLLC. */
	cmpq $0, P_HYBRID(%rbp)
	je .Lhllc_prepare
	cmpq $0, R_HFLAG(%rbp)
	jne .Lhll_select

.Lhllc_prepare:
	/* N_L = S_L-u_L and N_R = S_R-u_R. */
	movsd R_SL(%rbp), %xmm0
	subsd 8(%r8), %xmm0
	movsd %xmm0, R_NL(%rbp)
	movsd R_SR(%rbp), %xmm1
	subsd 8(%r9), %xmm1
	movsd %xmm1, R_NR(%rbp)

	/* Contact-wave speed q*. */
	movsd R_UR+8(%rbp), %xmm2
	mulsd %xmm1, %xmm2
	movsd R_UL+8(%rbp), %xmm3
	mulsd %xmm0, %xmm3
	subsd %xmm3, %xmm2
	movsd 32(%r8), %xmm4
	subsd 32(%r9), %xmm4
	addsd %xmm4, %xmm2

	movsd 0(%r9), %xmm4
	mulsd R_NR(%rbp), %xmm4
	movsd 0(%r8), %xmm5
	mulsd R_NL(%rbp), %xmm5
	subsd %xmm5, %xmm4
	divsd %xmm4, %xmm2
	movsd %xmm2, R_QSTAR(%rbp)

	/* p* = rho_L*N_L*(q*-u_L)+p_L. */
	movsd 0(%r8), %xmm0
	mulsd R_NL(%rbp), %xmm0
	movsd R_QSTAR(%rbp), %xmm1
	subsd 8(%r8), %xmm1
	mulsd %xmm1, %xmm0
	addsd 32(%r8), %xmm0
	movsd %xmm0, R_PSTAR(%rbp)

	movsd R_SL(%rbp), %xmm0
	subsd R_QSTAR(%rbp), %xmm0
	movsd %xmm0, R_DL(%rbp)
	movsd R_SR(%rbp), %xmm0
	subsd R_QSTAR(%rbp), %xmm0
	movsd %xmm0, R_DR(%rbp)

	/* Left star state. */
	movsd 0(%r8), %xmm0
	mulsd R_NL(%rbp), %xmm0
	divsd R_DL(%rbp), %xmm0         /* rho*_L */
	movsd %xmm0, R_USTARL(%rbp)

	movapd %xmm0, %xmm1
	mulsd R_QSTAR(%rbp), %xmm1
	movsd %xmm1, R_USTARL+8(%rbp)
	movapd %xmm0, %xmm1
	mulsd 16(%r8), %xmm1
	movsd %xmm1, R_USTARL+16(%rbp)
	movapd %xmm0, %xmm1
	mulsd 24(%r8), %xmm1
	movsd %xmm1, R_USTARL+24(%rbp)

	movsd R_UL+32(%rbp), %xmm1
	mulsd R_NL(%rbp), %xmm1
	movsd R_PSTAR(%rbp), %xmm2
	mulsd R_QSTAR(%rbp), %xmm2
	addsd %xmm2, %xmm1
	movsd 32(%r8), %xmm2
	mulsd 8(%r8), %xmm2
	subsd %xmm2, %xmm1
	divsd R_DL(%rbp), %xmm1
	movsd %xmm1, R_USTARL+32(%rbp)

	/* Right star state. */
	movsd 0(%r9), %xmm0
	mulsd R_NR(%rbp), %xmm0
	divsd R_DR(%rbp), %xmm0         /* rho*_R */
	movsd %xmm0, R_USTARR(%rbp)

	movapd %xmm0, %xmm1
	mulsd R_QSTAR(%rbp), %xmm1
	movsd %xmm1, R_USTARR+8(%rbp)
	movapd %xmm0, %xmm1
	mulsd 16(%r9), %xmm1
	movsd %xmm1, R_USTARR+16(%rbp)
	movapd %xmm0, %xmm1
	mulsd 24(%r9), %xmm1
	movsd %xmm1, R_USTARR+24(%rbp)

	movsd R_UR+32(%rbp), %xmm1
	mulsd R_NR(%rbp), %xmm1
	movsd R_PSTAR(%rbp), %xmm2
	mulsd R_QSTAR(%rbp), %xmm2
	addsd %xmm2, %xmm1
	movsd 32(%r9), %xmm2
	mulsd 8(%r9), %xmm2
	subsd %xmm2, %xmm1
	divsd R_DR(%rbp), %xmm1
	movsd %xmm1, R_USTARR+32(%rbp)

	/* HLLC branch selection. */
	movsd R_SL(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jae .Lface_copy_fl

	movsd R_QSTAR(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jae .Lface_left_star

	movsd R_SR(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jae .Lface_right_star
	jmp .Lface_copy_fr

.Lhll_select:
	movsd R_SL(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	ja .Lface_copy_fl               /* S_L > 0 */

	movsd R_SR(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jb .Lface_copy_fr               /* S_R < 0 */

	/* HLL flux. */
	movsd R_SR(%rbp), %xmm0
	subsd R_SL(%rbp), %xmm0
	movsd %xmm0, R_DEN(%rbp)
	xorl %eax, %eax

.Lhll_components:
	movsd R_SR(%rbp), %xmm0
	mulsd R_FL(%rbp,%rax), %xmm0
	movsd R_SL(%rbp), %xmm1
	mulsd R_FR(%rbp,%rax), %xmm1
	subsd %xmm1, %xmm0

	movsd R_UR(%rbp,%rax), %xmm2
	subsd R_UL(%rbp,%rax), %xmm2
	movsd R_SR(%rbp), %xmm3
	mulsd R_SL(%rbp), %xmm3
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm0
	divsd R_DEN(%rbp), %xmm0
	movsd %xmm0, R_FINAL(%rbp,%rax)

	addq $8, %rax
	cmpq $40, %rax
	jne .Lhll_components
	jmp .Lface_viscosity

.Lface_copy_fl:
	xorl %eax, %eax
.Lcopy_fl_loop:
	movsd R_FL(%rbp,%rax), %xmm0
	movsd %xmm0, R_FINAL(%rbp,%rax)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lcopy_fl_loop
	jmp .Lface_viscosity

.Lface_copy_fr:
	xorl %eax, %eax
.Lcopy_fr_loop:
	movsd R_FR(%rbp,%rax), %xmm0
	movsd %xmm0, R_FINAL(%rbp,%rax)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lcopy_fr_loop
	jmp .Lface_viscosity

.Lface_left_star:
	xorl %eax, %eax
.Lleft_star_loop:
	movsd R_USTARL(%rbp,%rax), %xmm0
	subsd R_UL(%rbp,%rax), %xmm0
	mulsd R_SL(%rbp), %xmm0
	addsd R_FL(%rbp,%rax), %xmm0
	movsd %xmm0, R_FINAL(%rbp,%rax)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lleft_star_loop
	jmp .Lface_viscosity

.Lface_right_star:
	xorl %eax, %eax
.Lright_star_loop:
	movsd R_USTARR(%rbp,%rax), %xmm0
	subsd R_UR(%rbp,%rax), %xmm0
	mulsd R_SR(%rbp), %xmm0
	addsd R_FR(%rbp,%rax), %xmm0
	movsd %xmm0, R_FINAL(%rbp,%rax)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lright_star_loop
	jmp .Lface_viscosity

.Lface_zero:
	pxor %xmm0, %xmm0
	movsd %xmm0, R_FINAL(%rbp)
	movsd %xmm0, R_FINAL+8(%rbp)
	movsd %xmm0, R_FINAL+16(%rbp)
	movsd %xmm0, R_FINAL+24(%rbp)
	movsd %xmm0, R_FINAL+32(%rbp)

.Lface_viscosity:
	/* nu = cvisc*max(u_A-u_B,0). */
	movsd 8(%r10), %xmm0
	subsd 8(%r11), %xmm0
	maxsd .Lzero(%rip), %xmm0
	mulsd P_CVISC(%rbp), %xmm0
	movsd %xmm0, R_NU(%rbp)

	/* Mass component: nu*(rho_A-rho_B). */
	movsd 0(%r10), %xmm0
	subsd 0(%r11), %xmm0
	mulsd R_NU(%rbp), %xmm0
	addsd R_FINAL(%rbp), %xmm0
	movsd %xmm0, R_FINAL(%rbp)

	/* X-momentum component: nu*(rho_A*u_A-rho_B*u_B). */
	movsd 0(%r10), %xmm0
	mulsd 8(%r10), %xmm0
	movsd 0(%r11), %xmm1
	mulsd 8(%r11), %xmm1
	subsd %xmm1, %xmm0
	mulsd R_NU(%rbp), %xmm0
	addsd R_FINAL+8(%rbp), %xmm0
	movsd %xmm0, R_FINAL+8(%rbp)

	/* Raw-cell energy E^v_A. */
	movsd 8(%r10), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%r10), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%r10), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(%r10), %xmm0
	mulsd .Lhalf(%rip), %xmm0
	addsd 48(%r10), %xmm0
	movsd %xmm0, R_TMP0(%rbp)

	/* Raw-cell energy E^v_B, followed by the energy viscous term. */
	movsd 8(%r11), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%r11), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%r11), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(%r11), %xmm0
	mulsd .Lhalf(%rip), %xmm0
	addsd 48(%r11), %xmm0

	movsd R_TMP0(%rbp), %xmm1
	subsd %xmm0, %xmm1
	mulsd R_NU(%rbp), %xmm1
	addsd R_FINAL+32(%rbp), %xmm1
	movsd %xmm1, R_FINAL+32(%rbp)

	/* Store mass, three momenta, and energy. */
	movsd R_FINAL(%rbp), %xmm0
	movsd %xmm0, 0(%rdi)
	movsd R_FINAL+8(%rbp), %xmm0
	movsd %xmm0, 8(%rdi)
	movsd R_FINAL+16(%rbp), %xmm0
	movsd %xmm0, 16(%rdi)
	movsd R_FINAL+24(%rbp), %xmm0
	movsd %xmm0, 24(%rdi)
	movsd R_FINAL+32(%rbp), %xmm0
	movsd %xmm0, 32(%rdi)

	addq $56, %r8
	addq $56, %r9
	addq $56, %r10
	addq $56, %r11
	addq $8, %rcx
	addq $40, %rdi
	decq T_COUNT(%rbp)
	jnz .Lface_loop

	leaq -40(%rbp), %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size spark_faceflux, .-spark_faceflux

	.section .rodata
	.p2align 4
.Labsmask:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lzero:
	.double 0.0
.Lone:
	.double 1.0
.Ltwo:
	.double 2.0
.Lthree:
	.double 3.0
.Lfour:
	.double 4.0
.Lhalf:
	.double 0.5
.Lquarter:
	.double 0.25
.Lpoint1:
	.double 0.1
.Lpoint3:
	.double 0.3
.Lpoint6:
	.double 0.6
.L75:
	.double 0.75
.L85:
	.double 0.85
.Leta:
	.double 1e-99
.Lweneps:
	.double 1e-36
.Lc_third:
	.double 0.333333333333333333333333333333
.Lc_m7sixth:
	.double -1.166666666666666666666666666667
.Lc_11sixth:
	.double 1.833333333333333333333333333333
.Lc_m1sixth:
	.double -0.166666666666666666666666666667
.Lc_5sixth:
	.double 0.833333333333333333333333333333
.Lc_13twelfth:
	.double 1.083333333333333333333333333333

	.section .note.GNU-stack,"",@progbits
