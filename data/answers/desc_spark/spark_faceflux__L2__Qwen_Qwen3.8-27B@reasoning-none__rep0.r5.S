	.text
	.p2align 4
	.globl spark_faceflux

spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$800, %rsp

	# Save args
	movq	%rdi, -8(%rbp)		# n
	movq	%rsi, -16(%rbp)		# q
	movq	%rdx, -24(%rbp)		# shock
	movq	%rcx, -32(%rbp)		# hybrid
	movq	%r8, -40(%rbp)		# tiny
	movq	%r9, -48(%rbp)		# smalldens
	# stack args: smallpres at rbp, cvisc at rbp+8, flux at rbp+16
	movq	(%rbp), -56(%rbp)		# smallpres
	movq	8(%rbp), -64(%rbp)		# cvisc
	movq	16(%rbp), -72(%rbp)		# flux

	# Load pointers
	movq	-8(%rbp), %r10		# n
	movq	-16(%rbp), %r11		# q
	movq	-24(%rbp), %r12		# shock
	movq	-32(%rbp), %r13		# hybrid

	# Load doubles
	movsd	-40(%rbp), %xmm2	# tiny
	movsd	-48(%rbp), %xmm3	# smalldens
	movsd	-56(%rbp), %xmm4	# smallpres
	movsd	-64(%rbp), %xmm5	# cvisc

	# Constants
	movsd	$.LC_eta, %xmm6
	movsd	$.LC_085, %xmm7
	movsd	$.LC_075, %xmm8
	movsd	$.LC_1em36, %xmm9
	movsd	$.LC_1312, %xmm10
	movsd	$.LC_01, %xmm11
	movsd	$.LC_06, %xmm12
	movsd	$.LC_03, %xmm13
	movsd	$.LC_10, %xmm14
	pxor	%xmm15, %xmm15
	movsd	$.LC_13, %xmm16
	movsd	$.LC_76, %xmm17
	movsd	$.LC_116, %xmm18
	movsd	$.LC_56, %xmm19
	movsd	$.LC_m16, %xmm20
	movsd	$.LC_m76, %xmm21
	movsd	$.LC_05, %xmm22
	movsd	$.LC_025, %xmm23

	movq	$0, %rcx		# face f

