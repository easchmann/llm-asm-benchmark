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
	subq	$128, %rsp

	# Save arguments
	movq	%rdi, %r10		# n
	movq	%rsi, %r11		# q
	movq	%rdx, %r12		# shock
	movq	%rcx, %r13		# hybrid

	# Get stack args (System V: rdi, rsi, rdx, rcx, r8, r9, then stack)
	# tiny is in r8, smalldens in r9, then stack: smallpres, cvisc, flux
	movq	%r8, %r14		# tiny (as qword pointer? No, it's a double)
	# Wait, tiny and smalldens are doubles, not pointers
	# Let me re-read: "long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens, double smallpres, double cvisc, double *flux"
	# So: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=tiny, r9=smalldens, then stack: smallpres, cvisc, flux
	# But r8 and r9 hold doubles directly (as bits), not pointers
	# Let me store tiny and smalldens on stack
	movq	%r8, -16(%rbp)		# tiny
	movq	%r9, -24(%rbp)		# smalldens
	movq	8(%rbp), -32(%rbp)	# smallpres
	movq	16(%rbp), -40(%rbp)	# cvisc
	movq	24(%rbp), -48(%rbp)	# flux

	# Load scalars
	movsd	-16(%rbp), %xmm2	# tiny
	movsd	-24(%rbp), %xmm3	# smalldens
	movsd	-32(%rbp), %xmm4	# smallpres
	movsd	-40(%rbp), %xmm5	# cvisc

	# Constants
	movsd	$.LC_eta, %xmm6
	movsd	$.LC_085, %xmm7
	movsd	$.LC_075, %xmm8
	movsd	$.LC_1e36, %xmm9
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
	movsd	$.LC_16, %xmm20
	movsd	$.LC_m16, %xmm21
	movsd	$.LC_m76, %xmm22
	movsd	$.LC_05, %xmm23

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

	# We need f~_j for j = f-3 to f+2
	# Store in stack
	# j = f-3
	movq	%rcx, %r14
	subq	$3, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -60(%rbp)

	# j = f-2
	movq	%rcx, %r14
	subq	$2, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -68(%rbp)

	# j = f-1
	movq	%rcx, %r14
	subq	$1, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -76(%rbp)

	# j = f
	movq	%rcx, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -84(%rbp)

	# j = f+1
	movq	%rcx, %r14
	addq	$1, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -92(%rbp)

	# j = f+2
	movq	%rcx, %r14
	addq	$2, %r14
	call	.Lcompute_f_tilde
	movsd	%xmm0, -100(%rbp)

	# f_{f-1} = min(f~_{f-2}, f~_{f-1}, f~_f)
	movsd	-68(%rbp), %xmm0
	movsd	-76(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-84(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -108(%rbp)	# f_A

	# f_f = min(f~_{f-1}, f~_f, f~_{f+1})
	movsd	-76(%rbp), %xmm0
	movsd	-84(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-92(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, -116(%rbp)	# f_B

	# For face f: A = f-1, B = f
	# Cell A base: rbx - 56
	# Cell B base: rbx

	# Do reconstruction for each variable v = 0..6
	# Store results on stack
	# Q+_A: 0..6 at -124, -132, -140, -148, -156, -164, -172
	# Q-_A: 0..6 at -180, -188, -196, -204, -212, -220, -228
	# Q+_B: 0..6 at -236, -244, -252, -260, -268, -276, -284
	# Q-_B: 0..6 at -292, -300, -308, -316, -324, -332, -340

	# Variable 0: density, offset 0
	movsd	-112(%rbx), %xmm0
	movsd	-56(%rbx), %xmm1
	movsd	0(%rbx), %xmm2
	movsd	56(%rbx), %xmm3
	movsd	112(%rbx), %xmm4
	movsd	-108(%rbp), %xmm5

	# For cell A: base is rbx-56
	# q_m2 = (rbx-56)-112 = rbx-168
	# q_m1 = (rbx-56)-56 = rbx-112
	# q_0  = rbx-56
	# q_1  = rbx
	# q_2  = rbx+56
	movsd	-168(%rbx), %xmm0
	movsd	-112(%rbx), %xmm1
	movsd	-56(%rbx), %xmm2
	movsd	0(%rbx), %xmm3
	movsd	56(%rbx), %xmm4
	movsd	-108(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -124(%rbp)	# Q+_A[0]
	movsd	%xmm1, -180(%rbp)	# Q-_A[0]

	# Cell B
	movsd	-112(%rbx), %xmm0
	movsd	-56(%rbx), %xmm1
	movsd	0(%rbx), %xmm2
	movsd	56(%rbx), %xmm3
	movsd	112(%rbx), %xmm4
	movsd	-116(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -236(%rbp)	# Q+_B[0]
	movsd	%xmm1, -292(%rbp)	# Q-_B[0]

	# Variable 1: u, offset 8
	movsd	-168+8(%rbx), %xmm0
	movsd	-112+8(%rbx), %xmm1
	movsd	-56+8(%rbx), %xmm2
	movsd	0+8(%rbx), %xmm3
	movsd	56+8(%rbx), %xmm4
	movsd	-108(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -132(%rbp)
	movsd	%xmm1, -188(%rbp)

	movsd	-112+8(%rbx), %xmm0
	movsd	-56+8(%rbx), %xmm1
	movsd	0+8(%rbx), %xmm2
	movsd	56+8(%rbx), %xmm3
	movsd	112+8(%rbx), %xmm4
	movsd	-116(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -244(%rbp)
	movsd	%xmm1, -300(%rbp)

	# Variable 2: v, offset 16
	movsd	-168+16(%rbx), %xmm0
	movsd	-112+16(%rbx), %xmm1
	movsd	-56+16(%rbx), %xmm2
	movsd	0+16(%rbx), %xmm3
	movsd	56+16(%rbx), %xmm4
	movsd	-108(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -140(%rbp)
	movsd	%xmm1, -196(%rbp)

	movsd	-112+16(%rbx), %xmm0
	movsd	-56+16(%rbx), %xmm1
	movsd	0+16(%rbx), %xmm2
	movsd	56+16(%rbx), %xmm3
	movsd	112+16(%rbx), %xmm4
	movsd	-116(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -252(%rbp)
	movsd	%xmm1, -308(%rbp)

	# Variable 3: w, offset 24
	movsd	-168+24(%rbx), %xmm0
	movsd	-112+24(%rbx), %xmm1
	movsd	-56+24(%rbx), %xmm2
	movsd	0+24(%rbx), %xmm3
	movsd	56+24(%rbx), %xmm4
	movsd	-108(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -148(%rbp)
	movsd	%xmm1, -204(%rbp)

	movsd	-112+24(%rbx), %xmm0
	movsd	-56+24(%rbx), %xmm1
	movsd	0+24(%rbx), %xmm2
	movsd	56+24(%rbx), %xmm3
	movsd	112+24(%rbx), %xmm4
	movsd	-116(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -260(%rbp)
	movsd	%xmm1, -316(%rbp)

	# Variable 4: pressure, offset 32
	movsd	-168+32(%rbx), %xmm0
	movsd	-112+32(%rbx), %xmm1
	movsd	-56+32(%rbx), %xmm2
	movsd	0+32(%rbx), %xmm3
	movsd	56+32(%rbx), %xmm4
	movsd	-108(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -156(%rbp)
	movsd	%xmm1, -212(%rbp)

	movsd	-112+32(%rbx), %xmm0
	movsd	-56+32(%rbx), %xmm1
	movsd	0+32(%rbx), %xmm2
	movsd	56+32(%rbx), %xmm3
	movsd	112+32(%rbx), %xmm4
	movsd	-116(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -268(%rbp)
	movsd	%xmm1, -324(%rbp)

	# Variable 5: gamma, offset 40
	movsd	-168+40(%rbx), %xmm0
	movsd	-112+40(%rbx), %xmm1
	movsd	-56+40(%rbx), %xmm2
	movsd	0+40(%rbx), %xmm3
	movsd	56+40(%rbx), %xmm4
	movsd	-108(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -164(%rbp)
	movsd	%xmm1, -220(%rbp)

	movsd	-112+40(%rbx), %xmm0
	movsd	-56+40(%rbx), %xmm1
	movsd	0+40(%rbx), %xmm2
	movsd	56+40(%rbx), %xmm3
	movsd	112+40(%rbx), %xmm4
	movsd	-116(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -276(%rbp)
	movsd	%xmm1, -332(%rbp)

	# Variable 6: eps, offset 48
	movsd	-168+48(%rbx), %xmm0
	movsd	-112+48(%rbx), %xmm1
	movsd	-56+48(%rbx), %xmm2
	movsd	0+48(%rbx), %xmm3
	movsd	56+48(%rbx), %xmm4
	movsd	-108(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -172(%rbp)
	movsd	%xmm1, -228(%rbp)

	movsd	-112+48(%rbx), %xmm0
	movsd	-56+48(%rbx), %xmm1
	movsd	0+48(%rbx), %xmm2
	movsd	56+48(%rbx), %xmm3
	movsd	112+48(%rbx), %xmm4
	movsd	-116(%rbp), %xmm5

	call	.Lrecon
	movsd	%xmm0, -284(%rbp)
	movsd	%xmm1, -340(%rbp)

	# V_L = Q+_A, V_R = Q-_B
	movsd	-124(%rbp), %xmm0	# rho_L
	movsd	-132(%rbp), %xmm1	# u_L
	movsd	-140(%rbp), %xmm2	# v_L
	movsd	-148(%rbp), %xmm3	# w_L
	movsd	-156(%rbp), %xmm4	# p_L
	movsd	-164(%rbp), %xmm5	# gamma_L
	movsd	-172(%rbp), %xmm6	# eps_L

	movsd	-292(%rbp), %xmm7	# rho_R
	movsd	-300(%rbp), %xmm8	# u_R
	movsd	-308(%rbp), %xmm9	# v_R
	movsd	-316(%rbp), %xmm10	# w_R
	movsd	-324(%rbp), %xmm11	# p_R
	movsd	-332(%rbp), %xmm12	# gamma_R
	movsd	-340(%rbp), %xmm13	# eps_R

	# Apply rho_min and p_min
	movsd	-24(%rbp), %xmm14	# smalldens
	ucomisd	%xmm14, %xmm0
	jbe	.Luse_rho_L
	movsd	%xmm14, %xmm0
.Luse_rho_L:
	ucomisd	%xmm14, %xmm7
	jbe	.Luse_rho_R
	movsd	%xmm14, %xmm7
.Luse_rho_R:

	movsd	-32(%rbp), %xmm14	# smallpres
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

	# Check zero Riemann
	movsd	-16(%rbp), %xmm14	# tiny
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
	movsd	%xmm14, -348(%rbp)

	movsd	%xmm12, %xmm14	# gamma_R
	mulsd	%xmm11, %xmm14	# gamma_R * p_R
	divsd	%xmm7, %xmm14	# a_R^2
	sqrtsd	%xmm14, %xmm14	# c_R
	movsd	%xmm14, -356(%rbp)

	# S_L = min(u_L - c_L, u_R - c_R)
	movsd	%xmm1, %xmm14	# u_L
	subsd	-348(%rbp), %xmm14	# u_L - c_L
	movsd	%xmm8, %xmm15	# u_R
	subsd	-356(%rbp), %xmm15	# u_R - c_R
	minsd	%xmm15, %xmm14
	movsd	%xmm14, -364(%rbp)	# S_L

	# S_R = max(u_L + c_L, u_R + c_R)
	movsd	%xmm1, %xmm14
	addsd	-348(%rbp), %xmm14
	movsd	%xmm8, %xmm15
	addsd	-356(%rbp), %xmm15
	maxsd	%xmm15, %xmm14
	movsd	%xmm14, -372(%rbp)	# S_R

	# E_s
	movsd	%xmm1, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm2, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	-124(%rbp), %xmm15	# rho_L
	movsd	%xmm15, %xmm14
	movsd	%xmm15, %xmm15
	mulsd	%xmm15, %xmm14	# 0.5*rho_L*|u_L|^2
	addsd	%xmm6, %xmm14	# E_L
	movsd	%xmm14, -380(%rbp)

	movsd	%xmm8, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm9, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm10, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	-292(%rbp), %xmm15	# rho_R
	mulsd	%xmm14, %xmm15	# rho_R*|u_R|^2
	movsd	$.LC_05, %xmm14
	mulsd	%xmm15, %xmm14
	addsd	%xmm13, %xmm14	# E_R
	movsd	%xmm14, -388(%rbp)

	# F^R computation
	# Check hybrid
	testq	%r13, %r13
	jne	.Lhybrid_check

	# Standard Riemann
	movsd	-364(%rbp), %xmm14	# S_L
	ucomisd	%xmm15, %xmm14
	jbe	.Luse_FL_std

	# S_L < 0
	# Compute q*
	movsd	-292(%rbp), %xmm14	# rho_R
	movsd	-300(%rbp), %xmm15	# u_R
	movsd	-372(%rbp), %xmm16	# S_R
	subsd	%xmm15, %xmm16		# S_R - u_R
	mulsd	%xmm16, %xmm15		# u_R*(S_R-u_R)
	mulsd	%xmm15, %xmm14		# rho_R*u_R*(S_R-u_R)
	movsd	-124(%rbp), %xmm17	# rho_L
	movsd	-132(%rbp), %xmm18	# u_L
	movsd	-364(%rbp), %xmm19	# S_L
	subsd	%xmm18, %xmm19		# S_L - u_L
	mulsd	%xmm19, %xmm18		# u_L*(S_L-u_L)
	mulsd	%xmm18, %xmm17		# rho_L*u_L*(S_L-u_L)
	subsd	%xmm17, %xmm14		# numerator
	movsd	-156(%rbp), %xmm17	# p_L
	movsd	-324(%rbp), %xmm18	# p_R
	subsd	%xmm18, %xmm17		# p_L - p_R
	addsd	%xmm17, %xmm14		# numerator = rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R

	# denominator = rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
	movsd	-292(%rbp), %xmm17	# rho_R
	movsd	-372(%rbp), %xmm18	# S_R
	movsd	-300(%rbp), %xmm19	# u_R
	subsd	%xmm19, %xmm18		# S_R - u_R
	mulsd	%xmm18, %xmm17		# rho_R*(S_R-u_R)
	movsd	-124(%rbp), %xmm19	# rho_L
	movsd	-364(%rbp), %xmm17	# S_L (reload)
	movsd	-132(%rbp), %xmm18	# u_L
	subsd	%xmm18, %xmm17		# S_L - u_L
	mulsd	%xmm17, %xmm19		# rho_L*(S_L-u_L)
	subsd	%xmm19, %xmm17		# denominator
	divsd	%xmm17, %xmm14		# q*
	movsd	%xmm14, -396(%rbp)	# q*

	# N_s = S_s - u_s, D_s = S_s - q*
	# For L: N_L = S_L - u_L, D_L = S_L - q*
	movsd	-364(%rbp), %xmm14	# S_L
	movsd	-132(%rbp), %xmm15	# u_L
	subsd	%xmm15, %xmm14		# N_L
	movsd	%xmm14, -404(%rbp)
	movsd	-364(%rbp), %xmm14
	subsd	-396(%rbp), %xmm14	# D_L
	movsd	%xmm14, -412(%rbp)

	# For R: N_R = S_R - u_R, D_R = S_R - q*
	movsd	-372(%rbp), %xmm14	# S_R
	movsd	-300(%rbp), %xmm15	# u_R
	subsd	%xmm15, %xmm14		# N_R
	movsd	%xmm14, -420(%rbp)
	movsd	-372(%rbp), %xmm14
	subsd	-396(%rbp), %xmm14	# D_R
	movsd	%xmm14, -428(%rbp)

	# p* = rho_L * N_L * (q* - u_L) + p_L
	movsd	-124(%rbp), %xmm14	# rho_L
	movsd	-404(%rbp), %xmm15	# N_L
	mulsd	%xmm15, %xmm14		# rho_L * N_L
	movsd	-396(%rbp), %xmm15	# q*
	movsd	-132(%rbp), %xmm16	# u_L
	subsd	%xmm16, %xmm15		# q* - u_L
	mulsd	%xmm15, %xmm14		# rho_L * N_L * (q* - u_L)
	movsd	-156(%rbp), %xmm15	# p_L
	addsd	%xmm15, %xmm14		# p*
	movsd	%xmm14, -436(%rbp)	# p*

	# Now compute U*_L and U*_R
	# U*_L = (rho_L*N_L/D_L, (rho_L*N_L/D_L)*q*, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L, (E_L*N_L + p* - p_L*u_L)/D_L)
	movsd	-124(%rbp), %xmm14	# rho_L
	movsd	-404(%rbp), %xmm15	# N_L
	mulsd	%xmm15, %xmm14		# rho_L * N_L
	divsd	-412(%rbp), %xmm14	# rho_L*N_L/D_L
	movsd	%xmm14, -444(%rbp)	# U*_L[0]

	movsd	-444(%rbp), %xmm14
	movsd	-396(%rbp), %xmm15	# q*
	mulsd	%xmm15, %xmm14		# U*_L[1]
	movsd	%xmm14, -452(%rbp)

	movsd	-124(%rbp), %xmm14	# rho_L
	movsd	-140(%rbp), %xmm15	# v_L
	mulsd	%xmm15, %xmm14		# rho_L*v_L
	movsd	-404(%rbp), %xmm15	# N_L
	mulsd	%xmm15, %xmm14		# rho_L*v_L*N_L
	divsd	-412(%rbp), %xmm14	# /D_L
	movsd	%xmm14, -460(%rbp)

	movsd	-124(%rbp), %xmm14	# rho_L
	movsd	-148(%rbp), %xmm15	# w_L
	mulsd	%xmm15, %xmm14		# rho_L*w_L
	movsd	-404(%rbp), %xmm15	# N_L
	mulsd	%xmm15, %xmm14		# rho_L*w_L*N_L
	divsd	-412(%rbp), %xmm14	# /D_L
	movsd	%xmm14, -468(%rbp)

	# U*_L[4] = (E_L*N_L + p* - p_L*u_L) / D_L
	movsd	-380(%rbp), %xmm14	# E_L
	movsd	-404(%rbp), %xmm15	# N_L
	mulsd	%xmm15, %xmm14		# E_L*N_L
	movsd	-436(%rbp), %xmm15	# p*
	addsd	%xmm15, %xmm14		# E_L*N_L + p*
	movsd	-156(%rbp), %xmm15	# p_L
	movsd	-132(%rbp), %xmm16	# u_L
	mulsd	%xmm16, %xmm15		# p_L*u_L
	subsd	%xmm15, %xmm14		# E_L*N_L + p* - p_L*u_L
	divsd	-412(%rbp), %xmm14	# /D_L
	movsd	%xmm14, -476(%rbp)

	# U*_R = (rho_R*N_R/D_R, (rho_R*N_R/D_R)*q*, rho_R*v_R*N_R/D_R, rho_R*w_R*N_R/D_R, (E_R*N_R + p* - p_R*u_R)/D_R)
	movsd	-292(%rbp), %xmm14	# rho_R
	movsd	-420(%rbp), %xmm15	# N_R
	mulsd	%xmm15, %xmm14		# rho_R * N_R
	divsd	-428(%rbp), %xmm14	# /D_R
	movsd	%xmm14, -484(%rbp)	# U*_R[0]

	movsd	-484(%rbp), %xmm14
	movsd	-396(%rbp), %xmm15	# q*
	mulsd	%xmm15, %xmm14		# U*_R[1]
	movsd	%xmm14, -492(%rbp)

	movsd	-292(%rbp), %xmm14	# rho_R
	movsd	-308(%rbp), %xmm15	# v_R
	mulsd	%xmm15, %xmm14		# rho_R*v_R
	movsd	-420(%rbp), %xmm15	# N_R
	mulsd	%xmm15, %xmm14		# rho_R*v_R*N_R
	divsd	-428(%rbp), %xmm14	# /D_R
	movsd	%xmm14, -500(%rbp)

	movsd	-292(%rbp), %xmm14	# rho_R
	movsd	-316(%rbp), %xmm15	# w_R
	mulsd	%xmm15, %xmm14		# rho_R*w_R
	movsd	-420(%rbp), %xmm15	# N_R
	mulsd	%xmm15, %xmm14		# rho_R*w_R*N_R
	divsd	-428(%rbp), %xmm14	# /D_R
	movsd	%xmm14, -508(%rbp)

	# U*_R[4] = (E_R*N_R + p* - p_R*u_R) / D_R
	movsd	-388(%rbp), %xmm14	# E_R
	movsd	-420(%rbp), %xmm15	# N_R
	mulsd	%xmm15, %xmm14		# E_R*N_R
	movsd	-436(%rbp), %xmm15	# p*
	addsd	%xmm15, %xmm14		# E_R*N_R + p*
	movsd	-324(%rbp), %xmm15	# p_R
	movsd	-300(%rbp), %xmm16	# u_R
	mulsd	%xmm16, %xmm15		# p_R*u_R
	subsd	%xmm15, %xmm14		# E_R*N_R + p* - p_R*u_R
	divsd	-428(%rbp), %xmm14	# /D_R
	movsd	%xmm14, -516(%rbp)

	# Now select F^R based on conditions
	# F_L if S_L >= 0
	# F_L + S_L*(U*_L - U_L) if S_L < 0 and q* >= 0
	# F_R + S_R*(U*_R - U_R) if S_L < 0, q* < 0 and S_R >= 0
	# F_R otherwise

	# Compute F_L and F_R first
	# F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
	movsd	-124(%rbp), %xmm14	# rho_L
	movsd	-132(%rbp), %xmm15	# u_L
	mulsd	%xmm15, %xmm14		# F_L[0]
	movsd	%xmm14, -524(%rbp)

	movsd	-524(%rbp), %xmm14
	movsd	-132(%rbp), %xmm15	# u_L
	mulsd	%xmm15, %xmm14		# rho_L*u_L^2
	movsd	-156(%rbp), %xmm15	# p_L
	addsd	%xmm15, %xmm14		# F_L[1]
	movsd	%xmm14, -532(%rbp)

	movsd	-524(%rbp), %xmm14
	movsd	-140(%rbp), %xmm15	# v_L
	mulsd	%xmm15, %xmm14		# F_L[2]
	movsd	%xmm14, -540(%rbp)

	movsd	-524(%rbp), %xmm14
	movsd	-148(%rbp), %xmm15	# w_L
	mulsd	%xmm15, %xmm14		# F_L[3]
	movsd	%xmm14, -548(%rbp)

	movsd	-380(%rbp), %xmm14	# E_L
	movsd	-156(%rbp), %xmm15	# p_L
	addsd	%xmm15, %xmm14		# E_L + p_L
	movsd	-132(%rbp), %xmm15	# u_L
	mulsd	%xmm15, %xmm14		# F_L[4]
	movsd	%xmm14, -556(%rbp)

	# F_R = (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R+p_R)*u_R)
	movsd	-292(%rbp), %xmm14	# rho_R
	movsd	-300(%rbp), %xmm15	# u_R
	mulsd	%xmm15, %xmm14		# F_R[0]
	movsd	%xmm14, -564(%rbp)

	movsd	-564(%rbp), %xmm14
	movsd	-300(%rbp), %xmm15	# u_R
	mulsd	%xmm15, %xmm14		# rho_R*u_R^2
	movsd	-324(%rbp), %xmm15	# p_R
	addsd	%xmm15, %xmm14		# F_R[1]
	movsd	%xmm14, -572(%rbp)

	movsd	-564(%rbp), %xmm14
	movsd	-308(%rbp), %xmm15	# v_R
	mulsd	%xmm15, %xmm14		# F_R[2]
	movsd	%xmm14, -580(%rbp)

	movsd	-564(%rbp), %xmm14
	movsd	-316(%rbp), %xmm15	# w_R
	mulsd	%xmm15, %xmm14		# F_R[3]
	movsd	%xmm14, -588(%rbp)

	movsd	-388(%rbp), %xmm14	# E_R
	movsd	-324(%rbp), %xmm15	# p_R
	addsd	%xmm15, %xmm14		# E_R + p_R
	movsd	-300(%rbp), %xmm15	# u_R
	mulsd	%xmm15, %xmm14		# F_R[4]
	movsd	%xmm14, -596(%rbp)

	# Now select
	movsd	-364(%rbp), %xmm14	# S_L
	ucomisd	%xmm15, %xmm14
	jbe	.Lselect_FL

	# S_L < 0
	movsd	-396(%rbp), %xmm14	# q*
	ucomisd	%xmm15, %xmm14
	jb	.Lselect_FR_or_mixed

	# q* >= 0: F_L + S_L*(U*_L - U_L)
	# For each component i: F_R[i] = F_L[i] + S_L*(U*_L[i] - U_L[i])
	# U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
	movsd	-524(%rbp), %xmm14	# F_L[0]
	movsd	-444(%rbp), %xmm15	# U*_L[0]
	movsd	-124(%rbp), %xmm16	# U_L[0] = rho_L
	subsd	%xmm16, %xmm15		# U*_L[0] - U_L[0]
	movsd	-364(%rbp), %xmm16	# S_L
	mulsd	%xmm16, %xmm15		# S_L*(...)
	addsd	%xmm15, %xmm14		# F_R[0]
	movsd	%xmm14, -604(%rbp)

	movsd	-532(%rbp), %xmm14	# F_L[1]
	movsd	-452(%rbp), %xmm15	# U*_L[1]
	movsd	-124(%rbp), %xmm16	# rho_L
	movsd	-132(%rbp), %xmm17	# u_L
	mulsd	%xmm17, %xmm16		# U_L[1]
	subsd	%xmm16, %xmm15		# U*_L[1] - U_L[1]
	movsd	-364(%rbp), %xmm16	# S_L
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -612(%rbp)

	movsd	-540(%rbp), %xmm14	# F_L[2]
	movsd	-460(%rbp), %xmm15	# U*_L[2]
	movsd	-124(%rbp), %xmm16	# rho_L
	movsd	-140(%rbp), %xmm17	# v_L
	mulsd	%xmm17, %xmm16		# U_L[2]
	subsd	%xmm16, %xmm15
	movsd	-364(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -620(%rbp)

	movsd	-548(%rbp), %xmm14	# F_L[3]
	movsd	-468(%rbp), %xmm15	# U*_L[3]
	movsd	-124(%rbp), %xmm16	# rho_L
	movsd	-148(%rbp), %xmm17	# w_L
	mulsd	%xmm17, %xmm16		# U_L[3]
	subsd	%xmm16, %xmm15
	movsd	-364(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -628(%rbp)

	movsd	-556(%rbp), %xmm14	# F_L[4]
	movsd	-476(%rbp), %xmm15	# U*_L[4]
	movsd	-380(%rbp), %xmm16	# U_L[4] = E_L
	subsd	%xmm16, %xmm15
	movsd	-364(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -636(%rbp)
	jmp	.Lfinish_riemann

.Lselect_FR_or_mixed:
	# q* < 0
	movsd	-372(%rbp), %xmm14	# S_R
	ucomisd	%xmm15, %xmm14
	jb	.Lselect_FR

	# S_R >= 0: F_R + S_R*(U*_R - U_R)
	movsd	-564(%rbp), %xmm14	# F_R[0]
	movsd	-484(%rbp), %xmm15	# U*_R[0]
	movsd	-292(%rbp), %xmm16	# U_R[0] = rho_R
	subsd	%xmm16, %xmm15
	movsd	-372(%rbp), %xmm16	# S_R
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -604(%rbp)

	movsd	-572(%rbp), %xmm14	# F_R[1]
	movsd	-492(%rbp), %xmm15	# U*_R[1]
	movsd	-292(%rbp), %xmm16	# rho_R
	movsd	-300(%rbp), %xmm17	# u_R
	mulsd	%xmm17, %xmm16		# U_R[1]
	subsd	%xmm16, %xmm15
	movsd	-372(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -612(%rbp)

	movsd	-580(%rbp), %xmm14	# F_R[2]
	movsd	-500(%rbp), %xmm15	# U*_R[2]
	movsd	-292(%rbp), %xmm16	# rho_R
	movsd	-308(%rbp), %xmm17	# v_R
	mulsd	%xmm17, %xmm16		# U_R[2]
	subsd	%xmm16, %xmm15
	movsd	-372(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -620(%rbp)

	movsd	-588(%rbp), %xmm14	# F_R[3]
	movsd	-508(%rbp), %xmm15	# U*_R[3]
	movsd	-292(%rbp), %xmm16	# rho_R
	movsd	-316(%rbp), %xmm17	# w_R
	mulsd	%xmm17, %xmm16		# U_R[3]
	subsd	%xmm16, %xmm15
	movsd	-372(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -628(%rbp)

	movsd	-596(%rbp), %xmm14	# F_R[4]
	movsd	-516(%rbp), %xmm15	# U*_R[4]
	movsd	-388(%rbp), %xmm16	# U_R[4] = E_R
	subsd	%xmm16, %xmm15
	movsd	-372(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm14, -636(%rbp)
	jmp	.Lfinish_riemann

.Lselect_FR:
	# F_R
	movsd	-564(%rbp), %xmm14
	movsd	%xmm14, -604(%rbp)
	movsd	-572(%rbp), %xmm14
	movsd	%xmm14, -612(%rbp)
	movsd	-580(%rbp), %xmm14
	movsd	%xmm14, -620(%rbp)
	movsd	-588(%rbp), %xmm14
	movsd	%xmm14, -628(%rbp)
	movsd	-596(%rbp), %xmm14
	movsd	%xmm14, -636(%rbp)
	jmp	.Lfinish_riemann

.Lselect_FL:
	# F_L
	movsd	-524(%rbp), %xmm14
	movsd	%xmm14, -604(%rbp)
	movsd	-532(%rbp), %xmm14
	movsd	%xmm14, -612(%rbp)
	movsd	-540(%rbp), %xmm14
	movsd	%xmm14, -620(%rbp)
	movsd	-548(%rbp), %xmm14
	movsd	%xmm14, -628(%rbp)
	movsd	-556(%rbp), %xmm14
	movsd	%xmm14, -636(%rbp)
	jmp	.Lfinish_riemann

.Lhybrid_check:
	testq	%r15, %r15
	jz	.Luse_std_riemann

	# hybrid and H: use hybrid Riemann
	movsd	-364(%rbp), %xmm14	# S_L
	ucomisd	%xmm15, %xmm14
	jbe	.Lhybrid_mixed

	# S_L > 0: F_L
	jmp	.Lselect_FL

.Luse_std_riemann:
	# Not hybrid or H is false, use standard
	jmp	.Ldo_riemann

.Lhybrid_mixed:
	# S_L <= 0
	movsd	-372(%rbp), %xmm14	# S_R
	ucomisd	%xmm15, %xmm14
	jge	.Lhybrid_FR

	# S_R < 0: F_R
	jmp	.Lselect_FR

.Lhybrid_FR:
	# S_L <= 0 and S_R >= 0: mixed hybrid
	# F^R = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
	# For each component: (S_R*F_L[i] - S_L*F_R[i] + S_R*S_L*(U_R[i] - U_L[i])) / (S_R - S_L)
	movsd	-372(%rbp), %xmm14	# S_R
	movsd	-364(%rbp), %xmm15	# S_L
	subsd	%xmm15, %xmm14		# S_R - S_L
	movsd	%xmm14, -644(%rbp)	# denominator

	# Component 0
	movsd	-372(%rbp), %xmm14	# S_R
	movsd	-524(%rbp), %xmm15	# F_L[0]
	mulsd	%xmm15, %xmm14		# S_R*F_L[0]
	movsd	-364(%rbp), %xmm15	# S_L
	movsd	-564(%rbp), %xmm16	# F_R[0]
	mulsd	%xmm16, %xmm15		# S_L*F_R[0]
	subsd	%xmm15, %xmm14		# S_R*F_L - S_L*F_R
	movsd	-372(%rbp), %xmm15	# S_R
	movsd	-364(%rbp), %xmm16	# S_L
	mulsd	%xmm16, %xmm15		# S_R*S_L
	movsd	-292(%rbp), %xmm16	# U_R[0]
	movsd	-124(%rbp), %xmm17	# U_L[0]
	subsd	%xmm17, %xmm16		# U_R[0] - U_L[0]
	mulsd	%xmm16, %xmm15		# S_R*S_L*(U_R-U_L)
	addsd	%xmm15, %xmm14		# numerator
	divsd	-644(%rbp), %xmm14	# /denominator
	movsd	%xmm14, -604(%rbp)

	# Component 1
	movsd	-372(%rbp), %xmm14	# S_R
	movsd	-532(%rbp), %xmm15	# F_L[1]
	mulsd	%xmm15, %xmm14
	movsd	-364(%rbp), %xmm15
	movsd	-572(%rbp), %xmm16	# F_R[1]
	mulsd	%xmm16, %xmm15
	subsd	%xmm15, %xmm14
	movsd	-372(%rbp), %xmm15
	movsd	-364(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	movsd	-292(%rbp), %xmm16	# rho_R
	movsd	-300(%rbp), %xmm17	# u_R
	mulsd	%xmm17, %xmm16		# U_R[1]
	movsd	-124(%rbp), %xmm16	# rho_L
	movsd	-132(%rbp), %xmm17	# u_L
	mulsd	%xmm17, %xmm16		# U_L[1]
	subsd	%xmm16, %xmm16		# wait, need U_R[1] - U_L[1]
	# Let me redo:
	movsd	-292(%rbp), %xmm16	# rho_R
	movsd	-300(%rbp), %xmm17	# u_R
	mulsd	%xmm17, %xmm16		# U_R[1]
	movsd	-124(%rbp), %xmm17	# rho_L
	movsd	-132(%rbp), %xmm18	# u_L
	mulsd	%xmm18, %xmm17		# U_L[1]
	subsd	%xmm17, %xmm16		# U_R[1] - U_L[1]
	mulsd	%xmm16, %xmm15		# S_R*S_L*(...)
	addsd	%xmm15, %xmm14
	divsd	-644(%rbp), %xmm14
	movsd	%xmm14, -612(%rbp)

	# Component 2
	movsd	-372(%rbp), %xmm14
	movsd	-540(%rbp), %xmm15	# F_L[2]
	mulsd	%xmm15, %xmm14
	movsd	-364(%rbp), %xmm15
	movsd	-580(%rbp), %xmm16	# F_R[2]
	mulsd	%xmm16, %xmm15
	subsd	%xmm15, %xmm14
	movsd	-372(%rbp), %xmm15
	movsd	-364(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	movsd	-292(%rbp), %xmm16	# rho_R
	movsd	-308(%rbp), %xmm17	# v_R
	mulsd	%xmm17, %xmm16		# U_R[2]
	movsd	-124(%rbp), %xmm17	# rho_L
	movsd	-140(%rbp), %xmm18	# v_L
	mulsd	%xmm18, %xmm17		# U_L[2]
	subsd	%xmm17, %xmm16		# U_R[2] - U_L[2]
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	divsd	-644(%rbp), %xmm14
	movsd	%xmm14, -620(%rbp)

	# Component 3
	movsd	-372(%rbp), %xmm14
	movsd	-548(%rbp), %xmm15	# F_L[3]
	mulsd	%xmm15, %xmm14
	movsd	-364(%rbp), %xmm15
	movsd	-588(%rbp), %xmm16	# F_R[3]
	mulsd	%xmm16, %xmm15
	subsd	%xmm15, %xmm14
	movsd	-372(%rbp), %xmm15
	movsd	-364(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	movsd	-292(%rbp), %xmm16	# rho_R
	movsd	-316(%rbp), %xmm17	# w_R
	mulsd	%xmm17, %xmm16		# U_R[3]
	movsd	-124(%rbp), %xmm17	# rho_L
	movsd	-148(%rbp), %xmm18	# w_L
	mulsd	%xmm18, %xmm17		# U_L[3]
	subsd	%xmm17, %xmm16
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	divsd	-644(%rbp), %xmm14
	movsd	%xmm14, -628(%rbp)

	# Component 4
	movsd	-372(%rbp), %xmm14
	movsd	-556(%rbp), %xmm15	# F_L[4]
	mulsd	%xmm15, %xmm14
	movsd	-364(%rbp), %xmm15
	movsd	-596(%rbp), %xmm16	# F_R[4]
	mulsd	%xmm16, %xmm15
	subsd	%xmm15, %xmm14
	movsd	-372(%rbp), %xmm15
	movsd	-364(%rbp), %xmm16
	mulsd	%xmm16, %xmm15
	movsd	-388(%rbp), %xmm16	# E_R
	movsd	-380(%rbp), %xmm17	# E_L
	subsd	%xmm17, %xmm16		# U_R[4] - U_L[4]
	mulsd	%xmm16, %xmm15
	addsd	%xmm15, %xmm14
	divsd	-644(%rbp), %xmm14
	movsd	%xmm14, -636(%rbp)
	jmp	.Lfinish_riemann

.Lzero_riemann:
	pxor	%xmm0, %xmm0
	movsd	%xmm0, -604(%rbp)
	movsd	%xmm0, -612(%rbp)
	movsd	%xmm0, -620(%rbp)
	movsd	%xmm0, -628(%rbp)
	movsd	%xmm0, -636(%rbp)
	jmp	.Lapply_viscosity

.Lfinish_riemann:
	jmp	.Lapply_viscosity

.Lapply_viscosity:
	# Artificial viscosity
	# nu = cvisc * max(u_A - u_B, 0)
	# A = f-1, B = f
	# u_A = q at cell A, offset 8
	# u_B = q at cell B, offset 8
	movsd	-56+8(%rbx), %xmm0	# u_A
	movsd	0+8(%rbx), %xmm1		# u_B
	subsd	%xmm1, %xmm0		# u_A - u_B
	ucomisd	%xmm15, %xmm0
	jbe	.Lnu_zero
	movsd	-40(%rbp), %xmm1		# cvisc
	mulsd	%xmm0, %xmm1
	jmp	.Lnu_done
.Lnu_zero:
	pxor	%xmm1, %xmm1
.Lnu_done:
	movsd	%xmm1, -644(%rbp)	# nu

	# W_A and W_B
	# W_C = (rho_C, rho_C*u_C, E^v_C)
	# E^v_C = 0.5*rho_C*|u_C|^2 + eps_C
	# For A:
	movsd	-56+0(%rbx), %xmm0	# rho_A
	movsd	-56+8(%rbx), %xmm2	# u_A
	movsd	-56+16(%rbx), %xmm3	# v_A
	movsd	-56+24(%rbx), %xmm4	# w_A
	movsd	-56+48(%rbx), %xmm6	# eps_A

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
	mulsd	%xmm0, %xmm15		# 0.5*rho_A*|u_A|^2
	addsd	%xmm6, %xmm15		# E^v_A
	movsd	%xmm15, -652(%rbp)

	movsd	%xmm0, %xmm14
	mulsd	%xmm2, %xmm14		# rho_A*u_A
	movsd	%xmm14, -660(%rbp)
	movsd	%xmm0, -668(%rbp)	# W_A[0] = rho_A

	# For B:
	movsd	0+0(%rbx), %xmm0		# rho_B
	movsd	0+8(%rbx), %xmm2		# u_B
	movsd	0+16(%rbx), %xmm3		# v_B
	movsd	0+24(%rbx), %xmm4		# w_B
	movsd	0+48(%rbx), %xmm6		# eps_B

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
	addsd	%xmm6, %xmm15		# E^v_B
	movsd	%xmm15, -676(%rbp)

	movsd	%xmm0, %xmm14
	mulsd	%xmm2, %xmm14		# rho_B*u_B
	movsd	%xmm14, -684(%rbp)
	movsd	%xmm0, -692(%rbp)	# W_B[0] = rho_B

	# F^v = F^R + nu*(W_A - W_B)
	# For each component: F^v[i] = F^R[i] + nu*(W_A[i] - W_B[i])
	# W_A = (rho_A, rho_A*u_A, E^v_A)
	# W_B = (rho_B, rho_B*u_B, E^v_B)
	# But flux has 5 components, W only has 3 defined in the problem? 
	# Looking at the problem: W_C = (rho_C, rho_C*u_C, E^v_C) - this is 3 components
	# But F^R has 5 components. The artificial viscosity formula says F^v = F^R + nu*(W_A - W_B)
	# This seems inconsistent. Let me re-read.
	# "E^v_C = (1/2) rho_C |u_C|^2 + eps_C, W_C = (rho_C, rho_C u_C, E^v_C), and the face flux is F^v = F^R + nu (W_A - W_B)"
	# W_C has 3 components but F has 5. This is likely an error in the problem statement or I'm misunderstanding.
	# Given the context of compressible flow, W should probably have 5 components matching the flux.
	# Let me assume W_C = (rho_C, rho_C*u_C, rho_C*v_C, rho_C*w_C, E^v_C) to match the 5 flux components.

	# Let me redo W with 5 components
	# Actually, looking at standard formulations, W is likely the conservative variables.
	# Let me assume:
	# W_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, E^v_A)
	# W_B = (rho_B, rho_B*u_B, rho_B*v_B, rho_B*w_B, E^v_B)

	# I already have W_A[0]=rho_A at -668, W_A[1]=rho_A*u_A at -660
	# Need W_A[2]=rho_A*v_A, W_A[3]=rho_A*w_A, W_A[4]=E^v_A at -652
	movsd	-56+0(%rbx), %xmm0	# rho_A
	movsd	-56+16(%rbx), %xmm2	# v_A
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -700(%rbp)	# W_A[2]

	movsd	-56+0(%rbx), %xmm0
	movsd	-56+24(%rbx), %xmm2	# w_A
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -708(%rbp)	# W_A[3]

	# W_B
	movsd	0+0(%rbx), %xmm0		# rho_B
	movsd	0+16(%rbx), %xmm2		# v_B
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -716(%rbp)	# W_B[2]

	movsd	0+0(%rbx), %xmm0
	movsd	0+24(%rbx), %xmm2		# w_B
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, -724(%rbp)	# W_B[3]

	# Now compute F^v[i] = F^R[i] + nu*(W_A[i] - W_B[i]) for i=0..4
	movsd	-644(%rbp), %xmm14	# nu

	# i=0
	movsd	-604(%rbp), %xmm15	# F^R[0]
	movsd	-668(%rbp), %xmm16	# W_A[0]
	movsd	-692(%rbp), %xmm17	# W_B[0]
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -732(%rbp)

	# i=1
	movsd	-612(%rbp), %xmm15
	movsd	-660(%rbp), %xmm16	# W_A[1]
	movsd	-684(%rbp), %xmm17	# W_B[1]
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -740(%rbp)

	# i=2
	movsd	-620(%rbp), %xmm15
	movsd	-700(%rbp), %xmm16	# W_A[2]
	movsd	-716(%rbp), %xmm17	# W_B[2]
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -748(%rbp)

	# i=3
	movsd	-628(%rbp), %xmm15
	movsd	-708(%rbp), %xmm16	# W_A[3]
	movsd	-724(%rbp), %xmm17	# W_B[3]
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -756(%rbp)

	# i=4
	movsd	-636(%rbp), %xmm15
	movsd	-652(%rbp), %xmm16	# W_A[4] = E^v_A
	movsd	-676(%rbp), %xmm17	# W_B[4] = E^v_B
	subsd	%xmm17, %xmm16
	mulsd	%xmm14, %xmm16
	addsd	%xmm16, %xmm15
	movsd	%xmm15, -764(%rbp)

	# Write to flux
	movq	-48(%rbp), %rax		# flux
	leaq	40*(%rcx), %rdx		# offset = 40*f
	movsd	-732(%rbp), (%rax, %rdx)
	movsd	-740(%rbp), 8(%rax, %rdx)
	movsd	-748(%rbp), 16(%rax, %rdx)
	movsd	-756(%rbp), 24(%rax, %rdx)
	movsd	-764(%rbp), 32(%rax, %rdx)

	addq	$1, %rcx
	jmp	.Lloop_test

.Ldone:
	addq	$128, %rsp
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
	subq	$64, %rsp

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
	movsd	$.LC_10, %xmm0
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
	movsd	%xmm0, -8(%rsp)	# save Delta p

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
	movsd	$.LC_eta, %xmm2
	maxsd	%xmm1, %xmm2

	# b_j = Delta p / max
	movsd	-8(%rsp), %xmm1
	divsd	%xmm2, %xmm1
	movsd	%xmm1, -16(%rsp)	# b_j

	# Z_j = Delta p / (gamma_j * p_j)
	movsd	40(%r12), %xmm2	# gamma_j
	movsd	32(%r12), %xmm3	# p_j
	mulsd	%xmm3, %xmm2
	movsd	-8(%rsp), %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, -24(%rsp)	# Z_j

	# a_j = max(0, min(1, (0.85 - b_j) / 0.1))
	movsd	-16(%rsp), %xmm2
	movsd	$.LC_085, %xmm7
	subsd	%xmm2, %xmm7	# 0.85 - b_j
	movsd	$.LC_01, %xmm11
	divsd	%xmm11, %xmm7	# / 0.1
	# min(1, xmm7)
	movsd	$.LC_10, %xmm2
	minsd	%xmm7, %xmm2
	# max(0, xmm2)
	maxsd	%xmm15, %xmm2
	movsd	%xmm2, -32(%rsp)	# a_j

	# f~ = max(a_j, min(1, (0.75 - Z_j) / 0.5))
	movsd	-24(%rsp), %xmm2
	movsd	$.LC_075, %xmm8
	subsd	%xmm2, %xmm8	# 0.75 - Z_j
	movsd	$.LC_05, %xmm3
	divsd	%xmm3, %xmm8	# / 0.5
	# min(1, xmm8)
	movsd	$.LC_10, %xmm3
	minsd	%xmm8, %xmm3
	# max(a_j, xmm3)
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

# Reconstruction: q_m2..q_2 in xmm0..xmm4, f_C in xmm5
# Returns Q+ in xmm0, Q- in xmm1
.Lrecon:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	# Save inputs
	movsd	%xmm0, -8(%rsp)		# q_m2
	movsd	%xmm1, -16(%rsp)		# q_m1
	movsd	%xmm2, -24(%rsp)		# q_0
	movsd	%xmm3, -32(%rsp)		# q_1
	movsd	%xmm4, -40(%rsp)		# q_2
	movsd	%xmm5, -48(%rsp)		# f_C

	# Compute P1, P2, P3
	# P1 = (1/3)q_m2 - (7/6)q_m1 + (11/6)q_0
	movsd	-8(%rsp), %xmm0		# q_m2
	movsd	$.LC_13, %xmm1		# 1/3
	mulsd	%xmm1, %xmm0
	movsd	-16(%rsp), %xmm2		# q_m1
	movsd	$.LC_m76, %xmm3		# -7/6
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	-24(%rsp), %xmm2		# q_0
	movsd	$.LC_116, %xmm3		# 11/6
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -56(%rsp)		# P1

	# P2 = -(1/6)q_m1 + (5/6)q_0 + (1/3)q_1
	movsd	-16(%rsp), %xmm0
	movsd	$.LC_m16, %xmm1		# -1/6
	mulsd	%xmm1, %xmm0
	movsd	-24(%rsp), %xmm2
	movsd	$.LC_56, %xmm3		# 5/6
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	-32(%rsp), %xmm2
	movsd	$.LC_13, %xmm3		# 1/3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -64(%rsp)		# P2

	# P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2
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
	movsd	%xmm0, -72(%rsp)		# P3

	# Compute M1, M2, M3
	# M1 = -(1/6)q_m2 + (5/6)q_m1 + (1/3)q_0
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
	movsd	%xmm0, -80(%rsp)		# M1

	# M2 = (1/3)q_m1 + (5/6)q_0 - (1/6)q_1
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
	movsd	%xmm0, -88(%rsp)		# M2

	# M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2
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
	movsd	%xmm0, -96(%rsp)		# M3

	# Compute beta1, beta2, beta3
	# beta1 = 13/12*(q_m2 - 2*q_m1 + q_0)^2 + 1/4*(q_m2 - 4*q_m1 + 3*q_0)^2
	movsd	-8(%rsp), %xmm0		# q_m2
	movsd	-16(%rsp), %xmm1		# q_m1
	movsd	$.LC_10, %xmm2		# 1.0
	movsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm3		# 2*q_m1
	subsd	%xmm3, %xmm0		# q_m2 - 2*q_m1
	movsd	-24(%rsp), %xmm1		# q_0
	addsd	%xmm1, %xmm0		# q_m2 - 2*q_m1 + q_0
	movsd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm0		# square
	movsd	$.LC_1312, %xmm2		# 13/12
	mulsd	%xmm2, %xmm0		# term1

	movsd	-8(%rsp), %xmm1		# q_m2
	movsd	-16(%rsp), %xmm2		# q_m1
	movsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2		# 4*q_m1
	subsd	%xmm2, %xmm1		# q_m2 - 4*q_m1
	movsd	-24(%rsp), %xmm2		# q_0
	movsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2		# 3*q_0
	addsd	%xmm2, %xmm1		# q_m2 - 4*q_m1 + 3*q_0
	movsd	%xmm1, %xmm2
	mulsd	%xmm2, %xmm1		# square
	movsd	$.LC_05, %xmm2		# 0.5
	mulsd	%xmm2, %xmm2		# 0.25
	mulsd	%xmm2, %xmm1		# term2
	addsd	%xmm1, %xmm0		# beta1
	movsd	%xmm0, -104(%rsp)		# beta1

	# beta2 = 13/12*(q_m1 - 2*q_0 + q_1)^2 + 1/4*(q_m1 - q_1)^2
	movsd	-16(%rsp), %xmm0		# q_m1
	movsd	-24(%rsp), %xmm1		# q_0
	movsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm1		# 2*q_0
	subsd	%xmm1, %xmm0		# q_m1 - 2*q_0
	movsd	-32(%rsp), %xmm1		# q_1
	addsd	%xmm1, %xmm0		# q_m1 - 2*q_0 + q_1
	movsd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	$.LC_1312, %xmm2
	mulsd	%xmm2, %xmm0		# term1

	movsd	-16(%rsp), %xmm1		# q_m1
	movsd	-32(%rsp), %xmm2		# q_1
	subsd	%xmm2, %xmm1		# q_m1 - q_1
	movsd	%xmm1, %xmm2
	mulsd	%xmm2, %xmm1
	movsd	$.LC_05, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	%xmm2, %xmm1		# term2
	addsd	%xmm1, %xmm0		# beta2
	movsd	%xmm0, -112(%rsp)		# beta2

	# beta3 = 13/12*(q_0 - 2*q_1 + q_2)^2 + 1/4*(3*q_0 - 4*q_1 + q_2)^2
	movsd	-24(%rsp), %xmm0		# q_0
	movsd	-32(%rsp), %xmm1		# q_1
	movsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm1		# 2*q_1
	subsd	%xmm1, %xmm0		# q_0 - 2*q_1
	movsd	-40(%rsp), %xmm1		# q_2
	addsd	%xmm1, %xmm0		# q_0 - 2*q_1 + q_2
	movsd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm0
	movsd	$.LC_1312, %xmm2
	mulsd	%xmm2, %xmm0		# term1

	movsd	-24(%rsp), %xmm1		# q_0
	movsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm1
	addsd	%xmm2, %xmm1		# 3*q_0
	movsd	-32(%rsp), %xmm2		# q_1
	movsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2
	addsd	%xmm3, %xmm2		# 4*q_1
	subsd	%xmm2, %xmm1		# 3*q_0 - 4*q_1
	movsd	-40(%rsp), %xmm2		# q_2
	addsd	%xmm2, %xmm1		# 3*q_0 - 4*q_1 + q_2
	movsd	%xmm1, %xmm2
	mulsd	%xmm2, %xmm1
	movsd	$.LC_05, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	%xmm2, %xmm1		# term2
	addsd	%xmm1, %xmm0		# beta3
	movsd	%xmm0, -120(%rsp)		# beta3

	# tau5 = |beta1 - beta3|
	movsd	-104(%rsp), %xmm0		# beta1
	movsd	-120(%rsp), %xmm1		# beta3
	subsd	%xmm1, %xmm0
	ucomisd	%xmm15, %xmm0
	jbe	.Ltau5_pos
	movapd	%xmm15, %xmm1
	subpd	%xmm0, %xmm1
	movapd	%xmm1, %xmm0
.Ltau5_pos:
	movsd	%xmm0, -128(%rsp)		# tau5

	# alpha^+_k = g^+_k * (1 + tau5 / (beta_k + 1e-36))
	# (g^+) = (0.1, 0.6, 0.3)
	movsd	-128(%rsp), %xmm0		# tau5
	movsd	-104(%rsp), %xmm1		# beta1
	movsd	$.LC_1e36, %xmm2		# 1e-36
	addsd	%xmm2, %xmm1		# beta1 + 1e-36
	divsd	%xmm1, %xmm0		# tau5/(beta1+1e-36)
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0		# 1 + tau5/(beta1+1e-36)
	movsd	$.LC_01, %xmm2		# g^+_1 = 0.1
	mulsd	%xmm2, %xmm0		# alpha^+_1
	movsd	%xmm0, -136(%rsp)

	movsd	-128(%rsp), %xmm0
	movsd	-112(%rsp), %xmm1		# beta2
	movsd	$.LC_1e36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_06, %xmm2		# g^+_2 = 0.6
	mulsd	%xmm2, %xmm0		# alpha^+_2
	movsd	%xmm0, -144(%rsp)

	movsd	-128(%rsp), %xmm0
	movsd	-120(%rsp), %xmm1		# beta3
	movsd	$.LC_1e36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_03, %xmm2		# g^+_3 = 0.3
	mulsd	%xmm2, %xmm0		# alpha^+_3
	movsd	%xmm0, -152(%rsp)

	# sum of alpha^+_k
	movsd	-136(%rsp), %xmm0
	movsd	-144(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-152(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -160(%rsp)		# sum_alpha_plus

	# omega^+_k = alpha^+_k / sum
	movsd	-136(%rsp), %xmm0
	divsd	-160(%rsp), %xmm0		# omega^+_1
	movsd	%xmm0, -168(%rsp)

	movsd	-144(%rsp), %xmm0
	divsd	-160(%rsp), %xmm0		# omega^+_2
	movsd	%xmm0, -176(%rsp)

	movsd	-152(%rsp), %xmm0
	divsd	-160(%rsp), %xmm0		# omega^+_3
	movsd	%xmm0, -184(%rsp)

	# Similarly for minus: (g^-) = (0.3, 0.6, 0.1)
	movsd	-128(%rsp), %xmm0
	movsd	-104(%rsp), %xmm1
	movsd	$.LC_1e36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_03, %xmm2		# g^-_1 = 0.3
	mulsd	%xmm2, %xmm0		# alpha^-_1
	movsd	%xmm0, -192(%rsp)

	movsd	-128(%rsp), %xmm0
	movsd	-112(%rsp), %xmm1
	movsd	$.LC_1e36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_06, %xmm2		# g^-_2 = 0.6
	mulsd	%xmm2, %xmm0		# alpha^-_2
	movsd	%xmm0, -200(%rsp)

	movsd	-128(%rsp), %xmm0
	movsd	-120(%rsp), %xmm1
	movsd	$.LC_1e36, %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	$.LC_10, %xmm2
	addsd	%xmm2, %xmm0
	movsd	$.LC_01, %xmm2		# g^-_3 = 0.1
	mulsd	%xmm2, %xmm0		# alpha^-_3
	movsd	%xmm0, -208(%rsp)

	# sum of alpha^-_k
	movsd	-192(%rsp), %xmm0
	movsd	-200(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-208(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -216(%rsp)		# sum_alpha_minus

	# omega^-_k
	movsd	-192(%rsp), %xmm0
	divsd	-216(%rsp), %xmm0		# omega^-_1
	movsd	%xmm0, -224(%rsp)

	movsd	-200(%rsp), %xmm0
	divsd	-216(%rsp), %xmm0		# omega^-_2
	movsd	%xmm0, -232(%rsp)

	movsd	-208(%rsp), %xmm0
	divsd	-216(%rsp), %xmm0		# omega^-_3
	movsd	%xmm0, -240(%rsp)

	# q+_C = f_C * sum_k omega^+_k * P_k + (1 - f_C) * q_0
	movsd	-48(%rsp), %xmm0		# f_C
	movsd	-56(%rsp), %xmm1		# P1
	movsd	-168(%rsp), %xmm2		# omega^+_1
	mulsd	%xmm2, %xmm1		# omega^+_1 * P1
	movsd	-64(%rsp), %xmm1		# P2
	movsd	-176(%rsp), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm1		# wait, need to add to previous
	# Let me redo:
	movsd	-56(%rsp), %xmm1		# P1
	movsd	-168(%rsp), %xmm2
	mulsd	%xmm2, %xmm1		# omega^+_1 * P1
	movsd	-64(%rsp), %xmm3		# P2
	movsd	-176(%rsp), %xmm4
	mulsd	%xmm4, %xmm3		# omega^+_2 * P2
	addsd	%xmm3, %xmm1
	movsd	-72(%rsp), %xmm3		# P3
	movsd	-184(%rsp), %xmm4
	mulsd	%xmm4, %xmm3		# omega^+_3 * P3
	addsd	%xmm3, %xmm1		# sum = omega^+_1*P1 + omega^+_2*P2 + omega^+_3*P3
	mulsd	%xmm0, %xmm1		# f_C * sum
	movsd	-24(%rsp), %xmm0		# q_0
	movsd	$.LC_10, %xmm3
	subsd	%xmm0, %xmm3		# 1 - f_C
	mulsd	%xmm3, %xmm0		# (1-f_C)*q_0
	addsd	%xmm0, %xmm1		# q+_C
	movsd	%xmm1, -248(%rsp)

	# q-_C = f_C * sum_k omega^-_k * M_k + (1 - f_C) * q_0
	movsd	-48(%rsp), %xmm0		# f_C
	movsd	-80(%rsp), %xmm1		# M1
	movsd	-224(%rsp), %xmm2		# omega^-_1
	mulsd	%xmm2, %xmm1
	movsd	-88(%rsp), %xmm3		# M2
	movsd	-232(%rsp), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm1
	movsd	-96(%rsp), %xmm3		# M3
	movsd	-240(%rsp), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1		# f_C * sum
	movsd	-24(%rsp), %xmm0
	movsd	$.LC_10, %xmm3
	subsd	%xmm0, %xmm3
	mulsd	%xmm3, %xmm0
	addsd	%xmm0, %xmm1		# q-_C
	movsd	%xmm1, -256(%rsp)

	# Check: if (q+_C - q_0)(q_0 - q-_C) <= 0, both become q_0
	movsd	-248(%rsp), %xmm0		# q+_C
	movsd	-24(%rsp), %xmm1		# q_0
	subsd	%xmm1, %xmm0		# q+_C - q_0
	movsd	-256(%rsp), %xmm2		# q-_C
	movsd	-24(%rsp), %xmm3		# q_0
	subsd	%xmm2, %xmm3		# q_0 - q-_C
	mulsd	%xmm3, %xmm0		# product
	ucomisd	%xmm15, %xmm0
	jg	.Lrecon_keep
	# product <= 0, set both to q_0
	movsd	-24(%rsp), %xmm0
	movsd	-24(%rsp), %xmm1
	jmp	.Lrecon_done
.Lrecon_keep:
	movsd	-248(%rsp), %xmm0
	movsd	-256(%rsp), %xmm1
.Lrecon_done:
	addq	$128, %rsp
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
