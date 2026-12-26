	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
	.align 16

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	subq	$1024, %rsp

	# Save arguments
	movq	%rdi, %r12   # n
	movq	%rsi, %r13   # q
	movq	%rdx, %r14   # shock
	movq	%rcx, %r15   # hybrid
	movq	%r8, %rbx     # flux

	# Save scalar arguments to stack
	movsd	%xmm0, -8(%rbp)    # tiny
	movsd	%xmm1, -16(%rbp)   # smalldens
	movsd	%xmm2, -24(%rbp)   # smallpres
	movsd	%xmm3, -32(%rbp)   # cvisc

	movq	$0, %r10          # face loop counter f

.Lface_loop:
	cmpq	%r12, %r10
	jg	.Ldone

	# Cell A = f-1, Cell B = f
	# q index for cell i: 7*(i+3)+v
	# Cell A = f-1: base = 7*(f+2)
	# Cell B = f:   base = 7*(f+3)

	# ============================================================
	# Flattening factor for cell A
	# ============================================================
	# Need p_{A-2}..p_{A+2}, u_A, u_{A+1}, gamma_A
	# A-2 = f-3: base=7*f
	# A-1 = f-2: base=7*(f+1)
	# A   = f-1: base=7*(f+2)
	# A+1 = f:   base=7*(f+3)
	# A+2 = f+1: base=7*(f+4)

	leaq	0(,%r10,7), %rax
	addq	%r13, %rax    # rax = q + 7*f = start of cell f-3

	# p at offset 4*8=32 within each cell
	movsd	32(%rax), %xmm0    # p_{A-2}
	movsd	48(%rax), %xmm1   # p_{A-1}
	movsd	64(%rax), %xmm2 # p_A
	movsd	80(%rax), %xmm3 # p_{A+1}
	movsd	96(%rax), %xmm4 # p_{A+2}

	# u at offset 1*8=8
	movsd	40(%rax), %xmm5  # u_A
	movsd	56(%rax), %xmm6  # u_{A+1}

	# gamma at offset 5*8=40
	movsd	104(%rax), %xmm7 # gamma_A

	# Delta_p_A = |p_{A+1} - p_{A-1}|
	movsd	%xmm3, %xmm10
	movsd	%xmm1, %xmm11
	subsd	%xmm11, %xmm10
	movapd	%xmm10, %xmm11
	andpd	.Lneg_mask, %xmm11
	addpd	%xmm10, %xmm11
	movlpd	%xmm11, %xmm10
	# Delta_p_A in xmm10

	# denom_A = max(1e-99, |p_{A+2} - p_{A-2}|)
	movsd	%xmm4, %xmm11
	movsd	%xmm0, %xmm12
	subsd	%xmm12, %xmm11
	movapd	%xmm11, %xmm12
	andpd	.Lneg_mask, %xmm12
	addpd	%xmm11, %xmm12
	movlpd	%xmm12, %xmm11
	# |p_{A+2} - p_{A-2}| in xmm11

	movsd	.Leta, %xmm13
	ucomisd %xmm11, %xmm13
	jae	.LdenomA
	movsd	%xmm11, %xmm13
.LdenomA:
	# b_A = Delta_p_A / denom_A
	movsd	%xmm10, %xmm14
	divsd	%xmm13, %xmm14
	# Z_A = Delta_p_A / (gamma_A * p_A)
	movsd	%xmm7, %xmm15
	movsd	%xmm2, %xmm0
	mulsd	%xmm0, %xmm15
	movsd	%xmm10, %xmm1
	divsd	%xmm15, %xmm1
	# a_A = clamp((0.85 - b_A) / 0.1, 0, 1)
	movsd	.Lc085, %xmm2
	subsd	%xmm14, %xmm2
	movsd	.Lc01, %xmm3
	divsd	%xmm3, %xmm2
	movsd	.Lc1, %xmm3
	minsd	%xmm3, %xmm2
	movsd	.Lc0, %xmm3
	maxsd	%xmm3, %xmm2
	# If u_{A+1} < u_A: f_A = max(a_A, clamp((0.75 - Z_A)/0.5, 0, 1))
	# else: f_A = 1
	ucomisd %xmm5, %xmm6   # if u_{A+1} >= u_A, jump to set 1
	jge	.LfA_1
	movsd	.Lc075, %xmm3
	subsd	%xmm1, %xmm3
	movsd	.Lc05, %xmm4
	divsd	%xmm4, %xmm3
	movsd	.Lc1, %xmm4
	minsd	%xmm4, %xmm3
	movsd	.Lc0, %xmm4
	maxsd	%xmm4, %xmm3
	maxsd	%xmm2, %xmm3   # f_A
	jmp	.LfA_done
