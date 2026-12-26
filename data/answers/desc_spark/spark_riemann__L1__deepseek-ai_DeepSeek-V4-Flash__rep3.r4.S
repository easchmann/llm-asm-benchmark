	.text
	.globl spark_riemann
	.type spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$400, %rsp

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r15		# shock
	movq	%r8, -320(%rbp)		# hybrid
	vmovsd	%xmm0, -8(%rbp)		# tiny
	movq	%r9, -16(%rbp)		# flux

	xorq	%rbx, %rbx		# f = 0

.Lface_loop:
	cmpq	%r12, %rbx
	jg	.Ldone

	# compute offsets
	movq	%rbx, %rax
	imulq	$7, %rax
	leaq	(%r14,%rax,8), %r10	# &qp[7*f] = left state
	leaq	(%r13,%rax,8), %r11	# &qm[7*f] = right state

	# load L state
	vmovsd	0(%r10), %xmm1		# rho_L
	vmovsd	8(%r10), %xmm2		# u_L
	vmovsd	16(%r10), %xmm3		# v_L
	vmovsd	24(%r10), %xmm4		# w_L
	vmovsd	32(%r10), %xmm5		# p_L
	vmovsd	40(%r10), %xmm6		# gamma_L
	vmovsd	48(%r10), %xmm7		# re_L

	# load R state
	vmovsd	0(%r11), %xmm8		# rho_R
	vmovsd	8(%r11), %xmm9		# u_R
	vmovsd	16(%r11), %xmm10	# v_R
	vmovsd	24(%r11), %xmm11	# w_R
	vmovsd	32(%r11), %xmm12	# p_R
	vmovsd	40(%r11), %xmm13	# gamma_R
	vmovsd	48(%r11), %xmm14	# re_R

	# tiny check
	vmovsd	-8(%rbp), %xmm0		# tiny
	vxorpd	%xmm15, %xmm15, %xmm15	# 0.0

	# rho_L
	vucomisd	%xmm15, %xmm1
	jbe	.check_rhoR
	vucomisd	%xmm0, %xmm1
	jb	.zero_flux

.check_rhoR:
	vucomisd	%xmm15, %xmm8
	jbe	.check_pL
	vucomisd	%xmm0, %xmm8
	jb	.zero_flux

.check_pL:
	vucomisd	%xmm15, %xmm5
	jbe	.check_pR
	vucomisd	%xmm0, %xmm5
	jb	.zero_flux

.check_pR:
	vucomisd	%xmm15, %xmm12
	jbe	.continue_main
	vucomisd	%xmm0, %xmm12
	jb	.zero_flux
	jmp	.continue_main

.zero_flux:
	movq	%rbx, %rax
	imulq	$5, %rax
	shlq	$3, %rax
	addq	-16(%rbp), %rax
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%rax)
	vmovsd	%xmm0, 8(%rax)
	vmovsd	%xmm0, 16(%rax)
	vmovsd	%xmm0, 24(%rax)
	vmovsd	%xmm0, 32(%rax)
	jmp	.next_face

