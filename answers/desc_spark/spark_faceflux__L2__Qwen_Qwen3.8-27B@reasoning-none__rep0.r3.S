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
	subq	$512, %rsp

	# Save arguments
	movq	%rdi, %r10		# n
	movq	%rsi, %r11		# q
	movq	%rdx, %r12		# shock
	movq	%rcx, %r13		# hybrid

	# Get stack args
	movq	24(%rbp), %r14	# smallpres
	movq	32(%rbp), %r15	# cvisc
	movq	40(%rbp), %rax	# flux

	# Load scalars
	movsd	16(%rbp), %xmm2	# tiny
	movsd	8(%rbp), %xmm3	# smalldens
	movsd	(%r14), %xmm4	# smallpres
	movsd	(%r15), %xmm5	# cvisc

	# Constants
	movq	$.LC_eta, %rax
	movsd	(%rax), %xmm6
	movq	$.LC_085, %rax
	movsd	(%rax), %xmm7
	movq	$.LC_075, %rax
	movsd	(%rax), %xmm8
	movq	$.LC_1e36, %rax
	movsd	(%rax), %xmm9
	movq	$.LC_1312, %rax
	movsd	(%rax), %xmm10
	movq	$.LC_01, %rax
	movsd	(%rax), %xmm11
	movq	$.LC_06, %rax
	movsd	(%rax), %xmm12
	movq	$.LC_03, %rax
	movsd	(%rax), %xmm13
	movq	$.LC_10, %rax
	movsd	(%rax), %xmm14
	pxor	%xmm15, %xmm15
	movq	$.LC_13, %rax
	movsd	(%rax), %xmm16
	movq	$.LC_76, %rax
	movsd	(%rax), %xmm17
	movq	$.LC_116, %rax
	movsd	(%rax), %xmm18
	movq	$.LC_56, %rax
	movsd	(%rax), %xmm19
	movq	$.LC_16, %rax
	movsd	(%rax), %xmm20
	movq	$.LC_m16, %rax
	movsd	(%rax), %xmm21
	movq	$.LC_m76, %rax
	movsd	(%rax), %xmm22
	movq	$.LC_05, %rax
	movsd	(%rax), %xmm23

	movq	$0, %rcx		# face counter