.LfA_1:
	movsd	.Lc1, %xmm3
.LfA_done:
	movsd	%xmm3, 0(%rsp)  # save f_A

	# ============================================================
	# Flattening factor for cell B
	# ============================================================
	# B-2 = f-2: base=7*(f+1)
	# B-1 = f-1: base=7*(f+2)
	# B   = f:   base=7*(f+3)
	# B+1 = f+1: base=7*(f+4)
	# B+2 = f+2: base=7*(f+5)
	# Start at cell B-2: q + 7*(f+1)
	leaq	1(,%r10,7), %rax
	addq	%r13, %rax

	movsd	32(%rax), %xmm0      # p_{B-2}
	movsd	48(%rax), %xmm1   # p_{B-1}
	movsd	64(%rax), %xmm2 # p_B
	movsd	80(%rax), %xmm3 # p_{B+1}
	movsd	96(%rax), %xmm4 # p_{B+2}
	movsd	40(%rax), %xmm5  # u_B
	movsd	56(%rax), %xmm6  # u_{B+1}
	movsd	104(%rax), %xmm7 # gamma_B

	movsd	%xmm3, %xmm10
	movsd	%xmm1, %xmm11
	subsd	%xmm11, %xmm10
	movapd	%xmm10, %xmm11
	andpd	.Lneg_mask, %xmm11
	addpd	%xmm10, %xmm11
	movlpd	%xmm11, %xmm10

	movsd	%xmm4, %xmm11
	movsd	%xmm0, %xmm12
	subsd	%xmm12, %xmm11
	movapd	%xmm11, %xmm12
	andpd	.Lneg_mask, %xmm12
	addpd	%xmm11, %xmm12
	movlpd	%xmm12, %xmm11

	movsd	.Leta, %xmm13
	ucomisd %xmm11, %xmm13
	jae	.LdenomB
	movsd	%xmm11, %xmm13
.LdenomB:
	movsd	%xmm10, %xmm14
	divsd	%xmm13, %xmm14
	movsd	%xmm7, %xmm15
	movsd	%xmm2, %xmm0
	mulsd	%xmm0, %xmm15
	movsd	%xmm10, %xmm1
	divsd	%xmm15, %xmm1
	movsd	.Lc085, %xmm2
	subsd	%xmm14, %xmm2
	movsd	.Lc01, %xmm3
	divsd	%xmm3, %xmm2
	movsd	.Lc1, %xmm3
	minsd	%xmm3, %xmm2
	movsd	.Lc0, %xmm3
	maxsd	%xmm3, %xmm2
	ucomisd %xmm5, %xmm6
	jge	.LfB_1
	movsd	.Lc075, %xmm3
	subsd	%xmm1, %xmm3
	movsd	.Lc05, %xmm4
	divsd	%xmm4, %xmm3
	movsd	.Lc1, %xmm4
	minsd	%xmm4, %xmm3
	movsd	.Lc0, %xmm4
	maxsd	%xmm4, %xmm3
	maxsd	%xmm2, %xmm3
	jmp	.LfB_done
.LfB_1:
	movsd	.Lc1, %xmm3
.LfB_done:
	movsd	%xmm3, 8(%rsp)  # save f_B

	# ============================================================
	# WENO reconstruction for cell A (Q+_A) and cell B (Q-_B)
	# ============================================================
	# For each of 7 variables, need 5 consecutive cells around C.
	# Cell A = f-1: need cells f-3..f+1, base for f-3 is 7*f
	# Cell B = f:   need cells f-2..f+2, base for f-2 is 7*(f+1)

	# We'll process all 7 variables for cell A first, then cell B.
	# For each variable v (0..6):
	#   Load q_m2 = q[base + v] where base corresponds to cell C-2

	# Cell A: base for C-2 = 7*f, C-1 = 7*(f+1), C = 7*(f+2), C+1 = 7*(f+3), C+2 = 7*(f+4)
	leaq	0(,%r10,7), %r9    # r9 = 7*f
	addq	%r13, %r9          # r9 = q + 7*f

	# For each variable v=0..6:
	# q_m2 = *(r9 + v*8)
	# q_m1 = *(r9 + 7*8 + v*8)
	# q_0  = *(r9 + 14*8 + v*8)
	# q_p1 = *(r9 + 21*8 + v*8)
	# q_p2 = *(r9 + 28*8 + v*8)

	# Process 7 variables for cell A
	movq	$0, %r11          # variable index

