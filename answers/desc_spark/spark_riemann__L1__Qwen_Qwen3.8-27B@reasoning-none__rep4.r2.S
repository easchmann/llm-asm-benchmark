	.file	"spark_riemann.S"
	.text
	.globl spark_riemann
	.type	spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$448, %rsp

	# Arguments:
	# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r15		# shock
	movq	%r8, %rbx		# hybrid
	movq	%r9, %r11		# flux
	movsd	%xmm0, -8(%rbp)	# tiny at -8(%rbp)

	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %rax

.Lface_loop:
	# f = %rax
	movq	%rax, %rcx
	imulq	$56, %rcx
	addq	%r14, %rcx		# ptr_L = qp + 56*f

	leaq	(%rax, %rax, 0), %rdx
	addq	$1, %rdx
	imulq	$56, %rdx
	addq	%r13, %rdx		# ptr_R = qm + 56*(f+1)

	# Store values on stack
	# -8(%rbp): tiny
	# -16(%rbp): rho_L
	# -24(%rbp): u_L
	# -32(%rbp): v_L
	# -40(%rbp): w_L
	# -48(%rbp): p_L
	# -56(%rbp): gamma_L
	# -64(%rbp): re_L
	# -72(%rbp): rho_R
	# -80(%rbp): u_R
	# -88(%rbp): v_R
	# -96(%rbp): w_R
	# -104(%rbp): p_R
	# -112(%rbp): gamma_R
	# -120(%rbp): re_R
	# -128(%rbp): c_L
	# -136(%rbp): c_R
	# -144(%rbp): SL
	# -152(%rbp): SR
	# -160(%rbp): E_L
	# -168(%rbp): E_R
	# -176(%rbp) to -208(%rbp): FL[0..4]
	# -216(%rbp) to -248(%rbp): FR[0..4]
	# -256(%rbp) to -288(%rbp): UL[0..4]
	# -296(%rbp) to -328(%rbp): UR[0..4]
	# -336(%rbp): qs
	# -344(%rbp): ps
	# -352(%rbp): d
	# -360(%rbp) to -392(%rbp): Us[0..4]
	# -400(%rbp) to -432(%rbp): F[0..4]
	# -440(%rbp): f (face index)

	movq	%rax, -440(%rbp)	# store f

	# Load L
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -16(%rbp)
	movsd	8(%rcx), %xmm0
	movsd	%xmm0, -24(%rbp)
	movsd	16(%rcx), %xmm0
	movsd	%xmm0, -32(%rbp)
	movsd	24(%rcx), %xmm0
	movsd	%xmm0, -40(%rbp)
	movsd	32(%rcx), %xmm0
	movsd	%xmm0, -48(%rbp)
	movsd	40(%rcx), %xmm0
	movsd	%xmm0, -56(%rbp)
	movsd	48(%rcx), %xmm0
	movsd	%xmm0, -64(%rbp)

	# Load R
	movsd	(%rdx), %xmm0
	movsd	%xmm0, -72(%rbp)
	movsd	8(%rdx), %xmm0
	movsd	%xmm0, -80(%rbp)
	movsd	16(%rdx), %xmm0
	movsd	%xmm0, -88(%rbp)
	movsd	24(%rdx), %xmm0
	movsd	%xmm0, -96(%rbp)
	movsd	32(%rdx), %xmm0
	movsd	%xmm0, -104(%rbp)
	movsd	40(%rdx), %xmm0
	movsd	%xmm0, -112(%rbp)
	movsd	48(%rdx), %xmm0
	movsd	%xmm0, -120(%rbp)

	# Check tiny condition: any of rho_L, rho_R, p_L, p_R in (0, tiny)
	pxor	%xmm1, %xmm1
	
	# Check rho_L
	movsd	-16(%rbp), %xmm0
	cmpltsd	-8(%rbp), %xmm0	# tiny < rho_L?
	seta	%al
	testb	$1, %al
	jz	.Lrhol_ok
	cmpltsd	%xmm1, %xmm0		# 0 < rho_L?
	seta	%al
	testb	$1, %al
	jz	.Lrhol_ok
	jmp	.Lzero_flux

.Lrhol_ok:
	# Check rho_R
	movsd	-72(%rbp), %xmm0
	cmpltsd	-8(%rbp), %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lrhorr_ok
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lrhorr_ok
	jmp	.Lzero_flux

.Lrhorr_ok:
	# Check p_L
	movsd	-48(%rbp), %xmm0
	cmpltsd	-8(%rbp), %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lpol_ok
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lpol_ok
	jmp	.Lzero_flux

