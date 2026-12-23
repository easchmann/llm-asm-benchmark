	.section .rodata
	.p2align 4
.LC_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_one:
	.double	1.0
.LC_two:
	.double	2.0
.LC_half:
	.double	0.5
.LC_four:
	.double	4.0
.LC_five:
	.double	5.0
.LC_six:
	.double	6.0
.LC_seven:
	.double	7.0
.LC_eleven:
	.double	11.0
.LC_flat_085:
	.double	0.85
.LC_flat_075:
	.double	0.75
.LC_flat_01:
	.double	0.1
.LC_flat_floor:
	.double	1.0e-99
.LC_c13_12:
	.double	1.083333333333333333333333333333
.LC_quarter:
	.double	0.25
.LC_recon_eps:
	.double	1.0e-36
.LC_weight_01:
	.double	0.1
.LC_weight_03:
	.double	0.3
.LC_weight_06:
	.double	0.6

	.text
	.p2align 4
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
	subq	$520, %rsp

	movq	%rdi, %r14		# n
	movq	%rsi, %r12		# q
	movq	%rdx, %r15		# shock
	movq	%rcx, -48(%rbp)		# hybrid
	movq	%r8, %r13		# flux
	movsd	%xmm0, -56(%rbp)	# tiny
	movsd	%xmm1, -64(%rbp)	# smalldens
	movsd	%xmm2, -72(%rbp)	# smallpres
	movsd	%xmm3, -80(%rbp)	# cvisc

	# Allocate n+2 coefficients and n+2 reconstructed cells.
	# Each reconstructed cell has seven left values followed by
	# seven right values, hence 112 bytes per cell.
	leaq	2(%r14), %rax
	movq	%rax, %rdx
	imulq	$120, %rax, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, -88(%rbp)
	shlq	$3, %rdx
	leaq	(%rsp,%rdx), %rax
	movq	%rax, -96(%rbp)

	# Step 1: flattening coefficients for cells -1 through n.
	xorl	%r10d, %r10d
	leaq	112(%r12), %rdi		# q cell -2
	movq	-88(%rbp), %rdx
	leaq	2(%r14), %rcx

.Lflatten_outer:
	movsd	.LC_one(%rip), %xmm15
	movq	%rdi, %rax
	xorl	%r11d, %r11d

