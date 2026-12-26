	.section .rodata
	.align 16
.LC_ABS:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC_ZERO:      .double 0.0
.LC_ONE:       .double 1.0
.LC_HALF:      .double 0.5
.LC_QUARTER:   .double 0.25
.LC_13_12:     .double 1.0833333333333333333333333333333
.LC_FOUR:      .double 4.0
.LC_FIVE:      .double 5.0
.LC_SIX:       .double 6.0
.LC_SEVEN:     .double 7.0
.LC_ELEVEN:    .double 11.0
.LC_P1:        .double 0.1
.LC_P3:        .double 0.3
.LC_P5:        .double 0.5
.LC_P6:        .double 0.6
.LC_P75:       .double 0.75
.LC_P85:       .double 0.85
.LC_EPS99:     .double 1.0e-99
.LC_EPS36:     .double 1.0e-36

	.equ LC_TINY,      -48
	.equ LC_SMALLDENS, -56
	.equ LC_SMALLPRES, -64
	.equ LC_CVISC,     -72
	.equ LC_STATE,     -80
	.equ LC_QC,        -88
	.equ LC_ST,        -96
	.equ LC_CELLN,     -104
	.equ LC_COEF,      -112
	.equ LC_RIGHT,     -120
	.equ LC_LEFT,      -128
	.equ LC_RS,        -152
	.equ LC_LS,        -160
	.equ LC_FLUX,      -168
	.equ LC_SL,        -184
	.equ LC_SR,        -192
	.equ LC_QS,        -200
	.equ LC_PS,        -208
	.equ LC_S,         -216
	.equ LC_ML,        -224
	.equ LC_MR,        -232

	.equ LC_U_L,       -272
	.equ LC_U_R,       -312
	.equ LC_F_L,       -352
	.equ LC_F_R,       -392
	.equ LC_STAR,      -432
	.equ LC_CH_UP,     -440
	.equ LC_CH_FP,     -448
	.equ LC_AL,        -456
	.equ LC_AR,        -464
	.equ LC_FACECNT,   -480
	.equ LC_QA,        -488
	.equ LC_SHCUR,     -496
	.equ LC_CHSTATE,   -504

	.text
	.globl ni_faceflux
	.type ni_faceflux,@function
ni_faceflux:
	pushq %rbp
	movq %rsp,%rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $640,%rsp

	movq %rdi,%r12                  /* n */
	movq %rsi,%r13                  /* q */
	movq %rdx,%r14                  /* shock */
	movq %rcx,%rbx                  /* hybrid */
	movq %r8,%r15                   /* flux */
	movsd %xmm0,LC_TINY(%rbp)
	movsd %xmm1,LC_SMALLDENS(%rbp)
	movsd %xmm2,LC_SMALLPRES(%rbp)
	movsd %xmm3,LC_CVISC(%rbp)

	/*
	 * Reconstructed states occupy 112 bytes per cell:
	 * seven right-face values followed by seven left-face values.
	 */
	leaq 2(%r12),%rax
	imulq $112,%rax,%rax
	addq $15,%rax
	andq $-16,%rax
	subq %rax,%rsp
	movq %rsp,LC_STATE(%rbp)

	leaq 112(%r13),%rax             /* cell -1 */
	movq %rax,LC_QC(%rbp)
	movq %rsp,LC_ST(%rbp)
	leaq 2(%r12),%rax
	movq %rax,LC_CELLN(%rbp)

/* Flattening followed by reconstruction of all seven variables. */
.Lcell_loop:
	movq LC_QC(%rbp),%r10

	movsd 88(%r10),%xmm0            /* p(c+1)-p(c-1) */
	subsd -24(%r10),%xmm0
	andpd .LC_ABS(%rip),%xmm0
	movapd %xmm0,%xmm15             /* d */

	movsd 144(%r10),%xmm1           /* outer pressure difference */
	subsd -80(%r10),%xmm1
	andpd .LC_ABS(%rip),%xmm1
	maxsd .LC_EPS99(%rip),%xmm1
	movapd %xmm15,%xmm2
	divsd %xmm1,%xmm2               /* b */

	movsd 40(%r10),%xmm3
	mulsd 32(%r10),%xmm3
	movapd %xmm15,%xmm4
	divsd %xmm3,%xmm4               /* z */

	movsd 64(%r10),%xmm5            /* u(c+1) */
	ucomisd 8(%r10),%xmm5
	jb .Lflatten_shock

	movsd .LC_ONE(%rip),%xmm0
	jmp .Lflatten_done

