	.file	"spark_riemann.S"
	.text
	.globl spark_riemann
	.type	spark_riemann, @function
	.p2align 4

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	subq	$640, %rsp

	# Arguments (System V):
	# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r15		# shock
	movq	%r8, %rbx		# hybrid
	movq	%r9, %r11		# flux

	# Stack layout (from %rbp):
	# -8:  tiny
	# -16: f (face index)
	# L state (qp, cell f-1):
	# -24: rho_L
	# -32: u_L
	# -40: v_L
	# -48: w_L
	# -56: p_L
	# -64: gamma_L
	# -72: re_L
	# R state (qm, cell f):
	# -80: rho_R
	# -88: u_R
	# -96: v_R
	# -104: w_R
	# -112: p_R
	# -120: gamma_R
	# -128: re_R
	# Derived:
	# -136: c_L
	# -144: c_R
	# -152: SL
	# -160: SR
	# -168: E_L
	# -176: E_R
	# U_L: -184 to -224 (5 doubles)
	# U_R: -232 to -272 (5 doubles)
	# F_L: -280 to -320 (5 doubles)
	# F_R: -328 to -368 (5 doubles)
	# Temp/intermediate:
	# -376: SR-SL
	# -384: SR*SL
	# -392: SR-u_R
	# -400: SL-u_L
	# -408: numerator for qs
	# -416: denominator for qs
	# -424: qs
	# -432: ps
	# -440: S
	# -448: u_K
	# -456: v_K
	# -464: w_K
	# -472: rho_K
	# -480: E_K
	# -488: p_K
	# -496: d
	# -504: (S-u_K)/d
	# Us: -512 to -552 (5 doubles)
	# flux result: -560 to -600 (5 doubles)

	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %rax

