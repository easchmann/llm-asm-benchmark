/* spark_faceflux.S
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * SysV x86-64: n=rdi, q=rsi, shock=rdx, hybrid=rcx,
 *              tiny=xmm0, smalldens=xmm1, smallpres=xmm2, cvisc=xmm3, flux=r8 (stack? no, 9th arg -> integer? )
 *
 * Args: integer args: n(rdi), q(rsi), shock(rdx), hybrid(rcx)
 * double args: tiny(xmm0), smalldens(xmm1), smallpres(xmm2), cvisc(xmm3)
 * flux is the 9th argument overall but 5th pointer/integer -> passed in r8? Let's recount:
 * Signature order: n, q, shock, hybrid, tiny, smalldens, smallpres, cvisc, flux
 * Integer/pointer args in order: n, q, shock, hybrid, flux -> rdi, rsi, rdx, rcx, r8
 * double args in order: tiny, smalldens, smallpres, cvisc -> xmm0, xmm1, xmm2, xmm3
 */

	.text
	.globl spark_faceflux
	.type spark_faceflux,@function

/* Stack layout (relative to rbp after prologue), all locals here.
 * We store scalar doubles and longs as needed, using named offsets.
 */

/* Local variable offsets (from rbp, negative) */
.set LOC_n,        -8      /* long n */
.set LOC_q,        -16     /* q ptr */
.set LOC_shock,     -24    /* shock ptr */
.set LOC_hybrid,    -32    /* long hybrid */
.set LOC_tiny,      -40    /* double */
.set LOC_smalldens, -48
.set LOC_smallpres, -56
.set LOC_cvisc,     -64
.set LOC_flux,      -72    /* flux ptr */

.set LOC_f,         -80    /* loop index f (long) */
.set LOC_C,         -88    /* cell index C for flattening/recon (long) */

/* temp doubles for computations */
.set LOC_t0, -96
.set LOC_t1, -104
.set LOC_t2, -112
.set LOC_t3, -120
.set LOC_t4, -128
.set LOC_t5, -136
.set LOC_t6, -144
.set LOC_t7, -152
.set LOC_t8, -160
.set LOC_t9, -168
.set LOC_t10, -176
.set LOC_t11, -184
.set LOC_t12, -192
.set LOC_t13, -200
.set LOC_t14, -208
.set LOC_t15, -216

/* fhat array: we need fhat_{C-1}, fhat_C, fhat_{C+1} for a given C to compute f_C.
 * We'll compute fhat for j on demand via a helper that reads q.
 * To avoid recompute duplication issues, just recompute fhat(j) each time it's needed (cost acceptable).
 */

/* storage for VL and VR (7 components not needed; we need rho,u,v,w,p,gamma,eps for each side = 7 doubles) */
.set LOC_VL, -400   /* 7 doubles -> -400..-344 */
.set LOC_VR, -344   /* 7 doubles -> -344..-288 */
/* reserve region -400 to -288 (112 bytes) used above; let's just push total frame big enough */

.set LOC_Qplus, -600   /* 7 doubles for Q+_A */
.set LOC_Qminus, -544  /* not used separately; we compute per side C each time */

/* We'll also need buffers for Qplus/Qminus of a given C (7 doubles each) reused for both cell f-1 (as A, need Q+) and cell f (as B, need Q-) */

.set FRAME_SIZE, 1024

	.text
spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	sub	$FRAME_SIZE, %rsp
	/* align stack: FRAME_SIZE chosen multiple of 16 already (1024) */

	/* save integer args */
	mov	%rdi, LOC_n(%rbp)
	mov	%rsi, LOC_q(%rbp)
	mov	%rdx, LOC_shock(%rbp)
	mov	%rcx, LOC_hybrid(%rbp)
	mov	%r8,  LOC_flux(%rbp)

	/* save double args */
	movsd	%xmm0, LOC_tiny(%rbp)
	movsd	%xmm1, LOC_smalldens(%rbp)
	movsd	%xmm2, LOC_smallpres(%rbp)
	movsd	%xmm3, LOC_cvisc(%rbp)

	/* loop over faces f = 0..n */
	mov	$0, %rax
	mov	%rax, LOC_f(%rbp)