.Lflatten_shock:
	movsd .LC_P85(%rip),%xmm0
	subsd %xmm2,%xmm0
	divsd .LC_P1(%rip),%xmm0
	maxsd .LC_ZERO(%rip),%xmm0
	minsd .LC_ONE(%rip),%xmm0

	movsd .LC_P75(%rip),%xmm1
	subsd %xmm4,%xmm1
	divsd .LC_P5(%rip),%xmm1
	minsd .LC_ONE(%rip),%xmm1

	maxsd %xmm1,%xmm0
	minsd .LC_ONE(%rip),%xmm0

.Lflatten_done:
	movsd %xmm0,LC_COEF(%rbp)
	xorl %edx,%edx                  /* variable byte offset */

.Lvar_loop:
	movq LC_QC(%rbp),%r10
	movsd -112(%r10,%rdx,1),%xmm0   /* s0 */
	movsd -56(%r10,%rdx,1),%xmm1    /* s1 */
	movsd 0(%r10,%rdx,1),%xmm2      /* s2 */
	movsd 56(%r10,%rdx,1),%xmm3     /* s3 */
	movsd 112(%r10,%rdx,1),%xmm4    /* s4 */

	/* b1 */
	movapd %xmm0,%xmm5
	movapd %xmm1,%xmm6
	addsd %xmm6,%xmm6
	subsd %xmm6,%xmm5
	addsd %xmm2,%xmm5
	mulsd %xmm5,%xmm5

	movapd %xmm0,%xmm6
	movapd %xmm1,%xmm7
	mulsd .LC_FOUR(%rip),%xmm7
	subsd %xmm7,%xmm6
	movapd %xmm2,%xmm7
	addsd %xmm2,%xmm7
	addsd %xmm2,%xmm7
	addsd %xmm7,%xmm6
	mulsd %xmm6,%xmm6

	mulsd .LC_13_12(%rip),%xmm5
	mulsd .LC_QUARTER(%rip),%xmm6
	addsd %xmm6,%xmm5
	movapd %xmm5,%xmm8              /* b1 */

	/* b2 */
	movapd %xmm1,%xmm5
	movapd %xmm2,%xmm6
	addsd %xmm6,%xmm6
	subsd %xmm6,%xmm5
	addsd %xmm3,%xmm5
	mulsd %xmm5,%xmm5

	movapd %xmm1,%xmm6
	subsd %xmm3,%xmm6
	mulsd %xmm6,%xmm6

	mulsd .LC_13_12(%rip),%xmm5
	mulsd .LC_QUARTER(%rip),%xmm6
	addsd %xmm6,%xmm5
	movapd %xmm5,%xmm9              /* b2 */

	/* b3 */
	movapd %xmm2,%xmm5
	movapd %xmm3,%xmm6
	addsd %xmm6,%xmm6
	subsd %xmm6,%xmm5
	addsd %xmm4,%xmm5
	mulsd %xmm5,%xmm5

	movapd %xmm2,%xmm6
	addsd %xmm2,%xmm6
	addsd %xmm2,%xmm6
	movapd %xmm3,%xmm7
	mulsd .LC_FOUR(%rip),%xmm7
	subsd %xmm7,%xmm6
	addsd %xmm4,%xmm6
	mulsd %xmm6,%xmm6

	mulsd .LC_13_12(%rip),%xmm5
	mulsd .LC_QUARTER(%rip),%xmm6
	addsd %xmm6,%xmm5
	movapd %xmm5,%xmm10             /* b3 */

	movapd %xmm8,%xmm11
	subsd %xmm10,%xmm11
	andpd .LC_ABS(%rip),%xmm11      /* tau */

	movapd %xmm8,%xmm5
	addsd .LC_EPS36(%rip),%xmm5
	movapd %xmm11,%xmm12
	divsd %xmm5,%xmm12
	addsd .LC_ONE(%rip),%xmm12      /* c1 */

	movapd %xmm9,%xmm5
	addsd .LC_EPS36(%rip),%xmm5
	movapd %xmm11,%xmm13
	divsd %xmm5,%xmm13
	addsd .LC_ONE(%rip),%xmm13      /* c2 */

	movapd %xmm10,%xmm5
	addsd .LC_EPS36(%rip),%xmm5
	movapd %xmm11,%xmm14
	divsd %xmm5,%xmm14
	addsd .LC_ONE(%rip),%xmm14      /* c3 */

	/* Right-face candidate polynomials. */
	movapd %xmm0,%xmm5
	addsd %xmm0,%xmm5
	movapd %xmm1,%xmm6
	mulsd .LC_SEVEN(%rip),%xmm6
	subsd %xmm6,%xmm5
	movapd %xmm2,%xmm6
	mulsd .LC_ELEVEN(%rip),%xmm6
	addsd %xmm6,%xmm5
	divsd .LC_SIX(%rip),%xmm5

	movapd %xmm2,%xmm6
	mulsd .LC_FIVE(%rip),%xmm6
	movapd %xmm3,%xmm7
	addsd %xmm3,%xmm7
	addsd %xmm7,%xmm6
	subsd %xmm1,%xmm6
	divsd .LC_SIX(%rip),%xmm6

	movapd %xmm2,%xmm7
	addsd %xmm2,%xmm7
	movapd %xmm3,%xmm8
	mulsd .LC_FIVE(%rip),%xmm8
	addsd %xmm8,%xmm7
	subsd %xmm4,%xmm7
	divsd .LC_SIX(%rip),%xmm7

	movapd %xmm12,%xmm8
	mulsd .LC_P1(%rip),%xmm8
	movapd %xmm13,%xmm9
	mulsd .LC_P6(%rip),%xmm9
	movapd %xmm14,%xmm10
	mulsd .LC_P3(%rip),%xmm10

	movapd %xmm8,%xmm15
	addsd %xmm9,%xmm15
	addsd %xmm10,%xmm15
	mulsd %xmm8,%xmm5
	mulsd %xmm9,%xmm6
	mulsd %xmm10,%xmm7
	addsd %xmm6,%xmm5
	addsd %xmm7,%xmm5
	divsd %xmm15,%xmm5
	movsd %xmm5,LC_RIGHT(%rbp)

	/* Left-face candidate polynomials. */
	movapd %xmm1,%xmm5
	mulsd .LC_FIVE(%rip),%xmm5
	movapd %xmm2,%xmm6
	addsd %xmm2,%xmm6
	addsd %xmm6,%xmm5
	subsd %xmm0,%xmm5
	divsd .LC_SIX(%rip),%xmm5

	movapd %xmm1,%xmm6
	addsd %xmm1,%xmm6
	movapd %xmm2,%xmm7
	mulsd .LC_FIVE(%rip),%xmm7
	addsd %xmm7,%xmm6
	subsd %xmm3,%xmm6
	divsd .LC_SIX(%rip),%xmm6

	movapd %xmm2,%xmm7
	mulsd .LC_ELEVEN(%rip),%xmm7
	movapd %xmm3,%xmm8
	mulsd .LC_SEVEN(%rip),%xmm8
	subsd %xmm8,%xmm7
	movapd %xmm4,%xmm8
	addsd %xmm4,%xmm8
	addsd %xmm8,%xmm7
	divsd .LC_SIX(%rip),%xmm7

	movapd %xmm12,%xmm8
	mulsd .LC_P3(%rip),%xmm8
	movapd %xmm13,%xmm9
	mulsd .LC_P6(%rip),%xmm9
	movapd %xmm14,%xmm10
	mulsd .LC_P1(%rip),%xmm10

	movapd %xmm8,%xmm15
	addsd %xmm9,%xmm15
	addsd %xmm10,%xmm15
	mulsd %xmm8,%xmm5
	mulsd %xmm9,%xmm6
	mulsd %xmm10,%xmm7
	addsd %xmm6,%xmm5
	addsd %xmm7,%xmm5
	divsd %xmm15,%xmm5
	movsd %xmm5,LC_LEFT(%rbp)

	/* Flattening mix and monotonicity limiter. */
	movsd LC_RIGHT(%rbp),%xmm5
	mulsd LC_COEF(%rbp),%xmm5
	movsd .LC_ONE(%rip),%xmm0
	subsd LC_COEF(%rbp),%xmm0
	movapd %xmm2,%xmm6
	mulsd %xmm0,%xmm6
	addsd %xmm6,%xmm5

	movsd LC_LEFT(%rbp),%xmm6
	mulsd LC_COEF(%rbp),%xmm6
	movapd %xmm2,%xmm7
	mulsd %xmm0,%xmm7
	addsd %xmm7,%xmm6

	movapd %xmm5,%xmm7
	subsd %xmm2,%xmm7
	movapd %xmm2,%xmm8
	subsd %xmm6,%xmm8
	mulsd %xmm8,%xmm7
	xorpd %xmm8,%xmm8
	ucomisd %xmm8,%xmm7
	jbe .Lrecon_cut
	jmp .Lrecon_clamp_dispatch