.Lface_loop:
	# f = %rax
	movq	%rax, -16(%rbp)		# store f

	# L = qp + 56*f
	movq	%rax, %rcx
	imulq	$56, %rcx
	addq	%r14, %rcx

	# R = qm + 56*(f+1)
	leaq	1(%rax), %rdx
	imulq	$56, %rdx
	addq	%r13, %rdx

	# Load L: rho, u, v, w, p, gamma, re
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -24(%rbp)		# rho_L
	movsd	8(%rcx), %xmm0
	movsd	%xmm0, -32(%rbp)		# u_L
	movsd	16(%rcx), %xmm0
	movsd	%xmm0, -40(%rbp)		# v_L
	movsd	24(%rcx), %xmm0
	movsd	%xmm0, -48(%rbp)		# w_L
	movsd	32(%rcx), %xmm0
	movsd	%xmm0, -56(%rbp)		# p_L
	movsd	40(%rcx), %xmm0
	movsd	%xmm0, -64(%rbp)		# gamma_L
	movsd	48(%rcx), %xmm0
	movsd	%xmm0, -72(%rbp)		# re_L

	# Load R
	movsd	(%rdx), %xmm0
	movsd	%xmm0, -80(%rbp)		# rho_R
	movsd	8(%rdx), %xmm0
	movsd	%xmm0, -88(%rbp)		# u_R
	movsd	16(%rdx), %xmm0
	movsd	%xmm0, -96(%rbp)		# v_R
	movsd	24(%rdx), %xmm0
	movsd	%xmm0, -104(%rbp)		# w_R
	movsd	32(%rdx), %xmm0
	movsd	%xmm0, -112(%rbp)		# p_R
	movsd	40(%rdx), %xmm0
	movsd	%xmm0, -120(%rbp)		# gamma_R
	movsd	48(%rdx), %xmm0
	movsd	%xmm0, -128(%rbp)		# re_R

	# Save tiny to stack
	movsd	%xmm0, -8(%rbp)		# tiny

	# Check if any of rho_L, rho_R, p_L, p_R is in (0, tiny)
	pxor	%xmm1, %xmm1		# zero
	movsd	-8(%rbp), %xmm1		# tiny

	# Check rho_L: 0 < rho_L < tiny
	movsd	-24(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# 0 < rho_L?
	seta	%al
	testb	$1, %al
	jz	.Lrhol_ok
	cmpltsd	-24(%rbp), %xmm0		# rho_L < tiny? (tiny > rho_L)
	movsd	-8(%rbp), %xmm1
	cmpltsd	-24(%rbp), %xmm1		# rho_L < tiny?
	seta	%al
	testb	$1, %al
	jz	.Lrhol_ok
	jmp	.Lzero_flux

.Lrhol_ok:
	# Check rho_R: 0 < rho_R < tiny
	movsd	-80(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# 0 < rho_R? (using zero in xmm1? No, we overwrote it)
	# Let me restructure: save tiny in a register-safe way
	# Actually, let me use a different approach: compare each value

	# Let me redo this more carefully
	# Save tiny in memory only, use comparisons properly

	# Check rho_R: 0 < rho_R < tiny
	movsd	-80(%rbp), %xmm0
	movsd	-8(%rbp), %xmm1		# tiny
	# 0 < rho_R
	movsd	-80(%rbp), %xmm2
	pxor	%xmm3, %xmm3
	cmpltsd	%xmm3, %xmm2		# 0 < rho_R?
	seta	%bl
	testb	$1, %bl
	jz	.Lrhorr_ok
	# rho_R < tiny
	cmpltsd	-80(%rbp), %xmm1		# tiny > rho_R? i.e. rho_R < tiny
	seta	%bl
	testb	$1, %bl
	jz	.Lrhorr_ok
	jmp	.Lzero_flux

.Lrhorr_ok:
	# Check p_L: 0 < p_L < tiny
	movsd	-56(%rbp), %xmm2
	pxor	%xmm3, %xmm3
	cmpltsd	%xmm3, %xmm2		# 0 < p_L?
	seta	%bl
	testb	$1, %bl
	jz	.Lpol_ok
	cmpltsd	-56(%rbp), %xmm1		# tiny > p_L?
	seta	%bl
	testb	$1, %bl
	jz	.Lpol_ok
	jmp	.Lzero_flux

.Lpol_ok:
	# Check p_R: 0 < p_R < tiny
	movsd	-112(%rbp), %xmm2
	pxor	%xmm3, %xmm3
	cmpltsd	%xmm3, %xmm2		# 0 < p_R?
	seta	%bl
	testb	$1, %bl
	jz	.Lpor_ok
	cmpltsd	-112(%rbp), %xmm1		# tiny > p_R?
	seta	%bl
	testb	$1, %bl
	jz	.Lpor_ok
	jmp	.Lzero_flux

.Lpor_ok:
	# c_L = sqrt(gamma_L * p_L / rho_L)
	movsd	-64(%rbp), %xmm0		# gamma_L
	mulsd	-56(%rbp), %xmm0		# * p_L
	divsd	-24(%rbp), %xmm0		# / rho_L
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, -136(%rbp)		# c_L

	# c_R = sqrt(gamma_R * p_R / rho_R)
	movsd	-120(%rbp), %xmm0		# gamma_R
	mulsd	-112(%rbp), %xmm0		# * p_R
	divsd	-80(%rbp), %xmm0		# / rho_R
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, -144(%rbp)		# c_R

	# SL = min(u_L - c_L, u_R - c_R)
	movsd	-32(%rbp), %xmm0		# u_L
	subsd	-136(%rbp), %xmm0		# u_L - c_L
	movsd	-88(%rbp), %xmm1		# u_R
	subsd	-144(%rbp), %xmm1		# u_R - c_R
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -152(%rbp)		# SL

	# SR = max(u_L + c_L, u_R + c_R)
	movsd	-32(%rbp), %xmm0		# u_L
	addsd	-136(%rbp), %xmm0		# u_L + c_L
	movsd	-88(%rbp), %xmm1		# u_R
	addsd	-144(%rbp), %xmm1		# u_R + c_R
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -160(%rbp)		# SR

	# E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
	movsd	-32(%rbp), %xmm0		# u_L
	mulsd	%xmm0, %xmm0		# u_L^2
	movsd	-40(%rbp), %xmm1		# v_L
	mulsd	%xmm1, %xmm1		# v_L^2
	addsd	%xmm1, %xmm0
	movsd	-48(%rbp), %xmm1		# w_L
	mulsd	%xmm1, %xmm1		# w_L^2
	addsd	%xmm1, %xmm0
	movsd	-24(%rbp), %xmm1		# rho_L
	mulsd	%xmm1, %xmm0
	movl	$0x3F000000, %eax		# 0.5
	movd	%eax, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-72(%rbp), %xmm1		# re_L
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -168(%rbp)		# E_L

	# E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
	movsd	-88(%rbp), %xmm0		# u_R
	mulsd	%xmm0, %xmm0		# u_R^2
	movsd	-96(%rbp), %xmm1		# v_R
	mulsd	%xmm1, %xmm1		# v_R^2
	addsd	%xmm1, %xmm0
	movsd	-104(%rbp), %xmm1		# w_R
	mulsd	%xmm1, %xmm1		# w_R^2
	addsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1		# rho_R
	mulsd	%xmm1, %xmm0
	movl	$0x3F000000, %eax		# 0.5
	movd	%eax, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-128(%rbp), %xmm1		# re_R
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -176(%rbp)		# E_R

	# U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
	movsd	-24(%rbp), %xmm0		# rho_L
	movsd	%xmm0, -184(%rbp)		# U_L[0]
	movsd	-32(%rbp), %xmm1		# u_L
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -192(%rbp)		# U_L[1]
	movsd	-40(%rbp), %xmm1		# v_L
	mulsd	-24(%rbp), %xmm1
	movsd	%xmm1, -200(%rbp)		# U_L[2]
	movsd	-48(%rbp), %xmm1		# w_L
	mulsd	-24(%rbp), %xmm1
	movsd	%xmm1, -208(%rbp)		# U_L[3]
	movsd	-168(%rbp), %xmm0		# E_L
	movsd	%xmm0, -216(%rbp)		# U_L[4]

	# U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
	movsd	-80(%rbp), %xmm0		# rho_R
	movsd	%xmm0, -224(%rbp)		# U_R[0]
	movsd	-88(%rbp), %xmm1		# u_R
	mulsd	-80(%rbp), %xmm1
	movsd	%xmm1, -232(%rbp)		# U_R[1]
	movsd	-96(%rbp), %xmm1		# v_R
	mulsd	-80(%rbp), %xmm1
	movsd	%xmm1, -240(%rbp)		# U_R[2]
	movsd	-104(%rbp), %xmm1		# w_R
	mulsd	-80(%rbp), %xmm1
	movsd	%xmm1, -248(%rbp)		# U_R[3]
	movsd	-176(%rbp), %xmm0		# E_R
	movsd	%xmm0, -256(%rbp)		# U_R[4]

	# F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
	movsd	-24(%rbp), %xmm0		# rho_L
	movsd	-32(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -264(%rbp)		# F_L[0]
	movsd	-32(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm1
	mulsd	-24(%rbp), %xmm1
	movsd	-56(%rbp), %xmm2		# p_L
	addsd	%xmm2, %xmm1
	movsd	%xmm1, -272(%rbp)		# F_L[1]
	movsd	-24(%rbp), %xmm0		# rho_L
	movsd	-32(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm0
	movsd	-40(%rbp), %xmm1		# v_L
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -280(%rbp)		# F_L[2]
	movsd	-24(%rbp), %xmm0		# rho_L
	movsd	-32(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm0
	movsd	-48(%rbp), %xmm1		# w_L
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -288(%rbp)		# F_L[3]
	movsd	-168(%rbp), %xmm0		# E_L
	movsd	-56(%rbp), %xmm1		# p_L
	addsd	%xmm1, %xmm0
	movsd	-32(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -296(%rbp)		# F_L[4]

	# F_R = (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R+p_R)*u_R)
	movsd	-80(%rbp), %xmm0		# rho_R
	movsd	-88(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -304(%rbp)		# F_R[0]
	movsd	-88(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm1
	mulsd	-80(%rbp), %xmm1
	movsd	-112(%rbp), %xmm2		# p_R
	addsd	%xmm2, %xmm1
	movsd	%xmm1, -312(%rbp)		# F_R[1]
	movsd	-80(%rbp), %xmm0		# rho_R
	movsd	-88(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1		# v_R
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -320(%rbp)		# F_R[2]
	movsd	-80(%rbp), %xmm0		# rho_R
	movsd	-88(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	movsd	-104(%rbp), %xmm1		# w_R
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -328(%rbp)		# F_R[3]
	movsd	-176(%rbp), %xmm0		# E_R
	movsd	-112(%rbp), %xmm1		# p_R
	addsd	%xmm1, %xmm0
	movsd	-88(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -336(%rbp)		# F_R[4]

	# Check HLLE condition
	testq	%rbx, %rbx
	jz	.Lhllc

	# Check shock[f-1] or shock[f]
	movq	-16(%rbp), %rax
	# shock[f-1] = shock[(f-1)+1] = shock[f]
	# shock array indexed by cell+1, so shock[cell i] is at shock[i+1]
	# cell f-1: shock[f-1+1] = shock[f]
	# cell f: shock[f+1]
	movq	(%r15, %rax, 8), %rax
	testq	%rax, %rax
	jnz	.Lhlle
	leaq	1(%rax), %rax
	movq	(%r15, %rax, 8), %rax
	testq	%rax, %rax
	jz	.Lhllc

.Lhlle:
	# HLLE scheme
	pxor	%xmm1, %xmm1
	movsd	-152(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# SL > 0?
	seta	%al
	testb	$1, %al
	jz	.Lhlle_sr
	# SL > 0: F = F_L
	movsd	-264(%rbp), %xmm0
	movsd	-272(%rbp), %xmm1
	movsd	-280(%rbp), %xmm2
	movsd	-288(%rbp), %xmm3
	movsd	-296(%rbp), %xmm4
	movsd	%xmm0, -560(%rbp)
	movsd	%xmm1, -568(%rbp)
	movsd	%xmm2, -576(%rbp)
	movsd	%xmm3, -584(%rbp)
	movsd	%xmm4, -592(%rbp)
	jmp	.Lnext

.Lhlle_sr:
	# SR < 0?
	movsd	-160(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# 0 > SR? i.e. SR < 0
	seta	%al
	testb	$1, %al
	jnz	.Lhlle_mid
	# SR < 0: F = F_R
	movsd	-304(%rbp), %xmm0
	movsd	-312(%rbp), %xmm1
	movsd	-320(%rbp), %xmm2
	movsd	-328(%rbp), %xmm3
	movsd	-336(%rbp), %xmm4
	movsd	%xmm0, -560(%rbp)
	movsd	%xmm1, -568(%rbp)
	movsd	%xmm2, -576(%rbp)
	movsd	%xmm3, -584(%rbp)
	movsd	%xmm4, -592(%rbp)
	jmp	.Lnext

.Lhlle_mid:
	# F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
	movsd	-160(%rbp), %xmm0		# SR
	movsd	-152(%rbp), %xmm1		# SL
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -376(%rbp)		# SR - SL
	movsd	-160(%rbp), %xmm1		# SR
	movsd	-152(%rbp), %xmm2		# SL
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, -384(%rbp)		# SR*SL

	# Component 0
	movsd	-160(%rbp), %xmm0		# SR
	movsd	-264(%rbp), %xmm1		# F_L[0]
	mulsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1		# SL
	movsd	-304(%rbp), %xmm2		# F_R[0]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-384(%rbp), %xmm1		# SR*SL
	movsd	-224(%rbp), %xmm2		# U_R[0]
	movsd	-184(%rbp), %xmm3		# U_L[0]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-376(%rbp), %xmm0
	movsd	%xmm0, -560(%rbp)

	# Component 1
	movsd	-160(%rbp), %xmm0		# SR
	movsd	-272(%rbp), %xmm1		# F_L[1]
	mulsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1		# SL
	movsd	-312(%rbp), %xmm2		# F_R[1]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-384(%rbp), %xmm1		# SR*SL
	movsd	-232(%rbp), %xmm2		# U_R[1]
	movsd	-192(%rbp), %xmm3		# U_L[1]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-376(%rbp), %xmm0
	movsd	%xmm0, -568(%rbp)

	# Component 2
	movsd	-160(%rbp), %xmm0		# SR
	movsd	-280(%rbp), %xmm1		# F_L[2]
	mulsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1		# SL
	movsd	-320(%rbp), %xmm2		# F_R[2]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-384(%rbp), %xmm1		# SR*SL
	movsd	-240(%rbp), %xmm2		# U_R[2]
	movsd	-200(%rbp), %xmm3		# U_L[2]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-376(%rbp), %xmm0
	movsd	%xmm0, -576(%rbp)

	# Component 3
	movsd	-160(%rbp), %xmm0		# SR
	movsd	-288(%rbp), %xmm1		# F_L[3]
	mulsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1		# SL
	movsd	-328(%rbp), %xmm2		# F_R[3]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-384(%rbp), %xmm1		# SR*SL
	movsd	-248(%rbp), %xmm2		# U_R[3]
	movsd	-208(%rbp), %xmm3		# U_L[3]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-376(%rbp), %xmm0
	movsd	%xmm0, -584(%rbp)

	# Component 4
	movsd	-160(%rbp), %xmm0		# SR
	movsd	-296(%rbp), %xmm1		# F_L[4]
	mulsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1		# SL
	movsd	-336(%rbp), %xmm2		# F_R[4]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-384(%rbp), %xmm1		# SR*SL
	movsd	-256(%rbp), %xmm2		# U_R[4]
	movsd	-216(%rbp), %xmm3		# U_L[4]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-376(%rbp), %xmm0
	movsd	%xmm0, -592(%rbp)
	jmp	.Lnext

.Lhllc:
	# HLLC scheme
	# Check SL >= 0
	pxor	%xmm1, %xmm1
	movsd	-152(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# 0 < SL? i.e. SL > 0
	seta	%al
	testb	$1, %al
	jz	.Lhllc_sl_nonneg
	# SL >= 0: F = F_L
	movsd	-264(%rbp), %xmm0
	movsd	-272(%rbp), %xmm1
	movsd	-280(%rbp), %xmm2
	movsd	-288(%rbp), %xmm3
	movsd	-296(%rbp), %xmm4
	movsd	%xmm0, -560(%rbp)
	movsd	%xmm1, -568(%rbp)
	movsd	%xmm2, -576(%rbp)
	movsd	%xmm3, -584(%rbp)
	movsd	%xmm4, -592(%rbp)
	jmp	.Lnext

.Lhllc_sl_nonneg:
	# Compute qs
	# SR - u_R
	movsd	-160(%rbp), %xmm0		# SR
	movsd	-88(%rbp), %xmm1		# u_R
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -392(%rbp)		# SR - u_R

	# SL - u_L
	movsd	-152(%rbp), %xmm0		# SL
	movsd	-32(%rbp), %xmm1		# u_L
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -400(%rbp)		# SL - u_L

	# rho_R*u_R*(SR - u_R)
	movsd	-80(%rbp), %xmm0		# rho_R
	movsd	-88(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	mulsd	-392(%rbp), %xmm0
	movsd	%xmm0, -408(%rbp)		# temp

	# rho_L*u_L*(SL - u_L)
	movsd	-24(%rbp), %xmm1		# rho_L
	movsd	-32(%rbp), %xmm2		# u_L
	mulsd	%xmm2, %xmm1
	mulsd	-400(%rbp), %xmm1
	movsd	%xmm1, -416(%rbp)		# temp

	# numerator = rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R
	movsd	-408(%rbp), %xmm0
	movsd	-416(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-56(%rbp), %xmm1		# p_L
	addsd	%xmm1, %xmm0
	movsd	-112(%rbp), %xmm1		# p_R
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -408(%rbp)		# numerator

	# denominator = rho_R*(SR - u_R) - rho_L*(SL - u_L)
	movsd	-80(%rbp), %xmm0		# rho_R
	mulsd	-392(%rbp), %xmm0
	movsd	-24(%rbp), %xmm1		# rho_L
	mulsd	-400(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -416(%rbp)		# denominator

	# qs = numerator / denominator
	movsd	-408(%rbp), %xmm0
	divsd	-416(%rbp), %xmm0
	movsd	%xmm0, -424(%rbp)		# qs

	# ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
	# Note: ps uses L-side values
	movsd	-424(%rbp), %xmm0		# qs
	movsd	-32(%rbp), %xmm1		# u_L
	subsd	%xmm1, %xmm0
	movsd	-24(%rbp), %xmm1		# rho_L
	mulsd	-400(%rbp), %xmm1		# rho_L * (SL - u_L)
	mulsd	%xmm1, %xmm0
	movsd	-56(%rbp), %xmm1		# p_L
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -432(%rbp)		# ps

	# Determine K and S
	pxor	%xmm1, %xmm1
	movsd	-424(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# qs >= 0?
	seta	%al
	testb	$1, %al
	jz	.Lhllc_qs_neg
	# qs >= 0: K = L, S = SL
	movsd	-152(%rbp), %xmm0		# SL
	movsd	%xmm0, -440(%rbp)		# S
	movsd	-32(%rbp), %xmm0		# u_L
	movsd	%xmm0, -448(%rbp)		# u_K
	movsd	-40(%rbp), %xmm0		# v_L
	movsd	%xmm0, -456(%rbp)		# v_K
	movsd	-48(%rbp), %xmm0		# w_L
	movsd	%xmm0, -464(%rbp)		# w_K
	movsd	-24(%rbp), %xmm0		# rho_L
	movsd	%xmm0, -472(%rbp)		# rho_K
	movsd	-168(%rbp), %xmm0		# E_L
	movsd	%xmm0, -480(%rbp)		# E_K
	movsd	-56(%rbp), %xmm0		# p_L
	movsd	%xmm0, -488(%rbp)		# p_K
	jmp	.Lhllc_compute

.Lhllc_qs_neg:
	# Check SR >= 0
	movsd	-160(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# 0 <= SR? (SR >= 0)
	seta	%al
	testb	$1, %al
	jz	.Lhllc_sr_neg
	# SR >= 0: K = R, S = SR
	movsd	-160(%rbp), %xmm0		# SR
	movsd	%xmm0, -440(%rbp)		# S
	movsd	-88(%rbp), %xmm0		# u_R
	movsd	%xmm0, -448(%rbp)		# u_K
	movsd	-96(%rbp), %xmm0		# v_R
	movsd	%xmm0, -456(%rbp)		# v_K
	movsd	-104(%rbp), %xmm0		# w_R
	movsd	%xmm0, -464(%rbp)		# w_K
	movsd	-80(%rbp), %xmm0		# rho_R
	movsd	%xmm0, -472(%rbp)		# rho_K
	movsd	-176(%rbp), %xmm0		# E_R
	movsd	%xmm0, -480(%rbp)		# E_K
	movsd	-112(%rbp), %xmm0		# p_R
	movsd	%xmm0, -488(%rbp)		# p_K
	jmp	.Lhllc_compute

.Lhllc_sr_neg:
	# SR < 0: F = F_R
	movsd	-304(%rbp), %xmm0
	movsd	-312(%rbp), %xmm1
	movsd	-320(%rbp), %xmm2
	movsd	-328(%rbp), %xmm3
	movsd	-336(%rbp), %xmm4
	movsd	%xmm0, -560(%rbp)
	movsd	%xmm1, -568(%rbp)
	movsd	%xmm2, -576(%rbp)
	movsd	%xmm3, -584(%rbp)
	movsd	%xmm4, -592(%rbp)
	jmp	.Lnext

.Lhllc_compute:
	# d = S - qs
	movsd	-440(%rbp), %xmm0		# S
	movsd	-424(%rbp), %xmm1		# qs
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -496(%rbp)		# d

	# (S - u_K) / d
	movsd	-440(%rbp), %xmm0		# S
	movsd	-448(%rbp), %xmm1		# u_K
	subsd	%xmm1, %xmm0
	divsd	-496(%rbp), %xmm0
	movsd	%xmm0, -504(%rbp)		# (S-u_K)/d

	# Us[0] = rho_K * (S - u_K)/d
	movsd	-472(%rbp), %xmm0		# rho_K
	mulsd	-504(%rbp), %xmm0
	movsd	%xmm0, -512(%rbp)

	# Us[1] = rho_K * (S - u_K)/d * qs
	movsd	-512(%rbp), %xmm0
	mulsd	-424(%rbp), %xmm0
	movsd	%xmm0, -520(%rbp)

	# Us[2] = rho_K * v_K * (S - u_K)/d
	movsd	-472(%rbp), %xmm0		# rho_K
	movsd	-456(%rbp), %xmm1		# v_K
	mulsd	%xmm1, %xmm0
	mulsd	-504(%rbp), %xmm0
	movsd	%xmm0, -528(%rbp)

	# Us[3] = rho_K * w_K * (S - u_K)/d
	movsd	-472(%rbp), %xmm0		# rho_K
	movsd	-464(%rbp), %xmm1		# w_K
	mulsd	%xmm1, %xmm0
	mulsd	-504(%rbp), %xmm0
	movsd	%xmm0, -536(%rbp)

	# Us[4] = E_K * (S - u_K)/d + (ps*qs - p_K*u_K)/d
	movsd	-480(%rbp), %xmm0		# E_K
	mulsd	-504(%rbp), %xmm0
	movsd	-432(%rbp), %xmm1		# ps
	mulsd	-424(%rbp), %xmm1		# ps * qs
	movsd	-488(%rbp), %xmm2		# p_K
	movsd	-448(%rbp), %xmm3		# u_K
	mulsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm1
	divsd	-496(%rbp), %xmm1		# (ps*qs - p_K*u_K)/d
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -544(%rbp)		# Us[4]

	# Now F = F_K + S * (Us - U_K)
	# Determine F_K and U_K based on K
	# We need to check if K=L or K=R
	# If S == SL then K=L, else K=R (since S is either SL or SR)
	# Compare S with SL
	movsd	-440(%rbp), %xmm0		# S
	movsd	-152(%rbp), %xmm1		# SL
	subsd	%xmm1, %xmm0
	# Check if zero
	movapd	%xmm0, %xmm2
	andpd	%xmm2, %xmm2
	movdqa	%xmm2, %xmm3
	movd	%xmm3, %eax
	cmpq	$0, %rax
	jne	.Lhllc_kR

.Lhllc_kL:
	# K=L: F = F_L + S*(Us - U_L)
	# Component 0
	movsd	-264(%rbp), %xmm0		# F_L[0]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-512(%rbp), %xmm2		# Us[0]
	movsd	-184(%rbp), %xmm3		# U_L[0]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -560(%rbp)

	# Component 1
	movsd	-272(%rbp), %xmm0		# F_L[1]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-520(%rbp), %xmm2		# Us[1]
	movsd	-192(%rbp), %xmm3		# U_L[1]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -568(%rbp)

	# Component 2
	movsd	-280(%rbp), %xmm0		# F_L[2]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-528(%rbp), %xmm2		# Us[2]
	movsd	-200(%rbp), %xmm3		# U_L[2]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -576(%rbp)

	# Component 3
	movsd	-288(%rbp), %xmm0		# F_L[3]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-536(%rbp), %xmm2		# Us[3]
	movsd	-208(%rbp), %xmm3		# U_L[3]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -584(%rbp)

	# Component 4
	movsd	-296(%rbp), %xmm0		# F_L[4]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-544(%rbp), %xmm2		# Us[4]
	movsd	-216(%rbp), %xmm3		# U_L[4]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -592(%rbp)
	jmp	.Lnext

.Lhllc_kR:
	# K=R: F = F_R + S*(Us - U_R)
	# Component 0
	movsd	-304(%rbp), %xmm0		# F_R[0]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-512(%rbp), %xmm2		# Us[0]
	movsd	-224(%rbp), %xmm3		# U_R[0]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -560(%rbp)

	# Component 1
	movsd	-312(%rbp), %xmm0		# F_R[1]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-520(%rbp), %xmm2		# Us[1]
	movsd	-232(%rbp), %xmm3		# U_R[1]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -568(%rbp)

	# Component 2
	movsd	-320(%rbp), %xmm0		# F_R[2]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-528(%rbp), %xmm2		# Us[2]
	movsd	-240(%rbp), %xmm3		# U_R[2]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -576(%rbp)

	# Component 3
	movsd	-328(%rbp), %xmm0		# F_R[3]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-536(%rbp), %xmm2		# Us[3]
	movsd	-248(%rbp), %xmm3		# U_R[3]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -584(%rbp)

	# Component 4
	movsd	-336(%rbp), %xmm0		# F_R[4]
	movsd	-440(%rbp), %xmm1		# S
	movsd	-544(%rbp), %xmm2		# Us[4]
	movsd	-256(%rbp), %xmm3		# U_R[4]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -592(%rbp)

.Lnext:
	# Store flux
	movq	-16(%rbp), %rax
	imulq	$40, %rax
	leaq	(%r11, %rax), %rcx
	movsd	-560(%rbp), (%rcx)
	movsd	-568(%rbp), 8(%rcx)
	movsd	-576(%rbp), 16(%rcx)
	movsd	-584(%rbp), 24(%rcx)
	movsd	-592(%rbp), 32(%rcx)

	# Next face
	leaq	1(%rax), %rax
	cmpq	%r12, %rax
	jle	.Lface_loop

.Ldone:
	leave
	ret

.Lzero_flux:
	movq	-16(%rbp), %rax
	imulq	$40, %rax
	leaq	(%r11, %rax), %rcx
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%rcx)
	movsd	%xmm0, 8(%rcx)
	movsd	%xmm0, 16(%rcx)
	movsd	%xmm0, 24(%rcx)
	movsd	%xmm0, 32(%rcx)
	jmp	.Lnext

	.size	spark_riemann, .-spark_riemann
