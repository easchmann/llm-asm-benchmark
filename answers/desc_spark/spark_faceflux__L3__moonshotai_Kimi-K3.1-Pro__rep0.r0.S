```asm
	.section .rodata
	.p2align 4
.LC_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_zero:
	.double	0.0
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

	# Register arguments and floating-point arguments.
	movq	%rdi, %r14		# n
	movq	%rsi, %r12		# q
	movq	%rdx, %r15		# shock
	movq	%rcx, -48(%rbp)		# hybrid
	movq	%r8, %r13		# flux
	movsd	%xmm0, -56(%rbp)	# tiny
	movsd	%xmm1, -64(%rbp)	# smalldens
	movsd	%xmm2, -72(%rbp)	# smallpres
	movsd	%xmm3, -80(%rbp)	# cvisc

	# Allocate (n+2) flattening coefficients followed by (n+2)
	# reconstructed cells.  Each reconstructed cell contains seven
	# left-face values followed by seven right-face values.
	leaq	2(%r14), %rax
	movq	%rax, %rdx
	imulq	$120, %rax, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, -88(%rbp)		# coefficients
	shlq	$3, %rdx
	leaq	(%rsp,%rdx), %rax
	movq	%rax, -96(%rbp)		# reconstructed states

	#----------------------------------------------------------------
	# Step 1: flattening coefficients for cells -1 through n.
	#----------------------------------------------------------------
	xorl	%r10d, %r10d		# i = c + 1
	leaq	112(%r12), %rdi		# q cell j=-2 for the first c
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

	# max(abs(p[j+2] - p[j-2]), 1e-99).
	movsd	144(%rax), %xmm1
	subsd	-80(%rax), %xmm1
	andpd	.LC_absmask(%rip), %xmm1
	maxsd	.LC_flat_floor(%rip), %xmm1

	# beta in xmm2.
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	# z = d / (gamma[j] * p[j]).
	movsd	40(%rax), %xmm3
	mulsd	32(%rax), %xmm3
	divsd	%xmm3, %xmm0

	# A non-compressive cell has value one, which cannot lower
	# the running minimum.
	movsd	64(%rax), %xmm4		# u[j+1]
	ucomisd	-48(%rax), %xmm4	# compare with u[j-1]
	jae	.Lflatten_next_j

	# First value: clamp((0.85-beta)/0.1, 0, 1).
	movsd	.LC_flat_085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	.LC_flat_01(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5
	minsd	.LC_one(%rip), %xmm5

	# Second value: min(2*(0.75-z), 1).
	movsd	.LC_flat_075(%rip), %xmm6
	subsd	%xmm0, %xmm6
	mulsd	.LC_two(%rip), %xmm6
	minsd	.LC_one(%rip), %xmm6

	# Larger of the two, then minimum over the three cells.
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

	#----------------------------------------------------------------
	# Step 2: fifth-order reconstruction for all seven variables.
	#
	# Local storage:
	#   -104 s2,             -112 flattening coefficient
	#   -120/-128/-136 b1/b2/b3
	#   -144/-152/-160 right candidates 1/2/3
	#   -168/-176/-184 left  candidates 1/2/3
	#   -192/-200 weighted right/left values
	#----------------------------------------------------------------
	xorl	%r10d, %r10d		# i = c + 1
	leaq	168(%r12), %r9		# q cell c=-1
	movq	-96(%rbp), %rdi		# output cell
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

	# b1 = 13/12*(s0-2*s1+s2)^2
	#      + 1/4*(s0-4*s1+3*s2)^2.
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

	# b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2.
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

	# b3 = 13/12*(s2-2*s3+s4)^2
	#      + 1/4*(3*s2-4*s3+s4)^2.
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
	addsd	.LC_one(%rip), %xmm6	# c1

	movapd	%xmm5, %xmm7
	movsd	-128(%rbp), %xmm8
	addsd	.LC_recon_eps(%rip), %xmm8
	divsd	%xmm8, %xmm7
	addsd	.LC_one(%rip), %xmm7	# c2

	movapd	%xmm5, %xmm8
	movsd	-136(%rbp), %xmm9
	addsd	.LC_recon_eps(%rip), %xmm9
	divsd	%xmm9, %xmm8
	addsd	.LC_one(%rip), %xmm8	# c3

	# Right weights: 0.1*c1, 0.6*c2, 0.3*c3.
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

	# Left weights: 0.3*c1, 0.6*c2, 0.1*c3.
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

	# Mix both values with s2.
	movsd	-112(%rbp), %xmm15	# coefficient
	movsd	.LC_one(%rip), %xmm14
	subsd	%xmm15, %xmm14		# 1-coefficient

	movsd	-192(%rbp), %xmm9
	mulsd	%xmm15, %xmm9
	movsd	-104(%rbp), %xmm10
	mulsd	%xmm14, %xmm10
	addsd	%xmm10, %xmm9		# right

	movsd	-200(%rbp), %xmm11
	mulsd	%xmm15, %xmm11
	movsd	-104(%rbp), %xmm10
	mulsd	%xmm14, %xmm10
	addsd	%xmm10, %xmm11		# left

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
	movsd	%xmm11, (%rdx)		# left-face state
	movsd	%xmm9, 56(%rdx)		# right-face state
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

	#----------------------------------------------------------------
	# Steps 3 and 4: face fluxes and artificial viscosity.
	#
	# Scalar solver locals:
	#   left rho,u,v,w,p,a,E  : -216,-224,-232,-240,-248,-256,-264
	#   right rho,u,v,w,p,a,E : -272,-280,-288,-296,-304,-312,-320
	#   SL,SR,qs,ps,S,r,S-qs  : -328,-336,-344,-352,-360,-368,-376
	#   UL[5] at -416, UR[5] at -456
	#   FL[5] at -496, FR[5] at -536
	#----------------------------------------------------------------
	xorl	%r10d, %r10d		# face f
	movq	%r13, %r11		# current output flux

.Lface_loop:
	movq	-96(%rbp), %rdi
	movq	%r10, %rax
	imulq	$112, %rax, %rax
	leaq	56(%rdi,%rax), %rdi	# right state of cell f-1
	leaq	56(%rdi), %rsi		# left state of cell f

	# If any density or pressure is positive and below tiny,
	# the step-3 flux is zero.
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
	# Left sound speed and total energy.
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

	# Right sound speed and total energy.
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
	movsd	%xmm0, -416(%rbp)	# rho
	movapd	%xmm0, %xmm1
	mulsd	-224(%rbp), %xmm1	# rho*u
	movsd	%xmm1, -408(%rbp)
	movsd	%xmm1, -496(%rbp)

	movapd	%xmm1, %xmm2
	mulsd	-224(%rbp), %xmm2
	addsd	-248(%rbp), %xmm2
	movsd	%xmm2, -488(%rbp)	# rho*u*u+p

	movapd	%xmm1, %xmm2
	mulsd	-232(%rbp), %xmm2
	movsd	%xmm2, -480(%rbp)	# rho*u*v

	movapd	%xmm1, %xmm2
	mulsd	-240(%rbp), %xmm2
	movsd	%xmm2, -472(%rbp)	# rho*u*w

	movsd	-216(%rbp), %xmm0
	mulsd	-232(%rbp), %xmm0
	movsd	%xmm0, -400(%rbp)	# rho*v
	movsd	-216(%rbp), %xmm0
	mulsd	-240(%rbp), %xmm0
	movsd	%xmm0, -392(%rbp)	# rho*w

	movsd	-264(%rbp), %xmm0
	movsd	%xmm0, -384(%rbp)	# E
	addsd	-248(%rbp), %xmm0
	mulsd	-224(%rbp), %xmm0
	movsd	%xmm0, -464(%rbp)	# (E+p)*u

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

	# Davis wave speeds.
	movsd	-224(%rbp), %xmm0
	subsd	-256(%rbp), %xmm0
	movsd	-280(%rbp), %xmm1
	subsd	-312(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -328(%rbp)	# SL

	movsd	-224(%rbp), %xmm0
	addsd	-256(%rbp), %xmm0
	movsd	-280(%rbp), %xmm1
	addsd	-312(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -336(%rbp)	# SR

	# Hybrid mode uses HLL only next to a flagged shock.
	cmpq	$0, -48(%rbp)
	je	.Lnormal_solver
	movq	(%r15,%r10,8), %rax
	orq	8(%r15,%r10,8), %rax
	je	.Lnormal_solver

	# Hybrid HLL solver.
	xorpd	%xmm1, %xmm1
	movsd	-328(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_left_flux	# SL > 0
	movsd	-336(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_right_flux	# SR < 0

	xorl	%eax, %eax
.Lhll_loop:
	movsd	-336(%rbp), %xmm0
	mulsd	-496(%rbp,%rax), %xmm0	# SR*FL
	movsd	-328(%rbp), %xmm1
	mulsd	-536(%rbp,%rax), %xmm1	# SL*FR
	subsd	%xmm1, %xmm0

	movsd	-336(%rbp), %xmm2
	mulsd	-328(%rbp), %xmm2	# SR*SL
	movsd	-456(%rbp,%rax), %xmm3
	subsd	-416(%rbp,%rax), %xmm3	# UR-UL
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
	# Supersonic flow to the right.
	xorpd	%xmm1, %xmm1
	movsd	-328(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_left_flux	# SL >= 0

	# Contact speed qs.
	movsd	-336(%rbp), %xmm0
	subsd	-280(%rbp), %xmm0	# SR-uR
	movapd	%xmm0, %xmm1
	mulsd	-448(%rbp), %xmm1	# rhoR*uR*(SR-uR)

	movsd	-328(%rbp), %xmm2
	subsd	-224(%rbp), %xmm2	# SL-uL
	movapd	%xmm2, %xmm3
	mulsd	-408(%rbp), %xmm3	# rhoL*uL*(SL-uL)

	subsd	%xmm3, %xmm1
	addsd	-248(%rbp), %xmm1
	subsd	-304(%rbp), %xmm1	# numerator

	movsd	-272(%rbp), %xmm3
	mulsd	%xmm0, %xmm3		# rhoR*(SR-uR)
	movsd	-216(%rbp), %xmm4
	mulsd	%xmm2, %xmm4		# rhoL*(SL-uL)
	subsd	%xmm4, %xmm3		# denominator
	divsd	%xmm3, %xmm1
	movsd	%xmm1, -344(%rbp)	# qs

	# Star pressure ps.
	movsd	-344(%rbp), %xmm0
	subsd	-224(%rbp), %xmm0	# qs-uL
	mulsd	%xmm0, %xmm4
	addsd	-248(%rbp), %xmm4
	movsd	%xmm4, -352(%rbp)	# ps

	# Select the appropriate star region.
	movsd	-344(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lchoose_left_star	# qs >= 0

	movsd	-336(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lchoose_right_star	# qs < 0 and SR >= 0
	jmp	.Lcopy_right_flux	# SR < 0

.Lchoose_left_star:
	movsd	-328(%rbp), %xmm0
	movsd	%xmm0, -360(%rbp)	# S = SL
	movq	%rdi, %rcx		# selected primitive state
	leaq	-416(%rbp), %r8		# selected U
	leaq	-496(%rbp), %r9		# selected physical flux
	jmp	.Lstar_flux

.Lchoose_right_star:
	movsd	-336(%rbp), %xmm0
	movsd	%xmm0, -360(%rbp)	# S = SR
	movq	%rsi, %rcx
	leaq	-456(%rbp), %r8
	leaq	-536(%rbp), %r9

.Lstar_flux:
	# r = (S-u)/(S-qs).
	movsd	-360(%rbp), %xmm0
	subsd	-344(%rbp), %xmm0
	movsd	%xmm0, -376(%rbp)	# S-qs
	movsd	-360(%rbp), %xmm1
	subsd	8(%rcx), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, -368(%rbp)	# r

	# Star density and mass flux.
	movsd	-368(%rbp), %xmm2
	mulsd	(%r8), %xmm2
	movsd	%xmm2, -192(%rbp)	# rho*r
	movapd	%xmm2, %xmm3
	subsd	(%r8),