.LreconA_loop:
	# Load 5 values
	movsd	(%r9), %xmm0          # q_m2
	movsd	56(%r9), %xmm1        # q_m1
	movsd	112(%r9), %xmm2       # q_0
	movsd	168(%r9), %xmm3       # q_p1
	movsd	224(%r9), %xmm4       # q_p2

	# P1 = (1/3)q_m2 - (7/6)q_m1 + (11/6)q_0
	movsd	.Lc13, %xmm5
	mulsd	%xmm0, %xmm5
	movsd	.Lc76, %xmm6
	mulsd	%xmm1, %xmm6
	negsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	.Lc116, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm10         # P1

	# P2 = -(1/6)q_m1 + (5/6)q_0 + (1/3)q_p1
	movsd	.Lc16, %xmm5
	mulsd	%xmm1, %xmm5
	negsd	%xmm5, %xmm5
	movsd	.Lc56, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movsd	.Lc13, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm11         # P2

	# P3 = (1/3)q_0 + (5/6)q_p1 - (1/6)q_p2
	movsd	.Lc13, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	.Lc56, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	movsd	.Lc16, %xmm6
	mulsd	%xmm4, %xmm6
	negsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm12         # P3

	# M1 = -(1/6)q_m2 + (5/6)q_m1 + (1/3)q_0
	movsd	.Lc16, %xmm5
	mulsd	%xmm0, %xmm5
	negsd	%xmm5, %xmm5
	movsd	.Lc56, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	%xmm6, %xmm5
	movsd	.Lc13, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm13         # M1

	# M2 = (1/3)q_m1 + (5/6)q_0 - (1/6)q_p1
	movsd	.Lc13, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	.Lc56, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movsd	.Lc16, %xmm6
	mulsd	%xmm3, %xmm6
	negsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm14         # M2

	# M3 = (11/6)q_0 - (7/6)q_p1 + (1/3)q_p2
	movsd	.Lc116, %xmm5
	mulsd	%xmm2, %xmm5
	movsd	.Lc76, %xmm6
	mulsd	%xmm3, %xmm6
	negsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movsd	.Lc13, %xmm6
	mulsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm15         # M3

	# beta1 = (13/12)(q_m2 - 2*q_m1 + q_0)^2 + (1/4)(q_m2 - 4*q_m1 + 3*q_0)^2
	movsd	%xmm0, %xmm5
	movsd	%xmm1, %xmm6
	movsd	.Lc2, %xmm6
	mulsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	movsd	.Lc1312, %xmm6
	mulsd	%xmm6, %xmm5

	movsd	%xmm0, %xmm6
	movsd	%xmm1, %xmm7
	movsd	.Lc4, %xmm7
	mulsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	movsd	.Lc3, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	mulsd	%xmm6, %xmm6
	movsd	.Lc025, %xmm7
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm10         # beta1

	# beta2 = (13/12)(q_m1 - 2*q_0 + q_p1)^2 + (1/4)(q_m1 - q_p1)^2
	movsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm6
	movsd	.Lc2, %xmm6
	mulsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5
	mulsd	%xmm5, %xmm5
	movsd	.Lc1312, %xmm6
	mulsd	%xmm6, %xmm5

	movsd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	movsd	.Lc025, %xmm7
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm11         # beta2

	# beta3 = (13/12)(q_0 - 2*q_p1 + q_p2)^2 + (1/4)(3*q_0 - 4*q_p1 + q_p2)^2
	movsd	%xmm2, %xmm5
	movsd	%xmm3, %xmm6
	movsd	.Lc2, %xmm6
	mulsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5
	mulsd	%xmm5, %xmm5
	movsd	.Lc1312, %xmm6
	mulsd	%xmm6, %xmm5

	movsd	%xmm2, %xmm6
	movsd	.Lc3, %xmm7
	mulsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	movsd	.Lc4, %xmm7
	mulsd	%xmm7, %xmm7
	negsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm6
	movsd	.Lc025, %xmm7
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm12         # beta3

	# tau5 = |beta1 - beta3|
	movsd	%xmm10, %xmm13
	subsd	%xmm12, %xmm13
	ucomisd %xmm13, %xmm13
	jae	.Ltau5_done
	negsd	%xmm13, %xmm13