.continue_main:
	# c_L = sqrt(gamma_L * p_L / rho_L)
	vmulsd	%xmm5, %xmm6, %xmm0
	vdivsd	%xmm1, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, -24(%rbp)	# c_L

	# c_R = sqrt(gamma_R * p_R / rho_R)
	vmulsd	%xmm12, %xmm13, %xmm0
	vdivsd	%xmm8, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, -32(%rbp)	# c_R

	# SL = min(u_L - c_L, u_R - c_R)
	vmovsd	-24(%rbp), %xmm0
	vsubsd	%xmm0, %xmm2, %xmm1	# u_L - c_L
	vmovsd	-32(%rbp), %xmm0
	vsubsd	%xmm0, %xmm9, %xmm2	# u_R - c_R
	vminsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, -40(%rbp)	# SL

	# SR = max(u_L + c_L, u_R + c_R)
	vmovsd	8(%r10), %xmm1
	vmovsd	-24(%rbp), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	8(%r11), %xmm3
	vmovsd	-32(%rbp), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmaxsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, -48(%rbp)	# SR

	# compute U_L, F_L
	vmovsd	8(%r10), %xmm1		# u_L
	vmovsd	16(%r10), %xmm2		# v_L
	vmovsd	24(%r10), %xmm3		# w_L
	vmovsd	0(%r10), %xmm4		# rho_L
	vmovsd	32(%r10), %xmm5		# p_L
	vmovsd	48(%r10), %xmm6		# re_L

	# E_L
	vmulsd	%xmm1, %xmm1, %xmm7
	vmulsd	%xmm2, %xmm2, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm8, %xmm7, %xmm7
	vaddsd	%xmm9, %xmm7, %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vmulsd	.half(%rip), %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7
	vmovsd	%xmm7, -56(%rbp)	# E_L

	vmulsd	%xmm4, %xmm1, %xmm8	# rho_L*u_L
	vmulsd	%xmm4, %xmm2, %xmm9	# rho_L*v_L
	vmulsd	%xmm4, %xmm3, %xmm10	# rho_L*w_L

	vmovsd	%xmm4, -64(%rbp)	# U_L0
	vmovsd	%xmm8, -72(%rbp)	# U_L1
	vmovsd	%xmm9, -80(%rbp)	# U_L2
	vmovsd	%xmm10, -88(%rbp)	# U_L3
	vmovsd	%xmm7, -96(%rbp)	# U_L4

	vmulsd	%xmm1, %xmm8, %xmm11	# rho_L*u_L^2
	vaddsd	%xmm5, %xmm11, %xmm11	# + p_L
	vmulsd	%xmm1, %xmm9, %xmm12	# rho_L*u_L*v_L
	vmulsd	%xmm1, %xmm10, %xmm13	# rho_L*u_L*w_L
	vaddsd	%xmm5, %xmm7, %xmm14	# E_L+p_L
	vmulsd	%xmm14, %xmm1, %xmm14	# (E_L+p_L)*u_L

	vmovsd	%xmm8, -104(%rbp)	# F_L0
	vmovsd	%xmm11, -112(%rbp)	# F_L1
	vmovsd	%xmm12, -120(%rbp)	# F_L2
	vmovsd	%xmm13, -128(%rbp)	# F_L3
	vmovsd	%xmm14, -136(%rbp)	# F_L4

	# compute U_R, F_R
	vmovsd	8(%r11), %xmm1		# u_R
	vmovsd	16(%r11), %xmm2		# v_R
	vmovsd	24(%r11), %xmm3		# w_R
	vmovsd	0(%r11), %xmm4		# rho_R
	vmovsd	32(%r11), %xmm5		# p_R
	vmovsd	48(%r11), %xmm6		# re_R

	vmulsd	%xmm1, %xmm1, %xmm7
	vmulsd	%xmm2, %xmm2, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm8, %xmm7, %xmm7
	vaddsd	%xmm9, %xmm7, %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vmulsd	.half(%rip), %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7
	vmovsd	%xmm7, -144(%rbp)	# E_R

	vmulsd	%xmm4, %xmm1, %xmm8	# rho_R*u_R
	vmulsd	%xmm4, %xmm2, %xmm9	# rho_R*v_R
	vmulsd	%xmm4, %xmm3, %xmm10	# rho_R*w_R

	vmovsd	%xmm4, -152(%rbp)	# U_R0
	vmovsd	%xmm8, -160(%rbp)	# U_R1
	vmovsd	%xmm9, -168(%rbp)	# U_R2
	vmovsd	%xmm10, -176(%rbp)	# U_R3
	vmovsd	%xmm7, -184(%rbp)	# U_R4

	vmulsd	%xmm1, %xmm8, %xmm11	# rho_R*u_R^2
	vaddsd	%xmm5, %xmm11, %xmm11
	vmulsd	%xmm1, %xmm9, %xmm12
	vmulsd	%xmm1, %xmm10, %xmm13
	vaddsd	%xmm5, %xmm7, %xmm14
	vmulsd	%xmm14, %xmm1, %xmm14

	vmovsd	%xmm8, -192(%rbp)	# F_R0
	vmovsd	%xmm11, -200(%rbp)	# F_R1
	vmovsd	%xmm12, -208(%rbp)	# F_R2
	vmovsd	%xmm13, -216(%rbp)	# F_R3
	vmovsd	%xmm14, -224(%rbp)	# F_R4

	# decide HLLE vs HLLC
	cmpq	$0, -320(%rbp)
	je	.not_hybrid

	# check shock[f] or shock[f+1]
	movq	%rbx, %rax
	imulq	$8, %rax
	addq	%r15, %rax
	movq	(%rax), %rcx
	testq	%rcx, %rcx
	jne	.use_hlle
	movq	8(%rax), %rcx
	testq	%rcx, %rcx
	jne	.use_hlle
	jmp	.not_hybrid