.Lpol_ok:
	# Check p_R
	movsd	-104(%rbp), %xmm0
	cmpltsd	-8(%rbp), %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lpor_ok
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lpor_ok
	jmp	.Lzero_flux

.Lpor_ok:
	# Continue with computation
	# c_L = sqrt(gamma_L * p_L / rho_L)
	movsd	-56(%rbp), %xmm0
	mulsd	-48(%rbp), %xmm0
	divsd	-16(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, -128(%rbp)

	# c_R
	movsd	-112(%rbp), %xmm0
	mulsd	-104(%rbp), %xmm0
	divsd	-72(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, -136(%rbp)

	# SL = min(u_L - c_L, u_R - c_R)
	movsd	-24(%rbp), %xmm0
	subsd	-128(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	subsd	-136(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -144(%rbp)

	# SR = max(u_L + c_L, u_R + c_R)
	movsd	-24(%rbp), %xmm0
	addsd	-128(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	addsd	-136(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -152(%rbp)

	# E_L
	movsd	-24(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	-32(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	-40(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	-16(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	$0.5, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-64(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -160(%rbp)

	# E_R
	movsd	-80(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	-72(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	$0.5, %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-120(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -168(%rbp)

	# U_L
	movsd	-16(%rbp), %xmm0
	movsd	%xmm0, -256(%rbp)
	movsd	-24(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -264(%rbp)
	movsd	-32(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -272(%rbp)
	movsd	-40(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -280(%rbp)
	movsd	-160(%rbp), %xmm0
	movsd	%xmm0, -288(%rbp)

	# U_R
	movsd	-72(%rbp), %xmm0
	movsd	%xmm0, -296(%rbp)
	movsd	-80(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -304(%rbp)
	movsd	-88(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -312(%rbp)
	movsd	-96(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, -320(%rbp)
	movsd	-168(%rbp), %xmm0
	movsd	%xmm0, -328(%rbp)

	# F_L
	movsd	-16(%rbp), %xmm0
	movsd	-24(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -176(%rbp)
	movsd	-24(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	-16(%rbp), %xmm1
	movsd	-48(%rbp), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, -184(%rbp)
	movsd	-16(%rbp), %xmm0
	movsd	-24(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-32(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -192(%rbp)
	movsd	-16(%rbp), %xmm0
	movsd	-24(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-40(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -200(%rbp)
	movsd	-160(%rbp), %xmm0
	movsd	-48(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-24(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -208(%rbp)

	# F_R
	movsd	-72(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -216(%rbp)
	movsd	-80(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	-72(%rbp), %xmm1
	movsd	-104(%rbp), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, -224(%rbp)
	movsd	-72(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -232(%rbp)
	movsd	-72(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -240(%rbp)
	movsd	-168(%rbp), %xmm0
	movsd	-104(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -248(%rbp)

	# Check HLLE
	testq	%rbx, %rbx
	jz	.Lhllc

	# Check shock
	movq	-440(%rbp), %rax
	movq	%r15, %rcx
	movq	(%rcx, %rax, 8), %rax
	testq	%rax, %rax
	jnz	.Lhlle
	leaq	1(%rax), %rax
	movq	%r15, %rcx
	movq	(%rcx, %rax, 8), %rax
	testq	%rax, %rax
	jz	.Lhllc

.Lhlle:
	movsd	-144(%rbp), %xmm0
	pxor	%xmm1, %xmm1
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lhlle_sr
	movsd	-176(%rbp), %xmm0
	movsd	-184(%rbp), %xmm1
	movsd	-192(%rbp), %xmm2
	movsd	-200(%rbp), %xmm3
	movsd	-208(%rbp), %xmm4
	jmp	.Lstore

.Lhlle_sr:
	movsd	-152(%rbp), %xmm0
	pxor	%xmm1, %xmm1
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jnz	.Lhlle_mid
	movsd	-216(%rbp), %xmm0
	movsd	-224(%rbp), %xmm1
	movsd	-232(%rbp), %xmm2
	movsd	-240(%rbp), %xmm3
	movsd	-248(%rbp), %xmm4
	jmp	.Lstore

.Lhlle_mid:
	movsd	-152(%rbp), %xmm0
	movsd	-144(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -344(%rbp)	# SR-SL

	# F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
	# Component 0
	movsd	-152(%rbp), %xmm0
	movsd	-176(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-216(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-144(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	-296(%rbp), %xmm2
	movsd	-256(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -400(%rbp)

	# Component 1
	movsd	-152(%rbp), %xmm0
	movsd	-184(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-224(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-144(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	-304(%rbp), %xmm2
	movsd	-264(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -408(%rbp)

	# Component 2
	movsd	-152(%rbp), %xmm0
	movsd	-192(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-232(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-144(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	-312(%rbp), %xmm2
	movsd	-272(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -416(%rbp)

	# Component 3
	movsd	-152(%rbp), %xmm0
	movsd	-200(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-240(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-144(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	-320(%rbp), %xmm2
	movsd	-280(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -424(%rbp)

	# Component 4
	movsd	-152(%rbp), %xmm0
	movsd	-208(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-248(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	subsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-144(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	-328(%rbp), %xmm2
	movsd	-288(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	divsd	-344(%rbp), %xmm0
	movsd	%xmm0, -432(%rbp)
	jmp	.Lstore

.Lhllc:
	pxor	%xmm1, %xmm1
	movsd	-144(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lhllc_neg
	movsd	-176(%rbp), %xmm0
	movsd	-184(%rbp), %xmm1
	movsd	-192(%rbp), %xmm2
	movsd	-200(%rbp), %xmm3
	movsd	-208(%rbp), %xmm4
	jmp	.Lstore

.Lhllc_neg:
	# Compute qs
	movsd	-152(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	-72(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	
	movsd	-144(%rbp), %xmm3
	movsd	-24(%rbp), %xmm4
	subsd	%xmm4, %xmm3
	movsd	-24(%rbp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	-16(%rbp), %xmm5
	mulsd	%xmm5, %xmm4
	
	movsd	-48(%rbp), %xmm5
	movsd	-104(%rbp), %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm1
	subsd	%xmm4, %xmm1
	
	movsd	-152(%rbp), %xmm2
	movsd	-80(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	movsd	-72(%rbp), %xmm3
	mulsd	%xmm3, %xmm2
	
	movsd	-144(%rbp), %xmm5
	movsd	-24(%rbp), %xmm6
	subsd	%xmm6, %xmm5
	movsd	-16(%rbp), %xmm6
	mulsd	%xmm6, %xmm5
	
	subsd	%xmm5, %xmm2
	divsd	%xmm2, %xmm1
	movsd	%xmm1, -336(%rbp)	# qs

	# ps
	movsd	-144(%rbp), %xmm0
	movsd	-24(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-16(%rbp), %xmm2
	mulsd	%xmm2, %xmm0
	movsd	-336(%rbp), %xmm2
	movsd	-24(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	-48(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -344(%rbp)	# ps

	pxor	%xmm1, %xmm1
	movsd	-336(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jz	.Lhllc_qs_neg
	# qs >= 0, K=L, S=SL
	movq	$0, %rax
	jmp	.Lhllc_select

.Lhllc_qs_neg:
	pxor	%xmm1, %xmm1
	movsd	-152(%rbp), %xmm0
	cmpltsd	%xmm1, %xmm0
	seta	%al
	testb	$1, %al
	jnz	.Lhllc_sr_nonneg
	# SR < 0, F = FR
	movsd	-216(%rbp), %xmm0
	movsd	-224(%rbp), %xmm1
	movsd	-232(%rbp), %xmm2
	movsd	-240(%rbp), %xmm3
	movsd	-248(%rbp), %xmm4
	jmp	.Lstore

.Lhllc_sr_nonneg:
	movq	$1, %rax		# K=R, S=SR

.Lhllc_select:
	# d = S - qs
	testq	$1, %rax
	jnz	.Lhllc_d_R
	movsd	-144(%rbp), %xmm0
	subsd	-336(%rbp), %xmm0
	movsd	%xmm0, -352(%rbp)
	jmp	.Lhllc_us

.Lhllc_d_R:
	movsd	-152(%rbp), %xmm0
	subsd	-336(%rbp), %xmm0
	movsd	%xmm0, -352(%rbp)

.Lhllc_us:
	testq	$1, %rax
	jnz	.Lhllc_us_R
	# K=L
	movsd	-144(%rbp), %xmm0
	movsd	-24(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-16(%rbp), %xmm2
	mulsd	%xmm2, %xmm0
	divsd	-352(%rbp), %xmm0
	movsd	%xmm0, -360(%rbp)
	
	movsd	-360(%rbp), %xmm0
	movsd	-336(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -368(%rbp)
	
	movsd	-144(%rbp), %xmm0
	movsd	-24(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-32(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-16(%rbp), %xmm2
	mulsd	%xmm2, %xmm0
	divsd	-352(%rbp), %xmm0
	movsd	%xmm0, -376(%rbp)
	
	movsd	-144(%rbp), %xmm0
	movsd	-24(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-40(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-16(%rbp), %xmm2
	mulsd	%xmm2, %xmm0
	divsd	-352(%rbp), %xmm0
	movsd	%xmm0, -384(%rbp)
	
	movsd	-160(%rbp), %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-24(%rbp), %xmm2
	subsd	%xmm2, %xmm1
	mulsd	%xmm1, %xmm0
	divsd	-352(%rbp), %xmm0
	movsd	-344(%rbp), %xmm1
	movsd	-336(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	-48(%rbp), %xmm3
	movsd	-24(%rbp), %xmm4
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1
	divsd	-352(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -392(%rbp)
	jmp	.Lhllc_final

.Lhllc_us_R:
	movsd	-152(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-72(%rbp), %xmm2
	mulsd	%xmm2, %xmm0
	divsd	-352(%rbp), %xmm0
	movsd	%xmm0, -360(%rbp)
	
	movsd	-360(%rbp), %xmm0
	movsd	-336(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, -368(%rbp)
	
	movsd	-152(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-72(%rbp), %xmm2
	mulsd	%xmm2, %xmm0
	divsd	-352(%rbp), %xmm0
	movsd	%xmm0, -376(%rbp)
	
	movsd	-152(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	-72(%rbp), %xmm2
	mulsd	%xmm2, %xmm0
	divsd	-352(%rbp), %xmm0
	movsd	%xmm0, -384(%rbp)
	
	movsd	-168(%rbp), %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-80(%rbp), %xmm2
	subsd	%xmm2, %xmm1
	mulsd	%xmm1, %xmm0
	divsd	-352(%rbp), %xmm0
	movsd	-344(%rbp), %xmm1
	movsd	-336(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	-104(%rbp), %xmm3
	movsd	-80(%rbp), %xmm4
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1
	divsd	-352(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -392(%rbp)

.Lhllc_final:
	testq	$1, %rax
	jnz	.Lhllc_final_R
	# K=L
	movsd	-176(%rbp), %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-360(%rbp), %xmm2
	movsd	-256(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -400(%rbp)
	
	movsd	-184(%rbp), %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-368(%rbp), %xmm2
	movsd	-264(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -408(%rbp)
	
	movsd	-192(%rbp), %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-376(%rbp), %xmm2
	movsd	-272(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -416(%rbp)
	
	movsd	-200(%rbp), %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-384(%rbp), %xmm2
	movsd	-280(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -424(%rbp)
	
	movsd	-208(%rbp), %xmm0
	movsd	-144(%rbp), %xmm1
	movsd	-392(%rbp), %xmm2
	movsd	-288(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -432(%rbp)
	jmp	.Lstore

.Lhllc_final_R:
	movsd	-216(%rbp), %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-360(%rbp), %xmm2
	movsd	-296(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -400(%rbp)
	
	movsd	-224(%rbp), %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-368(%rbp), %xmm2
	movsd	-304(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -408(%rbp)
	
	movsd	-232(%rbp), %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-376(%rbp), %xmm2
	movsd	-312(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -416(%rbp)
	
	movsd	-240(%rbp), %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-384(%rbp), %xmm2
	movsd	-320(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -424(%rbp)
	
	movsd	-248(%rbp), %xmm0
	movsd	-152(%rbp), %xmm1
	movsd	-392(%rbp), %xmm2
	movsd	-328(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -432(%rbp)

.Lstore:
	# Store F to flux
	movq	-440(%rbp), %rax
	imulq	$40, %rax
	movq	%r11, %rcx
	addq	%rax, %rcx
	movsd	-400(%rbp), (%rcx)
	movsd	-408(%rbp), 8(%rcx)
	movsd	-416(%rbp), 16(%rcx)
	movsd	-424(%rbp), 24(%rcx)
	movsd	-432(%rbp), 32(%rcx)
	jmp	.Lnext

.Lzero_flux:
	movq	-440(%rbp), %rax
	imulq	$40, %rax
	movq	%r11, %rcx
	addq	%rax, %rcx
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%rcx)
	movsd	%xmm0, 8(%rcx)
	movsd	%xmm0, 16(%rcx)
	movsd	%xmm0, 24(%rcx)
	movsd	%xmm0, 32(%rcx)
	jmp	.Lnext

.Lnext:
	leaq	1(%rax), %rax
	cmpq	%r12, %rax
	jle	.Lface_loop

.Ldone:
	leave
	ret

	.size	spark_riemann, .-spark_riemann