.Lrecon_cut:
	movapd %xmm2,%xmm5
	movapd %xmm2,%xmm6

.Lrecon_clamp_dispatch:
	testq %rdx,%rdx
	jz .Lrecon_clamp_density
	cmpq $32,%rdx
	je .Lrecon_clamp_pressure
	jmp .Lrecon_store

.Lrecon_clamp_density:
	maxsd LC_SMALLDENS(%rbp),%xmm5
	maxsd LC_SMALLDENS(%rbp),%xmm6
	jmp .Lrecon_store

.Lrecon_clamp_pressure:
	maxsd LC_SMALLPRES(%rbp),%xmm5
	maxsd LC_SMALLPRES(%rbp),%xmm6

.Lrecon_store:
	movq LC_ST(%rbp),%r11
	movsd %xmm5,0(%r11,%rdx,1)
	movsd %xmm6,56(%r11,%rdx,1)
	addq $8,%rdx
	cmpq $56,%rdx
	jne .Lvar_loop

	addq $56,LC_QC(%rbp)
	addq $112,LC_ST(%rbp)
	decq LC_CELLN(%rbp)
	jnz .Lcell_loop

	/* Initialize face traversal. */
	movq LC_STATE(%rbp),%rax
	movq %rax,LC_RS(%rbp)
	leaq 168(%rax),%rdx
	movq %rdx,LC_LS(%rbp)
	movq %r15,LC_FLUX(%rbp)
	leaq 112(%r13),%rax
	movq %rax,LC_QA(%rbp)
	movq %r14,LC_SHCUR(%rbp)
	leaq 1(%r12),%rax
	movq %rax,LC_FACECNT(%rbp)