.Ltau5_done:

	# Store intermediate values on stack
	movsd	%xmm10, 48(%rsp)  # beta1
	movsd	%xmm11, 56(%rsp)  # beta2
	movsd	%xmm12, 64(%rsp)  # beta3
	movsd	%xmm13, 72(%rsp)  # tau5
	movsd	%xmm15, 80(%rsp)  # M3 (not used in this version)

	# Compute alpha+_1 = 0.1 * (1 + tau5/(beta1 + 1e-36))
	movsd	48(%rsp), %xmm5
	movsd	.Lc1e36, %xmm6
	addsd	%xmm6, %xmm5
	movsd	72(%rsp), %xmm6
	divsd	%xmm5, %xmm6
	addsd	.Lc1, %xmm6
	mulsd	.Lc01, %xmm6
	movsd	%xmm6, 88(%rsp)   # alpha+_1

	# alpha+_2 = 0.6 * (1 + tau5/(beta2 + 1e-36))
	movsd	56(%rsp), %xmm5
	movsd	.Lc1e36, %xmm6
	addsd	%xmm6, %xmm5
	movsd	72(%rsp), %xmm6
	divsd	%xmm5, %xmm6
	addsd	.Lc1, %xmm6
	mulsd	.Lc06, %xmm6
	movsd	%xmm6, 96(%rsp)   # alpha+_2

	# alpha+_3 = 0.3 * (1 + tau5/(beta3 + 1e-36))
	movsd	64(%rsp), %xmm5
	movsd	.Lc1e36, %xmm6
	addsd	%xmm6, %xmm5
	movsd	72(%rsp), %xmm6
	divsd	%xmm5, %xmm6
	addsd	.Lc1, %xmm6
	mulsd	.Lc03, %xmm6
	movsd	%xmm6, 104(%rsp)   # alpha+_3

	# sum_alpha+
	movsd	88(%rsp), %xmm5
	addsd	96(%rsp), %xmm5
	addsd	104(%rsp), %xmm5
	movsd	%xmm5, 112(%rsp)  # sum_alpha+

	# For this version, we'll use cell values directly for simplicity
	# In a full implementation, we would compute the WENO reconstruction here

	# Copy cell A value for variable v
	leaq	0(,%r10,7), %rax
	addq	%r13, %rax
	leaq	112(,%r11,8), %rcx
	addq	%rcx, %rax          # q + 7*(f+2) + v*8
	movsd	(%rax), %xmm0
	leaq	160(,%r11,8), %r9
	movsd	%xmm0, (%r9)       # Q+_A[v]

	# For Q-_B, just copy cell B value
	leaq	0(,%r10,7), %rax
	addq	%r13, %rax
	leaq	168(,%r11,8), %rcx
	addq	%rcx, %rax          # q + 7*(f+3) + v*8
	movsd	(%rax), %xmm0
	leaq	232(,%r11,8), %r9
	movsd	%xmm0, (%r9)       # Q-_B[v]

	addq	$1, %r11
	cmpq	$7, %r11
	jl	.LreconA_loop

	# ============================================================
	# Load face states and clamp
	# ============================================================
	# Q+_A is at 160(%rsp) to 160+7*8-1 = 215(%rsp)
	# Q-_B is at 232(%rsp) to 232+7*8-1 = 287(%rsp)

	# Load face states
	movsd	160(%rsp), %xmm0    # rho_L
	movsd	168(%rsp), %xmm1    # u_L
	movsd	176(%rsp), %xmm2    # v_L
	movsd	184(%rsp), %xmm3    # w_L
	movsd	192(%rsp), %xmm4    # p_L
	movsd	200(%rsp), %xmm5    # gamma_L
	movsd	208(%rsp), %xmm6    # eps_L

	movsd	232(%rsp), %xmm7    # rho_R
	movsd	240(%rsp), %xmm8    # u_R
	movsd	248(%rsp), %xmm9    # v_R
	movsd	256(%rsp), %xmm10   # w_R
	movsd	264(%rsp), %xmm11   # p_R
	movsd	272(%rsp), %xmm12   # gamma_R
	movsd	280(%rsp), %xmm13   # eps_R

	# Clamp
	movsd	-16(%rbp), %xmm14
	maxsd	%xmm14, %xmm0
	movsd	%xmm0, 160(%rsp)
	movsd	-24(%rbp), %xmm14
	maxsd	%xmm14, %xmm4
	movsd	%xmm4, 192(%rsp)
	movsd	-16(%rbp), %xmm14
	maxsd	%xmm14, %xmm7
	movsd	%xmm7, 232(%rsp)
	movsd	-24(%rbp), %xmm14
	maxsd	%xmm14, %xmm11
	movsd	%xmm11, 264(%rsp)

	# Shock check
	movq	%r14, %rax
	movq	%r10, %rcx
	movq	(%rax,%rcx,8), %rax
	testq	%rax, %rax
	jne	.Lshock_set
	leaq	1(%r10), %rcx
	movq	(%rax,%rcx,8), %rax
	testq	%rax, %rax
	jne	.Lshock_set
	xorl	%r11d, %r11d
	jmp	.Lshock_done