.Lflatten_inner:
	# d = abs(p[j+1] - p[j-1]).
	movsd	88(%rax), %xmm0
	subsd	-24(%rax), %xmm0
	andpd	.LC_absmask(%rip), %xmm0

	# beta = d / max(abs(p[j+2]-p[j-2]), 1e-99).
	movsd	144(%rax), %xmm1
	subsd	-80(%rax), %xmm1
	andpd	.LC_absmask(%rip), %xmm1
	maxsd	.LC_flat_floor(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	# z = d / (gamma[j] * p[j]).
	movsd	40(%rax), %xmm3
	mulsd	32(%rax), %xmm3
	divsd	%xmm3, %xmm0

	# A non-compressive cell has value one.
	movsd	64(%rax), %xmm4
	ucomisd	-48(%rax), %xmm4
	jae	.Lflatten_next_j

	# clamp((0.85-beta)/0.1, 0, 1).
	movsd	.LC_flat_085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	.LC_flat_01(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5
	minsd	.LC_one(%rip), %xmm5

	# min((0.75-z)/0.5, 1), with no lower cap.
	movsd	.LC_flat_075(%rip), %xmm6
	subsd	%xmm0, %xmm6
	mulsd	.LC_two(%rip), %xmm6
	minsd	.LC_one(%rip), %xmm6

	maxsd	%xmm6, %xmm5
	minsd	%xmm5, %xmm15

.Lflatten_next_j:
	addq	$56, %rax
	incq	%r11
	cmpq	$3, %r11
	jb	.Lflatten_inner

	movsd	%xmm15, (%rdx)
	addq	$56, %rdi
	addq	$8, %rdx
	incq	%r10
	cmpq	%rcx, %r10
	jb	.Lflatten_outer

	# Step 2: reconstruction.
	xorl	%r10d, %r10d
	leaq	168(%r12), %r9		# q cell -1
	movq	-96(%rbp), %rdi
	movq	-88(%rbp), %rbx
	leaq	2(%r14), %rcx

.Lrecon_cell:
	movsd	(%rbx,%r10,8), %xmm0
	movsd	%xmm0, -112(%rbp)
	movq	%r9, %rax
	movq	%rdi, %rdx
	xorl	%r11d, %r11d

.Lrecon_var:
	movsd	-112(%rax), %xmm0	# s0
	movsd	-56(%rax), %xmm1	# s1
	movsd	(%rax), %xmm2		# s2
	movsd	56(%rax), %xmm3		# s3
	movsd	112(%rax), %xmm4	# s4
	movsd	%xmm2, -104(%rbp)

	# b1.
	movapd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.LC_c13_12(%rip), %xmm5

	movapd	%xmm0, %xmm6
	movapd	%xmm1, %xmm7
	mulsd	.LC_four(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, -120(%rbp)

	# Right candidate 1: (2*s0 - 7*s1 + 11*s2)/6.
	movapd	%xmm0, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.LC_seven(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.LC_eleven(%rip), %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC_six(%rip), %xmm5
	movsd	%xmm5, -144(%rbp)

	# Left candidate 1: (-s0 + 5*s1 + 2*s2)/6.
	movapd	%xmm1, %xmm5
	mulsd	.LC_five(%rip), %xmm5
	subsd	%xmm0, %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC_six(%rip), %xmm5
	movsd	%xmm5, -168(%rbp)

	# b2.
	movapd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.LC_c13_12(%rip), %xmm5

	movapd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, -128(%rbp)

	# Right candidate 2: (-s1 + 5*s2 + 2*s3)/6.
	movapd	%xmm2, %xmm5
	mulsd	.LC_five(%rip), %xmm5
	subsd	%xmm1, %xmm5
	movapd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC_six(%rip), %xmm5
	movsd	%xmm5, -152(%rbp)

	# Left candidate 2: (2*s1 + 5*s2 - s3)/6.
	movapd	%xmm1, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.LC_five(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm3, %xmm5
	divsd	.LC_six(%rip), %xmm5
	movsd	%xmm5, -176(%rbp)

	# b3.
	movapd	%xmm2, %xmm5
	movapd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.LC_c13_12(%rip), %xmm5

	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	movapd	%xmm3, %xmm7
	mulsd	.LC_four(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC_quarter(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, -136(%rbp)

	# Right candidate 3: (2*s2 + 5*s3 - s4)/6.
	movapd	%xmm2, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	.LC_five(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm4, %xmm5
	divsd	.LC_six(%rip), %xmm5
	movsd	%xmm5, -160(%rbp)

	# Left candidate 3: (11*s2 - 7*s3 + 2*s4)/6.
	movapd	%xmm2, %xmm5
	mulsd	.LC_eleven(%rip), %xmm5
	movapd	%xmm3, %xmm6
	mulsd	.LC_seven(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm4, %xmm6
	addsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC_six(%rip), %xmm5
	movsd	%xmm5, -184(%rbp)

	# tau and c1,c2,c3.
	movsd	-120(%rbp), %xmm5
	subsd	-136(%rbp), %xmm5
	andpd	.LC_absmask(%rip), %xmm5

	movapd	%xmm5, %xmm6
	movsd	-120(%rbp), %xmm7
	addsd	.LC_recon_eps(%rip), %xmm7
	divsd	%xmm7, %xmm6
	addsd	.LC_one(%rip), %xmm6

	movapd	%xmm5, %xmm7
	movsd	-128(%rbp), %xmm8
	addsd	.LC_recon_eps(%rip), %xmm8
	divsd	%xmm8, %xmm7
	addsd	.LC_one(%rip), %xmm7

	movapd	%xmm5, %xmm8
	movsd	-136(%rbp), %xmm9
	addsd	.LC_recon_eps(%rip), %xmm9
	divsd	%xmm9, %xmm8
	addsd	.LC_one(%rip), %xmm8

	# Weighted right-face value.
	movapd	%xmm6, %xmm9
	mulsd	.LC_weight_01(%rip), %xmm9
	movapd	%xmm7, %xmm10
	mulsd	.LC_weight_06(%rip), %xmm10
	movapd	%xmm8, %xmm11
	mulsd	.LC_weight_03(%rip), %xmm11

	movapd	%xmm9, %xmm12
	addsd	%xmm10, %xmm12
	addsd	%xmm11, %xmm12
	mulsd	-144(%rbp), %xmm9
	mulsd	-152(%rbp), %xmm10
	mulsd	-160(%rbp), %xmm11
	addsd	%xmm10, %xmm9
	addsd	%xmm11, %xmm9
	divsd	%xmm12, %xmm9
	movsd	%xmm9, -192(%rbp)

	# Weighted left-face value.
	movapd	%xmm6, %xmm9
	mulsd	.LC_weight_03(%rip), %xmm9
	movapd	%xmm7, %xmm10
	mulsd	.LC_weight_06(%rip), %xmm10
	movapd	%xmm8, %xmm11
	mulsd	.LC_weight_01(%rip), %xmm11

	movapd	%xmm9, %xmm12
	addsd	%xmm10, %xmm12
	addsd	%xmm11, %xmm12
	mulsd	-168(%rbp), %xmm9
	mulsd	-176(%rbp), %xmm10
	mulsd	-184(%rbp), %xmm11
	addsd	%xmm10, %xmm9
	addsd	%xmm11, %xmm9
	divsd	%xmm12, %xmm9
	movsd	%xmm9, -200(%rbp)

	# Mix with the cell value.
	movsd	-112(%rbp), %xmm15
	movsd	.LC_one(%rip), %xmm14
	subsd	%xmm15, %xmm14

	movsd	-192(%rbp), %xmm9
	mulsd	%xmm15, %xmm9
	movsd	-104(%rbp), %xmm10
	mulsd	%xmm14, %xmm10
	addsd	%xmm10, %xmm9

	movsd	-200(%rbp), %xmm11
	mulsd	%xmm15, %xmm11
	movsd	-104(%rbp), %xmm10
	mulsd	%xmm14, %xmm10
	addsd	%xmm10, %xmm11

	# Monotonicity test.
	movapd	%xmm9, %xmm12
	subsd	-104(%rbp), %xmm12
	movsd	-104(%rbp), %xmm13
	subsd	%xmm11, %xmm13
	mulsd	%xmm13, %xmm12
	xorpd	%xmm13, %xmm13
	ucomisd	%xmm13, %xmm12
	ja	.Lrecon_floors
	movsd	-104(%rbp), %xmm9
	movapd	%xmm9, %xmm11

.Lrecon_floors:
	testq	%r11, %r11
	jnz	.Lrecon_check_pressure
	maxsd	-64(%rbp), %xmm9
	maxsd	-64(%rbp), %xmm11
	jmp	.Lrecon_store

.Lrecon_check_pressure:
	cmpq	$4, %r11
	jne	.Lrecon_store
	maxsd	-72(%rbp), %xmm9
	maxsd	-72(%rbp), %xmm11

.Lrecon_store:
	movsd	%xmm11, (%rdx)
	movsd	%xmm9, 56(%rdx)
	addq	$8, %rax
	addq	$8, %rdx
	incq	%r11
	cmpq	$7, %r11
	jb	.Lrecon_var

	addq	$56, %r9
	addq	$112, %rdi
	incq	%r10
	cmpq	%rcx, %r10
	jb	.Lrecon_cell

	# Steps 3 and 4: Riemann fluxes and artificial viscosity.
	#
	# Left rho,u,v,w,p,a,E:  -216,-224,-232,-240,-248,-256,-264
	# Right rho,u,v,w,p,a,E: -272,-280,-288,-296,-304,-312,-320
	# SL,SR,qs,ps,S,r,S-qs:  -328,-336,-344,-352,-360,-368,-376
	# UL[5]: -416, UR[5]: -456
	# FL[5]: -496, FR[5]: -536
	xorl	%r10d, %r10d		# face f
	movq	%r13, %r11		# output pointer

.Lface_loop:
	movq	-96(%rbp), %rdi
	movq	%r10, %rax
	imulq	$112, %rax, %rax
	leaq	56(%rdi,%rax), %rdi	# right state of cell f-1
	leaq	56(%rdi), %rsi		# left state of cell f

	# A positive density or pressure below tiny suppresses step 3.
	movsd	(%rdi), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_check_rho_r
	ucomisd	-56(%rbp), %xmm0
	jb	.Lsolver_zero

.Ltiny_check_rho_r:
	movsd	(%rsi), %xmm0
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_check_p_l
	ucomisd	-56(%rbp), %xmm0
	jb	.Lsolver_zero

.Ltiny_check_p_l:
	movsd	32(%rdi), %xmm0
	ucomisd	%xmm1, %xmm0
	jbe	.Ltiny_check_p_r
	ucomisd	-56(%rbp), %xmm0
	jb	.Lsolver_zero

.Ltiny_check_p_r:
	movsd	32(%rsi), %xmm0
	ucomisd	%xmm1, %xmm0
	jbe	.Lsolver_active
	ucomisd	-56(%rbp), %xmm0
	jb	.Lsolver_zero

.Lsolver_active:
	# Left primitives, sound speed and total energy.
	movsd	(%rdi), %xmm0
	movsd	%xmm0, -216(%rbp)
	movsd	8(%rdi), %xmm0
	movsd	%xmm0, -224(%rbp)
	movsd	16(%rdi), %xmm0
	movsd	%xmm0, -232(%rbp)
	movsd	24(%rdi), %xmm0
	movsd	%xmm0, -240(%rbp)
	movsd	32(%rdi), %xmm0
	movsd	%xmm0, -248(%rbp)

	movsd	40(%rdi), %xmm5
	mulsd	-248(%rbp), %xmm5
	divsd	-216(%rbp), %xmm5
	sqrtsd	%xmm5, %xmm5
	movsd	%xmm5, -256(%rbp)

	movsd	-224(%rbp), %xmm5
	mulsd	%xmm5, %xmm5
	movsd	-232(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	-240(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	-216(%rbp), %xmm5
	mulsd	.LC_half(%rip), %xmm5
	addsd	48(%rdi), %xmm5
	movsd	%xmm5, -264(%rbp)

	# Right primitives, sound speed and total energy.
	movsd	(%rsi), %xmm0
	movsd	%xmm0, -272(%rbp)
	movsd	8(%rsi), %xmm0
	movsd	%xmm0, -280(%rbp)
	movsd	16(%rsi), %xmm0
	movsd	%xmm0, -288(%rbp)
	movsd	24(%rsi), %xmm0
	movsd	%xmm0, -296(%rbp)
	movsd	32(%rsi), %xmm0
	movsd	%xmm0, -304(%rbp)

	movsd	40(%rsi), %xmm5
	mulsd	-304(%rbp), %xmm5
	divsd	-272(%rbp), %xmm5
	sqrtsd	%xmm5, %xmm5
	movsd	%xmm5, -312(%rbp)

	movsd	-280(%rbp), %xmm5
	mulsd	%xmm5, %xmm5
	movsd	-288(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	-296(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	-272(%rbp), %xmm5
	mulsd	.LC_half(%rip), %xmm5
	addsd	48(%rsi), %xmm5
	movsd	%xmm5, -320(%rbp)

	# Left conserved vector and physical flux.
	movsd	-216(%rbp), %xmm0
	movsd	%xmm0, -416(%rbp)
	movapd	%xmm0, %xmm1
	mulsd	-224(%rbp), %xmm1
	movsd	%xmm1, -408(%rbp)
	movsd	%xmm1, -496(%rbp)

	movapd	%xmm1, %xmm2
	mulsd	-224(%rbp), %xmm2
	addsd	-248(%rbp), %xmm2
	movsd	%xmm2, -488(%rbp)

	movapd	%xmm1, %xmm2
	mulsd	-232(%rbp), %xmm2
	movsd	%xmm2, -480(%rbp)

	movapd	%xmm1, %xmm2
	mulsd	-240(%rbp), %xmm2
	movsd	%xmm2, -472(%rbp)

	movsd	-216(%rbp), %xmm0
	mulsd	-232(%rbp), %xmm0
	movsd	%xmm0, -400(%rbp)
	movsd	-216(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	movsd	%xmm0, -392(%rbp)

	movsd	-264(%rbp), %xmm0
	movsd	%xmm0, -384(%rbp)
	addsd	-248(%rbp), %xmm0
	mulsd	-224(%rbp), %xmm0
	movsd	%xmm0, -464(%rbp)

	# Right conserved vector and physical flux.
	movsd	-272(%rbp), %xmm0
	movsd	%xmm0, -456(%rbp)
	movapd	%xmm0, %xmm1
	mulsd	-280(%rbp), %xmm1
	movsd	%xmm1, -448(%rbp)
	movsd	%xmm1, -536(%rbp)

	movapd	%xmm1, %xmm2
	mulsd	-280(%rbp), %xmm2
	addsd	-304(%rbp), %xmm2
	movsd	%xmm2, -528(%rbp)

	movapd	%xmm1, %xmm2
	mulsd	-288(%rbp), %xmm2
	movsd	%xmm2, -520(%rbp)

	movapd	%xmm1, %xmm2
	mulsd	-296(%rbp), %xmm2
	movsd	%xmm2, -512(%rbp)

	movsd	-272(%rbp), %xmm0
	mulsd	-288(%rbp), %xmm0
	movsd	%xmm0, -440(%rbp)
	movsd	-272(%rbp), %xmm0
	mulsd	-296(%rbp), %xmm0
	movsd	%xmm0, -432(%rbp)

	movsd	-320(%rbp), %xmm0
	movsd	%xmm0, -424(%rbp)
	addsd	-304(%rbp), %xmm0
	mulsd	-280(%rbp), %xmm0
	movsd	%xmm0, -504(%rbp)

	# Davis wave-speed estimates.
	movsd	-224(%rbp), %xmm0
	subsd	-256(%rbp), %xmm0
	movsd	-280(%rbp), %xmm1
	subsd	-312(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -328(%rbp)

	movsd	-224(%rbp), %xmm0
	addsd	-256(%rbp), %xmm0
	movsd	-280(%rbp), %xmm1
	addsd	-312(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -336(%rbp)

	# Select hybrid HLL when requested next to a flagged shock.
	cmpq	$0, -48(%rbp)
	je	.Lnormal_solver
	movq	(%r15,%r10,8), %rax
	orq	8(%r15,%r10,8), %rax
	je	.Lnormal_solver

	xorpd	%xmm1, %xmm1
	movsd	-328(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_left_flux
	movsd	-336(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_right_flux

	xorl	%eax, %eax
.Lhll_loop:
	movsd	-336(%rbp), %xmm0
	mulsd	-496(%rbp,%rax), %xmm0
	movsd	-328(%rbp), %xmm1
	mulsd	-536(%rbp,%rax), %xmm1
	subsd	%xmm1, %xmm0

	movsd	-336(%rbp), %xmm2
	mulsd	-328(%rbp), %xmm2
	movsd	-456(%rbp,%rax), %xmm3
	subsd	-416(%rbp,%rax), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0

	movsd	-336(%rbp), %xmm4
	subsd	-328(%rbp), %xmm4
	divsd	%xmm4, %xmm0
	movsd	%xmm0, (%r11,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lhll_loop
	jmp	.Lviscosity

.Lnormal_solver:
	xorpd	%xmm1, %xmm1
	movsd	-328(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_left_flux

	# Contact speed qs.
	movsd	-336(%rbp), %xmm0
	subsd	-280(%rbp), %xmm0
	movapd	%xmm0, %xmm1
	mulsd	-448(%rbp), %xmm1

	movsd	-328(%rbp), %xmm2
	subsd	-224(%rbp), %xmm2
	movapd	%xmm2, %xmm3
	mulsd	-408(%rbp), %xmm3

	subsd	%xmm3, %xmm1
	addsd	-248(%rbp), %xmm1
	subsd	-304(%rbp), %xmm1

	movsd	-272(%rbp), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	-216(%rbp), %xmm4
	mulsd	%xmm2, %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm1
	movsd	%xmm1, -344(%rbp)

	# Star pressure ps.
	movsd	-344(%rbp), %xmm0
	subsd	-224(%rbp), %xmm0
	mulsd	%xmm0, %xmm4
	addsd	-248(%rbp), %xmm4
	movsd	%xmm4, -352(%rbp)

	movsd	-344(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lchoose_left_star

	movsd	-336(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lchoose_right_star
	jmp	.Lcopy_right_flux

.Lchoose_left_star:
	movsd	-328(%rbp), %xmm0
	movsd	%xmm0, -360(%rbp)
	movq	%rdi, %rcx
	leaq	-416(%rbp), %r8
	leaq	-496(%rbp), %r9
	jmp	.Lstar_flux

.Lchoose_right_star:
	movsd	-336(%rbp), %xmm0
	movsd	%xmm0, -360(%rbp)
	movq	%rsi, %rcx
	leaq	-456(%rbp), %r8
	leaq	-536(%rbp), %r9

.Lstar_flux:
	# r = (S-u)/(S-qs).
	movsd	-360(%rbp), %xmm0
	subsd	-344(%rbp), %xmm0
	movsd	%xmm0, -376(%rbp)
	movsd	-360(%rbp), %xmm1
	subsd	8(%rcx), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, -368(%rbp)

	# Star density, and mass flux.
	movsd	-368(%rbp), %xmm2
	mulsd	(%r8), %xmm2
	movsd	%xmm2, -192(%rbp)
	movapd	%xmm2, %xmm3
	subsd	(%r8), %xmm3
	mulsd	-360(%rbp), %xmm3
	addsd	(%r9), %xmm3
	movsd	%xmm3, (%r11)

	# Star x-momentum, and x-momentum flux.
	movsd	-192(%rbp), %xmm2
	mulsd	-344(%rbp), %xmm2
	subsd	8(%r8), %xmm2
	mulsd	-360(%rbp), %xmm2
	addsd	8(%r9), %xmm2
	movsd	%xmm2, 8(%r11)

	# Star y-momentum, and y-momentum flux.
	movsd	-368(%rbp), %xmm2
	mulsd	16(%r8), %xmm2
	subsd	16(%r8), %xmm2
	mulsd	-360(%rbp), %xmm2
	addsd	16(%r9), %xmm2
	movsd	%xmm2, 16(%r11)

	# Star z-momentum, and z-momentum flux.
	movsd	-368(%rbp), %xmm2
	mulsd	24(%r8), %xmm2
	subsd	24(%r8), %xmm2
	mulsd	-360(%rbp), %xmm2
	addsd	24(%r9), %xmm2
	movsd	%xmm2, 24(%r11)

	# Star energy, and energy flux.
	movsd	-352(%rbp), %xmm0
	mulsd	-344(%rbp), %xmm0
	movsd	32(%rcx), %xmm1
	mulsd	8(%rcx), %xmm1
	subsd	%xmm1, %xmm0
	divsd	-376(%rbp), %xmm0

	movsd	-368(%rbp), %xmm2
	mulsd	32(%r8), %xmm2
	addsd	%xmm0, %xmm2
	subsd	32(%r8), %xmm2
	mulsd	-360(%rbp), %xmm2
	addsd	32(%r9), %xmm2
	movsd	%xmm2, 32(%r11)
	jmp	.Lviscosity

.Lcopy_left_flux:
	leaq	-496(%rbp), %rax
	jmp	.Lcopy_flux

.Lcopy_right_flux:
	leaq	-536(%rbp), %rax

.Lcopy_flux:
	movsd	0(%rax), %xmm0
	movsd	%xmm0, 0(%r11)
	movsd	8(%rax), %xmm0
	movsd	%xmm0, 8(%r11)
	movsd	16(%rax), %xmm0
	movsd	%xmm0, 16(%r11)
	movsd	24(%rax), %xmm0
	movsd	%xmm0, 24(%r11)
	movsd	32(%rax), %xmm0
	movsd	%xmm0, 32(%r11)
	jmp	.Lviscosity

.Lsolver_zero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r11)
	movsd	%xmm0, 8(%r11)
	movsd	%xmm0, 16(%r11)
	movsd	%xmm0, 24(%r11)
	movsd	%xmm0, 32(%r11)

.Lviscosity:
	# Original q cells A=f-1 and B=f.
	movq	%r10, %rax
	imulq	$56, %rax, %rax
	leaq	168(%r12,%rax), %rdi
	leaq	56(%rdi), %rsi

	# nu = cvisc * max(uA-uB, 0).
	movsd	8(%rdi), %xmm0
	subsd	8(%rsi), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	-80(%rbp), %xmm0
	movsd	%xmm0, -192(%rbp)

	# Mass.
	movsd	(%rdi), %xmm1
	subsd	(%rsi), %xmm1
	mulsd	-192(%rbp), %xmm1
	addsd	0(%r11), %xmm1
	movsd	%xmm1, 0(%r11)

	# X-momentum.
	movsd	(%rdi), %xmm1
	mulsd	8(%rdi), %xmm1
	movsd	(%rsi), %xmm2
	mulsd	8(%rsi), %xmm2
	subsd	%xmm2, %xmm1
	mulsd	-192(%rbp), %xmm1
	addsd	8(%r11), %xmm1
	movsd	%xmm1, 8(%r11)

	# Y-momentum.
	movsd	(%rdi), %xmm1
	mulsd	16(%rdi), %xmm1
	movsd	(%rsi), %xmm2
	mulsd	16(%rsi), %xmm2
	subsd	%xmm2, %xmm1
	mulsd	-192(%rbp), %xmm1
	addsd	16(%r11), %xmm1
	movsd	%xmm1, 16(%r11)

	# Z-momentum.
	movsd	(%rdi), %xmm1
	mulsd	24(%rdi), %xmm1
	movsd	(%rsi), %xmm2
	mulsd	24(%rsi), %xmm2
	subsd	%xmm2, %xmm1
	mulsd	-192(%rbp), %xmm1
	addsd	24(%r11), %xmm1
	movsd	%xmm1, 24(%r11)

	# Conserved total energy of A.
	movsd	8(%rdi), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	(%rdi), %xmm1
	mulsd	.LC_half(%rip), %xmm1
	addsd	48(%rdi), %xmm1

	# Conserved total energy of B, in xmm2.
	movsd	8(%rsi), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	(%rsi), %xmm2
	mulsd	.LC_half(%rip), %xmm2
	addsd	48(%rsi), %xmm2

	subsd	%xmm2, %xmm1
	mulsd	-192(%rbp), %xmm1
	addsd	32(%r11), %xmm1
	movsd	%xmm1, 32(%r11)

	addq	$40, %r11
	incq	%r10
	cmpq	%r14, %r10
	jbe	.Lface_loop

	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section	.note.GNU-stack,"",@progbits