.Lface_loop:
	movq LC_RS(%rbp),%r10
	movq LC_LS(%rbp),%r11

	movsd 0(%r10),%xmm0
	movsd 0(%r11),%xmm1
	movsd 32(%r10),%xmm2
	movsd 32(%r11),%xmm3
	movapd %xmm0,%xmm4
	minsd %xmm1,%xmm4
	minsd %xmm2,%xmm4
	minsd %xmm3,%xmm4
	comisd LC_TINY(%rbp),%xmm4
	jb .Lface_zero

	/* Davis wave-speed estimates. */
	movsd 40(%r10),%xmm4
	mulsd 32(%r10),%xmm4
	divsd 0(%r10),%xmm4
	sqrtsd %xmm4,%xmm4
	movsd %xmm4,LC_AL(%rbp)

	movsd 40(%r11),%xmm4
	mulsd 32(%r11),%xmm4
	divsd 0(%r11),%xmm4
	sqrtsd %xmm4,%xmm4
	movsd %xmm4,LC_AR(%rbp)

	movsd 8(%r10),%xmm5             /* uL */
	movsd 8(%r11),%xmm6             /* uR */
	movapd %xmm5,%xmm7
	subsd LC_AL(%rbp),%xmm7
	movapd %xmm6,%xmm8
	subsd LC_AR(%rbp),%xmm8
	minsd %xmm8,%xmm7
	movsd %xmm7,LC_SL(%rbp)

	movapd %xmm5,%xmm7
	addsd LC_AL(%rbp),%xmm7
	movapd %xmm6,%xmm8
	addsd LC_AR(%rbp),%xmm8
	maxsd %xmm8,%xmm7
	movsd %xmm7,LC_SR(%rbp)

	/* Left conserved vector and physical flux. */
	movsd 0(%r10),%xmm0             /* rho */
	movsd 8(%r10),%xmm1             /* u */
	movsd 16(%r10),%xmm2            /* v */
	movsd 24(%r10),%xmm3            /* w */
	movsd 32(%r10),%xmm4            /* p */
	movsd 48(%r10),%xmm5            /* internal energy/volume */

	movsd %xmm0,LC_U_L(%rbp)
	movapd %xmm0,%xmm6
	mulsd %xmm1,%xmm6
	movsd %xmm6,LC_U_L+8(%rbp)
	movapd %xmm0,%xmm7
	mulsd %xmm2,%xmm7
	movsd %xmm7,LC_U_L+16(%rbp)
	movapd %xmm0,%xmm8
	mulsd %xmm3,%xmm8
	movsd %xmm8,LC_U_L+24(%rbp)

	movapd %xmm1,%xmm9
	mulsd %xmm1,%xmm9
	movapd %xmm2,%xmm10
	mulsd %xmm2,%xmm10
	addsd %xmm10,%xmm9
	movapd %xmm3,%xmm11
	mulsd %xmm3,%xmm11
	addsd %xmm11,%xmm9
	mulsd %xmm0,%xmm9
	mulsd .LC_HALF(%rip),%xmm9
	addsd %xmm5,%xmm9
	movsd %xmm9,LC_U_L+32(%rbp)

	movsd %xmm6,LC_F_L(%rbp)
	mulsd %xmm1,%xmm6
	addsd %xmm4,%xmm6
	movsd %xmm6,LC_F_L+8(%rbp)
	movapd %xmm7,%xmm12
	mulsd %xmm1,%xmm12
	movsd %xmm12,LC_F_L+16(%rbp)
	movapd %xmm8,%xmm12
	mulsd %xmm1,%xmm12
	movsd %xmm12,LC_F_L+24(%rbp)
	movapd %xmm9,%xmm12
	addsd %xmm4,%xmm12
	mulsd %xmm1,%xmm12
	movsd %xmm12,LC_F_L+32(%rbp)

	/* Right conserved vector and physical flux. */
	movq LC_LS(%rbp),%r11
	movsd 0(%r11),%xmm0
	movsd 8(%r11),%xmm1
	movsd 16(%r11),%xmm2
	movsd 24(%r11),%xmm3
	movsd 32(%r11),%xmm4
	movsd 48(%r11),%xmm5

	movsd %xmm0,LC_U_R(%rbp)
	movapd %xmm0,%xmm6
	mulsd %xmm1,%xmm6
	movsd %xmm6,LC_U_R+8(%rbp)
	movapd %xmm0,%xmm7
	mulsd %xmm2,%xmm7
	movsd %xmm7,LC_U_R+16(%rbp)
	movapd %xmm0,%xmm8
	mulsd %xmm3,%xmm8
	movsd %xmm8,LC_U_R+24(%rbp)

	movapd %xmm1,%xmm9
	mulsd %xmm1,%xmm9
	movapd %xmm2,%xmm10
	mulsd %xmm2,%xmm10
	addsd %xmm10,%xmm9
	movapd %xmm3,%xmm11
	mulsd %xmm3,%xmm11
	addsd %xmm11,%xmm9
	mulsd %xmm0,%xmm9
	mulsd .LC_HALF(%rip),%xmm9
	addsd %xmm5,%xmm9
	movsd %xmm9,LC_U_R+32(%rbp)

	movsd %xmm6,LC_F_R(%rbp)
	mulsd %xmm1,%xmm6
	addsd %xmm4,%xmm6
	movsd %xmm6,LC_F_R+8(%rbp)
	movapd %xmm7,%xmm12
	mulsd %xmm1,%xmm12
	movsd %xmm12,LC_F_R+16(%rbp)
	movapd %xmm8,%xmm12
	mulsd %xmm1,%xmm12
	movsd %xmm12,LC_F_R+24(%rbp)
	movapd %xmm9,%xmm12
	addsd %xmm4,%xmm12
	mulsd %xmm1,%xmm12
	movsd %xmm12,LC_F_R+32(%rbp)

	testq %rbx,%rbx
	jz .Lhllc_entry
	movq LC_SHCUR(%rbp),%rax
	cmpq $0,0(%rax)
	jne .Lhll
	cmpq $0,8(%rax)
	jne .Lhll
	jmp .Lhllc_entry

	/* Hybrid solver: HLL at flagged shocks. */