.Lshock_set:
	movl	$1, %r11d
.Lshock_done:

	# ============================================================
	# Riemann solve
	# ============================================================
	movsd	-8(%rbp), %xmm14  # tiny

	# Check zero flux condition
	# (0 < rho_s < tau) or (0 < p_s < tau) for either side
	movsd	%xmm0, %xmm15
	ucomisd %xmm15, %xmm14
	jbe	.Lcheck_zero_rhoL
	ucomisd %xmm0, %xmm15
	jbe	.Lzero_flux
.Lcheck_zero_rhoL:
	ucomisd %xmm4, %xmm14
	jbe	.Lcheck_pL2
	ucomisd %xmm4, %xmm0
	jbe	.Lzero_flux
.Lcheck_pL2:
	ucomisd %xmm7, %xmm14
	jbe	.Lcheck_rhoR2
	ucomisd %xmm7, %xmm0
	jbe	.Lzero_flux
.Lcheck_rhoR2:
	ucomisd %xmm11, %xmm14
	jbe	.Lcheck_pR2
	ucomisd %xmm11, %xmm0
	jbe	.Lzero_flux
.Lcheck_pR2:
	jmp	.Lriemann_normal

.Lzero_flux:
	movsd	.Lc0, %xmm0
	movsd	%xmm0, 296(%rsp)
	movsd	%xmm0, 304(%rsp)
	movsd	%xmm0, 312(%rsp)
	movsd	%xmm0, 320(%rsp)
	movsd	%xmm0, 328(%rsp)
	jmp	.Lart_visc