.use_hlle:
	# HLLE
	vmovsd	-40(%rbp), %xmm0	# SL
	vucomisd	.zero(%rip), %xmm0
	ja	.use_flux_L

	vmovsd	-48(%rbp), %xmm0	# SR
	vucomisd	.zero(%rip), %xmm0
	jb	.use_flux_R

	# F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL)
	vmovsd	-48(%rbp), %xmm0	# SR
	vmovsd	-40(%rbp), %xmm1	# SL
	vsubsd	%xmm1, %xmm0, %xmm2	# SR-SL

	# component 0
	vmovsd	-104(%rbp), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	-192(%rbp), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vmovsd	-152(%rbp), %xmm4
	vmovsd	-64(%rbp), %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3
	movq	%rbx, %rax
	imulq	$5, %rax
	shlq	$3, %rax
	addq	-16(%rbp), %rax
	vmovsd	%xmm3, 0(%rax)

	# component 1
	vmovsd	-112(%rbp), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	-200(%rbp), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vmovsd	-160(%rbp), %xmm4
	vmovsd	-72(%rbp), %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, 8(%rax)

	# component 2
	vmovsd	-120(%rbp), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	-208(%rbp), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vmovsd	-168(%rbp), %xmm4
	vmovsd	-80(%rbp), %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, 16(%rax)

	# component 3
	vmovsd	-128(%rbp), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	-216(%rbp), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vmovsd	-176(%rbp), %xmm4
	vmovsd	-88(%rbp), %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, 24(%rax)

	# component 4
	vmovsd	-136(%rbp), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	-224(%rbp), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vmovsd	-184(%rbp), %xmm4
	vmovsd	-96(%rbp), %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, 32(%rax)

	jmp	.next_face

.not_hybrid:
	# HLLC
	vmovsd	-40(%rbp), %xmm0	# SL
	vucomisd	.zero(%rip), %xmm0
	jae	.use_flux_L

	# compute qs
	vmovsd	-160(%rbp), %xmm0	# rho_R*u_R
	vmovsd	-48(%rbp), %xmm1	# SR
	vmovsd	8(%r11), %xmm2		# u_R
	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm0

	vmovsd	-72(%rbp), %xmm3	# rho_L*u_L
	vmovsd	-40(%rbp), %xmm4	# SL
	vmovsd	8(%r10), %xmm5		# u_L
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm3
	vsubsd	%xmm3, %xmm0, %xmm0

	vmovsd	32(%r10), %xmm3		# p_L
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	32(%r11), %xmm3		# p_R
	vsubsd	%xmm3, %xmm0, %xmm0	# numerator

	# denominator
	vmovsd	0(%r11), %xmm3		# rho_R
	vmovsd	-48(%rbp), %xmm4	# SR
	vmovsd	8(%r11), %xmm5		# u_R
	vsubsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm3

	vmovsd	0(%r10), %xmm6		# rho_L
	vmovsd	-40(%rbp), %xmm7	# SL
	vmovsd	8(%r10), %xmm8		# u_L
	vsubsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm6, %xmm7, %xmm6
	vsubsd	%xmm6, %xmm3, %xmm3	# denominator

	vdivsd	%xmm3, %xmm0, %xmm0	# qs
	vmovsd	%xmm0, -232(%rbp)	# qs

	# ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
	vmovsd	0(%r10), %xmm1
	vmovsd	-40(%rbp), %xmm2
	vmovsd	8(%r10), %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm1
	vmovsd	-232(%rbp), %xmm2
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm1
	vmovsd	32(%r10), %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, -240(%rbp)	# ps

	# branch
	vmovsd	-232(%rbp), %xmm0	# qs
	vucomisd	.zero(%rip), %xmm0
	jae	.use_SL

	vmovsd	-48(%rbp), %xmm0	# SR
	vucomisd	.zero(%rip), %xmm0
	jae	.use_SR

	jmp	.use_flux_R