.Lhll:
	movsd LC_SL(%rbp),%xmm0
	xorpd %xmm1,%xmm1
	ucomisd %xmm1,%xmm0
	ja .Lface_left
	movsd LC_SR(%rbp),%xmm0
	ucomisd %xmm1,%xmm0
	jb .Lface_right

	movsd LC_SR(%rbp),%xmm0
	movsd LC_SL(%rbp),%xmm1
	movapd %xmm0,%xmm2
	mulsd %xmm1,%xmm2               /* SR*SL */
	movapd %xmm0,%xmm3
	subsd %xmm1,%xmm3               /* SR-SL */
	movq LC_FLUX(%rbp),%rdi
	xorl %edx,%edx

.Lhll_component:
	movapd %xmm0,%xmm4
	mulsd LC_F_L(%rbp,%rdx,1),%xmm4
	movapd %xmm1,%xmm5
	mulsd LC_F_R(%rbp,%rdx,1),%xmm5
	subsd %xmm5,%xmm4
	movsd LC_U_R(%rbp,%rdx,1),%xmm5
	subsd LC_U_L(%rbp,%rdx,1),%xmm5
	mulsd %xmm2,%xmm5
	addsd %xmm5,%xmm4
	divsd %xmm3,%xmm4
	movsd %xmm4,(%rdi,%rdx,1)
	addq $8,%rdx
	cmpq $40,%rdx
	jne .Lhll_component
	jmp .Lface_viscosity

	/* HLLC solver. */
