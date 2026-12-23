```asm
	.equ	L_HYB,    -48
	.equ	L_TINY,   -56
	.equ	L_SDENS,  -64
	.equ	L_SPRES,  -72
	.equ	L_CVISC,  -80
	.equ	L_FFLAT,  -88
	.equ	L_DENOM,  -96
	.equ	L_HLL,    -104
	.equ	L_RL,     -112
	.equ	L_UL,     -120
	.equ	L_PL,     -128
	.equ	L_RR,     -136
	.equ	L_UR,     -144
	.equ	L_PR,     -152
	.equ	L_SL,     -160
	.equ	L_SR,     -168
	.equ	L_QS,     -176
	.equ	L_PS,     -184
	.equ	L_S,      -192
	.equ	L_N,      -200
	.equ	L_D,      -208
	.equ	L_PX,     -216
	.equ	L_UX,     -224
	.equ	L_FOUT,   -232
	.equ	L_AVISC,  -240
	.equ	L_EA,     -248
	.equ	L_EB,     -256
	.equ	L_NL,     -264
	.equ	L_NR,     -272
	.equ	L_DL,     -280
	.equ	L_DR,     -288

	.equ	A_PREVP,  -384
	.equ	A_QM,     -448
	.equ	A_QP,     -512
	.equ	A_UL,     -576
	.equ	A_UR,     -640
	.equ	A_FL,     -704
	.equ	A_FR,     -768
	.equ	A_US,     -832

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$1024, %rsp

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* q */
	movq	%rdx, %r14		/* shock */
	movq	%r8,  %r15		/* flux */
	movq	%rcx, L_HYB(%rbp)
	movsd	%xmm0, L_TINY(%rbp)
	movsd	%xmm1, L_SDENS(%rbp)
	movsd	%xmm2, L_SPRES(%rbp)
	movsd	%xmm3, L_CVISC(%rbp)

	/* The rounded value of 0.85 - 0.75. */
	movsd	.LC_085(%rip), %xmm4
	subsd	.LC_075(%rip), %xmm4
	movsd	%xmm4, L_DENOM(%rbp)

	movq	$-1, %rbx		/* c */

.Lcell_loop:
	/* flattening(q, c) */
	movsd	.LC_ONE(%rip), %xmm0	/* m = 1 */
	leaq	3(%rbx), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %r8	/* Q(c-1,0), then ii advances */
	movl	$3, %r9d

.Lflat_loop:
	/* dp and dp2 */
	movsd	88(%r8), %xmm1
	subsd	-24(%r8), %xmm1
	movsd	144(%r8), %xmm2
	subsd	-80(%r8), %xmm2

	movsd	%xmm1, %xmm3
	andpd	.LC_ABS(%rip), %xmm3	/* ad */
	movsd	%xmm2, %xmm4
	andpd	.LC_ABS(%rip), %xmm4	/* ad2 */

	ucomisd	.LC_EPS99(%rip), %xmm4
	ja	.Lflat_beta_ready
	movsd	.LC_EPS99(%rip), %xmm4
.Lflat_beta_ready:
	movsd	%xmm3, %xmm5
	divsd	%xmm4, %xmm5		/* beta */

	movsd	40(%r8), %xmm6
	mulsd	32(%r8), %xmm6
	movsd	%xmm3, %xmm7
	divsd	%xmm6, %xmm7		/* z */

	movsd	.LC_085(%rip), %xmm6
	subsd	%xmm5, %xmm6
	divsd	L_DENOM(%rbp), %xmm6	/* f */

	ucomisd	.LC_ONE(%rip), %xmm6
	jb	.Lflat_f_cap_done
	movsd	.LC_ONE(%rip), %xmm6
.Lflat_f_cap_done:
	xorpd	%xmm5, %xmm5
	ucomisd	%xmm5, %xmm6
	ja	.Lflat_f_floor_done
	xorpd	%xmm6, %xmm6
.Lflat_f_floor_done:

	/* Compression test using x-velocity. */
	movsd	64(%r8), %xmm1
	ucomisd	-48(%r8), %xmm1
	jb	.Lflat_compression
	movsd	.LC_ONE(%rip), %xmm6
	jmp	.Lflat_have_f

.Lflat_compression:
	movsd	.LC_075(%rip), %xmm1
	subsd	%xmm7, %xmm1
	addsd	%xmm1, %xmm1		/* (0.75-z)/0.5 */
	ucomisd	.LC_ONE(%rip), %xmm1
	jb	.Lflat_fz_cap_done
	movsd	.LC_ONE(%rip), %xmm1
.Lflat_fz_cap_done:
	/* f = f > fz ? f : fz */
	ucomisd	%xmm1, %xmm6
	ja	.Lflat_have_f
	movsd	%xmm1, %xmm6

.Lflat_have_f:
	/* m = m < f ? m : f */
	ucomisd	%xmm6, %xmm0
	jb	.Lflat_m_done
	movsd	%xmm6, %xmm0
.Lflat_m_done:
	addq	$56, %r8
	decl	%r9d
	jnz	.Lflat_loop

	movsd	%xmm0, L_FFLAT(%rbp)

	/* Base address of Q(c,0). */
	leaq	4(%rbx), %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %r8
	xorl	%r9d, %r9d		/* v */

.Lrecon_v:
	leaq	(%r8,%r9,8), %r10
	movsd	-112(%r10), %xmm0	/* s0 */
	movsd	-56(%r10), %xmm1	/* s1 */
	movsd	0(%r10), %xmm2		/* s2 */
	movsd	56(%r10), %xmm3		/* s3 */
	movsd	112(%r10), %xmm4	/* s4 */

	/* b1 */
	movsd	%xmm0, %xmm5
	movsd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5		/* t */

	movsd	%xmm0, %xmm6
	movsd	%xmm1, %xmm7
	mulsd	.LC_FOUR(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.LC_THREE(%rip), %xmm7
	addsd	%xmm7, %xmm6		/* u */

	movsd	%xmm5, %xmm8
	mulsd	%xmm5, %xmm8
	mulsd	.LC_K1312(%rip), %xmm8
	movsd	%xmm6, %xmm7
	mulsd	%xmm6, %xmm7
	mulsd	.LC_QUARTER(%rip), %xmm7
	addsd	%xmm7, %xmm8

	/* b2 */
	movsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5		/* t */

	movsd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6		/* u */

	movsd	%xmm5, %xmm9
	mulsd	%xmm5, %xmm9
	mulsd	.LC_K1312(%rip), %xmm9
	movsd	%xmm6, %xmm7
	mulsd	%xmm6, %xmm7
	mulsd	.LC_QUARTER(%rip), %xmm7
	addsd	%xmm7, %xmm9

	/* b3 */
	movsd	%xmm2, %xmm5
	movsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5		/* t */

	movsd	%xmm2, %xmm6
	mulsd	.LC_THREE(%rip), %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.LC_FOUR(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6		/* u */

	movsd	%xmm5, %xmm10
	mulsd	%xmm5, %xmm10
	mulsd	.LC_K1312(%rip), %xmm10
	movsd	%xmm6, %xmm7
	mulsd	%xmm6, %xmm7
	mulsd	.LC_QUARTER(%rip), %xmm7
	addsd	%xmm7, %xmm10

	/* tau = abs(b1-b3) */
	movsd	%xmm8, %xmm11
	subsd	%xmm10, %xmm11
	andpd	.LC_ABS(%rip), %xmm11

	/* Mapped smoothness indicators. */
	movsd	%xmm8, %xmm12
	addsd	.LC_EPS36(%rip), %xmm12
	movsd	%xmm11, %xmm13
	divsd	%xmm12, %xmm13
	addsd	.LC_ONE(%rip), %xmm13
	movsd	%xmm13, %xmm8

	movsd	%xmm9, %xmm12
	addsd	.LC_EPS36(%rip), %xmm12
	movsd	%xmm11, %xmm13
	divsd	%xmm12, %xmm13
	addsd	.LC_ONE(%rip), %xmm13
	movsd	%xmm13, %xmm9

	movsd	%xmm10, %xmm12
	addsd	.LC_EPS36(%rip), %xmm12
	movsd	%xmm11, %xmm13
	divsd	%xmm12, %xmm13
	addsd	.LC_ONE(%rip), %xmm13
	movsd	%xmm13, %xmm10

	/* up weights: 0.1, 0.6, 0.3 */
	movsd	%xmm8, %xmm12
	mulsd	.LC_W01(%rip), %xmm12
	movsd	%xmm9, %xmm13
	mulsd	.LC_W06(%rip), %xmm13
	movsd	%xmm10, %xmm14
	mulsd	.LC_W03(%rip), %xmm14

	movsd	%xmm12, %xmm15
	addsd	%xmm13, %xmm15
	addsd	%xmm14, %xmm15
	movsd	.LC_ONE(%rip), %xmm11
	divsd	%xmm15, %xmm11		/* inv */

	/* First up candidate. */
	movsd	%xmm11, %xmm6
	mulsd	%xmm12, %xmm6
	movsd	.LC_C26(%rip), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	.LC_CM76(%rip), %xmm7
	mulsd	%xmm1, %xmm7
	addsd	%xmm7, %xmm5
	movsd	.LC_C116(%rip), %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm5
	mulsd	%xmm5, %xmm6

	/* Second up candidate. */
	movsd	%xmm11, %xmm5
	mulsd	%xmm13, %xmm5
	movsd	.LC_CM16(%rip), %xmm7
	mulsd	%xmm1, %xmm7
	movsd	.LC_C56(%rip), %xmm15
	mulsd	%xmm2, %xmm15
	addsd	%xmm15, %xmm7
	movsd	.LC_C26(%rip), %xmm15
	mulsd	%xmm3, %xmm15
	addsd	%xmm15, %xmm7
	mulsd	%xmm7, %xmm5
	addsd	%xmm5, %xmm6

	/* Third up candidate. */
	movsd	%xmm11, %xmm5
	mulsd	%xmm14, %xmm5
	movsd	.LC_C26(%rip), %xmm7
	mulsd	%xmm2, %xmm7
	movsd	.LC_C56(%rip), %xmm15
	mulsd	%xmm3, %xmm15
	addsd	%xmm15, %xmm7
	movsd	.LC_CM16(%rip), %xmm15
	mulsd	%xmm4, %xmm15
	addsd	%xmm15, %xmm7
	mulsd	%xmm7, %xmm5
	addsd	%xmm5, %xmm6

	/* Flatten and save up. */
	mulsd	L_FFLAT(%rbp), %xmm6
	movsd	.LC_ONE(%rip), %xmm5
	subsd	L_FFLAT(%rbp), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm6
	movsd	%xmm6, A_QP(%rbp,%r9,8)

	/* um weights: 0.3, 0.6, 0.1 */
	movsd	%xmm8, %xmm12
	mulsd	.LC_W03(%rip), %xmm12
	movsd	%xmm9, %xmm13
	mulsd	.LC_W06(%rip), %xmm13
	movsd	%xmm10, %xmm14
	mulsd	.LC_W01(%rip), %xmm14

	movsd	%xmm12, %xmm15
	addsd	%xmm13, %xmm15
	addsd	%xmm14, %xmm15
	movsd	.LC_ONE(%rip), %xmm11
	divsd	%xmm15, %xmm11

	/* First um candidate. */
	movsd	%xmm11, %xmm6
	mulsd	%xmm12, %xmm6
	movsd	.LC_CM16(%rip), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	.LC_C56(%rip), %xmm7
	mulsd	%xmm1, %xmm7
	addsd	%xmm7, %xmm5
	movsd	.LC_C26(%rip), %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm5
	mulsd	%xmm5, %xmm6

	/* Second um candidate. */
	movsd	%xmm11, %xmm5
	mulsd	%xmm13, %xmm5
	movsd	.LC_C26(%rip), %xmm7
	mulsd	%xmm1, %xmm7
	movsd	.LC_C56(%rip), %xmm15
	mulsd	%xmm2, %xmm15
	addsd	%xmm15, %xmm7
	movsd	.LC_CM16(%rip), %xmm15
	mulsd	%xmm3, %xmm15
	addsd	%xmm15, %xmm7
	mulsd	%xmm7, %xmm5
	addsd	%xmm5, %xmm6

	/* Third um candidate. */
	movsd	%xmm11, %xmm5
	mulsd	%xmm14, %xmm5
	movsd	.LC_C116(%rip), %xmm7
	mulsd	%xmm2, %xmm7
	movsd	.LC_CM76(%rip), %xmm15
	mulsd	%xmm3, %xmm15
	addsd	%xmm15, %xmm7
	movsd	.LC_C26(%rip), %xmm15
	mulsd	%xmm4, %xmm15
	addsd	%xmm15, %xmm7
	mulsd	%xmm7, %xmm5
	addsd	%xmm5, %xmm6

	/* Flatten and save um. */
	mulsd	L_FFLAT(%rbp), %xmm6
	movsd	.LC_ONE(%rip), %xmm5
	subsd	L_FFLAT(%rbp), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm6
	movsd	%xmm6, A_QM(%rbp,%r9,8)

	/* Monotonicity limiter. */
	movsd	A_QP(%rbp,%r9,8), %xmm5
	subsd	%xmm2, %xmm5
	movsd	%xmm2, %xmm6
	subsd	A_QM(%rbp,%r9,8), %xmm6
	mulsd	%xmm6, %xmm5
	xorpd	%xmm6, %xmm6
	ucomisd	%xmm6, %xmm5
	jp	.Lrecon_limiter_done
	ja	.Lrecon_limiter_done
	movsd	%xmm2, A_QP(%rbp,%r9,8)
	movsd	%xmm2, A_QM(%rbp,%r9,8)
.Lrecon_limiter_done:
	incq	%r9
	cmpq	$7, %r9
	jl	.Lrecon_v

	/* Density and pressure floors. */
	movsd	A_QP(%rbp), %xmm0
	ucomisd	L_SDENS(%rbp), %xmm0
	jae	.Lqp_d_ok
	movsd	L_SDENS(%rbp), %xmm1
	movsd	%xmm1, A_QP(%rbp)
.Lqp_d_ok:
	movsd	A_QP+32(%rbp), %xmm0
	ucomisd	L_SPRES(%rbp), %xmm0
	jae	.Lqp_p_ok
	movsd	L_SPRES(%rbp), %xmm1
	movsd	%xmm1, A_QP+32(%rbp)
.Lqp_p_ok:
	movsd	A_QM(%rbp), %xmm0
	ucomisd	L_SDENS(%rbp), %xmm0
	jae	.Lqm_d_ok
	movsd	L_SDENS(%rbp), %xmm1
	movsd	%xmm1, A_QM(%rbp)
.Lqm_d_ok:
	movsd	A_QM+32(%rbp), %xmm0
	ucomisd	L_SPRES(%rbp), %xmm0
	jae	.Lqm_p_ok
	movsd	L_SPRES(%rbp), %xmm1
	movsd	%xmm1, A_QM+32(%rbp)
.Lqm_p_ok:

	testq	%rbx, %rbx
	js	.Lcopy_prevp

	/* F = flux + 5*c. */
	leaq	(%rbx,%rbx,4), %rax
	leaq	(%r15,%rax,8), %rax
	movq	%rax, L_FOUT(%rbp)

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	movq	$0, L_HLL(%rbp)
	cmpq	$0, L_HYB(%rbp)
	je	.Lhll_ready
	movq	(%r14,%rbx,8), %rax
	orq	8(%r14,%rbx,8), %rax
	testq	%rax, %rax
	je	.Lhll_ready
	movq	$1, L_HLL(%rbp)
.Lhll_ready:

	/* Load primitive Riemann inputs. */
	movsd	A_PREVP(%rbp), %xmm0
	movsd	%xmm0, L_RL(%rbp)
	movsd	A_PREVP+8(%rbp), %xmm0
	movsd	%xmm0, L_UL(%rbp)
	movsd	A_PREVP+32(%rbp), %xmm0
	movsd	%xmm0, L_PL(%rbp)
	movsd	A_QM(%rbp), %xmm0
	movsd	%xmm0, L_RR(%rbp)
	movsd	A_QM+8(%rbp), %xmm0
	movsd	%xmm0, L_UR(%rbp)
	movsd	A_QM+32(%rbp), %xmm0
	movsd	%xmm0, L_PR(%rbp)

	/* Very small positive density/pressure test. */
	xorpd	%xmm15, %xmm15

	movsd	L_RL(%rbp), %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Ltiny_check_rr
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lriemann_zero
.Ltiny_check_rr:
	movsd	L_RR(%rbp), %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Ltiny_check_pl
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lriemann_zero
.Ltiny_check_pl:
	movsd	L_PL(%rbp), %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Ltiny_check_pr
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lriemann_zero
.Ltiny_check_pr:
	movsd	L_PR(%rbp), %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Lriemann_compute
	ucomisd	L_TINY(%rbp), %xmm0
	jb	.Lriemann_zero

.Lriemann_compute:
	/* Sound speeds. */
	movsd	A_PREVP+40(%rbp), %xmm0
	mulsd	L_PL(%rbp), %xmm0
	divsd	L_RL(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0		/* cL */
	movsd	A_QM+40(%rbp), %xmm1
	mulsd	L_PR(%rbp), %xmm1
	divsd	L_RR(%rbp), %xmm1
	sqrtsd	%xmm1, %xmm1		/* cR */

	/* SL = min(uL-cL,uR-cR). */
	movsd	L_UL(%rbp), %xmm3
	subsd	%xmm0, %xmm3
	movsd	L_UR(%rbp), %xmm4
	subsd	%xmm1, %xmm4
	ucomisd	%xmm4, %xmm3
	jb	.Lsl_ready
	movsd	%xmm4, %xmm3
.Lsl_ready:
	movsd	%xmm3, L_SL(%rbp)

	/* SR = max(uL+cL,uR+cR). */
	movsd	L_UL(%rbp), %xmm3
	addsd	%xmm0, %xmm3
	movsd	L_UR(%rbp), %xmm4
	addsd	%xmm1, %xmm4
	ucomisd	%xmm4, %xmm3
	ja	.Lsr_ready
	movsd	%xmm4, %xmm3
.Lsr_ready:
	movsd	%xmm3, L_SR(%rbp)

	/* Conserved left state. */
	movsd	L_RL(%rbp), %xmm0
	movsd	%xmm0, A_UL(%rbp)
	mulsd	A_PREVP+8(%rbp), %xmm0
	movsd	%xmm0, A_UL+8(%rbp)
	movsd	L_RL(%rbp), %xmm0
	mulsd	A_PREVP+16(%rbp), %xmm0
	movsd	%xmm0, A_UL+16(%rbp)
	movsd	L_RL(%rbp), %xmm0
	mulsd	A_PREVP+24(%rbp), %xmm0
	movsd	%xmm0, A_UL+24(%rbp)

	movsd	A_PREVP+8(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	A_PREVP+16(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	A_PREVP+24(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0		/* u2L */
	movsd	.LC_HALF(%rip), %xmm1
	mulsd	L_RL(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	A_PREVP+48(%rbp), %xmm1
	movsd	%xmm1, A_UL+32(%rbp)

	/* Conserved right state. */
	movsd	L_RR(%rbp), %xmm0
	movsd	%xmm0, A_UR(%rbp)
	mulsd	A_QM+8(%rbp), %xmm0
	movsd	%xmm0, A_UR+8(%rbp)
	movsd	L_RR(%rbp), %xmm0
	mulsd	A_QM+16(%rbp), %xmm0
	movsd	%xmm0, A_UR+16(%rbp)
	movsd	L_RR(%rbp), %xmm0
	mulsd	A_QM+24(%rbp), %xmm0
	movsd	%xmm0, A_UR+24(%rbp)

	movsd	A_QM+8(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	A_QM+16(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	A_QM+24(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0		/* u2R */
	movsd	.LC_HALF(%rip), %xmm1
	mulsd	L_RR(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	A_QM+48(%rbp), %xmm1
	movsd	%xmm1, A_UR+32(%rbp)

	/* Physical left flux. */
	movsd	L_RL(%rbp), %xmm0
	mulsd	L_UL(%rbp), %xmm0
	movsd	%xmm0, A_FL(%rbp)
	mulsd	L_UL(%rbp), %xmm0
	addsd	L_PL(%rbp), %xmm0
	movsd	%xmm0, A_FL+8(%rbp)
	movsd	A_FL(%rbp), %xmm0
	mulsd	A_PREVP+16(%rbp), %xmm0
	movsd	%xmm0, A_FL+16(%rbp)
	movsd	A_FL(%rbp), %xmm0
	mulsd	A_PREVP+24(%rbp), %xmm0
	movsd	%xmm0, A_FL+24(%rbp)
	movsd	A_UL+32(%rbp), %xmm0
	addsd	L_PL(%rbp), %xmm0
	mulsd	L_UL(%rbp), %xmm0
	movsd	%xmm0, A_FL+32(%rbp)

	/* Physical right flux. */
	movsd	L_RR(%rbp), %xmm0
	mulsd	L_UR(%rbp), %xmm0
	movsd	%xmm0, A_FR(%rbp)
	mulsd	L_UR(%rbp), %xmm0
	addsd	L_PR(%rbp), %xmm0
	movsd	%xmm0, A_FR+8(%rbp)
	movsd	A_FR(%rbp), %xmm0
	mulsd	A_QM+16(%rbp), %xmm0
	movsd	%xmm0, A_FR+16(%rbp)
	movsd	A_FR(%rbp), %xmm0
	mulsd	A_QM+24(%rbp), %xmm0
	movsd	%xmm0, A_FR+24(%rbp)
	movsd	A_UR+32(%rbp), %xmm0
	addsd	L_PR(%rbp), %xmm0
	mulsd	L_UR(%rbp), %xmm0
	movsd	%xmm0, A_FR+32(%rbp)

	cmpq	$0, L_HLL(%rbp)
	je	.Lhllc_start

	/* HLL solver. */
	movsd	L_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_FL
	movsd	L_SR(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_FR

	xorl	%r9d, %r9d
	movq	L_FOUT(%rbp), %rdx
.Lhll_loop:
	movsd	A_FL(%rbp,%r9,8), %xmm0
	mulsd	L_SR(%rbp), %xmm0
	movsd	A_FR(%rbp,%r9,8), %xmm1
	mulsd	L_SL(%rbp), %xmm1
	subsd	%xmm1, %xmm0

	movsd	A_UR(%rbp,%r9,8), %xmm1
	subsd	A_UL(%rbp,%r9,8), %xmm1
	movsd	L_SR(%rbp), %xmm2
	mulsd	L_SL(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	movsd	L_SR(%rbp), %xmm1
	subsd	L_SL(%rbp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdx,%r9,8)
	incq	%r9
	cmpq	$5, %r9
	jl	.Lhll_loop
	jmp	.Lviscosity

.Lhllc_start:
	/* HLLC supersonic left case. */
	movsd	L_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_FL

	/* Star-region contact speed. */
	movsd	L_SR(%rbp), %xmm0
	subsd	L_UR(%rbp), %xmm0
	movsd	%xmm0, L_NR(%rbp)
	movsd	L_SL(%rbp), %xmm1
	subsd	L_UL(%rbp), %xmm1
	movsd	%xmm1, L_NL(%rbp)

	movsd	L_RR(%rbp), %xmm2
	mulsd	L_UR(%rbp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	L_RL(%rbp), %xmm3
	mulsd	L_UL(%rbp), %xmm3
	mulsd	%xmm1, %xmm3
	subsd	%xmm3,