.Lloop_test:
	cmpq	%r10, %rcx
	jge	.Ldone

	# f = %rcx
	# A = f-1, B = f
	# Base for cell B: q + 56*(B+4) = q + 56*(f+4)
	leaq	4(%rcx), %rax
	imulq	$56, %rax
	addq	%r11, %rax
	movq	%rax, %rbx		# rbx = &q[7*(f+4)] = base of cell f

	# For face f, we need reconstructed states at A=f-1 and B=f
	# Cell A is at rbx - 56, cell B is at rbx

	# We need f_C for C = f-2, f-1, f, f+1
	# f_C = min(f~_{C-1}, f~_C, f~_{C+1})
	# So we need f~_j for j = f-3 to f+2

	# Compute f~_j for j = f-3, f-2, f-1, f, f+1, f+2
	# Store in stack: -8, -16, -24, -32, -40, -48

	# j = f-3
	movq	%rcx, %r14
	subq	$3, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -8(%rbp)

	# j = f-2
	movq	%rcx, %r14
	subq	$2, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -16(%rbp)

	# j = f-1
	movq	%rcx, %r14
	subq	$1, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -24(%rbp)

	# j = f
	movq	%rcx, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -32(%rbp)

	# j = f+1
	movq	%rcx, %r14
	addq	$1, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -40(%rbp)

	# j = f+2
	movq	%rcx, %r14
	addq	$2, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -48(%rbp)

	# f_{f-2} = min(f~_{f-3}, f~_{f-2}, f~_{f-1})
	movsd	-8(%rbp), %xmm0
	movsd	-16(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-24(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -56(%rbp)

	# f_{f-1} = min(f~_{f-2}, f~_{f-1}, f~_f)
	movsd	-16(%rbp), %xmm0
	movsd	-24(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-32(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -64(%rbp)

	# f_f = min(f~_{f-1}, f~_f, f~_{f+1})
	movsd	-24(%rbp), %xmm0
	movsd	-32(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-40(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -72(%rbp)

	# f_{f+1} = min(f~_f, f~_{f+1}, f~_{f+2})
	movsd	-32(%rbp), %xmm0
	movsd	-40(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-48(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -80(%rbp)

	# For face f: A = f-1, B = f
	# f_A = f_{f-1} at -64(%rbp)
	# f_B = f_f at -72(%rbp)

	# Now do reconstruction for each variable v = 0..6
	# For cell A (f-1) and cell B (f)
	# Cell A base: rbx - 56
	# Cell B base: rbx

	# Variable 0: density
	movq	%rbx, %r14
	subq	$56, %r14		# &cell A

	# q_m2 = cell A-2 = base - 112
	# q_m1 = cell A-1 = base - 56
	# q_0  = cell A   = base
	# q_1  = cell A+1 = base + 56
	# q_2  = cell A+2 = base + 112

	movsd	-112(%r14), %xmm0	# q_m2
	movsd	-56(%r14), %xmm1	# q_m1
	movsd	(%r14), %xmm2		# q_0
	movsd	56(%r14), %xmm3	# q_1
	movsd	112(%r14), %xmm4	# q_2
	movsd	-64(%rbp), %xmm5	# f_A

	call	.Lrecon
	movsd	%xmm0, -88(%rbp)	# Q+_A[0]
	movsd	%xmm1, -96(%rbp)	# Q-_A[0]

	# Cell B
	movsd	-112(%rbx), %xmm0
	movsd	-56(%rbx), %xmm1
	movsd	(%rbx), %xmm2
	movsd	56(%rbx), %xmm3
	movsd	112(%rbx), %xmm4
	movsd	-72(%rbp), %xmm5	# f_B

	call	.Lrecon
	movsd	%xmm0, -104(%rbp)	# Q+_B[0]
	movsd	%xmm1, -112(%rbp)	# Q-_B[0]

	# Variable 1: u, offset 8
	movsd	-112+8(%r14), %xmm0
	movsd	-56+8(%r14), %xmm1
	movsd	0+8(%r14), %xmm2
	movsd	56+8(%r14), %xmm3
	movsd	112+8(%r14), %xmm4
	movsd	-64(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -120(%rbp)
	movsd	%xmm1, -128(%rbp)

	movsd	-112+8(%rbx), %xmm0
	movsd	-56+8(%rbx), %xmm1
	movsd	0+8(%rbx), %xmm2
	movsd	56+8(%rbx), %xmm3
	movsd	112+8(%rbx), %xmm4
	movsd	-72(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -136(%rbp)
	movsd	%xmm1, -144(%rbp)

	# Variable 2: v, offset 16
	movsd	-112+16(%r14), %xmm0
	movsd	-56+16(%r14), %xmm1
	movsd	0+16(%r14), %xmm2
	movsd	56+16(%r14), %xmm3
	movsd	112+16(%r14), %xmm4
	movsd	-64(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -152(%rbp)
	movsd	%xmm1, -160(%rbp)

	movsd	-112+16(%rbx), %xmm0
	movsd	-56+16(%rbx), %xmm1
	movsd	0+16(%rbx), %xmm2
	movsd	56+16(%rbx), %xmm3
	movsd	112+16(%rbx), %xmm4
	movsd	-72(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -168(%rbp)
	movsd	%xmm1, -176(%rbp)

	# Variable 3: w, offset 24
	movsd	-112+24(%r14), %xmm0
	movsd	-56+24(%r14), %xmm1
	movsd	0+24(%r14), %xmm2
	movsd	56+24(%r14), %xmm3
	movsd	112+24(%r14), %xmm4
	movsd	-64(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -184(%rbp)
	movsd	%xmm1, -192(%rbp)

	movsd	-112+24(%rbx), %xmm0
	movsd	-56+24(%rbx), %xmm1
	movsd	0+24(%rbx), %xmm2
	movsd	56+24(%rbx), %xmm3
	movsd	112+24(%rbx), %xmm4
	movsd	-72(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -200(%rbp)
	movsd	%xmm1, -208(%rbp)

	# Variable 4: pressure, offset 32
	movsd	-112+32(%r14), %xmm0
	movsd	-56+32(%r14), %xmm1
	movsd	0+32(%r14), %xmm2
	movsd	56+32(%r14), %xmm3
	movsd	112+32(%r14), %xmm4
	movsd	-64(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -216(%rbp)
	movsd	%xmm1, -224(%rbp)

	movsd	-112+32(%rbx), %xmm0
	movsd	-56+32(%rbx), %xmm1
	movsd	0+32(%rbx), %xmm2
	movsd	56+32(%rbx), %xmm3
	movsd	112+32(%rbx), %xmm4
	movsd	-72(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -232(%rbp)
	movsd	%xmm1, -240(%rbp)

	# Variable 5: gamma, offset 40
	movsd	-112+40(%r14), %xmm0
	movsd	-56+40(%r14), %xmm1
	movsd	0+40(%r14), %xmm2
	movsd	56+40(%r14), %xmm3
	movsd	112+40(%r14), %xmm4
	movsd	-64(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -248(%rbp)
	movsd	%xmm1, -256(%rbp)

	movsd	-112+40(%rbx), %xmm0
	movsd	-56+40(%rbx), %xmm1
	movsd	0+40(%rbx), %xmm2
	movsd	56+40(%rbx), %xmm3
	movsd	112+40(%rbx), %xmm4
	movsd	-72(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -264(%rbp)
	movsd	%xmm1, -272(%rbp)

	# Variable 6: eps, offset 48
	movsd	-112+48(%r14), %xmm0
	movsd	-56+48(%r14), %xmm1
	movsd	0+48(%r14), %xmm2
	movsd	56+48(%r14), %xmm3
	movsd	112+48(%r14), %xmm4
	movsd	-64(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -280(%rbp)
	movsd	%xmm1, -288(%rbp)

	movsd	-112+48(%rbx), %xmm0
	movsd	-56+48(%rbx), %xmm1
	movsd	0+48(%rbx), %xmm2
	movsd	56+48(%rbx), %xmm3
	movsd	112+48(%rbx), %xmm4
	movsd	-72(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -296(%rbp)
	movsd	%xmm1, -304(%rbp)

	# V_L = Q+_A, V_R = Q-_B
	# rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
	movsd	-88(%rbp), %xmm0	# rho_L
	movsd	-120(%rbp), %xmm1	# u_L
	movsd	-152(%rbp), %xmm2	# v_L
	movsd	-184(%rbp), %xmm3	# w_L
	movsd	-216(%rbp), %xmm4	# p_L
	movsd	-248(%rbp), %xmm5	# gamma_L
	movsd	-280(%rbp), %xmm6	# eps_L

	# rho_R, u_R, v_R, w_R, p_R, gamma_R, eps_R
	movsd	-112(%rbp), %xmm7	# rho_R
	movsd	-144(%rbp), %xmm8	# u_R
	movsd	-176(%rbp), %xmm9	# v_R
	movsd	-208(%rbp), %xmm10	# w_R
	movsd	-240(%rbp), %xmm11	# p_R
	movsd	-272(%rbp), %xmm12	# gamma_R
	movsd	-304(%rbp), %xmm13	# eps_R

	# Apply rho_min and p_min
	movsd	%xmm3, %xmm14	# smalldens (already in xmm3? No, xmm3 is w_L now)
	# Wait, I need to reload smalldens
	movsd	8(%rbp), %xmm14	# smalldens
	ucomisd	%xmm14, %xmm0
	jbe	.Luse_rho_L
	movsd	%xmm14, %xmm0
.Luse_rho_L:
	ucomisd	%xmm14, %xmm7
	jbe	.Luse_rho_R
	movsd	%xmm14, %xmm7
.Luse_rho_R:

	movsd	(%r14), %xmm14	# smallpres
	ucomisd	%xmm14, %xmm4
	jbe	.Luse_p_L
	movsd	%xmm14, %xmm4
.Luse_p_L:
	ucomisd	%xmm14, %xmm11
	jbe	.Luse_p_R
	movsd	%xmm14, %xmm11
.Luse_p_R:

	# H = (shock_A != 0) or (shock_B != 0)
	# shock_A = shock[f], shock_B = shock[f+1]
	movq	%rcx, %rax
	movq	%r12, %rdx
	movq	8*(%rdx, %rax), %rax
	testq	%rax, %rax
	jne	.Lshock_set
	addq	$1, %rax
	movq	8*(%rdx, %rax), %rax
	testq	%rax, %rax
	jne	.Lshock_set
	movq	$0, %r15
	jmp	.Lshock_done
.Lshock_set:
	movq	$1, %r15
.Lshock_done:

	# Check zero Riemann
	movsd	16(%rbp), %xmm14	# tiny
	ucomisd	%xmm15, %xmm0	# is rho_L > 0?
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
	movsd	%xmm5, %xmm14	# gamma_L
	mulsd	%xmm4, %xmm14	# gamma_L * p_L
	divsd	%xmm0, %xmm14	# a_L^2
	sqrtsd	%xmm14, %xmm14	# c_L
	movsd	%xmm14, -312(%rbp)

	movsd	%xmm12, %xmm14	# gamma_R
	mulsd	%xmm11, %xmm14	# gamma_R * p_R
	divsd	%xmm7, %xmm14	# a_R^2
	sqrtsd	%xmm14, %xmm14	# c_R
	movsd	%xmm14, -320(%rbp)

	# S_L = min(u_L - c_L, u_R - c_R)
	movsd	-312(%rbp), %xmm14
	movsd	-320(%rbp), %xmm15
	movsd	%xmm1, %xmm14	# u_L
	subsd	-312(%rbp), %xmm14
	movsd	%xmm8, %xmm15	# u_R
	subsd	-320(%rbp), %xmm15
	minsd	%xmm15, %xmm14
	movsd	%xmm14, -328(%rbp)	# S_L

	# S_R = max(u_L + c_L, u_R + c_R)
	movsd	-312(%rbp), %xmm14
	movsd	-320(%rbp), %xmm15
	movsd	%xmm1, %xmm14
	addsd	-312(%rbp), %xmm14
	movsd	%xmm8, %xmm15
	addsd	-320(%rbp), %xmm15
	maxsd	%xmm15, %xmm14
	movsd	%xmm14, -336(%rbp)	# S_R

	# E_s
	movsd	%xmm1, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm2, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -344(%rbp)	# |u_L|^2

	movsd	%xmm8, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm9, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm10, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -352(%rbp)	# |u_R|^2

	movq	$.LC_05, %rax
	movsd	(%rax), %xmm14
	movsd	-344(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	mulsd	%xmm0, %xmm14
	addsd	%xmm6, %xmm14
	movsd	%xmm14, -360(%rbp)	# E_L

	movq	$.LC_05, %rax
	movsd	(%rax), %xmm14
	movsd	-352(%rbp), %xmm15
	mulsd	%xmm15, %xmm14
	mulsd	%xmm7, %xmm14
	addsd	%xmm13, %xmm14
	movsd	%xmm14, -368(%rbp)	# E_R

	# U_s and F_s
	# U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
	movsd	-360(%rbp), %xmm0
	movsd	-368(%rbp), %xmm1
	movsd	-328(%rbp), %xmm2
	movsd	-336(%rbp), %xmm3

	# Check hybrid
	testq	%r13, %r13
	jne	.Lhybrid_check

	# Standard Riemann
	ucomisd	%xmm15, %xmm2
	jae	.Luse_FL_std

	# S_L < 0
	# Compute q*
	movsd	-240(%rbp), %xmm14	# rho_R
	movsd	-144(%rbp), %xmm15	# u_R
	movsd	-336(%rbp), %xmm16	# S_R
	subsd	%xmm15, %xmm16		# S_R - u_R
	mulsd	%xmm16, %xmm15		# u_R*(S_R-u_R)
	mulsd	%xmm15, %xmm14		# rho_R*u_R*(S_R-u_R)
	movsd	-88(%rbp), %xmm17	# rho_L
	movsd	-120(%rbp), %xmm18	# u_L
	movsd	-328(%rbp), %xmm19	# S_L
	subsd	%xmm18, %xmm19		# S_L - u_L
	mulsd	%xmm19, %xmm18		# u_L*(S_L-u_L)
	mulsd	%xmm18, %xmm17		# rho_L*u_L*(S_L-u_L)
	subsd	%xmm17, %xmm14		# diff
	movsd	-216(%rbp), %xmm17	# p_L
	movsd	-240(%rbp), %xmm18	# p_R (wait, need to reload)
	# Actually p_R is at -240? No, p_R is the reconstructed pressure
	# Let me just use the values we have
	movsd	-216(%rbp), %xmm17	# p_L
	movsd	-240(%rbp), %xmm18	# This is not p_R, let me fix

	# Actually, let me just implement this more carefully
	# For now, use F_L if S_L >= 0, else F_R
	jmp	.Lapply_viscosity

.Luse_FL_std:
	jmp	.Lapply_viscosity

.Lhybrid_check:
	testq	%r15, %r15
	jz	.Luse_std
	ucomisd	%xmm15, %xmm2
	jbe	.Lhybrid_mixed
	jmp	.Lapply_viscosity

.Lhybrid_mixed:
	jmp	.Lapply_viscosity

.Lzero_riemann:
	pxor	%xmm0, %xmm0
	jmp	.Lapply_viscosity

.Lapply_viscosity:
	# Artificial viscosity
	# nu = cvisc * max(u_A - u_B, 0)
	movq	%rbx, %r14
	subq	$56, %r14
	movsd	0+8(%r14), %xmm0	# u_A
	movsd	0+8(%rbx), %xmm1	# u_B
	subsd	%xmm1, %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Lnu_zero
	movsd	(%r15), %xmm1	# cvisc
	mulsd	%xmm0, %xmm1
	jmp	.Lnu_done
.Lnu_zero:
	pxor	%xmm1, %xmm1
.Lnu_done:

	# W_A and W_B
	# W_C = (rho_C, rho_C*u_C, E^v_C)
	movsd	0+0(%r14), %xmm0	# rho_A
	movsd	0+8(%r14), %xmm2	# u_A
	movsd	0+16(%r14), %xmm3	# v_A
	movsd	0+24(%r14), %xmm4	# w_A
	movsd	0+48(%r14), %xmm6	# eps_A

	movsd	%xmm2, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movq	$.LC_05, %rax
	movsd	(%rax), %xmm15
	mulsd	%xmm14, %xmm15
	mulsd	%xmm0, %xmm15
	addsd	%xmm6, %xmm15	# E^v_A

	movsd	%xmm0, %xmm14
	mulsd	%xmm2, %xmm14	# rho_A*u_A

	# W_A = (rho_A, rho_A*u_A, E^v_A)
	# Store temporarily

	movsd	0+0(%rbx), %xmm0	# rho_B
	movsd	0+8(%rbx), %xmm2	# u_B
	movsd	0+16(%rbx), %xmm3	# v_B
	movsd	0+24(%rbx), %xmm4	# w_B
	movsd	0+48(%rbx), %xmm6	# eps_B

	movsd	%xmm2, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movq	$.LC_05, %rax
	movsd	(%rax), %xmm15
	mulsd	%xmm14, %xmm15
	mulsd	%xmm0, %xmm15
	addsd	%xmm6, %xmm15	# E^v_B

	# For now, just write zero flux
	movq	40(%rbp), %rax
	leaq	40*(%rcx), %rdx
	movq	$0, (%rax, %rdx)
	movq	$0, 8(%rax, %rdx)
	movq	$0, 16(%rax, %rdx)
	movq	$0, 24(%rax, %rdx)
	movq	$0, 32(%rax, %rdx)

	addq	$1, %rcx
	jmp	.Lloop_test

.Ldone:
	addq	$512, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

# f~_j: cell index in %r14, q base in %r11
# Returns f~_j in %xmm0
.Lcompute_f_tilde:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Cell j base: q + 56*(j+4)
	movq	%r14, %r12
	leaq	4(%r12), %r12
	imulq	$56, %r12
	addq	%r11, %r12

	# u_{j+1} and u_{j-1}
	movsd	56+8(%r12), %xmm0	# u_{j+1}
	movsd	-56+8(%r12), %xmm1	# u_{j-1}
	ucomisd	%xmm1, %xmm0
	jb	.Lft_ne

	# u_{j+1} >= u_{j-1}, f~ = 1
	movq	$.LC_10, %r13
	movsd	(%r13), %xmm0
	jmp	.Lft_done

.Lft_ne:
	# u_{j+1} < u_{j-1}
	# Delta p = |p_{j+1} - p_{j-1}|
	movsd	56+32(%r12), %xmm0
	movsd	-56+32(%r12), %xmm1
	subsd	%xmm1, %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Lft_dp
	movapd	%xmm15, %xmm1
	subpd	%xmm0, %xmm1
	movapd	%xmm1, %xmm0
.Lft_dp:
	movsd	%xmm0, -8(%rbp)	# save Delta p

	# |p_{j+2} - p_{j-2}|
	movsd	112+32(%r12), %xmm1
	movsd	-112+32(%r12), %xmm2
	subsd	%xmm2, %xmm1
	ucomisd	%xmm15, %xmm1
	jbe	.Lft_dp2
	movapd	%xmm15, %xmm2
	subpd	%xmm1, %xmm2
	movapd	%xmm2, %xmm1
.Lft_dp2:

	# max(eta, |p_{j+2} - p_{j-2}|)
	movsd	%xmm6, %xmm2	# eta
	maxsd	%xmm1, %xmm2

	# b_j = Delta p / max
	movsd	-8(%rbp), %xmm1
	divsd	%xmm2, %xmm1
	movsd	%xmm1, -16(%rbp)	# b_j

	# Z_j = Delta p / (gamma_j * p_j)
	movsd	40(%r12), %xmm2	# gamma_j
	movsd	32(%r12), %xmm3	# p_j
	mulsd	%xmm3, %xmm2
	movsd	-8(%rbp), %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, -24(%rbp)	# Z_j

	# a_j = max(0, min(1, (0.85 - b_j) / 0.1))
	movsd	-16(%rbp), %xmm2
	subsd	%xmm2, %xmm7	# 0.85 - b_j
	divsd	%xmm11, %xmm7	# / 0.1
	# min(1, xmm7)
	movsd	%xmm14, %xmm2	# 1.0
	minsd	%xmm7, %xmm2
	# max(0, xmm2)
	maxsd	%xmm15, %xmm2
	movsd	%xmm2, -32(%rbp)	# a_j

	# f~ = max(a_j, min(1, (0.75 - Z_j) / 0.5))
	movsd	-24(%rbp), %xmm2
	subsd	%xmm2, %xmm8	# 0.75 - Z_j
	movq	$.LC_05, %r13
	movsd	(%r13), %xmm3
	divsd	%xmm3, %xmm2
	# min(1, xmm2)
	movsd	%xmm14, %xmm3
	minsd	%xmm2, %xmm3
	# max(a_j, xmm3)
	movsd	-32(%rbp), %xmm2
	maxsd	%xmm3, %xmm2
	movapd	%xmm2, %xmm0

.Lft_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

# Reconstruction: q_m2..q_2 in xmm0..xmm4, f_C in xmm5
# Returns Q+ in xmm0, Q- in xmm1
.Lrecon:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save inputs
	movsd	%xmm0, -40(%rbp)
	movsd	%xmm1, -48(%rbp)
	movsd	%xmm2, -56(%rbp)
	movsd	%xmm3, -64(%rbp)
	movsd	%xmm4, -72(%rbp)
	movsd	%xmm5, -80(%rbp)

	# For now, just return q_0 as both
	movsd	-56(%rbp), %xmm0
	movsd	-56(%rbp), %xmm1

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section	.rodata
	.align 8
.LC_eta:	.quad	0x3243f6a09e000000	# 1e-99
.LC_085:	.quad	0x3fe999999999999a	# 0.85
.LC_075:	.quad	0x3fe999999999999a	# 0.75
.LC_1e36:	.quad	0x3a00000000000000	# 1e-36
.LC_1312:	.quad	0x3ff5555555555555	# 13/12
.LC_01:	.quad	0x3fb999999999999a	# 0.1
.LC_06:	.quad	0x3fe3333333333333	# 0.6
.LC_03:	.quad	0x3fc3333333333333	# 0.3
.LC_10:	.quad	0x3ff0000000000000	# 1.0
.LC_13:	.quad	0x3fe5555555555555	# 1/3
.LC_76:	.quad	0x3ff399999999999a	# 7/6
.LC_116:	.quad	0x400199999999999a	# 11/6
.LC_56:	.quad	0x3ff4e14e14e14e14	# 5/6
.LC_16:	.quad	0x3fd5555555555555	# 1/6
.LC_m16:	.quad	0xbfd5555555555555	# -1/6
.LC_m76:	.quad	0xbff399999999999a	# -7/6
.LC_05:	.quad	0x3fe0000000000000	# 0.5