.Lhllc_entry:
	movsd LC_SL(%rbp),%xmm0
	xorpd %xmm1,%xmm1
	ucomisd %xmm1,%xmm0
	jae .Lface_left
	movsd LC_SR(%rbp),%xmm0
	ucomisd %xmm1,%xmm0
	jb .Lface_right

	movq LC_RS(%rbp),%r10
	movq LC_LS(%rbp),%r11

	movsd 0(%r10),%xmm0             /* rhoL */
	movsd 8(%r10),%xmm2             /* uL */
	movsd LC_SL(%rbp),%xmm1
	subsd %xmm2,%xmm1
	mulsd %xmm0,%xmm1
	movsd %xmm1,LC_ML(%rbp)

	movsd 0(%r11),%xmm3             /* rhoR */
	movsd 8(%r11),%xmm5             /* uR */
	movsd LC_SR(%rbp),%xmm4
	subsd %xmm5,%xmm4
	mulsd %xmm3,%xmm4
	movsd %xmm4,LC_MR(%rbp)

	movapd %xmm4,%xmm6
	mulsd %xmm5,%xmm6               /* mR*uR */
	movapd %xmm1,%xmm7
	mulsd %xmm2,%xmm7               /* mL*uL */
	subsd %xmm7,%xmm6
	addsd 32(%r10),%xmm6
	subsd 32(%r11),%xmm6
	movapd %xmm4,%xmm8
	subsd %xmm1,%xmm8
	divsd %xmm8,%xmm6
	movsd %xmm6,LC_QS(%rbp)

	movapd %xmm1,%xmm7
	movapd %xmm6,%xmm8
	subsd %xmm2,%xmm8
	mulsd %xmm8,%xmm7
	addsd 32(%r10),%xmm7
	movsd %xmm7,LC_PS(%rbp)

	xorpd %xmm0,%xmm0
	movsd LC_QS(%rbp),%xmm1
	ucomisd %xmm0,%xmm1
	jae .Lstar_left_setup
	jmp .Lstar_right_setup