.Lface_loop:
	mov	LOC_f(%rbp), %rax
	cmp	LOC_n(%rbp), %rax
	jg	.Lface_done

	/* Compute Q+ for cell A = f-1, store into LOC_Qplus (7 doubles) */
	mov	LOC_f(%rbp), %rax
	dec	%rax
	mov	%rax, LOC_C(%rbp)
	call	.Lcompute_qplus_for_C   /* uses LOC_C, writes LOC_Qplus */

	/* Compute Q- for cell B = f, store into VR temp (reuse LOC_VR region: use LOC_Qplus+... no)
	   We'll store Qminus into a separate buffer at LOC_VR (7 doubles) via compute_qminus */
	mov	LOC_f(%rbp), %rax
	mov	%rax, LOC_C(%rbp)
	call	.Lcompute_qminus_for_C  /* writes result into LOC_VR (reused as Qminus buffer) */

	/* Now VL = Qplus (LOC_Qplus), VR = Qminus (LOC_VR) */
	/* clamp density and pressure */
	movsd	LOC_Qplus(%rbp), %xmm0      /* rho_L */
	movsd	LOC_smalldens(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_Qplus(%rbp)

	movsd	LOC_Qplus+32(%rbp), %xmm0   /* p_L is index 4 -> offset 32 */
	movsd	LOC_smallpres(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_Qplus+32(%rbp)

	movsd	LOC_VR(%rbp), %xmm0         /* rho_R */
	movsd	LOC_smalldens(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_VR(%rbp)

	movsd	LOC_VR+32(%rbp), %xmm0      /* p_R */
	movsd	LOC_smallpres(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_VR+32(%rbp)

	/* determine H: shock[A+1] != 0 or shock[B+1] != 0 ; A = f-1, B=f ; shock index i+1 */
	mov	LOC_shock(%rbp), %rbx
	mov	LOC_f(%rbp), %rax      /* f = B index; A = f-1 */
	/* shock index for A: (f-1)+1 = f ; for B: f+1 */
	mov	(%rbx,%rax,8), %rcx    /* shock[f] = shock for A */
	lea	1(%rax), %rdx
	mov	(%rbx,%rdx,8), %rdx    /* shock[f+1] = shock for B */
	or	%rcx, %rdx
	mov	%rdx, LOC_t15(%rbp)    /* reuse t15 as H flag storage (nonzero means H true) - note t15 is double slot but store int bits is fine as scratch int storage we don't reinterpret as double */

	/* --- Riemann solver --- */
	/* load VL, VR components */
	movsd	LOC_Qplus(%rbp), %xmm0      /* rho_L */
	movsd	LOC_Qplus+8(%rbp), %xmm1    /* u_L */
	movsd	LOC_Qplus+16(%rbp), %xmm2   /* v_L */
	movsd	LOC_Qplus+24(%rbp), %xmm3   /* w_L */
	movsd	LOC_Qplus+32(%rbp), %xmm4   /* p_L */
	movsd	LOC_Qplus+40(%rbp), %xmm5   /* gamma_L */
	movsd	LOC_Qplus+48(%rbp), %xmm6   /* eps_L */

	movsd	LOC_VR(%rbp), %xmm7         /* rho_R */
	/* we need more regs than available; spill to stack scratch area instead */
	movsd	%xmm0, LOC_t0(%rbp)   /* rho_L */
	movsd	%xmm1, LOC_t1(%rbp)   /* u_L */
	movsd	%xmm2, LOC_t2(%rbp)   /* v_L */
	movsd	%xmm3, LOC_t3(%rbp)   /* w_L */
	movsd	%xmm4, LOC_t4(%rbp)   /* p_L */
	movsd	%xmm5, LOC_t5(%rbp)   /* gamma_L */
	movsd	%xmm6, LOC_t6(%rbp)   /* eps_L */
	movsd	%xmm7, LOC_t7(%rbp)   /* rho_R */

	movsd	LOC_VR+8(%rbp), %xmm0   /* u_R */
	movsd	LOC_VR+16(%rbp), %xmm1  /* v_R */
	movsd	LOC_VR+24(%rbp), %xmm2  /* w_R */
	movsd	LOC_VR+32(%rbp), %xmm3  /* p_R */
	movsd	LOC_VR+40(%rbp), %xmm4  /* gamma_R */
	movsd	LOC_VR+48(%rbp), %xmm5  /* eps_R */
	movsd	%xmm0, LOC_t8(%rbp)
	movsd	%xmm1, LOC_t9(%rbp)
	movsd	%xmm2, LOC_t10(%rbp)
	movsd	%xmm3, LOC_t11(%rbp)
	movsd	%xmm4, LOC_t12(%rbp)
	movsd	%xmm5, LOC_t13(%rbp)

	/* check tiny condition: for L: 0<rho_L<tau or 0<p_L<tau ; same for R -> zero flux */
	movsd	LOC_tiny(%rbp), %xmm0  /* tau */
	xorpd	%xmm1, %xmm1           /* 0.0 */
	mov	$0, %r9d  /* zero flag accumulator */

	/* test rho_L */
	movsd	LOC_t0(%rbp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	1f
	ucomisd	%xmm0, %xmm2
	jae	1f
	mov	$1, %r9d
1:
	/* test p_L */
	movsd	LOC_t4(%rbp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	2f
	ucomisd	%xmm0, %xmm2
	jae	2f
	mov	$1, %r9d
2:
	/* test rho_R */
	movsd	LOC_t7(%rbp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	3f
	ucomisd	%xmm0, %xmm2
	jae	3f
	mov	$1, %r9d
3:
	/* test p_R */
	movsd	LOC_t11(%rbp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	4f
	ucomisd	%xmm0, %xmm2
	jae	4f
	mov	$1, %r9d
4:
	mov	%r9d, %r10d
	test	%r10d, %r10d
	jnz	.Lzero_flux

	/* compute c_L = sqrt(gamma_L*p_L/rho_L), c_R similarly */
	movsd	LOC_t5(%rbp), %xmm0  /* gamma_L */
	mulsd	LOC_t4(%rbp), %xmm0  /* * p_L */
	movsd	LOC_t0(%rbp), %xmm1  /* rho_L */
	divsd	%xmm1, %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, LOC_t14(%rbp)  /* c_L */

	movsd	LOC_t12(%rbp), %xmm0 /* gamma_R */
	mulsd	LOC_t11(%rbp), %xmm0 /* * p_R */
	movsd	LOC_t7(%rbp), %xmm1  /* rho_R */
	divsd	%xmm1, %xmm0
	sqrtsd	%xmm0, %xmm0
	/* store c_R at a free temp; use stack below rbp beyond named temps */
	movsd	%xmm0, -224(%rbp)    /* c_R */

	/* S_L = min(u_L - c_L, u_R - c_R) */
	movsd	LOC_t1(%rbp), %xmm0  /* u_L */
	subsd	LOC_t14(%rbp), %xmm0 /* u_L - c_L */
	movsd	LOC_t8(%rbp), %xmm1  /* u_R */
	subsd	-224(%rbp), %xmm1    /* u_R - c_R */
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -232(%rbp)    /* S_L */

	/* S_R = max(u_L + c_L, u_R + c_R) */
	movsd	LOC_t1(%rbp), %xmm0
	addsd	LOC_t14(%rbp), %xmm0
	movsd	LOC_t8(%rbp), %xmm1
	addsd	-224(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -240(%rbp)    /* S_R */

	/* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L */
	movsd	LOC_t1(%rbp), %xmm0
	mulsd	%xmm0, %xmm0         /* u_L^2 */
	movsd	LOC_t2(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t3(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t0(%rbp), %xmm1  /* rho_L */
	mulsd	%xmm1, %xmm0
	mulsd	$0x3FE0000000000000(%rip), %xmm0  /* placeholder fixed below */
	addsd	LOC_t6(%rbp), %xmm0
	movsd	%xmm0, -248(%rbp)    /* E_L */

	/* E_R */
	movsd	LOC_t8(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	LOC_t9(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t10(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t7(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	mulsd	$0x3FE0000000000000(%rip), %xmm0
	addsd	LOC_t13(%rbp), %xmm0
	movsd	%xmm0, -256(%rbp)    /* E_R */

	/* F_L components: mass=rho_L*u_L, xmom=rho_L*u_L*u_L+p_L, ymom=rho_L*u_L*v_L, zmom=rho_L*u_L*w_L, energy=(E_L+p_L)*u_L */
	movsd	LOC_t0(%rbp), %xmm0
	mulsd	LOC_t1(%rbp), %xmm0
	movsd	%xmm0, -264(%rbp)    /* FL_mass = rho_L*u_L */

	movsd	-264(%rbp), %xmm0
	mulsd	LOC_t1(%rbp), %xmm0
	addsd	LOC_t4(%rbp), %xmm0
	movsd	%xmm0, -272(%rbp)    /* FL_xmom */

	movsd	-264(%rbp), %xmm0
	mulsd	LOC_t2(%rbp), %xmm0
	movsd	%xmm0, -280(%rbp)    /* FL_ymom */

	movsd	-264(%rbp), %xmm0
	mulsd	LOC_t3(%rbp), %xmm0
	movsd	%xmm0, -288(%rbp)    /* FL_zmom */

	movsd	-248(%rbp), %xmm0
	addsd	LOC_t4(%rbp), %xmm0
	mulsd	LOC_t1(%rbp), %xmm0
	movsd	%xmm0, -296(%rbp)    /* FL_energy */

	/* F_R */
	movsd	LOC_t7(%rbp), %xmm0
	mulsd	LOC_t8(%rbp), %xmm0
	movsd	%xmm0, -304(%rbp)    /* FR_mass */

	movsd	-304(%rbp), %xmm0
	mulsd	LOC_t8(%rbp), %xmm0
	addsd	LOC_t11(%rbp), %xmm0
	movsd	%xmm0, -312(%rbp)    /* FR_xmom */

	movsd	-304(%rbp), %xmm0
	mulsd	LOC_t9(%rbp), %xmm0
	movsd	%xmm0, -320(%rbp)    /* FR_ymom */

	movsd	-304(%rbp), %xmm0
	mulsd	LOC_t10(%rbp), %xmm0
	movsd	%xmm0, -328(%rbp)    /* FR_zmom */

	movsd	-256(%rbp), %xmm0
	addsd	LOC_t11(%rbp), %xmm0
	mulsd	LOC_t8(%rbp), %xmm0
	movsd	%xmm0, -336(%rbp)    /* FR_energy */

	/* q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) /
	        (rho_R*(S_R-u_R) - rho_L*(S_L-u_L)) */
	movsd	-240(%rbp), %xmm0    /* S_R */
	subsd	LOC_t8(%rbp), %xmm0  /* S_R - u_R */
	movsd	%xmm0, -352(%rbp)    /* NR_term = S_R - u_R  (this is -N_R actually: N_R = S_R-u_R) */
	movsd	-232(%rbp), %xmm1    /* S_L */
	subsd	LOC_t1(%rbp), %xmm1  /* S_L - u_L */
	movsd	%xmm1, -360(%rbp)    /* N_L */

	movsd	LOC_t7(%rbp), %xmm0  /* rho_R */
	mulsd	LOC_t8(%rbp), %xmm0  /* * u_R */
	mulsd	-352(%rbp), %xmm0    /* * (S_R-u_R) */
	movsd	LOC_t0(%rbp), %xmm1  /* rho_L */
	mulsd	LOC_t1(%rbp), %xmm1  /* * u_L */
	mulsd	-360(%rbp), %xmm1    /* * (S_L-u_L) */
	subsd	%xmm1, %xmm0
	addsd	LOC_t4(%rbp), %xmm0  /* + p_L */
	subsd	LOC_t11(%rbp), %xmm0 /* - p_R */
	movsd	%xmm0, -368(%rbp)    /* numerator */

	movsd	LOC_t7(%rbp), %xmm0
	mulsd	-352(%rbp), %xmm0    /* rho_R*(S_R-u_R) */
	movsd	LOC_t0(%rbp), %xmm1
	mulsd	-360(%rbp), %xmm1    /* rho_L*(S_L-u_L) */
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -376(%rbp)    /* denominator */

	movsd	-368(%rbp), %xmm0
	divsd	-376(%rbp), %xmm0
	movsd	%xmm0, -384(%rbp)    /* qstar */

	/* N_L = S_L - u_L already in -360 ; N_R = S_R - u_R already in -352 */
	/* D_L = S_L - qstar ; D_R = S_R - qstar */
	movsd	-232(%rbp), %xmm0
	subsd	-384(%rbp), %xmm0
	movsd	%xmm0, -392(%rbp)    /* D_L */
	movsd	-240(%rbp), %xmm0
	subsd	-384(%rbp), %xmm0
	movsd	%xmm0, -400(%rbp)    /* D_R */

	/* p* = rho_L*N_L*(qstar-u_L) + p_L */
	movsd	-384(%rbp), %xmm0
	subsd	LOC_t1(%rbp), %xmm0  /* qstar - u_L */
	mulsd	-360(%rbp), %xmm0    /* * N_L */
	mulsd	LOC_t0(%rbp), %xmm0  /* * rho_L */
	addsd	LOC_t4(%rbp), %xmm0  /* + p_L */
	movsd	%xmm0, -408(%rbp)    /* pstar */

	/* Ustar_L: rhoNL_over_DL = rho_L*N_L/D_L */
	movsd	LOC_t0(%rbp), %xmm0
	mulsd	-360(%rbp), %xmm0
	divsd	-392(%rbp), %xmm0
	movsd	%xmm0, -416(%rbp)    /* rhoNoD_L */

	movsd	LOC_t7(%rbp), %xmm0
	mulsd	-352(%rbp), %xmm0
	divsd	-400(%rbp), %xmm0
	movsd	%xmm0, -424(%rbp)    /* rhoNoD_R */

	/* UstarL components: mass=rhoNoD_L, xmom=rhoNoD_L*qstar, ymom=rhoNoD_L*v_L, zmom=rhoNoD_L*w_L,
	   energy=(E_L*N_L + pstar*qstar - p_L*u_L)/D_L */
	movsd	-416(%rbp), %xmm0
	movsd	%xmm0, -432(%rbp)    /* UL_mass */
	mulsd	-384(%rbp), %xmm0
	movsd	%xmm0, -440(%rbp)    /* UL_xmom */
	movsd	-416(%rbp), %xmm0
	mulsd	LOC_t2(%rbp), %xmm0
	movsd	%xmm0, -448(%rbp)    /* UL_ymom */
	movsd	-416(%rbp), %xmm0
	mulsd	LOC_t3(%rbp), %xmm0
	movsd	%xmm0, -456(%rbp)    /* UL_zmom */

	movsd	-248(%rbp), %xmm0    /* E_L */
	mulsd	-360(%rbp), %xmm0    /* * N_L */
	movsd	-408(%rbp), %xmm1    /* pstar */
	mulsd	-384(%rbp), %xmm1    /* * qstar */
	addsd	%xmm1, %xmm0
	movsd	LOC_t4(%rbp), %xmm1  /* p_L */
	mulsd	LOC_t1(%rbp), %xmm1  /* * u_L */
	subsd	%xmm1, %xmm0
	divsd	-392(%rbp), %xmm0    /* / D_L */
	movsd	%xmm0, -464(%rbp)    /* UL_energy */

	/* UstarR components */
	movsd	-424(%rbp), %xmm0
	movsd	%xmm0, -472(%rbp)    /* UR_mass */
	mulsd	-384(%rbp), %xmm0
	movsd	%xmm0, -480(%rbp)    /* UR_xmom */
	movsd	-424(%rbp), %xmm0
	mulsd	LOC_t9(%rbp), %xmm0
	movsd	%xmm0, -488(%rbp)    /* UR_ymom */
	movsd	-424(%rbp), %xmm0
	mulsd	LOC_t10(%rbp), %xmm0
	movsd	%xmm0, -496(%rbp)    /* UR_zmom */

	movsd	-256(%rbp), %xmm0    /* E_R */
	mulsd	-352(%rbp), %xmm0    /* * N_R */
	movsd	-408(%rbp), %xmm1
	mulsd	-384(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t11(%rbp), %xmm1 /* p_R */
	mulsd	LOC_t8(%rbp), %xmm1  /* * u_R */
	subsd	%xmm1, %xmm0
	divsd	-400(%rbp), %xmm0
	movsd	%xmm0, -504(%rbp)    /* UR_energy */

	/* U_L (non-star): mass=rho_L, xmom=rho_L*u_L, ymom=rho_L*v_L, zmom=rho_L*w_L, energy=E_L */
	movsd	LOC_t0(%rbp), %xmm0
	movsd	%xmm0, -512(%rbp)
	movsd	-264(%rbp), %xmm0    /* rho_L*u_L (FL_mass) reuse */
	movsd	%xmm0, -520(%rbp)
	movsd	LOC_t0(%rbp), %xmm0
	mulsd	LOC_t2(%rbp), %xmm0
	movsd	%xmm0, -528(%rbp)
	movsd	LOC_t0(%rbp), %xmm0
	mulsd	LOC_t3(%rbp), %xmm0
	movsd	%xmm0, -536(%rbp)
	movsd	-248(%rbp), %xmm0
	movsd	%xmm0, -544(%rbp)

	/* U_R */
	movsd	LOC_t7(%rbp), %xmm0
	movsd	%xmm0, -552(%rbp)
	movsd	-304(%rbp), %xmm0
	movsd	%xmm0, -560(%rbp)
	movsd	LOC_t7(%rbp), %xmm0
	mulsd	LOC_t9(%rbp), %xmm0
	movsd	%xmm0, -568(%rbp)
	movsd	LOC_t7(%rbp), %xmm0
	mulsd	LOC_t10(%rbp), %xmm0
	movsd	%xmm0, -576(%rbp)
	movsd	-256(%rbp), %xmm0
	movsd	%xmm0, -584(%rbp)

	/* Decide HLLC vs hybrid-HLL based on hybrid flag and H */
	mov	LOC_hybrid(%rbp), %rax
	test	%rax, %rax
	jz	.Lhllc_branch
	mov	LOC_t15(%rbp), %rax
	test	%rax, %rax
	jz	.Lhllc_branch

	/* hybrid HLL branch */
	movsd	-232(%rbp), %xmm0    /* S_L */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Luse_FL         /* S_L > 0 */
	movsd	-240(%rbp), %xmm0    /* S_R */
	ucomisd	%xmm1, %xmm0
	jb	.Luse_FR         /* S_R < 0 */

	/* middle HLL case: (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R-S_L), per component */
	movsd	-240(%rbp), %xmm9    /* S_R */
	movsd	-232(%rbp), %xmm10   /* S_L */
	movsd	%xmm9, %xmm11
	subsd	%xmm10, %xmm11
	movsd	%xmm11, -592(%rbp)   /* S_R - S_L */
	movsd	%xmm9, %xmm11
	mulsd	%xmm10, %xmm11
	movsd	%xmm11, -600(%rbp)   /* S_R*S_L */

	/* component 0: mass */
	movsd	-264(%rbp), %xmm0    /* FL_mass */
	mulsd	-240(%rbp), %xmm0    /* S_R*FL */
	movsd	-304(%rbp), %xmm1    /* FR_mass */
	mulsd	-232(%rbp), %xmm1    /* S_L*FR */
	subsd	%xmm1, %xmm0
	movsd	-552(%rbp), %xmm1    /* UR_mass */
	subsd	-512(%rbp), %xmm1    /* UR - UL */
	mulsd	-600(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	-592(%rbp), %xmm0
	movsd	%xmm0, -608(%rbp)    /* result mass */

	/* component 1: xmom */
	movsd	-272(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	movsd	-312(%rbp), %xmm1
	mulsd	-232(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-560(%rbp), %xmm1
	subsd	-520(%rbp), %xmm1
	mulsd	-600(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	-592(%rbp), %xmm0
	movsd	%xmm0, -616(%rbp)

	/* component 2: ymom */
	movsd	-280(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	movsd	-320(%rbp), %xmm1
	mulsd	-232(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-568(%rbp), %xmm1
	subsd	-528(%rbp), %xmm1
	mulsd	-600(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	-592(%rbp), %xmm0
	movsd	%xmm0, -624(%rbp)

	/* component 3: zmom */
	movsd	-288(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	movsd	-328(%rbp), %xmm1
	mulsd	-232(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-576(%rbp), %xmm1
	subsd	-536(%rbp), %xmm1
	mulsd	-600(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	-592(%rbp), %xmm0
	movsd	%xmm0, -632(%rbp)

	/* component 4: energy */
	movsd	-296(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	movsd	-336(%rbp), %xmm1
	mulsd	-232(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-584(%rbp), %xmm1
	subsd	-544(%rbp), %xmm1
	mulsd	-600(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	-592(%rbp), %xmm0
	movsd	%xmm0, -640(%rbp)

	jmp	.Lflux_ready

.Luse_FL:
	movsd	-264(%rbp), %xmm0
	movsd	%xmm0, -608(%rbp)
	movsd	-272(%rbp), %xmm0
	movsd	%xmm0, -616(%rbp)
	movsd	-280(%rbp), %xmm0
	movsd	%xmm0, -624(%rbp)
	movsd	-288(%rbp), %xmm0
	movsd	%xmm0, -632(%rbp)
	movsd	-296(%rbp), %xmm0
	movsd	%xmm0, -640(%rbp)
	jmp	.Lflux_ready

.Luse_FR:
	movsd	-304(%rbp), %xmm0
	movsd	%xmm0, -608(%rbp)
	movsd	-312(%rbp), %xmm0
	movsd	%xmm0, -616(%rbp)
	movsd	-320(%rbp), %xmm0
	movsd	%xmm0, -624(%rbp)
	movsd	-328(%rbp), %xmm0
	movsd	%xmm0, -632(%rbp)
	movsd	-336(%rbp), %xmm0
	movsd	%xmm0, -640(%rbp)
	jmp	.Lflux_ready

.Lhllc_branch:
	/* standard HLLC */
	movsd	-232(%rbp), %xmm0    /* S_L */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.LhllcFL        /* S_L >= 0 */

	xorpd	%xmm1, %xmm1
	movsd	-384(%rbp), %xmm0    /* qstar */
	ucomisd	%xmm1, %xmm0
	jae	.LhllcStarL     /* qstar >= 0 */

	movsd	-240(%rbp), %xmm0    /* S_R */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.LhllcStarR     /* S_R >= 0 */

	/* else F_R */
	movsd	-304(%rbp), %xmm0
	movsd	%xmm0, -608(%rbp)
	movsd	-312(%rbp), %xmm0
	movsd	%xmm0, -616(%rbp)
	movsd	-320(%rbp), %xmm0
	movsd	%xmm0, -624(%rbp)
	movsd	-328(%rbp), %xmm0
	movsd	%xmm0, -632(%rbp)
	movsd	-336(%rbp), %xmm0
	movsd	%xmm0, -640(%rbp)
	jmp	.Lflux_ready

.LhllcFL:
	movsd	-264(%rbp), %xmm0
	movsd	%xmm0, -608(%rbp)
	movsd	-272(%rbp), %xmm0
	movsd	%xmm0, -616(%rbp)
	movsd	-280(%rbp), %xmm0
	movsd	%xmm0, -624(%rbp)
	movsd	-288(%rbp), %xmm0
	movsd	%xmm0, -632(%rbp)
	movsd	-296(%rbp), %xmm0
	movsd	%xmm0, -640(%rbp)
	jmp	.Lflux_ready

.LhllcStarL:
	/* F_L + S_L*(UstarL - U_L) */
	movsd	-432(%rbp), %xmm0
	subsd	-512(%rbp), %xmm0
	mulsd	-232(%rbp), %xmm0
	addsd	-264(%rbp), %xmm0
	movsd	%xmm0, -608(%rbp)

	movsd	-440(%rbp), %xmm0
	subsd	-520(%rbp), %xmm0
	mulsd	-232(%rbp), %xmm0
	addsd	-272(%rbp), %xmm0
	movsd	%xmm0, -616(%rbp)

	movsd	-448(%rbp), %xmm0
	subsd	-528(%rbp), %xmm0
	mulsd	-232(%rbp), %xmm0
	addsd	-280(%rbp), %xmm0
	movsd	%xmm0, -624(%rbp)

	movsd	-456(%rbp), %xmm0
	subsd	-536(%rbp), %xmm0
	mulsd	-232(%rbp), %xmm0
	addsd	-288(%rbp), %xmm0
	movsd	%xmm0, -632(%rbp)

	movsd	-464(%rbp), %xmm0
	subsd	-544(%rbp), %xmm0
	mulsd	-232(%rbp), %xmm0
	addsd	-296(%rbp), %xmm0
	movsd	%xmm0, -640(%rbp)
	jmp	.Lflux_ready

.LhllcStarR:
	/* F_R + S_R*(UstarR - U_R) */
	movsd	-472(%rbp), %xmm0
	subsd	-552(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	addsd	-304(%rbp), %xmm0
	movsd	%xmm0, -608(%rbp)

	movsd	-480(%rbp), %xmm0
	subsd	-560(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	addsd	-312(%rbp), %xmm0
	movsd	%xmm0, -616(%rbp)

	movsd	-488(%rbp), %xmm0
	subsd	-568(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	addsd	-320(%rbp), %xmm0
	movsd	%xmm0, -624(%rbp)

	movsd	-496(%rbp), %xmm0
	subsd	-576(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	addsd	-328(%rbp), %xmm0
	movsd	%xmm0, -632(%rbp)

	movsd	-504(%rbp), %xmm0
	subsd	-584(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	addsd	-336(%rbp), %xmm0
	movsd	%xmm0, -640(%rbp)
	jmp	.Lflux_ready

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, -608(%rbp)
	movsd	%xmm0, -616(%rbp)
	movsd	%xmm0, -624(%rbp)
	movsd	%xmm0, -632(%rbp)
	movsd	%xmm0, -640(%rbp)

.Lflux_ready:
	/* Artificial viscosity using unreconstructed cells A=f-1, B=f */
	mov	LOC_q(%rbp), %rbx
	mov	LOC_f(%rbp), %rax
	dec	%rax                 /* A index */
	add	$4, %rax             /* offset into array (since -4..n+3 stored from 0) */
	imul	$7, %rax, %rax
	lea	(%rbx,%rax,8), %r10  /* pointer to cell A's 7 doubles */

	mov	LOC_f(%rbp), %rax    /* B index = f */
	add	$4, %rax
	imul	$7, %rax, %rax
	lea	(%rbx,%rax,8), %r11  /* pointer to cell B's 7 doubles */

	/* load A: rho,u,v,w,p,gamma,eps */
	movsd	0(%r10), %xmm0   /* rhoA */
	movsd	8(%r10), %xmm1   /* uA */
	movsd	16(%r10), %xmm2  /* vA */
	movsd	24(%r10), %xmm3  /* wA */
	movsd	48(%r10), %xmm4  /* epsA */

	movsd	0(%r11), %xmm5   /* rhoB */
	movsd	8(%r11), %xmm6   /* uB */
	movsd	16(%r11), %xmm7  /* vB */
	movsd	24(%r11), %xmm8  /* wB */
	movsd	48(%r11), %xmm9  /* epsB */

	/* nu = cvisc * max(uA-uB, 0) */
	movsd	%xmm1, %xmm10
	subsd	%xmm6, %xmm10
	xorpd	%xmm11, %xmm11
	maxsd	%xmm11, %xmm10
	mulsd	LOC_cvisc(%rbp), %xmm10   /* nu */
	movsd	%xmm10, -648(%rbp)

	/* EvA = 0.5*rhoA*(uA^2+vA^2+wA^2) + epsA */
	movsd	%xmm1, %xmm12
	mulsd	%xmm12, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm0, %xmm12
	mulsd	$0x3FE0000000000000(%rip), %xmm12
	addsd	%xmm4, %xmm12
	movsd	%xmm12, -656(%rbp)   /* EvA */

	/* EvB */
	movsd	%xmm6, %xmm12
	mulsd	%xmm12, %xmm12
	movsd	%xmm7, %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm8, %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm5, %xmm12
	mulsd	$0x3FE0000000000000(%rip), %xmm12
	addsd	%xmm9, %xmm12
	movsd	%xmm12, -664(%rbp)   /* EvB */

	/* WA = (rhoA, rhoA*uA, rhoA*vA, rhoA*wA, EvA) ; WB similarly */
	movsd	%xmm0, -672(%rbp)      /* WA_mass */
	movsd	%xmm0, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, -680(%rbp)     /* WA_xmom */
	movsd	%xmm0, %xmm12
	mulsd	%xmm2, %xmm12
	movsd	%xmm12, -688(%rbp)     /* WA_ymom */
	movsd	%xmm0, %xmm12
	mulsd	%xmm3, %xmm12
	movsd	%xmm12, -696(%rbp)     /* WA_zmom */
	movsd	-656(%rbp), %xmm12
	movsd	%xmm12, -704(%rbp)     /* WA_energy */

	movsd	%xmm5, -712(%rbp)      /* WB_mass */
	movsd	%xmm5, %xmm12
	mulsd	%xmm6, %xmm12
	movsd	%xmm12, -720(%rbp)     /* WB_xmom */
	movsd	%xmm5, %xmm12
	mulsd	%xmm7, %xmm12
	movsd	%xmm12, -728(%rbp)     /* WB_ymom */
	movsd	%xmm5, %xmm12
	mulsd	%xmm8, %xmm12
	movsd	%xmm12, -736(%rbp)     /* WB_zmom */
	movsd	-664(%rbp), %xmm12
	movsd	%xmm12, -744(%rbp)     /* WB_energy */

	/* flux = Fr + nu*(WA-WB), component-wise */
	movsd	-672(%rbp), %xmm0
	subsd	-712(%rbp), %xmm0
	mulsd	-648(%rbp), %xmm0
	addsd	-608(%rbp), %xmm0
	movsd	%xmm0, -608(%rbp)

	movsd	-680(%rbp), %xmm0
	subsd	-720(%rbp), %xmm0
	mulsd	-648(%rbp), %xmm0
	addsd	-616(%rbp), %xmm0
	movsd	%xmm0, -616(%rbp)

	movsd	-688(%rbp), %xmm0
	subsd	-728(%rbp), %xmm0
	mulsd	-648(%rbp), %xmm0
	addsd	-624(%rbp), %xmm0
	movsd	%xmm0, -624(%rbp)

	movsd	-696(%rbp), %xmm0
	subsd	-736(%rbp), %xmm0
	mulsd	-648(%rbp), %xmm0
	addsd	-632(%rbp), %xmm0
	movsd	%xmm0, -632(%rbp)

	movsd	-704(%rbp), %xmm0
	subsd	-744(%rbp), %xmm0
	mulsd	-648(%rbp), %xmm0
	addsd	-640(%rbp), %xmm0
	movsd	%xmm0, -640(%rbp)

	/* write out to flux[5*f + v] */
	mov	LOC_flux(%rbp), %rbx
	mov	LOC_f(%rbp), %rax
	imul	$5, %rax, %rax
	lea	(%rbx,%rax,8), %rax
	movsd	-608(%rbp), %xmm0
	movsd	%xmm0, 0(%rax)
	movsd	-616(%rbp), %xmm0
	movsd	%xmm0, 8(%rax)
	movsd	-624(%rbp), %xmm0
	movsd	%xmm0, 16(%rax)
	movsd	-632(%rbp), %xmm0
	movsd	%xmm0, 24(%rax)
	movsd	-640(%rbp), %xmm0
	movsd	%xmm0, 32(%rax)

	/* next face */
	mov	LOC_f(%rbp), %rax
	inc	%rax
	mov	%rax, LOC_f(%rbp)
	jmp	.Lface_loop

.Lface_done:
	leave
	ret

/* ===================================================================
 * .Lcompute_fhat_for_j: compute f~_j for cell index j (in rax on entry via LOC_C style call)
 * We implement a dedicated subroutine that reads cell j-2..j+2 pressures/u/gamma from q,
 * and returns f~_j in xmm0. Takes j in register passed via stack slot LOC_t0 as integer bits? 
 * Simpler: this routine expects the cell index j in integer register %r12 (callee-saved), set by caller.
 * =================================================================== */

/* helper to get pointer to cell k's 7 doubles: q + 8*7*(k+4) */
.macro CELLPTR reg, idx_reg
	lea	4(\idx_reg), \reg
	imul	$7, \reg, \reg
	lea	(%rbx,\reg,8), \reg
.endm

.Lfhat_j:
	/* input: %r12 = j ; rbx = q pointer (must be set by caller before calling) */
	/* compute pointers for j-2,j-1,j,j+1,j+2 pressures, u, gamma */
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%r12, %r13
	sub	$2, %r13
	CELLPTR %r14, %r13         /* ptr to j-2 */
	movsd	32(%r14), %xmm8    /* p_{j-2} */

	lea	-1(%r12), %r13
	CELLPTR %r14, %r13         /* ptr to j-1 */
	movsd	32(%r14), %xmm9    /* p_{j-1} */
	movsd	8(%r14), %xmm12    /* u_{j-1} */

	mov	%r12, %r13
	CELLPTR %r14, %r13         /* ptr to j */
	movsd	32(%r14), %xmm10   /* p_j */
	movsd	40(%r14), %xmm13   /* gamma_j */

	lea	1(%r12), %r13
	CELLPTR %r14, %r13         /* ptr to j+1 */
	movsd	32(%r14), %xmm11   /* p_{j+1} */
	movsd	8(%r14), %xmm14    /* u_{j+1} */

	lea	2(%r12), %r13
	CELLPTR %r14, %r13         /* ptr to j+2 */
	movsd	32(%r14), %xmm15   /* p_{j+2} */

	/* Delta p_j = |p_{j+1} - p_{j-1}| */
	movsd	%xmm11, %xmm0
	subsd	%xmm9, %xmm0
	andpd	.Lfabs_mask(%rip), %xmm0
	movsd	%xmm0, -16(%rsp)        /* won't use red zone issues since we pushed 4 regs; use local area below rsp carefully */
	/* Actually we need scratch stack space; allocate 64 bytes */
	sub	$64, %rsp
	movsd	%xmm0, 0(%rsp)          /* Delta p_j */

	/* |p_{j+2}-p_{j-2}| */
	movsd	%xmm15, %xmm1
	subsd	%xmm8, %xmm1
	andpd	.Lfabs_mask(%rip), %xmm1
	/* b_j = Deltap / max(eta, that) */
	movsd	.Leta(%rip), %xmm2
	maxsd	%xmm2, %xmm1
	movsd	0(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, 8(%rsp)          /* b_j */

	/* Z_j = Deltap / (gamma_j * p_j) */
	movsd	%xmm13, %xmm1
	mulsd	%xmm10, %xmm1
	movsd	0(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, 16(%rsp)         /* Z_j */

	/* a_j = clamp((0.85-b_j)/0.10, 0, 1) */
	movsd	.Lc085(%rip), %xmm0
	subsd	8(%rsp), %xmm0
	mulsd	.Linv010(%rip), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	movsd	.Lone(%rip), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 24(%rsp)         /* a_j */

	/* zterm = clamp((0.75-Z_j)/0.5, 0,1) ; but formula: max(a_j, min(1,(0.75-Z)/0.5)) only if condition else f=1 */
	movsd	.Lc075(%rip), %xmm0
	subsd	16(%rsp), %xmm0
	mulsd	.Linv050(%rip), %xmm0
	movsd	.Lone(%rip), %xmm1
	minsd	%xmm1, %xmm0
	movsd	24(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 32(%rsp)         /* candidate f~ (if condition true) */

	/* condition: u_{j+1} < u_{j-1} */
	movsd	%xmm14, %xmm1           /* u_{j+1} */
	ucomisd	%xmm12, %xmm1           /* compare u_{j+1} vs u_{j-1} */
	jae	.Lfhat_one
	movsd	32(%rsp), %xmm0
	jmp	.Lfhat_done
.Lfhat_one:
	movsd	.Lone(%rip), %xmm0
.Lfhat_done:
	add	$64, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret

/* ===================================================================
 * .Lcompute_f_for_C: compute flattening coefficient f_C = min(fhat_{C-1}, fhat_C, fhat_{C+1})
 * Input: LOC_C holds C. rbx must be set to q pointer by caller.
 * Output: xmm0 = f_C
 * =================================================================== */
.Lcompute_f_for_C:
	push	%r12
	mov	LOC_q(%rbp), %rbx
	mov	LOC_C(%rbp), %r12
	dec	%r12
	call	.Lfhat_j
	movsd	%xmm0, -16(%rsp)
	sub	$16, %rsp
	movsd	%xmm0, 0(%rsp)

	mov	LOC_q(%rbp), %rbx
	mov	LOC_C(%rbp), %r12
	call	.Lfhat_j
	movsd	0(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 0(%rsp)

	mov	LOC_q(%rbp), %rbx
	mov	LOC_C(%rbp), %r12
	inc	%r12
	call	.Lfhat_j
	movsd	0(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	add	$16, %rsp
	pop	%r12
	ret

/* ===================================================================
 * Reconstruction for a single scalar variable across stencil q_{-2..2} (5 values in xmm0..xmm4)
 * Computes WENO q+ and q- (P-combination and M-combination), returns:
 *   xmm0 = sum_k omega+_k P_k  (before blending with f_C)
 *   xmm1 = sum_k omega-_k M_k
 * Inputs: xmm0=q_{-2}, xmm1=q_{-1}, xmm2=q_0, xmm3=q_1, xmm4=q_2
 * Uses many xmm regs; caller must not rely on xmm5-xmm15 across call.
 * =================================================================== */
.Lweno_recon:
	/* P1 = 1/3*q-2 -7/6*q-1 +11/6*q0 */
	movsd	%xmm0, %xmm5
	mulsd	.Lc1_3(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.Lcm7_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.Lc11_6(%rip), %xmm6
	addsd	%xmm6, %xmm5          /* P1 */

	/* P2 = -1/6*q-1 + 5/6*q0 + 1/3*q1 */
	movsd	%xmm1, %xmm6
	mulsd	.Lcm1_6(%rip), %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.Lc5_6(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.Lc1_3(%rip), %xmm7
	addsd	%xmm7, %xmm6          /* P2 */

	/* P3 = 1/3*q0 + 5/6*q1 - 1/6*q2 */
	movsd	%xmm2, %xmm7
	mulsd	.Lc1_3(%rip), %xmm7
	movsd	%xmm3, %xmm8
	mulsd	.Lc5_6(%rip), %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm4, %xmm8
	mulsd	.Lcm1_6(%rip), %xmm8
	addsd	%xmm8, %xmm7          /* P3 */

	/* M1 = -1/6*q-2 + 5/6*q-1 + 1/3*q0 */
	movsd	%xmm0, %xmm9
	mulsd	.Lcm1_6(%rip), %xmm9
	movsd	%xmm1, %xmm10
	mulsd	.Lc5_6(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm2, %xmm10
	mulsd	.Lc1_3(%rip), %xmm10
	addsd	%xmm10, %xmm9        /* M1 */

	/* M2 = 1/3*q-1 + 5/6*q0 - 1/6*q1 */
	movsd	%xmm1, %xmm10
	mulsd	.Lc1_3(%rip), %xmm10
	movsd	%xmm2, %xmm11
	mulsd	.Lc5_6(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	.Lcm1_6(%rip), %xmm11
	addsd	%xmm11, %xmm10       /* M2 */

	/* M3 = 11/6*q0 - 7/6*q1 + 1/3*q2 */
	movsd	%xmm2, %xmm11
	mulsd	.Lc11_6(%rip), %xmm11
	movsd	%xmm3, %xmm12
	mulsd	.Lcm7_6(%rip), %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	.Lc1_3(%rip), %xmm12
	addsd	%xmm12, %xmm11       /* M3 */

	/* beta1 = 13/12*(q-2 -2q-1+q0)^2 + 1/4*(q-2-4q-1+3q0)^2 */
	movsd	%xmm0, %xmm12
	subsd	%xmm1, %xmm12
	subsd	%xmm1, %xmm12
	addsd	%xmm2, %xmm12         /* q-2-2q-1+q0 */
	mulsd	%xmm12, %xmm12
	mulsd	.Lc13_12(%rip), %xmm12

	movsd	%xmm0, %xmm13
	movsd	%xmm1, %xmm14
	mulsd	.Lc4(%rip), %xmm14
	subsd	%xmm14, %xmm13
	movsd	%xmm2, %xmm14
	mulsd	.Lc3(%rip), %xmm14
	addsd	%xmm14, %xmm13        /* q-2-4q-1+3q0 */
	mulsd	%xmm13, %xmm13
	mulsd	.Lc1_4(%rip), %xmm13
	addsd	%xmm13, %xmm12        /* beta1 */
	sub	$96, %rsp
	movsd	%xmm12, 0(%rsp)       /* beta1 */

	/* beta2 = 13/12*(q-1-2q0+q1)^2 + 1/4*(q-1-q1)^2 */
	movsd	%xmm1, %xmm12
	subsd	%xmm2, %xmm12
	subsd	%xmm2, %xmm12
	addsd	%xmm3, %xmm12
	mulsd	%xmm12, %xmm12
	mulsd	.Lc13_12(%rip), %xmm12
	movsd	%xmm1, %xmm13
	subsd	%xmm3, %xmm13
	mulsd	%xmm13, %xmm13
	mulsd	.Lc1_4(%rip), %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm12, 8(%rsp)       /* beta2 */

	/* beta3 = 13/12*(q0-2q1+q2)^2 + 1/4*(3q0-4q1+q2)^2 */
	movsd	%xmm2, %xmm12
	subsd	%xmm3, %xmm12
	subsd	%xmm3, %xmm12
	addsd	%xmm4, %xmm12
	mulsd	%xmm12, %xmm12
	mulsd	.Lc13_12(%rip), %xmm12
	movsd	%xmm2, %xmm13
	mulsd	.Lc3(%rip), %xmm13
	movsd	%xmm3, %xmm14
	mulsd	.Lc4(%rip), %xmm14
	subsd	%xmm14, %xmm13
	addsd	%xmm4, %xmm13
	mulsd	%xmm13, %xmm13
	mulsd	.Lc1_4(%rip), %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm12, 16(%rsp)      /* beta3 */

	/* tau5 = |beta1-beta3| */
	movsd	0(%rsp), %xmm0
	subsd	16(%rsp), %xmm0
	andpd	.Lfabs_mask(%rip), %xmm0
	movsd	%xmm0, 24(%rsp)       /* tau5 */

	/* save P1,P2,P3,M1,M2,M3 to stack (we had them in xmm5,6,7,9,10,11) */
	movsd	%xmm5, 32(%rsp)   /* P1 */
	movsd	%xmm6, 40(%rsp)   /* P2 */
	movsd	%xmm7, 48(%rsp)   /* P3 */
	movsd	%xmm9, 56(%rsp)   /* M1 */
	movsd	%xmm10, 64(%rsp)  /* M2 */
	movsd	%xmm11, 72(%rsp)  /* M3 */

	/* compute alpha+ k = g+_k*(1+tau5/(beta_k+1e-36)) ; g+=(0.1,0.6,0.3) */
	movsd	24(%rsp), %xmm0       /* tau5 */

	movsd	0(%rsp), %xmm1        /* beta1 */
	addsd	.Leps36(%rip), %xmm1
	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgp0(%rip), %xmm2
	movsd	%xmm2, 80(%rsp)       /* alphaP1 */

	movsd	8(%rsp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgp1(%rip), %xmm2
	movsd	%xmm2, 88(%rsp)       /* alphaP2 */

	/* alphaP3 needs third stack slot; extend region */
	sub	$32, %rsp
	movsd	16+32(%rsp), %xmm1    /* beta3 is at old offset 16, now +32 */
	addsd	.Leps36(%rip), %xmm1
	movsd	24+32(%rsp), %xmm0    /* tau5 at old 24 now +32 */
	divsd	%xmm1, %xmm0
	addsd	.Lone(%rip), %xmm0
	mulsd	.Lgp2(%rip), %xmm0
	movsd	%xmm0, 0(%rsp)        /* alphaP3 (new slot at offset 0 of new sub-frame) */

	/* sum alphaP */
	movsd	80+32(%rsp), %xmm1
	movsd	88+32(%rsp), %xmm2
	addsd	%xmm2, %xmm1
	addsd	%xmm0, %xmm1          /* sum */
	movsd	%xmm1, 8(%rsp)        /* sumP */

	/* omega+ = alphaP/sum ; result+ = sum omega*P */
	movsd	80+32(%rsp), %xmm0
	divsd	8(%rsp), %xmm0
	mulsd	32+32(%rsp), %xmm0    /* * P1 */
	movsd	%xmm0, 16(%rsp)       /* accum */

	movsd	88+32(%rsp), %xmm0
	divsd	8(%rsp), %xmm0
	mulsd	40+32(%rsp), %xmm0    /* * P2 */
	addsd	%xmm0, 16(%rsp)
	movsd	16(%rsp), %xmm0
	movsd	%xmm0, 16(%rsp)

	movsd	0(%rsp), %xmm0
	divsd	8(%rsp), %xmm0
	mulsd	48+32(%rsp), %xmm0    /* * P3 */
	movsd	16(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 16(%rsp)       /* final q+ sum */

	/* now alpha- k: g-=(0.3,0.6,0.1) using same betas,tau5 but with M terms */
	movsd	0+32(%rsp), %xmm1     /* beta1 */
	addsd	.Leps36(%rip), %xmm1
	movsd	24+32(%rsp), %xmm2    /* tau5 */
	movsd	%xmm2, %xmm3
	divsd	%xmm1, %xmm3
	addsd	.Lone(%rip), %xmm3
	mulsd	.Lgm0(%rip), %xmm3
	movsd	%xmm3, 24(%rsp)       /* alphaM1 (reuse slot at new-frame offset 24) */

	movsd	8+32(%rsp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	24+32(%rsp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgm1(%rip), %xmm2
	/* store alphaM2 to a new slot; extend again to be safe */
	sub	$32, %rsp
	movsd	%xmm2, 0(%rsp)        /* alphaM2 */

	movsd	16+32(%rsp), %xmm1    /* beta3 (old offset16 of mid frame -> +32 now) */
	addsd	.Leps36(%rip), %xmm1
	movsd	24+32(%rsp), %xmm0    /* tau5 */
	divsd	%xmm1, %xmm0
	addsd	.Lone(%rip), %xmm0
	mulsd	.Lgm2(%rip), %xmm0
	movsd	%xmm0, 8(%rsp)        /* alphaM3 */

	movsd	24+32(%rsp), %xmm1    /* alphaM1 */
	movsd	0(%rsp), %xmm2        /* alphaM2 */
	addsd	%xmm2, %xmm1
	addsd	%xmm0, %xmm1          /* sumM */
	movsd	%xmm1, 16(%rsp)       /* sumM */

	movsd	24+32(%rsp), %xmm0    /* alphaM1 */
	divsd	16(%rsp), %xmm0
	mulsd	56+32+32(%rsp), %xmm0 /* * M1 (orig offset 56 in first subframe, now +64) */
	movsd	%xmm0, 24(%rsp)       /* accumM */

	movsd	0(%rsp), %xmm0        /* alphaM2 */
	divsd	16(%rsp), %xmm0
	mulsd	64+32+32(%rsp), %xmm0 /* * M2 */
	addsd	24(%rsp), %xmm0
	movsd	%xmm0, 24(%rsp)

	movsd	8(%rsp), %xmm0        /* alphaM3 */
	divsd	16(%rsp), %xmm0
	mulsd	72+32+32(%rsp), %xmm0 /* * M3 */
	addsd	24(%rsp), %xmm0
	movsd	%xmm0, 24(%rsp)       /* final q- sum */

	movsd	16+32(%rsp), %xmm1    /* Pplus final sum, originally stored at mid-frame off16 -> +32 */
	movsd	24(%rsp), %xmm2       /* Mminus final sum */

	add	$160, %rsp            /* pop all our sub-allocations: 96+32+32=160 */
	movsd	%xmm1, %xmm0
	movsd	%xmm2, %xmm1
	ret

/* ===================================================================
 * .Lcompute_qplus_for_C: compute Q+_C (7 vars) for cell index C (LOC_C), store into LOC_Qplus
 * =================================================================== */
.Lcompute_qplus_for_C:
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbx

	mov	LOC_q(%rbp), %rbx
	call	.Lcompute_f_for_C
	movsd	%xmm0, -752(%rbp)   /* f_C */

	mov	LOC_C(%rbp), %r12
	/* pointers for k=-2..2 */
	lea	-2(%r12), %r13
	CELLPTR %r14, %r13
	mov	%r14, -760(%rbp)
	lea	-1(%r12), %r13
	CELLPTR %r14, %r13
	mov	%r14, -768(%rbp)
	CELLPTR %r14, %r12
	mov	%r14, -776(%rbp)
	lea	1(%r12), %r13
	CELLPTR %r14, %r13
	mov	%r14, -784(%rbp)
	lea	2(%r12), %r13
	CELLPTR %r14, %r13
	mov	%r14, -792(%rbp)

	mov	$0, %r15               /* variable index 0..6 */
.Lqp_varloop:
	mov	-760(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	mov	-768(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm1
	mov	-776(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2
	mov	-784(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm3
	mov	-792(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm4

	call	.Lweno_recon            /* xmm0=sumP, xmm1=sumM */
	movsd	%xmm0, -800(%rbp)       /* sumP */

	/* q+ = f_C*sumP + (1-f_C)*q0 */
	mov	-776(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2    /* q0 */
	movsd	-752(%rbp), %xmm3       /* f_C */
	movsd	-800(%rbp), %xmm0
	mulsd	%xmm3, %xmm0            /* f_C*sumP */
	movsd	.Lone(%rip), %xmm4
	subsd	%xmm3, %xmm4            /* 1-f_C */
	mulsd	%xmm2, %xmm4
	addsd	%xmm4, %xmm0            /* qplus candidate */

	/* also need q- for monotonic check: q- = f_C*sumM + (1-f_C)*q0 */
	movsd	%xmm1, %xmm5            /* sumM */
	mulsd	%xmm3, %xmm5
	movsd	.Lone(%rip), %xmm6
	subsd	%xmm3, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5            /* qminus candidate */

	/* check (qplus-q0)*(q0-qminus) <=0 -> both = q0 */
	movsd	%xmm0, %xmm7
	subsd	%xmm2, %xmm7            /* qplus-q0 */
	movsd	%xmm2, %xmm8
	subsd	%xmm5, %xmm8            /* q0-qminus */
	mulsd	%xmm8, %xmm7
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm7
	ja	.Lqp_keep
	movsd	%xmm2, %xmm0            /* use q0 */
.Lqp_keep:
	movsd	%xmm0, LOC_Qplus(%rbp,%r15,8)

	inc	%r15
	cmp	$7, %r15
	jl	.Lqp_varloop

	pop	%rbx
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret

/* ===================================================================
 * .Lcompute_qminus_for_C: compute Q-_C (7 vars) for cell index C (LOC_C), store into LOC_VR
 * =================================================================== */
.Lcompute_qminus_for_C:
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbx

	mov	LOC_q(%rbp), %rbx
	call	.Lcompute_f_for_C
	movsd	%xmm0, -752(%rbp)

	mov	LOC_C(%rbp), %r12
	lea	-2(%r12), %r13
	CELLPTR %r14, %r13
	mov	%r14, -760(%rbp)
	lea	-1(%r12), %r13
	CELLPTR %r14, %r13
	mov	%r14, -768(%rbp)
	CELLPTR %r14, %r12
	mov	%r14, -776(%rbp)
	lea	1(%r12), %r13
	CELLPTR %r14, %r13
	mov	%r14, -784(%rbp)
	lea	2(%r12), %r13
	CELLPTR %r14, %r13
	mov	%r14, -792(%rbp)

	mov	$0, %r15
.Lqm_varloop:
	mov	-760(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	mov	-768(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm1
	mov	-776(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2
	mov	-784(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm3
	mov	-792(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm4

	call	.Lweno_recon
	movsd	%xmm1, -800(%rbp)       /* sumM */

	mov	-776(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2    /* q0 */
	movsd	-752(%rbp), %xmm3       /* f_C */

	movsd	%xmm0, %xmm5            /* sumP */
	mulsd	%xmm3, %xmm5
	movsd	.Lone(%rip), %xmm6
	subsd	%xmm3, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5            /* qplus candidate */

	movsd	-800(%rbp), %xmm0       /* sumM */
	mulsd	%xmm3, %xmm0
	movsd	.Lone(%rip), %xmm4
	subsd	%xmm3, %xmm4
	mulsd	%xmm2, %xmm4
	addsd	%xmm4, %xmm0            /* qminus candidate */

	movsd	%xmm5, %xmm7
	subsd	%xmm2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm0, %xmm8
	mulsd	%xmm8, %xmm7
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm7
	ja	.Lqm_keep
	movsd	%xmm2, %xmm0
.Lqm_keep:
	movsd	%xmm0, LOC_VR(%rbp,%r15,8)

	inc	%r15
	cmp	$7, %r15
	jl	.Lqm_varloop

	pop	%rbx
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret

	.section .rodata
	.align 16
.Lfabs_mask:
	.quad 0x7FFFFFFFFFFFFFFF
	.quad 0x7FFFFFFFFFFFFFFF
	.align 8
.Leta:
	.double 1e-99
.Lc085:
	.double 0.85
.Lc075:
	.double 0.75
.Linv010:
	.double 10.0            /* 1/0.10 */
.Linv050:
	.double 2.0             /* 1/0.50 */
.Lone:
	.double 1.0
.Leps36:
	.double 1e-36
.Lc1_3:
	.double 0.3333333333333333
.Lcm7_6:
	.double -1.1666666666666667
.Lc11_6:
	.double 1.8333333333333333
.Lcm1_6:
	.double -0.16666666666666666
.Lc5_6:
	.double 0.8333333333333334
.Lc13_12:
	.double 1.0833333333333333
.Lc1_4:
	.double 0.25
.Lc4:
	.double 4.0
.Lc3:
	.double 3.0
.Lgp0:
	.double 0.1
.Lgp1:
	.double 0.6
.Lgp2:
	.double 0.3
.Lgm0:
	.double 0.3
.Lgm1:
	.double 0.6
.Lgm2:
	.double 0.1
	.align 16
	.quad 0x3FE0000000000000  /* 0.5 as a reachable 8-byte constant for rip-relative mulsd */
