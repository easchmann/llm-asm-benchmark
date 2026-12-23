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
	subq	$512, %rsp

	# Arguments (System V):
	# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r15		# shock
	movq	%r8, %rbx		# hybrid
	movq	%r9, %r11		# flux
	movsd	%xmm0, -8(%rbp)		# tiny

	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %rax

.Lface_loop:
	# f = %rax
	movq	%rax, -512(%rbp)		# store f

	# L = qp[7*(f+0+1)+v] = qp + 56*f
	movq	%rax, %rcx
	imulq	$56, %rcx
	addq	%r14, %rcx

	# R = qm[7*(f+1+1)+v] = qm + 56*(f+1)
	leaq	1(%rax), %rdx
	imulq	$56, %rdx
	addq	%r13, %rdx

	# Load L: rho, u, v, w, p, gamma, re
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -16(%rbp)		# rho_L
	movsd	8(%rcx), %xmm0
	movsd	%xmm0, -24(%rbp)		# u_L
	movsd	16(%rcx), %xmm0
	movsd	%xmm0, -32(%rbp)		# v_L
	movsd	24(%rcx), %xmm0
	movsd	%xmm0, -40(%rbp)		# w_L
	movsd	32(%rcx), %xmm0
	movsd	%xmm0, -48(%rbp)		# p_L
	movsd	40(%rcx), %xmm0
	movsd	%xmm0, -56(%rbp)		# gamma_L
	movsd	48(%rcx), %xmm0
	movsd	%xmm0, -64(%rbp)		# re_L

	# Load R
	movsd	(%rdx), %xmm0
	movsd	%xmm0, -72(%rbp)		# rho_R
	movsd	8(%rdx), %xmm0
	movsd	%xmm0, -80(%rbp)		# u_R
	movsd	16(%rdx), %xmm0
	movsd	%xmm0, -88(%rbp)		# v_R
	movsd	24(%rdx), %xmm0
	movsd	%xmm0, -96(%rbp)		# w_R
	movsd	32(%rdx), %xmm0
	movsd	%xmm0, -104(%rbp)		# p_R
	movsd	40(%rdx), %xmm0
	movsd	%xmm0, -112(%rbp)		# gamma_R
	movsd	48(%rdx), %xmm0
	movsd	%xmm0, -120(%rbp)		# re_R

	# Check if any of rho_L, rho_R, p_L, p_R is in (0, tiny)
	pxor	%xmm1, %xmm1		# zero

	# Check rho_L: 0 < rho_L < tiny
	movsd	-16(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# 0 < rho_L?
	seta	%al
	testb	$1, %al
	jz	.Lrhol_ok
	cmpltsd	-8(%rbp), %xmm0		# tiny > rho_L? (i.e. rho_L < tiny)
	seta	%al
	testb	$1, %al
	jz	.Lrhol_ok
	jmp	.Lzero_flux

.Lrhol_ok:
	# Check rho_R: 0 < rho_R < tiny
	movsd	-72(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lrhorr_ok
	cmpltsd	-8(%rbp), %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lrhorr_ok
	jmp	.Lzero_flux

.Lrhorr_ok:
	# Check p_L: 0 < p_L < tiny
	movsd	-48(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lpol_ok
	cmpltsd	-8(%rbp), %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lpol_ok
	jmp	.Lzero_flux

.Lpol_ok:
	# Check p_R: 0 < p_R < tiny
	movsd	-104(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lpor_ok
	cmpltsd	-8(%rbp), %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lpor_ok
	jmp	.Lzero_flux

.Lpor_ok:
	# c_L = sqrt(gamma_L * p_L / rho_L)
	movsd	-56(%rbp), %xmm0		# gamma_L
	mulsd	-48(%rbp), %xmm0		# * p_L
	divsd	-16(%rbp), %xmm0		# / rho_L
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, -128(%rbp)		# c_L

	# c_R = sqrt(gamma_R * p_R / rho_R)
	movsd	-112(%rbp), %xmm0		# gamma_R
	mulsd	-104(%rbp), %xmm0		# * p_R
	divsd	-72(%rbp), %xmm0		# / rho_R
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, -136(%rbp)		# c_R

	# SL = min(u_L - c_L, u_R - c_R)
	movsd	-24(%rbp), %xmm0		# u_L
	subsd	-128(%rbp), %xmm0		# u_L - c_L
	movsd	-80(%rbp), %xmm1		# u_R
	subsd	-136(%rbp), %xmm1		# u_R - c_R
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -144(%rbp)		# SL

	# SR = max(u_L + c_L, u_R + c_R)
	movsd	-24(%rbp), %xmm0		# u_L
	addsd	-128(%rbp), %xmm0		# u_L + c_L
	movsd	-80(%rbp), %xmm1		# u_R
	addsd	-136(%rbp), %xmm1		# u_R + c_R
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -152(%rbp)		# SR

	# E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
	movsd	-24(%rbp), %xmm0		# u_L
	mulsd	%xmm0, %xmm0		# u_L^2
	movsd	-32(%rbp), %xmm1		# v_L
	mulsd	%xmm1, %xmm1		# v_L^2
	addsd	%xmm1, %xmm0
	movsd	-40(%rbp), %xmm1		# w_L
	mulsd	%xmm1, %xmm1		# w_L^2
	addsd	%xmm1, %xmm0
	movsd	-16(%rbp), %xmm1		# rho_L
	mulsd	%xmm1, %xmm0
	movsd	-16(%rbp), %xmm1		# use temp
	movl	$0x3F000000, %eax		# 0.5 as int
	movd	%eax, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-64(%rbp), %xmm1		# re_L
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -160(%rbp)		# E_L

	# E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
	movsd	-80(%rbp), %xmm0		# u_R
	mulsd	%xmm0, %xmm0		# u_R^2
	movsd	-88(%rbp), %xmm1		# v_R
	mulsd	%xmm1, %xmm1		# v_R^2
	addsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1		# w_R
	mulsd	%xmm1, %xmm1		# w_R^2
	addsd	%xmm1, %xmm0
	movsd	-72(%rbp), %xmm1		# rho_R
	mulsd	%xmm1, %xmm0
	movl	$0x3F000000, %eax		# 0.5 as int
	movd	%eax, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-120(%rbp), %xmm1		# re_R
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -168(%rbp)		# E_R

	# U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
	movsd	-16(%rbp), %xmm0		# rho_L
	movsd	%xmm0, -256(%rbp)		# U_L[0]
	movsd	-24(%rbp), %xmm1		# u_L
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -264(%rbp)		# U_L[1]
	movsd	-32(%rbp), %xmm1		# v_L
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -272(%rbp)		# U_L[2]
	movsd	-40(%rbp), %xmm1		# w_L
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -280(%rbp)		# U_L[3]
	movsd	-160(%rbp), %xmm0
	movsd	%xmm0, -288(%rbp)		# U_L[4]

	# U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
	movsd	-72(%rbp), %xmm0		# rho_R
	movsd	%xmm0, -296(%rbp)		# U_R[0]
	movsd	-80(%rbp), %xmm1		# u_R
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -304(%rbp)		# U_R[1]
	movsd	-88(%rbp), %xmm1		# v_R
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -312(%rbp)		# U_R[2]
	movsd	-96(%rbp), %xmm1		# w_R
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -320(%rbp)		# U_R[3]
	movsd	-168(%rbp), %xmm0
	movsd	%xmm0, -328(%rbp)		# U_R[4]

	# F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
	movsd	-16(%rbp), %xmm0		# rho_L
	movsd	-24(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -176(%rbp)		# F_L[0]
	movsd	-24(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm1
	mulsd	-16(%rbp), %xmm1
	movsd	-48(%rbp), %xmm2		# p_L
	addsd	%xmm2, %xmm1
	movsd	%xmm1, -184(%rbp)		# F_L[1]
	movsd	-16(%rbp), %xmm0		# rho_L
	movsd	-24(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm0
	movsd	-32(%rbp), %xmm1		# v_L
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -192(%rbp)		# F_L[2]
	movsd	-16(%rbp), %xmm0		# rho_L
	movsd	-24(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm0
	movsd	-40(%rbp), %xmm1		# w_L
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -200(%rbp)		# F_L[3]
	movsd	-160(%rbp), %xmm0		# E_L
	movsd	-48(%rbp), %xmm1		# p_L
	addsd	%xmm1, %xmm0
	movsd	-24(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -208(%rbp)		# F_L[4]

	# F_R = (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R+p_R)*u_R)
	movsd	-72(%rbp), %xmm0		# rho_R
	movsd	-80(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -216(%rbp)		# F_R[0]
	movsd	-80(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm1
	mulsd	-72(%rbp), %xmm1
	movsd	-104(%rbp), %xmm2		# p_R
	addsd	%xmm2, %xmm1
	movsd	%xmm1, -224(%rbp)		# F_R[1]
	movsd	-72(%rbp), %xmm0		# rho_R
	movsd	-80(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	movsd	-88(%rbp), %xmm1		# v_R
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -232(%rbp)		# F_R[2]
	movsd	-72(%rbp), %xmm0		# rho_R
	movsd	-80(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1		# w_R
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -240(%rbp)		# F_R[3]
	movsd	-168(%rbp), %xmm0		# E_R
	movsd	-104(%rbp), %xmm1		# p_R
	addsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -248(%rbp)		# F_R[4]

	# Check HLLE condition
	testq	%rbx, %rbx
	jz	.Lhllc

	# Check shock[f-1] or shock[f]
	movq	-512(%rbp), %rax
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
	movsd	-144(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# SL > 0?
	seta	%al
	testb	$1, %al
	jz	.Lhlle_sr
	# SL > 0: F = F_L
	movsd	-176(%rbp), %xmm0
	movsd	-184(%rbp), %xmm1
	movsd	-192(%rbp), %xmm2
	movsd	-200(%rbp), %xmm3
	movsd	-208(%rbp), %xmm4
	movsd	%xmm0, -400(%rbp)
	movsd	%xmm1, -408(%rbp)
	movsd	%xmm2, -416(%rbp)
	movsd	%xmm3, -424(%rbp)
	movsd	%xmm4, -432(%rbp)
	jmp	.Lnext

.Lhlle_sr:
	# SR < 0?
	movsd	-152(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# 0 > SR? i.e. SR < 0
	seta	%al
	testb	$1, %al
	jnz	.Lhlle_mid
	# SR < 0: F = F_R
	movsd	-216(%rbp), %xmm0
	movsd	-224(%rbp), %xmm1
	movsd	-232(%rbp), %xmm2
	movsd	-240(%rbp), %xmm3
	movsd	-248(%rbp), %xmm4
	movsd	%xmm0, -400(%rbp)
	movsd	%xmm1, -408(%rbp)
	movsd	%xmm2, -416(%rbp)
	movsd	%xmm3, -424(%rbp)
	movsd	%xmm4, -432(%rbp)
	jmp	.Lnext

.Lhlle_mid:
	# F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
	movsd	-152(%rbp), %xmm0		# SR
	movsd	-144(%rbp), %xmm1		# SL
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -344(%rbp)		# SR - SL
	movsd	-152(%rbp), %xmm1		# SR
	movsd	-144(%rbp), %xmm2		# SL
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, -352(%rbp)		# SR*SL

	# Component 0
	movsd	-152(%rbp), %xmm0		# SR
	movsd	-176(%rbp), %xmm1		# F_L[0]
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1		# SL
	movsd	-216(%rbp), %xmm2		# F_R[0]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-352(%rbp), %xmm1		# SR*SL
	movsd	-296(%rbp), %xmm2		# U_R[0]
	movsd	-256(%rbp), %xmm3		# U_L[0]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -400(%rbp)

	# Component 1
	movsd	-152(%rbp), %xmm0		# SR
	movsd	-184(%rbp), %xmm1		# F_L[1]
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1		# SL
	movsd	-224(%rbp), %xmm2		# F_R[1]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-352(%rbp), %xmm1		# SR*SL
	movsd	-304(%rbp), %xmm2		# U_R[1]
	movsd	-264(%rbp), %xmm3		# U_L[1]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -408(%rbp)

	# Component 2
	movsd	-152(%rbp), %xmm0		# SR
	movsd	-192(%rbp), %xmm1		# F_L[2]
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1		# SL
	movsd	-232(%rbp), %xmm2		# F_R[2]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-352(%rbp), %xmm1		# SR*SL
	movsd	-312(%rbp), %xmm2		# U_R[2]
	movsd	-272(%rbp), %xmm3		# U_L[2]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -416(%rbp)

	# Component 3
	movsd	-152(%rbp), %xmm0		# SR
	movsd	-200(%rbp), %xmm1		# F_L[3]
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1		# SL
	movsd	-240(%rbp), %xmm2		# F_R[3]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-352(%rbp), %xmm1		# SR*SL
	movsd	-320(%rbp), %xmm2		# U_R[3]
	movsd	-280(%rbp), %xmm3		# U_L[3]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -424(%rbp)

	# Component 4
	movsd	-152(%rbp), %xmm0		# SR
	movsd	-208(%rbp), %xmm1		# F_L[4]
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1		# SL
	movsd	-248(%rbp), %xmm2		# F_R[4]
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-352(%rbp), %xmm1		# SR*SL
	movsd	-328(%rbp), %xmm2		# U_R[4]
	movsd	-288(%rbp), %xmm3		# U_L[4]
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -432(%rbp)
	jmp	.Lnext

.Lhllc:
	# HLLC scheme
	# Check SL >= 0
	pxor	%xmm1, %xmm1
	movsd	-144(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# 0 < SL? i.e. SL > 0
	seta	%al
	testb	$1, %al
	jz	.Lhllc_sl_nonneg
	# SL >= 0: F = F_L
	movsd	-176(%rbp), %xmm0
	movsd	-184(%rbp), %xmm1
	movsd	-192(%rbp), %xmm2
	movsd	-200(%rbp), %xmm3
	movsd	-208(%rbp), %xmm4
	movsd	%xmm0, -400(%rbp)
	movsd	%xmm1, -408(%rbp)
	movsd	%xmm2, -416(%rbp)
	movsd	%xmm3, -424(%rbp)
	movsd	%xmm4, -432(%rbp)
	jmp	.Lnext

.Lhllc_sl_nonneg:
	# Compute qs
	# numerator = rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R
	# denominator = rho_R*(SR - u_R) - rho_L*(SL - u_L)

	# SR - u_R
	movsd	-152(%rbp), %xmm0		# SR
	movsd	-80(%rbp), %xmm1		# u_R
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -360(%rbp)		# SR - u_R

	# SL - u_L
	movsd	-144(%rbp), %xmm0		# SL
	movsd	-24(%rbp), %xmm1		# u_L
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -368(%rbp)		# SL - u_L

	# rho_R*u_R*(SR - u_R)
	movsd	-72(%rbp), %xmm0		# rho_R
	movsd	-80(%rbp), %xmm1		# u_R
	mulsd	%xmm1, %xmm0
	mulsd	-360(%rbp), %xmm0
	movsd	%xmm0, -376(%rbp)

	# rho_L*u_L*(SL - u_L)
	movsd	-16(%rbp), %xmm0		# rho_L
	movsd	-24(%rbp), %xmm1		# u_L
	mulsd	%xmm1, %xmm0
	mulsd	-368(%rbp), %xmm0
	movsd	%xmm0, -384(%rbp)

	# numerator = rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R
	movsd	-376(%rbp), %xmm0
	movsd	-384(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-48(%rbp), %xmm1		# p_L
	addsd	%xmm1, %xmm0
	movsd	-104(%rbp), %xmm1		# p_R
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -392(%rbp)		# numerator

	# denominator = rho_R*(SR - u_R) - rho_L*(SL - u_L)
	movsd	-72(%rbp), %xmm0		# rho_R
	mulsd	-360(%rbp), %xmm0
	movsd	-16(%rbp), %xmm1		# rho_L
	mulsd	-368(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -336(%rbp)		# denominator

	# qs = numerator / denominator
	movsd	-392(%rbp), %xmm0
	divsd	-336(%rbp), %xmm0
	movsd	%xmm0, -336(%rbp)		# qs (overwrite denominator for reuse)

	# ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
	movsd	-336(%rbp), %xmm0		# qs
	movsd	-24(%rbp), %xmm1		# u_L
	subsd	%xmm1, %xmm0
	movsd	-16(%rbp), %xmm1		# rho_L
	mulsd	-368(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-48(%rbp), %xmm1		# p_L
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -344(%rbp)		# ps

	# Determine K and S
	pxor	%xmm1, %xmm1
	movsd	-336(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# qs >= 0?
	seta	%al
	testb	$1, %al
	jz	.Lhllc_qs_neg
	# qs >= 0: K = L, S = SL
	movsd	-144(%rbp), %xmm0		# SL
	movsd	%xmm0, -352(%rbp)		# S
	movsd	-144(%rbp), %xmm0		# S = SL
	movsd	-24(%rbp), %xmm1		# u_K = u_L
	movsd	%xmm1, -360(%rbp)		# store u_K
	movsd	-32(%rbp), %xmm1		# v_K
	movsd	%xmm1, -368(%rbp)		# store v_K
	movsd	-40(%rbp), %xmm1		# w_K
	movsd	%xmm1, -376(%rbp)		# store w_K
	movsd	-16(%rbp), %xmm1		# rho_K
	movsd	%xmm1, -384(%rbp)		# store rho_K
	movsd	-160(%rbp), %xmm1		# E_K
	movsd	%xmm1, -392(%rbp)		# store E_K
	movsd	-48(%rbp), %xmm1		# p_K
	movsd	%xmm1, -400(%rbp)		# store p_K
	jmp	.Lhllc_compute

.Lhllc_qs_neg:
	# Check SR >= 0
	movsd	-152(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0		# SR >= 0?
	seta	%al
	testb	$1, %al
	jz	.Lhllc_sr_neg
	# SR >= 0: K = R, S = SR
	movsd	-152(%rbp), %xmm0		# SR
	movsd	%xmm0, -352(%rbp)		# S
	movsd	-152(%rbp), %xmm0		# S = SR
	movsd	-80(%rbp), %xmm1		# u_K = u_R
	movsd	%xmm1, -360(%rbp)		# store u_K
	movsd	-88(%rbp), %xmm1		# v_K
	movsd	%xmm1, -368(%rbp)		# store v_K
	movsd	-96(%rbp), %xmm1		# w_K
	movsd	%xmm1, -376(%rbp)		# store w_K
	movsd	-72(%rbp), %xmm1		# rho_K
	movsd	%xmm1, -384(%rbp)		# store rho_K
	movsd	-168(%rbp), %xmm1		# E_K
	movsd	%xmm1, -392(%rbp)		# store E_K
	movsd	-104(%rbp), %xmm1		# p_K
	movsd	%xmm1, -400(%rbp)		# store p_K
	jmp	.Lhllc_compute

.Lhllc_sr_neg:
	# SR < 0: F = F_R
	movsd	-216(%rbp), %xmm0
	movsd	-224(%rbp), %xmm1
	movsd	-232(%rbp), %xmm2
	movsd	-240(%rbp), %xmm3
	movsd	-248(%rbp), %xmm4
	movsd	%xmm0, -400(%rbp)
	movsd	%xmm1, -408(%rbp)
	movsd	%xmm2, -416(%rbp)
	movsd	%xmm3, -424(%rbp)
	movsd	%xmm4, -432(%rbp)
	jmp	.Lnext

.Lhllc_compute:
	# d = S - qs
	movsd	-352(%rbp), %xmm0		# S
	movsd	-336(%rbp), %xmm1		# qs
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -344(%rbp)		# d (reuse ps slot temporarily)

	# (S - u_K) / d
	movsd	-352(%rbp), %xmm0		# S
	movsd	-360(%rbp), %xmm1		# u_K
	subsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -408(%rbp)		# (S - u_K)/d

	# Us[0] = rho_K * (S - u_K)/d
	movsd	-384(%rbp), %xmm0		# rho_K
	mulsd	-408(%rbp), %xmm0
	movsd	%xmm0, -416(%rbp)

	# Us[1] = rho_K * (S - u_K)/d * qs
	movsd	-416(%rbp), %xmm0
	mulsd	-336(%rbp), %xmm0
	movsd	%xmm0, -424(%rbp)

	# Us[2] = rho_K * v_K * (S - u_K)/d
	movsd	-384(%rbp), %xmm0		# rho_K
	movsd	-368(%rbp), %xmm1		# v_K
	mulsd	%xmm1, %xmm0
	mulsd	-408(%rbp), %xmm0
	movsd	%xmm0, -432(%rbp)

	# Us[3] = rho_K * w_K * (S - u_K)/d
	movsd	-384(%rbp), %xmm0		# rho_K
	movsd	-376(%rbp), %xmm1		# w_K
	mulsd	%xmm1, %xmm0
	mulsd	-408(%rbp), %xmm0
	movsd	%xmm0, -440(%rbp)

	# Us[4] = E_K * (S - u_K)/d + (ps*qs - p_K*u_K)/d
	movsd	-392(%rbp), %xmm0		# E_K
	mulsd	-408(%rbp), %xmm0
	movsd	-344(%rbp), %xmm1		# ps (but we stored d there... need to reload)
	# Actually we need ps which was at -344 before we overwrote it
	# Let me reorganize: store ps somewhere else

	# Redo: store ps at -448
	# Let me recompute ps
	movsd	-336(%rbp), %xmm0		# qs
	movsd	-360(%rbp), %xmm1		# u_K
	subsd	%xmm1, %xmm0
	movsd	-384(%rbp), %xmm1		# rho_K
	mulsd	-360(%rbp), %xmm1		# this is wrong, need (S-u_K) not (SL-u_L)
	# Let me be more careful
	# ps = rho_K * (S - u_K) * (qs - u_K) + p_K
	movsd	-352(%rbp), %xmm0		# S
	movsd	-360(%rbp), %xmm1		# u_K
	subsd	%xmm1, %xmm0
	movsd	-384(%rbp), %xmm1		# rho_K
	mulsd	%xmm1, %xmm0
	movsd	-336(%rbp), %xmm1		# qs
	movsd	-360(%rbp), %xmm2		# u_K
	subsd	%xmm2, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-400(%rbp), %xmm1		# p_K
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -448(%rbp)		# ps

	# Now compute Us[4]
	movsd	-392(%rbp), %xmm0		# E_K
	mulsd	-408(%rbp), %xmm0
	movsd	-448(%rbp), %xmm1		# ps
	mulsd	-336(%rbp), %xmm1		# ps * qs
	movsd	-400(%rbp), %xmm2		# p_K
	movsd	-360(%rbp), %xmm3		# u_K
	mulsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm1
	divsd	-344(%rbp), %xmm1		# (ps*qs - p_K*u_K)/d
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -440(%rbp)		# Us[4] (overwrite Us[3] slot? No, Us[4] should be separate)
	# Let me use -440 for Us[3] and -448 for Us[4]
	# Actually I already used -440 for Us[3]. Let me use -456 for Us[4]
	# Redo Us[4]
	movsd	-392(%rbp), %xmm0		# E_K
	mulsd	-408(%rbp), %xmm0
	movsd	-448(%rbp), %xmm1		# ps
	mulsd	-336(%rbp), %xmm1		# ps * qs
	movsd	-400(%rbp), %xmm2		# p_K
	movsd	-360(%rbp), %xmm3		# u_K
	mulsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm1
	divsd	-344(%rbp), %xmm1		# (ps*qs - p_K*u_K)/d
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -456(%rbp)		# Us[4]

	# Now F = F_K + S * (Us - U_K)
	# Determine F_K and U_K based on K
	# If K=L: F_K at -176..-208, U_K at -256..-288
	# If K=R: F_K at -216..-248, U_K at -296..-328
	# Need to check which side. We can check if S == SL or S == SR
	# Or we can store a flag. Let's check: if K=L then S=SL, else S=SR
	# Compare S with SL
	movsd	-352(%rbp), %xmm0		# S
	movsd	-144(%rbp), %xmm1		# SL
	# Check if S == SL (they should be if K=L)
	# Use cmpunordsd or just check bits
	# Simpler: check if S is close to SL. But for exact comparison:
	# Actually we know from the logic: if qs>=0 then K=L, S=SL
	# Let's just check the sign of (S - SL)
	subsd	-144(%rbp), %xmm0
	# If xmm0 == 0, K=L
	# Convert to flag
	movapd	%xmm0, %xmm2
	# Check if zero
	andpd	%xmm2, %xmm2
	movdqa	%xmm2, %xmm3
	# Extract sign bit and all zero
	movd	%xmm3, %eax
	cmpq	$0, %rax
	jne	.Lhllc_kR

.Lhllc_kL:
	# K=L: F = F_L + SL*(Us - U_L)
	# Component 0
	movsd	-176(%rbp), %xmm0		# F_L[0]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-416(%rbp), %xmm2		# Us[0]
	movsd	-256(%rbp), %xmm3		# U_L[0]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -464(%rbp)

	# Component 1
	movsd	-184(%rbp), %xmm0		# F_L[1]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-424(%rbp), %xmm2		# Us[1]
	movsd	-264(%rbp), %xmm3		# U_L[1]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -472(%rbp)

	# Component 2
	movsd	-192(%rbp), %xmm0		# F_L[2]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-432(%rbp), %xmm2		# Us[2]
	movsd	-272(%rbp), %xmm3		# U_L[2]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -480(%rbp)

	# Component 3
	movsd	-200(%rbp), %xmm0		# F_L[3]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-440(%rbp), %xmm2		# Us[3]
	movsd	-280(%rbp), %xmm3		# U_L[3]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -488(%rbp)

	# Component 4
	movsd	-208(%rbp), %xmm0		# F_L[4]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-456(%rbp), %xmm2		# Us[4]
	movsd	-288(%rbp), %xmm3		# U_L[4]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -496(%rbp)
	jmp	.Lnext

.Lhllc_kR:
	# K=R: F = F_R + SR*(Us - U_R)
	# Component 0
	movsd	-216(%rbp), %xmm0		# F_R[0]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-416(%rbp), %xmm2		# Us[0]
	movsd	-296(%rbp), %xmm3		# U_R[0]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -464(%rbp)

	# Component 1
	movsd	-224(%rbp), %xmm0		# F_R[1]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-424(%rbp), %xmm2		# Us[1]
	movsd	-304(%rbp), %xmm3		# U_R[1]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -472(%rbp)

	# Component 2
	movsd	-232(%rbp), %xmm0		# F_R[2]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-432(%rbp), %xmm2		# Us[2]
	movsd	-312(%rbp), %xmm3		# U_R[2]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -480(%rbp)

	# Component 3
	movsd	-240(%rbp), %xmm0		# F_R[3]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-440(%rbp), %xmm2		# Us[3]
	movsd	-320(%rbp), %xmm3		# U_R[3]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -488(%rbp)

	# Component 4
	movsd	-248(%rbp), %xmm0		# F_R[4]
	movsd	-352(%rbp), %xmm1		# S
	movsd	-456(%rbp), %xmm2		# Us[4]
	movsd	-328(%rbp), %xmm3		# U_R[4]
	subsd	%xmm3, %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -496(%rbp)

.Lnext:
	# Store flux
	movq	-512(%rbp), %rax
	imulq	$40, %rax
	leaq	(%r11, %rax), %rcx
	movsd	-400(%rbp), (%rcx)
	movsd	-408(%rbp), 8(%rcx)
	movsd	-416(%rbp), 16(%rcx)
	movsd	-424(%rbp), 24(%rcx)
	movsd	-432(%rbp), 32(%rcx)

	# Next face
	leaq	1(%rax), %rax
	cmpq	%r12, %rax
	jle	.Lface_loop

.Ldone:
	leave
	ret

.Lzero_flux:
	movq	-512(%rbp), %rax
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