.Lstar_left_setup:
	movsd LC_SL(%rbp),%xmm0
	movsd %xmm0,LC_S(%rbp)
	movq LC_RS(%rbp),%rax
	movq %rax,LC_CHSTATE(%rbp)
	leaq LC_U_L(%rbp),%rax
	movq %rax,LC_CH_UP(%rbp)
	leaq LC_F_L(%rbp),%rax
	movq %rax,LC_CH_FP(%rbp)
	jmp .Lstar_common

.Lstar_right_setup:
	movsd LC_SR(%rbp),%xmm0
	movsd %xmm0,LC_S(%rbp)
	movq LC_LS(%rbp),%rax
	movq %rax,LC_CHSTATE(%rbp)
	leaq LC_U_R(%rbp),%rax
	movq %rax,LC_CH_UP(%rbp)
	leaq LC_F_R(%rbp),%rax
	movq %rax,LC_CH_FP(%rbp)

.Lstar_common:
	movq LC_CHSTATE(%rbp),%r10
	movsd LC_S(%rbp),%xmm0          /* S */
	movsd 8(%r10),%xmm1             /* u */
	movapd %xmm0,%xmm2
	subsd %xmm1,%xmm2               /* k=S-u */
	movsd LC_QS(%rbp),%xmm3
	movapd %xmm0,%xmm4
	subsd %xmm3,%xmm4               /* d=S-qs */

	movsd 0(%r10),%xmm5
	mulsd %xmm2,%xmm5
	divsd %xmm4,%xmm5               /* rho*k/d */
	movsd %xmm5,LC_STAR(%rbp)

	movapd %xmm5,%xmm6
	mulsd %xmm3,%xmm6
	movsd %xmm6,LC_STAR+8(%rbp)
	movapd %xmm5,%xmm6
	mulsd 16(%r10),%xmm6
	movsd %xmm6,LC_STAR+16(%rbp)
	movapd %xmm5,%xmm6
	mulsd 24(%r10),%xmm6
	movsd %xmm6,LC_STAR+24(%rbp)

	movq LC_CH_UP(%rbp),%rsi
	movsd 32(%rsi),%xmm6            /* conserved energy */
	mulsd %xmm2,%xmm6               /* E*k */
	movsd LC_PS(%rbp),%xmm7
	mulsd LC_QS(%rbp),%xmm7
	addsd %xmm7,%xmm6
	movsd 32(%r10),%xmm7
	mulsd %xmm1,%xmm7
	subsd %xmm7,%xmm6
	divsd %xmm4,%xmm6
	movsd %xmm6,LC_STAR+32(%rbp)

	movq LC_CH_FP(%rbp),%rsi
	movq LC_CH_UP(%rbp),%r9
	movq LC_FLUX(%rbp),%rdi
	movsd LC_S(%rbp),%xmm0
	xorl %edx,%edx

.Lstar_flux_component:
	movsd (%rsi,%rdx,1),%xmm1
	movsd LC_STAR(%rbp,%rdx,1),%xmm2
	subsd (%r9,%rdx,1),%xmm2
	mulsd %xmm0,%xmm2
	addsd %xmm2,%xmm1
	movsd %xmm1,(%rdi,%rdx,1)
	addq $8,%rdx
	cmpq $40,%rdx
	jne .Lstar_flux_component
	jmp .Lface_viscosity

.Lface_left:
	leaq LC_F_L(%rbp),%rsi
	jmp .Lcopy_physical_flux

.Lface_right:
	leaq LC_F_R(%rbp),%rsi

.Lcopy_physical_flux:
	movq LC_FLUX(%rbp),%rdi
	movsd 0(%rsi),%xmm0
	movsd %xmm0,0(%rdi)
	movsd 8(%rsi),%xmm0
	movsd %xmm0,8(%rdi)
	movsd 16(%rsi),%xmm0
	movsd %xmm0,16(%rdi)
	movsd 24(%rsi),%xmm0
	movsd %xmm0,24(%rdi)
	movsd 32(%rsi),%xmm0
	movsd %xmm0,32(%rdi)
	jmp .Lface_viscosity