.Lloop_test:
	cmpq	%r10, %rcx
	jge	.Ldone

	# f = %rcx, A = f-1, B = f
	leaq	4(%rcx), %rax
	imulq	$56, %rax
	addq	%r11, %rax
	movq	%rax, %rbx		# base of cell f

	# f~ for j = f-2, f-1, f, f+1
	movq	%rcx, %r14
	subq	$2, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -80(%rbp)

	movq	%rcx, %r14
	subq	$1, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -88(%rbp)

	movq	%rcx, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -96(%rbp)

	movq	%rcx, %r14
	addq	$1, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -104(%rbp)

	# f_A = min(f~_{f-2}, f~_{f-1}, f~_f)
	movsd	-80(%rbp), %xmm0
	movsd	-88(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -112(%rbp)

	# f_B = min(f~_{f-1}, f~_f, f~_{f+1})
	movsd	-88(%rbp), %xmm0
	movsd	-96(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-104(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -120(%rbp)

	# Reconstruction for 7 variables
	# Q+_A[v] at -128-8v, Q-_A[v] at -192-8v
	# Q+_B[v] at -256-8v, Q-_B[v] at -320-8v

	# v=0 (rho)
	movsd	-168(%rbx), %xmm0
	movsd	-112(%rbx), %xmm1
	movsd	-56(%rbx), %xmm2
	movsd	0(%rbx), %xmm3
	movsd	56(%rbx), %xmm4
	movsd	-112(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -128(%rbp)
	movsd	%xmm1, -192(%rbp)

	movsd	-112(%rbx), %xmm0
	movsd	-56(%rbx), %xmm1
	movsd	0(%rbx), %xmm2
	movsd	56(%rbx), %xmm3
	movsd	112(%rbx), %xmm4
	movsd	-120(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -256(%rbp)
	movsd	%xmm1, -320(%rbp)

	# v=1 (u)
	movsd	-160(%rbx), %xmm0
	movsd	-104(%rbx), %xmm1
	movsd	-48(%rbx), %xmm2
	movsd	8(%rbx), %xmm3
	movsd	64(%rbx), %xmm4
	movsd	-112(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -136(%rbp)
	movsd	%xmm1, -200(%rbp)

	movsd	-104(%rbx), %xmm0
	movsd	-48(%rbx), %xmm1
	movsd	8(%rbx), %xmm2
	movsd	64(%rbx), %xmm3
	movsd	120(%rbx), %xmm4
	movsd	-120(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -264(%rbp)
	movsd	%xmm1, -328(%rbp)

	# v=2 (v)
	movsd	-152(%rbx), %xmm0
	movsd	-96(%rbx), %xmm1
	movsd	-40(%rbx), %xmm2
	movsd	16(%rbx), %xmm3
	movsd	72(%rbx), %xmm4
	movsd	-112(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -144(%rbp)
	movsd	%xmm1, -208(%rbp)

	movsd	-96(%rbx), %xmm0
	movsd	-40(%rbx), %xmm1
	movsd	16(%rbx), %xmm2
	movsd	72(%rbx), %xmm3
	movsd	128(%rbx), %xmm4
	movsd	-120(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -272(%rbp)
	movsd	%xmm1, -336(%rbp)

	# v=3 (w)
	movsd	-144(%rbx), %xmm0
	movsd	-88(%rbx), %xmm1
	movsd	-32(%rbx), %xmm2
	movsd	24(%rbx), %xmm3
	movsd	80(%rbx), %xmm4
	movsd	-112(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -152(%rbp)
	movsd	%xmm1, -216(%rbp)

	movsd	-88(%rbx), %xmm0
	movsd	-32(%rbx), %xmm1
	movsd	24(%rbx), %xmm2
	movsd	80(%rbx), %xmm3
	movsd	136(%rbx), %xmm4
	movsd	-120(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -280(%rbp)
	movsd	%xmm1, -344(%rbp)

	# v=4 (p)
	movsd	-136(%rbx), %xmm0
	movsd	-80(%rbx), %xmm1
	movsd	-24(%rbx), %xmm2
	movsd	32(%rbx), %xmm3
	movsd	88(%rbx), %xmm4
	movsd	-112(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -160(%rbp)
	movsd	%xmm1, -224(%rbp)

	movsd	-80(%rbx), %xmm0
	movsd	-24(%rbx), %xmm1
	movsd	32(%rbx), %xmm2
	movsd	88(%rbx), %xmm3
	movsd	144(%rbx), %xmm4
	movsd	-120(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -288(%rbp)
	movsd	%xmm1, -352(%rbp)

	# v=5 (gamma)
	movsd	-128(%rbx), %xmm0
	movsd	-72(%rbx), %xmm1
	movsd	-16(%rbx), %xmm2
	movsd	40(%rbx), %xmm3
	movsd	96(%rbx), %xmm4
	movsd	-112(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -168(%rbp)
	movsd	%xmm1, -232(%rbp)

	movsd	-72(%rbx), %xmm0
	movsd	-16(%rbx), %xmm1
	movsd	40(%rbx), %xmm2
	movsd	96(%rbx), %xmm3
	movsd	152(%rbx), %xmm4
	movsd	-120(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -296(%rbp)
	movsd	%xmm1, -360(%rbp)

	# v=6 (eps)
	movsd	-120(%rbx), %xmm0
	movsd	-64(%rbx), %xmm1
	movsd	-8(%rbx), %xmm2
	movsd	48(%rbx), %xmm3
	movsd	104(%rbx), %xmm4
	movsd	-112(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -176(%rbp)
	movsd	%xmm1, -240(%rbp)

	movsd	-64(%rbx), %xmm0
	movsd	-8(%rbx), %xmm1
	movsd	48(%rbx), %xmm2
	movsd	104(%rbx), %xmm3
	movsd	160(%rbx), %xmm4
	movsd	-120(%rbp), %xmm5
	call	.Lrecon
	movsd	%xmm0, -304(%rbp)
	movsd	%xmm1, -368(%rbp)

	# Load face states
	movsd	-128(%rbp), %xmm0	# rho_L
	movsd	-136(%rbp), %xmm1	# u_L
	movsd	-144(%rbp), %xmm2	# v_L
	movsd	-152(%rbp), %xmm3	# w_L
	movsd	-160(%rbp), %xmm4	# p_L
	movsd	-168(%rbp), %xmm5	# gamma_L
	movsd	-176(%rbp), %xmm6	# eps_L

	movsd	-320(%rbp), %xmm7	# rho_R
	movsd	-328(%rbp), %xmm8	# u_R
	movsd	-336(%rbp), %xmm9	# v_R
	movsd	-344(%rbp), %xmm10	# w_R
	movsd	-352(%rbp), %xmm11	# p_R
	movsd	-360(%rbp), %xmm12	# gamma_R
	movsd	-368(%rbp), %xmm13	# eps_R

	# Clamp rho and p
	movsd	-48(%rbp), %xmm14
	ucomisd	%xmm14, %xmm0
	jbe	.Luse_rho_L
	movsd	%xmm14, %xmm0
.Luse_rho_L:
	ucomisd	%xmm14, %xmm7
	jbe	.Luse_rho_R
	movsd	%xmm14, %xmm7
.Luse_rho_R:

	movsd	-56(%rbp), %xmm14
	ucomisd	%xmm14, %xmm4
	jbe	.Luse_p_L
	movsd	%xmm14, %xmm4
.Luse_p_L:
	ucomisd	%xmm14, %xmm11
	jbe	.Luse_p_R
	movsd	%xmm14, %xmm11
.Luse_p_R:

	# H = shock_A != 0 or shock_B != 0
	movq	%rcx, %rax
	movq	(%r12, %rax, 8), %rax
	testq	%rax, %rax
	jne	.Lshock_set
	addq	$1, %rax
	movq	(%r12, %rax, 8), %rax
	testq	%rax, %rax
	jne	.Lshock_set
	movq	$0, %r15
	jmp	.Lshock_done
.Lshock_set:
	movq	$1, %r15
.Lshock_done:

	# Zero Riemann check
	movsd	-40(%rbp), %xmm14
	ucomisd	%xmm15, %xmm0
	jbe	.Lcheck_rho_R
	ucomisd	%xmm0, %xmm14
	jbe	.Lzero_riemann
.Lcheck_rho_R:
	ucomisd	%xmm15, %xmm7
	jbe	.Lcheck_p_L
	ucomisd	%xmm7, %xmm14
	jbe	.Lzero_riemann
.Lcheck_p_L:
	ucomisd	%xmm15, %xmm4
	jbe	.Lcheck_p_R
	ucomisd	%xmm4, %xmm14
	jbe	.Lzero_riemann
.Lcheck_p_R:
	ucomisd	%xmm15, %xmm11
	jbe	.Ldo_riemann
	ucomisd	%xmm11, %xmm14
	jbe	.Lzero_riemann
.Ldo_riemann:

	# Sound speeds
	movsd	%xmm5, %xmm14
	mulsd	%xmm4, %xmm14
	divsd	%xmm0, %xmm14
	sqrtsd	%xmm14, %xmm14
	movsd	%xmm14, -376(%rbp)

	movsd	%xmm12, %xmm14
	mulsd	%xmm11, %xmm14
	divsd	%xmm7, %xmm14
	sqrtsd	%xmm14, %xmm14
	movsd	%xmm14, -384(%rbp)

	# S_L, S_R
	movsd	%xmm1, %xmm14
	subsd	-376(%rbp), %xmm14
	movsd	%xmm8, %xmm15
	subsd	-384(%rbp), %xmm15
	minsd	%xmm15, %xmm14
	movsd	%xmm14, -392(%rbp)

	movsd	%xmm1, %xmm14
	addsd	-376(%rbp), %xmm14
	movsd	%xmm8, %xmm15
	addsd	-384(%rbp), %xmm15
	maxsd	%xmm15, %xmm14
	movsd	%xmm14, -400(%rbp)

	# E_L, E_R
	movsd	%xmm1, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm2, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	-128(%rbp), %xmm15
	mulsd	%xmm14, %xmm15
	movsd	$.LC_05, %xmm14
	mulsd	%xmm15, %xmm14
	addsd	%xmm6, %xmm14
	movsd	%xmm14, -408(%rbp)

	movsd	%xmm8, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm9, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm10, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	-320(%rbp), %xmm15
	mulsd	%xmm14, %xmm15
	movsd	$.LC_05, %xmm14
	mulsd	%xmm15, %xmm14
	addsd	%xmm13, %xmm14
	movsd	%xmm14, -416(%rbp)

	# Hybrid check
	testq	%r13, %r13
	jne	.Lhybrid_check

	# Standard Riemann
	movsd	-392(%rbp), %xmm14
	ucomisd	%xmm15, %xmm14
	jbe	.Lsel_FL

	movsd	-320(%rbp), %xmm14
	movsd	-328(%rbp), %xmm15
	movsd	-400(%rbp), %xmm16
	subsd	%xmm15, %xmm16
	mulsd	%xmm16, %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-128(%rbp), %xmm17
	movsd	-136(%rbp), %xmm18
	movsd	-392(%rbp), %xmm19
	subsd	%xmm18, %xmm19
	mulsd	%xmm19, %xmm18
	mulsd	%xmm18, %xmm17
	subsd	%xmm17, %xmm14
	movsd	-160(%rbp), %xmm17
	movsd	-352(%rbp), %xmm18
	subsd	%xmm18, %xmm17
	addsd	%xmm17, %xmm14

	movsd	-320(%rbp), %xmm17
	movsd	-400(%rbp), %xmm18
	movsd	-328(%rbp), %xmm19
	subsd	%xmm19, %xmm18
	mulsd	%xmm18, %xmm17
	movsd	-128(%rbp), %xmm19
	movsd	-392(%rbp), %xmm17
	movsd	-136(%rbp), %xmm18
	subsd	%xmm18, %xmm17
	mulsd	%xmm17, %xmm19
	subsd	%xmm19, %xmm17
	divsd	%xmm17, %xmm14
	movsd	%xmm14, -424(%rbp)

	movsd	-392(%rbp), %xmm14
	movsd	-136(%rbp), %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm14, -432(%rbp)
	movsd	-392(%rbp), %xmm14
	subsd	-424(%rbp), %xmm14
	movsd	%xmm14, -440(%rbp)

	movsd	-400(%rbp), %xmm14
	movsd	-328(%rbp), %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm14, -448(%rbp)
	movsd	-400(%rbp), %xmm14
	subsd	-424(%rbp), %xmm14
	movsd	%xmm14, -456(%rbp)

	movsd	-128(%rbp), %xmm14
	movsd	-432(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-424(%rbp), %xmm15
	movsd	-136(%rbp), %xmm16
	subsd	%xmm16, %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-160(%rbp), %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -464(%rbp)

	movsd	-128(%rbp), %xmm14
	movsd	-432(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	divsd	-440(%rbp), %xmm14
	movsd	%xmm14, -472(%rbp)
	movsd	-472(%rbp), %xmm14
	movsd	-424(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -480(%rbp)
	movsd	-128(%rbp), %xmm14
	movsd	-144(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-432(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	divsd	-440(%rbp), %xmm14
	movsd	%xmm14, -488(%rbp)
	movsd	-128(%rbp), %xmm14
	movsd	-152(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-432(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	divsd	-440(%rbp), %xmm14
	movsd	%xmm14, -496(%rbp)
	movsd	-408(%rbp), %xmm14
	movsd	-432(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-464(%rbp), %xmm15
	addsd	%xmm15, %xmm14
	movsd	-160(%rbp), %xmm15
	movsd	-136(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	subsd	%xmm15, %xmm14
	divsd	-440(%rbp), %xmm14
	movsd	%xmm14, -504(%rbp)

	movsd	-320(%rbp), %xmm14
	movsd	-448(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	divsd	-456(%rbp), %xmm14
	movsd	%xmm14, -512(%rbp)
	movsd	-512(%rbp), %xmm14
	movsd	-424(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -520(%rbp)
	movsd	-320(%rbp), %xmm14
	movsd	-336(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-448(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	divsd	-456(%rbp), %xmm14
	movsd	%xmm14, -528(%rbp)
	movsd	-320(%rbp), %xmm14
	movsd	-344(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-448(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	divsd	-456(%rbp), %xmm14
	movsd	%xmm14, -536(%rbp)
	movsd	-416(%rbp), %xmm14
	movsd	-448(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-464(%rbp), %xmm15
	addsd	%xmm15, %xmm14
	movsd	-352(%rbp), %xmm15
	movsd	-328(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	subsd	%xmm15, %xmm14
	divsd	-456(%rbp), %xmm14
	movsd	%xmm14, -544(%rbp)

	# F_L
	movsd	-128(%rbp), %xmm14
	movsd	-136(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -552(%rbp)
	movsd	-552(%rbp), %xmm14
	movsd	-136(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-160(%rbp), %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -560(%rbp)
	movsd	-552(%rbp), %xmm14
	movsd	-144(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -568(%rbp)
	movsd	-552(%rbp), %xmm14
	movsd	-152(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -576(%rbp)
	movsd	-408(%rbp), %xmm14
	movsd	-160(%rbp), %xmm15
	addsd	%xmm15, %xmm14
	movsd	-136(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -584(%rbp)

	# F_R
	movsd	-320(%rbp), %xmm14
	movsd	-328(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -592(%rbp)
	movsd	-592(%rbp), %xmm14
	movsd	-328(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	-352(%rbp), %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -600(%rbp)
	movsd	-592(%rbp), %xmm14
	movsd	-336(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -608(%rbp)
	movsd	-592(%rbp), %xmm14
	movsd	-344(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -616(%rbp)
	movsd	-416(%rbp), %xmm14
	movsd	-352(%rbp), %xmm15
	addsd	%xmm15, %xmm14
	movsd	-328(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm14, -624(%rbp)

	# Select
	movsd	-424(%rbp), %xmm14
	ucomisd	%xmm15, %xmm14
	jb	.Lsel_FR_mix

	# q* >= 0: F_L + S_L*(U*_L - U_L)
	movsd	-552(%rbp), %xmm14
	movsd	-472(%rbp), %xmm15
	movsd	-128(%rbp), %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -632(%rbp)
	movsd	-560(%rbp), %xmm14
	movsd	-480(%rbp), %xmm15
	movsd	-128(%rbp), %xmm16
	movsd	-136(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -640(%rbp)
	movsd	-568(%rbp), %xmm14
	movsd	-488(%rbp), %xmm15
	movsd	-128(%rbp), %xmm16
	movsd	-144(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -648(%rbp)
	movsd	-576(%rbp), %xmm14
	movsd	-496(%rbp), %xmm15
	movsd	-128(%rbp), %xmm16
	movsd	-152(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -656(%rbp)
	movsd	-584(%rbp), %xmm14
	movsd	-504(%rbp), %xmm15
	movsd	-408(%rbp), %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -664(%rbp)
	jmp	.Lfinish

.Lsel_FR_mix:
	movsd	-400(%rbp), %xmm14
	ucomisd	%xmm15, %xmm14
	jb	.Lsel_FR

	# S_R >= 0: F_R + S_R*(U*_R - U_R)
	movsd	-592(%rbp), %xmm14
	movsd	-512(%rbp), %xmm15
	movsd	-320(%rbp), %xmm16
	subsd	%xmm16, %xmm15
	movsd	-400(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -632(%rbp)
	movsd	-600(%rbp), %xmm14
	movsd	-520(%rbp), %xmm15
	movsd	-320(%rbp), %xmm16
	movsd	-328(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm15
	movsd	-400(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -640(%rbp)
	movsd	-608(%rbp), %xmm14
	movsd	-528(%rbp), %xmm15
	movsd	-320(%rbp), %xmm16
	movsd	-336(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm15
	movsd	-400(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -648(%rbp)
	movsd	-616(%rbp), %xmm14
	movsd	-536(%rbp), %xmm15
	movsd	-320(%rbp), %xmm16
	movsd	-344(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm15
	movsd	-400(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -656(%rbp)
	movsd	-624(%rbp), %xmm14
	movsd	-544(%rbp), %xmm15
	movsd	-416(%rbp), %xmm16
	subsd	%xmm16, %xmm15
	movsd	-400(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -664(%rbp)
	jmp	.Lfinish

.Lsel_FR:
	movsd	-592(%rbp), %xmm14
	movsd	%xmm14, -632(%rbp)
	movsd	-600(%rbp), %xmm14
	movsd	%xmm14, -640(%rbp)
	movsd	-608(%rbp), %xmm14
	movsd	%xmm14, -648(%rbp)
	movsd	-616(%rbp), %xmm14
	movsd	%xmm14, -656(%rbp)
	movsd	-624(%rbp), %xmm14
	movsd	%xmm14, -664(%rbp)
	jmp	.Lfinish

.Lsel_FL:
	movsd	-552(%rbp), %xmm14
	movsd	%xmm14, -632(%rbp)
	movsd	-560(%rbp), %xmm14
	movsd	%xmm14, -640(%rbp)
	movsd	-568(%rbp), %xmm14
	movsd	%xmm14, -648(%rbp)
	movsd	-576(%rbp), %xmm14
	movsd	%xmm14, -656(%rbp)
	movsd	-584(%rbp), %xmm14
	movsd	%xmm14, -664(%rbp)
	jmp	.Lfinish

.Lhybrid_check:
	testq	%r15, %r15
	jz	.Ldo_std
	movsd	-392(%rbp), %xmm14
	ucomisd	%xmm15, %xmm14
	jbe	.Lhyb_mix
	jmp	.Lsel_FL
.Ldo_std:
	movsd	-392(%rbp), %xmm14
	ucomisd	%xmm15, %xmm14
	jbe	.Lsel_FL
	movsd	-424(%rbp), %xmm14
	ucomisd	%xmm15, %xmm14
	jb	.Lsel_FR_mix
	movsd	-552(%rbp), %xmm14
	movsd	-472(%rbp), %xmm15
	movsd	-128(%rbp), %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -632(%rbp)
	movsd	-560(%rbp), %xmm14
	movsd	-480(%rbp), %xmm15
	movsd	-128(%rbp), %xmm16
	movsd	-136(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -640(%rbp)
	movsd	-568(%rbp), %xmm14
	movsd	-488(%rbp), %xmm15
	movsd	-128(%rbp), %xmm16
	movsd	-144(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -648(%rbp)
	movsd	-576(%rbp), %xmm14
	movsd	-496(%rbp), %xmm15
	movsd	-128(%rbp), %xmm16
	movsd	-152(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -656(%rbp)
	movsd	-584(%rbp), %xmm14
	movsd	-504(%rbp), %xmm15
	movsd	-408(%rbp), %xmm16
	subsd	%xmm16, %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -664(%rbp)
	jmp	.Lfinish

.Lhyb_mix:
	movsd	-400(%rbp), %xmm14
	ucomisd	%xmm15, %xmm14
	jge	.Lhyb_FR
	jmp	.Lsel_FR
.Lhyb_FR:
	# (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L)
	movsd	-400(%rbp), %xmm14
	movsd	-392(%rbp), %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm14, -672(%rbp)
	movsd	-400(%rbp), %xmm15
	movsd	-392(%rbp), %xmm16
	mulsd	%xmm16, %xmm15

	movsd	-400(%rbp), %xmm14
	movsd	-552(%rbp), %xmm16
	mulsd	%xmm16, %xmm14
	movsd	-392(%rbp), %xmm16
	movsd	-592(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm14
	movsd	-320(%rbp), %xmm16
	movsd	-128(%rbp), %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	divsd	-672(%rbp), %xmm14
	movsd	%xmm14, -632(%rbp)

	movsd	-400(%rbp), %xmm14
	movsd	-560(%rbp), %xmm16
	mulsd	%xmm16, %xmm14
	movsd	-392(%rbp), %xmm16
	movsd	-600(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm14
	movsd	-320(%rbp), %xmm16
	movsd	-328(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	movsd	-128(%rbp), %xmm17
	movsd	-136(%rbp), %xmm18
	mulsd	%xmm18, %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	divsd	-672(%rbp), %xmm14
	movsd	%xmm14, -640(%rbp)

	movsd	-400(%rbp), %xmm14
	movsd	-568(%rbp), %xmm16
	mulsd	%xmm16, %xmm14
	movsd	-392(%rbp), %xmm16
	movsd	-608(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm14
	movsd	-320(%rbp), %xmm16
	movsd	-336(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	movsd	-128(%rbp), %xmm17
	movsd	-144(%rbp), %xmm18
	mulsd	%xmm18, %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	divsd	-672(%rbp), %xmm14
	movsd	%xmm14, -648(%rbp)

	movsd	-400(%rbp), %xmm14
	movsd	-576(%rbp), %xmm16
	mulsd	%xmm16, %xmm14
	movsd	-392(%rbp), %xmm16
	movsd	-616(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm14
	movsd	-320(%rbp), %xmm16
	movsd	-344(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	movsd	-128(%rbp), %xmm17
	movsd	-152(%rbp), %xmm18
	mulsd	%xmm18, %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	divsd	-672(%rbp), %xmm14
	movsd	%xmm14, -656(%rbp)

	movsd	-400(%rbp), %xmm14
	movsd	-584(%rbp), %xmm16
	mulsd	%xmm16, %xmm14
	movsd	-392(%rbp), %xmm16
	movsd	-624(%rbp), %xmm17
	mulsd	%xmm17, %xmm16
	subsd	%xmm16, %xmm14
	movsd	-416(%rbp), %xmm16
	movsd	-408(%rbp), %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	divsd	-672(%rbp), %xmm14
	movsd	%xmm14, -664(%rbp)
	jmp	.Lfinish

.Lzero_riemann:
	pxor	%xmm0, %xmm0
	movsd	%xmm0, -632(%rbp)
	movsd	%xmm0, -640(%rbp)
	movsd	%xmm0, -648(%rbp)
	movsd	%xmm0, -656(%rbp)
	movsd	%xmm0, -664(%rbp)
	jmp	.Lvisc

.Lfinish:
	jmp	.Lvisc

.Lvisc:
	# nu = cvisc * max(u_A - u_B, 0)
	movsd	-48(%rbx), %xmm0
	movsd	8(%rbx), %xmm1
	subsd	%xmm1, %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Lnu0
	movsd	-64(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	jmp	.Lnud
.Lnu0:
	pxor	%xmm1, %xmm1
.Lnud:
	movsd	%xmm1, -672(%rbp)

	# W_A
	movsd	-56(%rbx), %xmm0
	movsd	-48(%rbx), %xmm2
	movsd	-40(%rbx), %xmm3
	movsd	-32(%rbx), %xmm4
	movsd	-8(%rbx), %xmm6
	movsd	%xmm2, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	$.LC_05, %xmm15
	mulsd	%xmm14, %xmm15
	mulsd	%xmm0, %xmm15
	addsd	%xmm6, %xmm15
	movsd	%xmm15, -680(%rbp)
	movsd	%xmm0, %xmm14
	mulsd	%xmm2, %xmm14
	movsd	%xmm14, -688(%rbp)
	movsd	%xmm0, -696(%rbp)
	movsd	%xmm0, %xmm14
	mulsd	%xmm3, %xmm14
	movsd	%xmm14, -704(%rbp)
	movsd	%xmm0, %xmm14
	mulsd	%xmm4, %xmm14
	movsd	%xmm14, -712(%rbp)

	# W_B
	movsd	0(%rbx), %xmm0
	movsd	8(%rbx), %xmm2
	movsd	16(%rbx), %xmm3
	movsd	24(%rbx), %xmm4
	movsd	48(%rbx), %xmm6
	movsd	%xmm2, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	$.LC_05, %xmm15
	mulsd	%xmm14, %xmm15
	mulsd	%xmm0, %xmm15
	addsd	%xmm6, %xmm15
	movsd	%xmm15, -720(%rbp)
	movsd	%xmm0, %xmm14
	mulsd	%xmm2, %xmm14
	movsd	%xmm14, -728(%rbp)
	movsd	%xmm0, -736(%rbp)
	movsd	%xmm0, %xmm14
	mulsd	%xmm3, %xmm14
	movsd	%xmm14, -744(%rbp)
	movsd	%xmm0, %xmm14
	mulsd	%xmm4, %xmm14
	movsd	%xmm14, -752(%rbp)

	# F^v = F^R + nu*(W_A - W_B)
	movsd	-672(%rbp), %xmm14
	movsd	-632(%rbp), %xmm15
	movsd	-696(%rbp), %xmm16
	movsd	-736(%rbp), %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -760(%rbp)
	movsd	-640(%rbp), %xmm15
	movsd	-688(%rbp), %xmm16
	movsd	-728(%rbp), %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -768(%rbp)
	movsd	-648(%rbp), %xmm15
	movsd	-704(%rbp), %xmm16
	movsd	-744(%rbp), %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -776(%rbp)
	movsd	-656(%rbp), %xmm15
	movsd	-712(%rbp), %xmm16
	movsd	-752(%rbp), %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -784(%rbp)
	movsd	-664(%rbp), %xmm15
	movsd	-680(%rbp), %xmm16
	movsd	-720(%rbp), %xmm17
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -792(%rbp)

	# Write flux
	movq	-72(%rbp), %rax
	leaq	40*(%rcx), %rdx
	movsd	-760(%rbp), (%rax, %rdx)
	movsd	-768(%rbp), 8(%rax, %rdx)
	movsd	-776(%rbp), 16(%rax, %rdx)
	movsd	-784(%rbp), 24(%rax, %rdx)
	movsd	-792(%rbp), 32(%rax, %rdx)

	addq	$1, %rcx
	jmp	.Lloop_test

.Ldone:
	leaveq
	ret

.Lcompute_f_tilde:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp
	movq	%r14, %r12
	leaq	4(%r12), %r12
	imulq	$56, %r12
	addq	%r11, %r12
	movsd	64(%r12), %xmm0
	movsd	-48(%r12), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lft_ne
	movsd	$.LC_10, %xmm0
	jmp	.Lft_done
.Lft_ne:
	movsd	88(%r12), %xmm0
	movsd	-24(%r12), %xmm1
	subsd	%xmm1, %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Lft_dp
	movapd	%xmm15, %xmm1
	subpd	%xmm0, %xmm1
	movapd	%xmm1, %xmm0
.Lft_dp:
	movsd	%xmm0, -8(%rsp)
	movsd	144(%r12), %xmm1
	movsd	-80(%r12), %xmm2
	subsd	%xmm2, %xmm1
	ucomisd	%xmm15, %xmm1
	jbe	.Lft_dp2
	movapd	%xmm15, %xmm2
	subpd	%xmm1, %xmm2
	movapd	%xmm2, %xmm1
.Lft_dp2:
	movsd	$.LC_eta, %xmm2
	maxsd	%xmm1, %xmm2
	movsd	-8(%rsp), %xmm1
	divsd	%xmm2, %xmm1
	movsd	%xmm1, -16(%rsp)
	movsd	40(%r12), %xmm2
	movsd	32(%r12), %xmm3
	mulsd	%xmm3, %xmm2
	movsd	-8(%rsp), %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, -24(%rsp)
	movsd	-16(%rsp), %xmm2
	movsd	$.LC_085, %xmm7
	subsd	%xmm2, %xmm7
	movsd	$.LC_01, %xmm11
	divsd	%xmm11, %xmm7
	movsd	$.LC_10, %xmm2
	minsd	%xmm7, %xmm2
	maxsd	%xmm15, %xmm2
	movsd	%xmm2, -32(%rsp)
	movsd	-24(%rsp), %xmm2
	movsd	$.LC_075, %xmm8
	subsd	%xmm2, %xmm8
	movsd	$.LC_05, %xmm3
	divsd	%xmm3, %xmm8
	movsd	$.LC_10, %xmm3
	minsd	%xmm8, %xmm3
	movsd	-32(%rsp), %xmm2
	maxsd	%xmm3, %xmm2
	movapd	%xmm2, %xmm0
.Lft_done:
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

.Lrecon:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$256, %rsp
	movsd	%xmm0, -8(%rsp)
	movsd	%xmm1, -16(%rsp)
	movsd	%xmm2, -24(%rsp)
	movsd	%xmm3, -32(%rsp)
	movsd	%xmm4, -40(%rsp)
	movsd	%xmm5, -48(%rsp)
	movsd	-8(%rsp), %xmm0
	movsd	$.LC_13, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-16(%rsp), %xmm2
	movsd	$.LC_m76, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	-24(%rsp), %xmm2
	movsd	$.LC_116, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -56(%rsp)
	movsd	-16(%rsp), %xmm0
	movsd	$.LC_m16, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-24(%rsp), %xmm2
	movsd	$.LC_56, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	-32(%rsp), %xmm2
	movsd	$.LC_13, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -64(%rsp)
	movsd	-24(%rsp), %xmm0
	movsd	$.LC_13, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-32(%rsp), %xmm2
	movsd	$.LC_56, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	-40(%rsp), %xmm2
	movsd	$.LC_m16, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -72(%rsp)
	movsd	-8(%rsp), %xmm0
	movsd	$.LC_m16, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-16(%rsp), %xmm2
	movsd	$.LC_56, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	-24(%rsp), %xmm2
	movsd	$.LC_13, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -80(%rsp)
	movsd	-16(%rsp), %xmm0
	movsd	$.LC_13, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-24(%rsp), %xmm2
	movsd	$.LC_56, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	-32(%rsp), %xmm2
	movsd	$.LC_m16, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -88(%rsp)
	movsd	-24(%rsp), %xmm0
	movsd	$.LC_116, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-32(%rsp), %xmm2
	movsd	$.LC_m76, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	-40(%rsp), %xmm2
	movsd	$.LC_13, %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -96(%rsp)
	movsd	-8(%rsp), %xmm0
	movsd	-16(%rsp), %xmm1
	movsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-24(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	$.LC_1312, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	-8(%rsp), %xmm1
	movsd	-16(%rsp), %xmm2
	movsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm1
	movsd	-24(%rsp), %xmm2
	movsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, %xmm2
	mulsd	%xmm2, %xmm1
	movsd	$.LC_025, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -104(%rsp)
	movsd	-16(%rsp), %xmm0
	movsd	-24(%rsp), %xmm1
	movsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-32(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	$.LC_1312, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	-16(%rsp), %xmm1
	movsd	-32(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	movsd	%xmm1, %xmm2
	mulsd	%xmm2, %xmm1
	movsd	$.LC_025, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -112(%rsp)
	movsd	-24(%rsp), %xmm0
	movsd	-32(%rsp), %xmm1
	movsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-40(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	$.LC_1312, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	-24(%rsp), %xmm1
	movsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm1
	addsd	%xmm2, %xmm1
	movsd	-32(%rsp), %xmm2
	movsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm1
	movsd	-40(%rsp), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, %xmm2
	mulsd	%xmm2, %xmm1
	movsd	$.LC_025, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -120(%rsp)
	movsd	-104(%rsp), %xmm0
	movsd	-120(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Ltau5p
	movapd	%xmm15, %xmm1
	subpd	%xmm0, %xmm1
	movapd	%xmm1, %xmm0
.Ltau5p:
	movsd	%xmm0, -128(%rsp)
	movsd	-128(%rsp), %xmm0
	movsd	-104(%rsp), %xmm1
	movsd	$.LC_1em36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_01, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -136(%rsp)
	movsd	-128(%rsp), %xmm0
	movsd	-112(%rsp), %xmm1
	movsd	$.LC_1em36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_06, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -144(%rsp)
	movsd	-128(%rsp), %xmm0
	movsd	-120(%rsp), %xmm1
	movsd	$.LC_1em36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_03, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -152(%rsp)
	movsd	-136(%rsp), %xmm0
	movsd	-144(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-152(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -160(%rsp)
	movsd	-136(%rsp), %xmm0
	divsd	-160(%rsp), %xmm0
	movsd	%xmm0, -168(%rsp)
	movsd	-144(%rsp), %xmm0
	divsd	-160(%rsp), %xmm0
	movsd	%xmm0, -176(%rsp)
	movsd	-152(%rsp), %xmm0
	divsd	-160(%rsp), %xmm0
	movsd	%xmm0, -184(%rsp)
	movsd	-128(%rsp), %xmm0
	movsd	-104(%rsp), %xmm1
	movsd	$.LC_1em36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_03, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -192(%rsp)
	movsd	-128(%rsp), %xmm0
	movsd	-112(%rsp), %xmm1
	movsd	$.LC_1em36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_06, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -200(%rsp)
	movsd	-128(%rsp), %xmm0
	movsd	-120(%rsp), %xmm1
	movsd	$.LC_1em36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_01, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -208(%rsp)
	movsd	-192(%rsp), %xmm0
	movsd	-200(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-208(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -216(%rsp)
	movsd	-192(%rsp), %xmm0
	divsd	-216(%rsp), %xmm0
	movsd	%xmm0, -224(%rsp)
	movsd	-200(%rsp), %xmm0
	divsd	-216(%rsp), %xmm0
	movsd	%xmm0, -232(%rsp)
	movsd	-208(%rsp), %xmm0
	divsd	-216(%rsp), %xmm0
	movsd	%xmm0, -240(%rsp)
	movsd	-48(%rsp), %xmm0
	movsd	-56(%rsp), %xmm1
	movsd	-168(%rsp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	-64(%rsp), %xmm3
	movsd	-176(%rsp), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm1
	movsd	-72(%rsp), %xmm3
	movsd	-184(%rsp), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1
	movsd	-24(%rsp), %xmm0
	movsd	$.LC_10, %xmm3
	subsd	%xmm0, %xmm3
	mulsd	%xmm3, %xmm0
	addsd	%xmm0, %xmm1
	movsd	%xmm1, -248(%rsp)
	movsd	-48(%rsp), %xmm0
	movsd	-80(%rsp), %xmm1
	movsd	-224(%rsp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	-88(%rsp), %xmm3
	movsd	-232(%rsp), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm1
	movsd	-96(%rsp), %xmm3
	movsd	-240(%rsp), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1
	movsd	-24(%rsp), %xmm0
	movsd	$.LC_10, %xmm3
	subsd	%xmm0, %xmm3
	mulsd	%xmm3, %xmm0
	addsd	%xmm0, %xmm1
	movsd	%xmm1, -256(%rsp)
	movsd	-248(%rsp), %xmm0
	movsd	-24(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-256(%rsp), %xmm2
	movsd	-24(%rsp), %xmm3
	subsd	%xmm2, %xmm3
	mulsd	%xmm3, %xmm0
	ucomisd	%xmm15, %xmm0
	jg	.Lrk
	movsd	-24(%rsp), %xmm0
	movsd	-24(%rsp), %xmm1
	jmp	.Lrd
.Lrk:
	movsd	-248(%rsp), %xmm0
	movsd	-256(%rsp), %xmm1
.Lrd:
	addq	$256, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .rodata
	.align 8
.LC_eta:	.quad 0x3243f6a09e000000
.LC_085:	.quad 0x3fe999999999999a
.LC_075:	.quad 0x3fe6666666666666
.LC_1em36:	.quad 0x3a00000000000000
.LC_1312:	.quad 0x3ff5555555555555
.LC_01:	.quad 0x3fb999999999999a
.LC_06:	.quad 0x3fe3333333333333
.LC_03:	.quad 0x3fc3333333333333
.LC_10:	.quad 0x3ff0000000000000
.LC_13:	.quad 0x3fe5555555555555
.LC_76:	.quad 0x3ff399999999999a
.LC_116:	.quad 0x400199999999999a
.LC_56:	.quad 0x3ff4e14e14e14e14
.LC_m16:	.quad 0xbfd5555555555555
.LC_m76:	.quad 0xbff399999999999a
.LC_05:	.quad 0x3fe0000000000000
.LC_025:	.quad 0x3fc0000000000000