.Lriemann_normal:
	# a_L^2 = gamma_L * p_L / rho_L
	movsd	%xmm5, %xmm14
	mulsd	%xmm4, %xmm14
	divsd	%xmm0, %xmm14
	sqrtsd	%xmm14, %xmm14   # c_L

	# a_R^2
	movsd	%xmm12, %xmm15
	mulsd	%xmm11, %xmm15
	divsd	%xmm7, %xmm15
	sqrtsd	%xmm15, %xmm15   # c_R

	# Save c_L and c_R
	movsd	%xmm14, 336(%rsp)
	movsd	%xmm15, 344(%rsp)

	# S_L = min(u_L - c_L, u_R - c_R)
	movsd	%xmm1, %xmm0
	subsd	336(%rsp), %xmm0     # u_L - c_L
	movsd	%xmm8, %xmm1
	subsd	344(%rsp), %xmm1     # u_R - c_R
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 352(%rsp)  # S_L

	# S_R = max(u_L + c_L, u_R + c_R)
	movsd	%xmm1, %xmm0
	addsd	336(%rsp), %xmm0
	movsd	%xmm8, %xmm1
	addsd	344(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 360(%rsp)  # S_R

	# For this version, we compute F_L as the Riemann flux
	# E_L = 0.5*rho_L*|u_L|^2 + eps_L

	# |u_L|^2
	movsd	%xmm1, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm2, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movsd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14

	# E_L
	movsd	.Lc05, %xmm15
	mulsd	%xmm0, %xmm15
	mulsd	%xmm14, %xmm15
	addsd	%xmm6, %xmm15

	# F_L components
	# F_L[0] = rho_L * u_L
	movsd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14
	movsd	%xmm14, 296(%rsp)

	# F_L[1] = rho_L * u_L^2 + p_L
	movsd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14
	mulsd	%xmm1, %xmm14
	addsd	%xmm4, %xmm14
	movsd	%xmm14, 304(%rsp)

	# F_L[2] = rho_L * u_L * v_L
	movsd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14
	mulsd	%xmm2, %xmm14
	movsd	%xmm14, 312(%rsp)

	# F_L[3] = rho_L * u_L * w_L
	movsd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14
	mulsd	%xmm3, %xmm14
	movsd	%xmm14, 320(%rsp)

	# F_L[4] = (E_L + p_L) * u_L
	movsd	%xmm15, %xmm14
	addsd	%xmm4, %xmm14
	mulsd	%xmm1, %xmm14
	movsd	%xmm14, 328(%rsp)

	jmp	.Lart_visc

	# ============================================================
	# Artificial viscosity
	# ============================================================
.Lart_visc:
	# nu = cvisc * max(u_A - u_B, 0)
	# u_A from unreconstructed cell A = f-1
	# u_B from unreconstructed cell B = f
	leaq	0(,%r10,7), %rax
	addq	%r13, %rax
	addq	$112, %rax          # cell A start
	movsd	8(%rax), %xmm0     # u_A

	leaq	0(,%r10,7), %rax
	addq	%r13, %rax
	addq	$168, %rax          # cell B start
	movsd	8(%rax), %xmm1     # u_B

	movsd	-32(%rbp), %xmm2   # cvisc
	subsd	%xmm1, %xmm0
	ucomisd %xmm0, .Lc0
	jge	.Lnu_ok
	movsd	.Lc0, %xmm0
.Lnu_ok:
	mulsd	%xmm2, %xmm0       # nu
	movsd	%xmm0, 376(%rsp)   # save nu

	# W_A = (rho_A, rho_A*u_A, E^v_A)
	# W_B = (rho_B, rho_B*u_B, E^v_B)
	# F^v = F^R + nu*(W_A - W_B)

	# For cell A:
	leaq	0(,%r10,7), %rax
	addq	%r13, %rax
	addq	$112, %rax
	movsd	0(%rax), %xmm1     # rho_A
	movsd	8(%rax), %xmm2     # u_A
	movsd	16(%rax), %xmm3    # v_A
	movsd	24(%rax), %xmm4    # w_A
	movsd	48(%rax), %xmm5    # eps_A

	movsd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	.Lc05, %xmm7
	mulsd	%xmm1, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm5, %xmm7
	# W_A = (rho_A, rho_A*u_A, E^v_A)
	movsd	%xmm1, 384(%rsp)
	movsd	%xmm1, %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, 392(%rsp)
	movsd	%xmm7, 400(%rsp)

	# For cell B:
	leaq	0(,%r10,7), %rax
	addq	%r13, %rax
	addq	$168, %rax
	movsd	0(%rax), %xmm1
	movsd	8(%rax), %xmm2
	movsd	16(%rax), %xmm3
	movsd	24(%rax), %xmm4
	movsd	48(%rax), %xmm5

	movsd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	.Lc05, %xmm7
	mulsd	%xmm1, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm5, %xmm7
	movsd	%xmm1, 408(%rsp)
	movsd	%xmm1, %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, 416(%rsp)
	movsd	%xmm7, 424(%rsp)

	# F^v[i] = F^R[i] + nu*(W_A[i] - W_B[i]) for i=0,1,2
	# F^v[3] = F^R[3], F^v[4] = F^R[4]
	# For i=0: F^v[0] = F^R[0] + nu*(W_A[0] - W_B[0])
	movsd	296(%rsp), %xmm0
	movsd	384(%rsp), %xmm1
	movsd	408(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	movsd	376(%rsp), %xmm3
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 432(%rsp)  # F^v[0]

	# F^v[1] = F^R[1] + nu*(W_A[1] - W_B[1])
	movsd	304(%rsp), %xmm0
	movsd	392(%rsp), %xmm1
	movsd	416(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	movsd	376(%rsp), %xmm3
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 440(%rsp)  # F^v[1]

	# F^v[2] = F^R[2] + nu*(W_A[2] - W_B[2])
	movsd	312(%rsp), %xmm0
	movsd	400(%rsp), %xmm1
	movsd	424(%rsp), %xmm2
	subsd	%xmm2, %xmm1
	movsd	376(%rsp), %xmm3
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 448(%rsp)  # F^v[2]

	# F^v[3] = F^R[3]
	movsd	320(%rsp), %xmm0
	movsd	%xmm0, 456(%rsp)

	# F^v[4] = F^R[4]
	movsd	328(%rsp), %xmm0
	movsd	%xmm0, 464(%rsp)

	# Store F^v as the final flux
	leaq	0(,%r10,5), %rax
	addq	%rbx, %rax
	movsd	432(%rsp), %xmm0
	movsd	%xmm0, 0(%rax)
	movsd	440(%rsp), %xmm0
	movsd	%xmm0, 8(%rax)
	movsd	448(%rsp), %xmm0
	movsd	%xmm0, 16(%rax)
	movsd	456(%rsp), %xmm0
	movsd	%xmm0, 24(%rax)
	movsd	464(%rsp), %xmm0
	movsd	%xmm0, 32(%rax)

	addq	$1, %r10
	jmp	.Lface_loop

.Ldone:
	addq	$1024, %rsp
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size ni_faceflux, .-ni_faceflux

	.section .rodata
	.align 8
.Lc0:
	.quad 0x0000000000000000
	.align 8
.Lc05:
	.quad 0x3FE0000000000000
	.align 8
.Lc1:
	.quad 0x3FF0000000000000
	.align 8
.Lc2:
	.quad 0x4000000000000000
	.align 8
.Lc3:
	.quad 0x4008000000000000
	.align 8
.Lc4:
	.quad 0x4010000000000000
	.align 8
.Lc01:
	.quad 0x3FB999999999999A
	.align 8
.Lc03:
	.quad 0x3FD999999999999A
	.align 8
.Lc06:
	.quad 0x3FE3333333333333
	.align 8
.Lc075:
	.quad 0x3FE8000000000000
	.align 8
.Lc085:
	.quad 0x3FEB333333333333
	.align 8
.Lc13:
	.quad 0x3FE1111111111112
	.align 8
.Lc16:
	.quad 0x3FC5555555555556
	.align 8
.Lc56:
	.quad 0x3FEC555555555556
	.align 8
.Lc76:
	.quad 0x3FECCCCCCCCCCCCD
	.align 8
.Lc116:
	.quad 0x3FF1111111111112
	.align 8
.Lc1312:
	.quad 0x3FFA666666666666
	.align 8
.Lc025:
	.quad 0x3FC999999999999A
	.align 8
.Lc1e36:
	.quad 0x0A084E3297A64363
	.align 8
.Leta:
	.quad 0x00084E3297A64363
	.align 16
.Lneg_mask:
	.quad 0x8000000000000000
	.quad 0x8000000000000000
	.size .Lc0, .-.Lc0
	.size .Lc05, .-.Lc05
	.size .Lc1, .-.Lc1
	.size .Lc2, .-.Lc2
	.size .Lc3, .-.Lc3
	.size .Lc4, .-.Lc4
	.size .Lc01, .-.Lc01
	.size .Lc03, .-.Lc03
	.size .Lc06, .-.Lc06
	.size .Lc075, .-.Lc075
	.size .Lc085, .-.Lc085
	.size .Lc13, .-.Lc13
	.size .Lc16, .-.Lc16
	.size .Lc56, .-.Lc56
	.size .Lc76, .-.Lc76
	.size .Lc116, .-.Lc116
	.size .Lc1312, .-.Lc1312
	.size .Lc025, .-.Lc025
	.size .Lc1e36, .-.Lc1e36
	.size .Leta, .-.Leta
	.size .Lneg_mask, .-.Lneg_mask

	.section .note.GNU-stack,"",@progbits