.Lface_zero:
	movq LC_FLUX(%rbp),%rdi
	xorpd %xmm0,%xmm0
	movsd %xmm0,0(%rdi)
	movsd %xmm0,8(%rdi)
	movsd %xmm0,16(%rdi)
	movsd %xmm0,24(%rdi)
	movsd %xmm0,32(%rdi)

	/* Artificial viscosity, using the original cell states. */
.Lface_viscosity:
	movsd LC_CVISC(%rbp),%xmm0
	xorpd %xmm1,%xmm1
	ucomisd %xmm1,%xmm0
	je .Lface_advance

	movq LC_QA(%rbp),%r10
	leaq 56(%r10),%r11
	movsd 8(%r10),%xmm2
	subsd 8(%r11),%xmm2
	maxsd %xmm1,%xmm2
	mulsd %xmm0,%xmm2               /* nu */
	movq LC_FLUX(%rbp),%rdi

	/* Mass. */
	movsd 0(%r10),%xmm3
	subsd 0(%r11),%xmm3
	mulsd %xmm2,%xmm3
	addsd 0(%rdi),%xmm3
	movsd %xmm3,0(%rdi)

	/* X momentum. */
	movsd 0(%r10),%xmm3
	mulsd 8(%r10),%xmm3
	movsd 0(%r11),%xmm4
	mulsd 8(%r11),%xmm4
	subsd %xmm4,%xmm3
	mulsd %xmm2,%xmm3
	addsd 8(%rdi),%xmm3
	movsd %xmm3,8(%rdi)

	/* Y momentum. */
	movsd 0(%r10),%xmm3
	mulsd 16(%r10),%xmm3
	movsd 0(%r11),%xmm4
	mulsd 16(%r11),%xmm4
	subsd %xmm4,%xmm3
	mulsd %xmm2,%xmm3
	addsd 16(%rdi),%xmm3
	movsd %xmm3,16(%rdi)

	/* Z momentum. */
	movsd 0(%r10),%xmm3
	mulsd 24(%r10),%xmm3
	movsd 0(%r11),%xmm4
	mulsd 24(%r11),%xmm4
	subsd %xmm4,%xmm3
	mulsd %xmm2,%xmm3
	addsd 24(%rdi),%xmm3
	movsd %xmm3,24(%rdi)

	/* Conserved energy of A. */
	movsd 8(%r10),%xmm3
	mulsd %xmm3,%xmm3
	movsd 16(%r10),%xmm4
	mulsd %xmm4,%xmm4
	addsd %xmm4,%xmm3
	movsd 24(%r10),%xmm4
	mulsd %xmm4,%xmm4
	addsd %xmm4,%xmm3
	mulsd 0(%r10),%xmm3
	mulsd .LC_HALF(%rip),%xmm3
	addsd 48(%r10),%xmm3

	/* Conserved energy of B, then add nu*(EA-EB). */
	movsd 8(%r11),%xmm4
	mulsd %xmm4,%xmm4
	movsd 16(%r11),%xmm5
	mulsd %xmm5,%xmm5
	addsd %xmm5,%xmm4
	movsd 24(%r11),%xmm5
	mulsd %xmm5,%xmm5
	addsd %xmm5,%xmm4
	mulsd 0(%r11),%xmm4
	mulsd .LC_HALF(%rip),%xmm4
	addsd 48(%r11),%xmm4

	subsd %xmm4,%xmm3
	mulsd %xmm2,%xmm3
	addsd 32(%rdi),%xmm3
	movsd %xmm3,32(%rdi)

.Lface_advance:
	addq $112,LC_RS(%rbp)
	addq $112,LC_LS(%rbp)
	addq $40,LC_FLUX(%rbp)
	addq $56,LC_QA(%rbp)
	addq $8,LC_SHCUR(%rbp)
	decq LC_FACECNT(%rbp)
	jnz .Lface_loop

	leaq -40(%rbp),%rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size ni_faceflux,.-ni_faceflux

	.section .note.GNU-stack,"",@progbits