.use_SL:
	movq	$0, %rax		# K=L
	vmovsd	-40(%rbp), %xmm0	# S=SL
	jmp	.compute_star

.use_SR:
	movq	$1, %rax		# K=R
	vmovsd	-48(%rbp), %xmm0	# S=SR
	jmp	.compute_star

.compute_star:
	vmovsd	%xmm0, -248(%rbp)	# S

	testq	%rax, %rax
	jnz	.use_R_state

	# L state
	vmovsd	0(%r10), %xmm1		# rho_L
	vmovsd	8(%r10), %xmm2		# u_L
	vmovsd	16(%r10), %xmm3		# v_L
	vmovsd	24(%r10), %xmm4		# w_L
	vmovsd	-56(%rbp), %xmm5	# E_L
	vmovsd	32(%r10), %xmm6		# p_L
	jmp	.star_common

.use_R_state:
	vmovsd	0(%r11), %xmm1		# rho_R
	vmovsd	8(%r11), %xmm2		# u_R
	vmovsd	16(%r11), %xmm3		# v_R
	vmovsd	24(%r11), %xmm4		# w_R
	vmovsd	-144(%rbp), %xmm5	# E_R
	vmovsd	32(%r11), %xmm6		# p_R

.star_common:
	# d = S - qs
	vmovsd	-248(%rbp), %xmm0
	vmovsd	-232(%rbp), %xmm7
	vsubsd	%xmm7, %xmm0, %xmm0	# d
	vmovsd	%xmm0, -256(%rbp)	# d

	# Us0 = rho_K*(S-u_K)/d
	vmovsd	-248(%rbp), %xmm8
	vsubsd	%xmm2, %xmm8, %xmm8
	vmulsd	%xmm1, %xmm8, %xmm8
	vdivsd	%xmm0, %xmm8, %xmm8
	vmovsd	%xmm8, -264(%rbp)	# Us0

	# Us1 = Us0 * qs
	vmulsd	-232(%rbp), %xmm8, %xmm9
	vmovsd	%xmm9, -272(%rbp)	# Us1

	# Us2 = Us0 * v_K
	vmulsd	%xmm3, %xmm8, %xmm10
	vmovsd	%xmm10, -280(%rbp)	# Us2

	# Us3 = Us0 * w_K
	vmulsd	%xmm4, %xmm8, %xmm11
	vmovsd	%xmm11, -288(%rbp)	# Us3

	# Us4 = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d
	vmovsd	-248(%rbp), %xmm12
	vsubsd	%xmm2, %xmm12, %xmm12
	vmulsd	%xmm5, %xmm12, %xmm12
	vdivsd	%xmm0, %xmm12, %xmm12

	vmovsd	-240(%rbp), %xmm13	# ps
	vmulsd	-232(%rbp), %xmm13, %xmm13	# ps*qs
	vmulsd	%xmm6, %xmm2, %xmm14	# p_K*u_K
	vsubsd	%xmm14, %xmm13, %xmm13
	vdivsd	%xmm0, %xmm13, %xmm13
	vaddsd	%xmm12, %xmm13, %xmm13
	vmovsd	%xmm13, -296(%rbp)	# Us4

	# F = F_K + S*(Us - U_K)
	testq	%rax, %rax
	jnz	.use_FR_star

	# L star
	vmovsd	-104(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1	# S
	vmovsd	-264(%rbp), %xmm2	# Us0
	vmovsd	0(%r10), %xmm3		# U_K0
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	movq	%rbx, %rax
	imulq	$5, %rax
	shlq	$3, %rax
	addq	-16(%rbp), %rax
	vmovsd	%xmm0, 0(%rax)

	vmovsd	-112(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1
	vmovsd	-272(%rbp), %xmm2
	vmovsd	-72(%rbp), %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rax)

	vmovsd	-120(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1
	vmovsd	-280(%rbp), %xmm2
	vmovsd	-80(%rbp), %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 16(%rax)

	vmovsd	-128(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1
	vmovsd	-288(%rbp), %xmm2
	vmovsd	-88(%rbp), %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 24(%rax)

	vmovsd	-136(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1
	vmovsd	-296(%rbp), %xmm2
	vmovsd	-96(%rbp), %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%rax)

	jmp	.next_face

.use_FR_star:
	vmovsd	-192(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1
	vmovsd	-264(%rbp), %xmm2
	vmovsd	0(%r11), %xmm3		# rho_R
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	movq	%rbx, %rax
	imulq	$5, %rax
	shlq	$3, %rax
	addq	-16(%rbp), %rax
	vmovsd	%xmm0, 0(%rax)

	vmovsd	-200(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1
	vmovsd	-272(%rbp), %xmm2
	vmovsd	-160(%rbp), %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rax)

	vmovsd	-208(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1
	vmovsd	-280(%rbp), %xmm2
	vmovsd	-168(%rbp), %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 16(%rax)

	vmovsd	-216(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1
	vmovsd	-288(%rbp), %xmm2
	vmovsd	-176(%rbp), %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 24(%rax)

	vmovsd	-224(%rbp), %xmm0
	vmovsd	-248(%rbp), %xmm1
	vmovsd	-296(%rbp), %xmm2
	vmovsd	-184(%rbp), %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%rax)

	jmp	.next_face

.use_flux_L:
	movq	%rbx, %rax
	imulq	$5, %rax
	shlq	$3, %rax
	addq	-16(%rbp), %rax
	vmovsd	-104(%rbp), %xmm0
	vmovsd	%xmm0, 0(%rax)
	vmovsd	-112(%rbp), %xmm0
	vmovsd	%xmm0, 8(%rax)
	vmovsd	-120(%rbp), %xmm0
	vmovsd	%xmm0, 16(%rax)
	vmovsd	-128(%rbp), %xmm0
	vmovsd	%xmm0, 24(%rax)
	vmovsd	-136(%rbp), %xmm0
	vmovsd	%xmm0, 32(%rax)
	jmp	.next_face

.use_flux_R:
	movq	%rbx, %rax
	imulq	$5, %rax
	shlq	$3, %rax
	addq	-16(%rbp), %rax
	vmovsd	-192(%rbp), %xmm0
	vmovsd	%xmm0, 0(%rax)
	vmovsd	-200(%rbp), %xmm0
	vmovsd	%xmm0, 8(%rax)
	vmovsd	-208(%rbp), %xmm0
	vmovsd	%xmm0, 16(%rax)
	vmovsd	-216(%rbp), %xmm0
	vmovsd	%xmm0, 24(%rax)
	vmovsd	-224(%rbp), %xmm0
	vmovsd	%xmm0, 32(%rax)
	jmp	.next_face

.next_face:
	incq	%rbx
	jmp	.Lface_loop

.Ldone:
	addq	$400, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.section .rodata
.zero:	.double 0.0
.half:	.double 0.5

.size	spark_riemann, .-spark_riemann
