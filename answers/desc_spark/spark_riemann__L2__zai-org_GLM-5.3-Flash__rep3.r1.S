# =============================================================================
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny,
#                    double *flux)
#
# System V AMD64 args:  n    = rdi
#                       qm   = rsi
#                       qp   = rdx
#                       shock= rcx
#                       hybrid=r8
#                       tiny = xmm0
#                       flux = r9
#
# HLLC Riemann solver with HLLE switch, scalar SSE2 per face.
# =============================================================================
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
	.p2align 4
spark_riemann:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$352, %rsp		# scratch frame (through offset 344)

	xor	%ebx, %ebx		# rbx = face index f = 0
	mov	%rdi, %r12		# r12 = n
	mov	%rdx, %r13		# r13 = qp
	mov	%rsi, %r14		# r14 = qm
	mov	%rcx, %r15		# r15 = shock
	mov	%r9, %rbp		# rbp = flux output pointer
#	r8 = hybrid (kept across the whole loop)
	movsd	%xmm0, (%rsp)		# tau

# ---------------------------------------------------------------------------
# Stack layout (doubles):
#   0    tau
#   8    rho_L   16 u_L   24 v_L   32 w_L   40 p_L   48 eps_L
#   56   c_L     64 E_L   72..104 F_L (5)
#   112  rho_R  120 u_R  128 v_R  136 w_R  144 p_R  152 eps_R
#   160  c_R    168 E_R  176..208 F_R (5)
#   216  S_L    224 S_R  232 q*   240 p*   248 D_L  256 D_R
#   264..296 F_HLLE (5)   304..336 F_HLLC (5)
# ---------------------------------------------------------------------------
.Lface:
	# rax = &L cell (qp of cell f-1) = qp + 56*f
	# r10 = &R cell (qm of cell f)   = qm + 56*f + 56
	imul	$56, %rbx, %rax
	add	%r13, %rax
	imul	$56, %rbx, %r10
	add	%r14, %r10
	add	$56, %r10

	# ---- load L state: rho, u, v, w, p, eps ----
	movsd	(%rax), %xmm1
	movsd	%xmm1, 8(%rsp)		# rho_L
	movsd	8(%rax), %xmm1
	movsd	%xmm1, 16(%rsp)		# u_L
	movsd	16(%rax), %xmm1
	movsd	%xmm1, 24(%rsp)		# v_L
	movsd	24(%rax), %xmm1
	movsd	%xmm1, 32(%rsp)		# w_L
	movsd	32(%rax), %xmm1
	movsd	%xmm1, 40(%rsp)		# p_L
	movsd	48(%rax), %xmm1
	movsd	%xmm1, 48(%rsp)		# eps_L

	# ---- load R state ----
	movsd	(%r10), %xmm1
	movsd	%xmm1, 112(%rsp)	# rho_R
	movsd	8(%r10), %xmm1
	movsd	%xmm1, 120(%rsp)	# u_R
	movsd	16(%r10), %xmm1
	movsd	%xmm1, 128(%rsp)	# v_R
	movsd	24(%r10), %xmm1
	movsd	%xmm1, 136(%rsp)	# w_R
	movsd	32(%r10), %xmm1
	movsd	%xmm1, 144(%rsp)	# p_R
	movsd	48(%r10), %xmm1
	movsd	%xmm1, 152(%rsp)	# eps_R

	# ---- zero-flux test: any of (0 < rho < tau) / (0 < p < tau) ----
	# min(x, tau - x) > 0  <=>  0 < x < tau ; trigger if max of the four > 0
	movsd	(%rsp), %xmm0		# tau
	pxor	%xmm6, %xmm6
	movsd	8(%rsp), %xmm1		# rho_L
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	minsd	%xmm2, %xmm1
	movsd	40(%rsp), %xmm3		# p_L
	movsd	%xmm0, %xmm2
	subsd	%xmm3, %xmm2
	minsd	%xmm2, %xmm3
	maxsd	%xmm3, %xmm1
	movsd	112(%rsp), %xmm3	# rho_R
	movsd	%xmm0, %xmm2
	subsd	%xmm3, %xmm2
	minsd	%xmm2, %xmm3
	maxsd	%xmm3, %xmm1
	movsd	144(%rsp), %xmm3	# p_R
	movsd	%xmm0, %xmm2
	subsd	%xmm3, %xmm2
	minsd	%xmm2, %xmm3
	maxsd	%xmm3, %xmm1
	comisd	%xmm6, %xmm1
	ja	.Lzeroflux

	# ---- sound speeds c_s = sqrt(gamma * p / rho) ----
	movsd	40(%rax), %xmm1		# gamma_L
	mulsd	40(%rsp), %xmm1		# * p_L
	divsd	8(%rsp), %xmm1		# / rho_L
	sqrtsd	%xmm1, %xmm1
	movsd	%xmm1, 56(%rsp)		# c_L
	movsd	40(%r10), %xmm1		# gamma_R
	mulsd	144(%rsp), %xmm1	# * p_R
	divsd	112(%rsp), %xmm1	# / rho_R
	sqrtsd	%xmm1, %xmm1
	movsd	%xmm1, 160(%rsp)	# c_R

	# ---- E_L, F_L ----
	movsd	16(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	24(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	32(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1		# |u_L|^2
	movsd	8(%rsp), %xmm3
	mulsd	%xmm1, %xmm3		# rho |u|^2
	mulsd	.Lhalf(%rip), %xmm3
	addsd	48(%rsp), %xmm3		# + eps_L
	movsd	%xmm3, 64(%rsp)		# E_L

	movsd	8(%rsp), %xmm1
	mulsd	16(%rsp), %xmm1		# rho u
	movsd	%xmm1, 72(%rsp)		# F_L0 (mass)
	mulsd	16(%rsp), %xmm1		# rho u^2
	addsd	40(%rsp), %xmm1
	movsd	%xmm1, 80(%rsp)		# F_L1 (x-mom)
	movsd	72(%rsp), %xmm1
	mulsd	24(%rsp), %xmm1
	movsd	%xmm1, 88(%rsp)		# F_L2 (y-mom)
	movsd	72(%rsp), %xmm1
	mulsd	32(%rsp), %xmm1
	movsd	%xmm1, 96(%rsp)		# F_L3 (z-mom)
	movsd	64(%rsp), %xmm1
	addsd	40(%rsp), %xmm1
	mulsd	16(%rsp), %xmm1
	movsd	%xmm1, 104(%rsp)	# F_L4 (energy)

	# ---- E_R, F_R ----
	movsd	120(%rsp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	128(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	136(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1		# |u_R|^2
	movsd	112(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	mulsd	.Lhalf(%rip), %xmm3
	addsd	152(%rsp), %xmm3
	movsd	%xmm3, 168(%rsp)	# E_R

	movsd	112(%rsp), %xmm1
	mulsd	120(%rsp), %xmm1
	movsd	%xmm1, 176(%rsp)	# F_R0
	mulsd	120(%rsp), %xmm1
	addsd	144(%rsp), %xmm1
	movsd	%xmm1, 184(%rsp)	# F_R1
	movsd	176(%rsp), %xmm1
	mulsd	128(%rsp), %xmm1
	movsd	%xmm1, 192(%rsp)	# F_R2
	movsd	176(%rsp), %xmm1
	mulsd	136(%rsp), %xmm1
	movsd	%xmm1, 200(%rsp)	# F_R3
	movsd	168(%rsp), %xmm1
	addsd	144(%rsp), %xmm1
	mulsd	120(%rsp), %xmm1
	movsd	%xmm1, 208(%rsp)	# F_R4

	# ---- S_L = min(u_L - c_L, u_R - c_R), S_R = max(u_L + c_L, u_R + c_R) ----
	movsd	16(%rsp), %xmm1
	subsd	56(%rsp), %xmm1		# u_L - c_L
	movsd	120(%rsp), %xmm2
	subsd	160(%rsp), %xmm2	# u_R - c_R
	minsd	%xmm2, %xmm1
	movsd	%xmm1, 216(%rsp)	# S_L
	movsd	16(%rsp), %xmm1
	addsd	56(%rsp), %xmm1
	movsd	120(%rsp), %xmm2
	addsd	160(%rsp), %xmm2
	maxsd	%xmm2, %xmm1
	movsd	%xmm1, 224(%rsp)	# S_R

	# ---- q*, p*, D_L, D_R ----
	movsd	224(%rsp), %xmm2
	subsd	120(%rsp), %xmm2	# N_R = S_R - u_R
	movsd	216(%rsp), %xmm4
	subsd	16(%rsp), %xmm4		# N_L = S_L - u_L
	movsd	112(%rsp), %xmm1
	mulsd	%xmm2, %xmm1		# rho_R N_R
	movsd	8(%rsp), %xmm3
	mulsd	%xmm4, %xmm3		# rho_L N_L
	subsd	%xmm3, %xmm1		# denominator
	movsd	112(%rsp), %xmm5
	mulsd	120(%rsp), %xmm5
	mulsd	%xmm2, %xmm5		# rho_R u_R N_R
	movsd	8(%rsp), %xmm6
	mulsd	16(%rsp), %xmm6
	mulsd	%xmm4, %xmm6		# rho_L u_L N_L
	subsd	%xmm6, %xmm5
	addsd	40(%rsp), %xmm5		# + p_L
	subsd	144(%rsp), %xmm5	# - p_R
	divsd	%xmm1, %xmm5		# q*
	movsd	%xmm5, 232(%rsp)
	subsd	16(%rsp), %xmm5		# q* - u_L
	mulsd	%xmm5, %xmm3		# rho_L N_L (q* - u_L)
	addsd	40(%rsp), %xmm3
	movsd	%xmm3, 240(%rsp)	# p*
	movsd	232(%rsp), %xmm0	# q*
	movsd	216(%rsp), %xmm6
	subsd	%xmm0, %xmm6
	movsd	%xmm6, 248(%rsp)	# D_L = S_L - q*
	movsd	224(%rsp), %xmm6
	subsd	%xmm0, %xmm6
	movsd	%xmm6, 256(%rsp)	# D_R = S_R - q*

# ===========================================================================
# HLLC flux -> 304..336
# ===========================================================================
	pxor	%xmm7, %xmm7
	movsd	216(%rsp), %xmm0	# S_L
	comisd	%xmm7, %xmm0
	jae	.Lhllc_fl		# S_L >= 0 -> F_L
	movsd	232(%rsp), %xmm0	# q*
	comisd	%xmm7, %xmm0
	jae	.Lhllc_ls		# q* >= 0 -> left star
	movsd	224(%rsp), %xmm0	# S_R
	comisd	%xmm7, %xmm0
	jae	.Lhllc_rs		# S_R >= 0 -> right star
	# otherwise: F_HLLC = F_R
	movsd	176(%rsp), %xmm0
	movsd	%xmm0, 304(%rsp)
	movsd	184(%rsp), %xmm0
	movsd	%xmm0, 312(%rsp)
	movsd	192(%rsp), %xmm0
	movsd	%xmm0, 320(%rsp)
	movsd	200(%rsp), %xmm0
	movsd	%xmm0, 328(%rsp)
	movsd	208(%rsp), %xmm0
	movsd	%xmm0, 336(%rsp)
	jmp	.Lhllc_done

.Lhllc_fl:			# F_HLLC = F_L
	movsd	72(%rsp), %xmm0
	movsd	%xmm0, 304(%rsp)
	movsd	80(%rsp), %xmm0
	movsd	%xmm0, 312(%rsp)
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 320(%rsp)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 328(%rsp)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 336(%rsp)
	jmp	.Lhllc_done

.Lhllc_ls:			# F = F_L + S_L (U*_L - U_L)
	movsd	232(%rsp), %xmm0	# q*
	movsd	%xmm0, %xmm1
	subsd	16(%rsp), %xmm1		# d = q* - u_L
	movsd	8(%rsp), %xmm2
	mulsd	%xmm1, %xmm2
	divsd	248(%rsp), %xmm2	# kL = rho_L d / D_L
	movsd	216(%rsp), %xmm3	# S_L
	movsd	%xmm3, %xmm4
	mulsd	%xmm2, %xmm4
	addsd	72(%rsp), %xmm4
	movsd	%xmm4, 304(%rsp)	# mass
	mulsd	%xmm3, %xmm3		# S_L^2
	mulsd	%xmm2, %xmm3
	addsd	80(%rsp), %xmm3
	movsd	%xmm3, 312(%rsp)	# x-mom
	movsd	216(%rsp), %xmm3
	mulsd	%xmm2, %xmm3
	mulsd	24(%rsp), %xmm3		# * v_L
	addsd	88(%rsp), %xmm3
	movsd	%xmm3, 320(%rsp)	# y-mom
	movsd	216(%rsp), %xmm3
	mulsd	%xmm2, %xmm3
	mulsd	32(%rsp), %xmm3		# * w_L
	addsd	96(%rsp), %xmm3
	movsd	%xmm3, 328(%rsp)	# z-mom
	movsd	64(%rsp), %xmm4
	mulsd	%xmm1, %xmm4		# E_L d
	movsd	240(%rsp), %xmm5
	mulsd	%xmm0, %xmm5		# p* q*
	addsd	%xmm5, %xmm4
	movsd	40(%rsp), %xmm5
	mulsd	16(%rsp), %xmm5		# p_L u_L
	subsd	%xmm5, %xmm4
	divsd	248(%rsp), %xmm4	# Eterm
	movsd	216(%rsp), %xmm5
	mulsd	%xmm4, %xmm5		# * S_L
	addsd	104(%rsp), %xmm5
	movsd	%xmm5, 336(%rsp)	# energy
	jmp	.Lhllc_done

.Lhllc_rs:			# F = F_R + S_R (U*_R - U_R)
	movsd	232(%rsp), %xmm0	# q*
	movsd	%xmm0, %xmm1
	subsd	120(%rsp), %xmm1	# d = q* - u_R
	movsd	112(%rsp), %xmm2
	mulsd	%xmm1, %xmm2
	divsd	256(%rsp), %xmm2	# kR = rho_R d / D_R
	movsd	224(%rsp), %xmm3	# S_R
	movsd	%xmm3, %xmm4
	mulsd	%xmm2, %xmm4
	addsd	176(%rsp), %xmm4
	movsd	%xmm4, 304(%rsp)	# mass
	mulsd	%xmm3, %xmm3		# S_R^2
	mulsd	%xmm2, %xmm3
	addsd	184(%rsp), %xmm3
	movsd	%xmm3, 312(%rsp)	# x-mom
	movsd	224(%rsp), %xmm3
	mulsd	%xmm2, %xmm3
	mulsd	128(%rsp), %xmm3	# * v_R
	addsd	192(%rsp), %xmm3
	movsd	%xmm3, 320(%rsp)	# y-mom
	movsd	224(%rsp), %xmm3
	mulsd	%xmm2, %xmm3
	mulsd	136(%rsp), %xmm3	# * w_R
	addsd	200(%rsp), %xmm3
	movsd	%xmm3, 328(%rsp)	# z-mom
	movsd	168(%rsp), %xmm4
	mulsd	%xmm1, %xmm4		# E_R d
	movsd	240(%rsp), %xmm5
	mulsd	%xmm0, %xmm5		# p* q*
	addsd	%xmm5, %xmm4
	movsd	144(%rsp), %xmm5
	mulsd	120(%rsp), %xmm5	# p_R u_R
	subsd	%xmm5, %xmm4
	divsd	256(%rsp), %xmm4	# Eterm
	movsd	224(%rsp), %xmm5
	mulsd	%xmm4, %xmm5		# * S_R
	addsd	208(%rsp), %xmm5
	movsd	%xmm5, 336(%rsp)	# energy

.Lhllc_done:
# ===========================================================================
# HLLE flux -> 264..296
# ===========================================================================
	movsd	216(%rsp), %xmm1	# S_L
	pxor	%xmm7, %xmm7
	comisd	%xmm7, %xmm1
	ja	.Lhlle_fl		# S_L > 0 -> F_L
	movsd	224(%rsp), %xmm1	# S_R
	comisd	%xmm7, %xmm1
	jb	.Lhlle_fr		# S_R < 0 -> F_R
	# blended: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
	movsd	%xmm1, %xmm0
	subsd	216(%rsp), %xmm0	# denom = S_R - S_L
	movsd	216(%rsp), %xmm2	# S_L
	movsd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3		# S_L * S_R
	# mass
	movsd	%xmm1, %xmm4
	mulsd	72(%rsp), %xmm4		# S_R F_L0
	movsd	%xmm2, %xmm5
	mulsd	176(%rsp), %xmm5	# S_L F_R0
	subsd	%xmm5, %xmm4
	movsd	%xmm3, %xmm6
	movsd	112(%rsp), %xmm7
	subsd	8(%rsp), %xmm7		# rho_R - rho_L
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm4
	divsd	%xmm0, %xmm4
	movsd	%xmm4, 264(%rsp)
	# x-momentum
	movsd	%xmm1, %xmm4
	mulsd	80(%rsp), %xmm4
	movsd	%xmm2, %xmm5
	mulsd	184(%rsp), %xmm5
	subsd	%xmm5, %xmm4
	movsd	%xmm3, %xmm6
	movsd	112(%rsp), %xmm7
	mulsd	120(%rsp), %xmm7	# rho_R u_R
	movsd	8(%rsp), %xmm5
	mulsd	16(%rsp), %xmm5		# rho_L u_L
	subsd	%xmm5, %xmm7
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm4
	divsd	%xmm0, %xmm4
	movsd	%xmm4, 272(%rsp)
	# y-momentum
	movsd	%xmm1, %xmm4
	mulsd	88(%rsp), %xmm4
	movsd	%xmm2, %xmm5
	mulsd	192(%rsp), %xmm5
	subsd	%xmm5, %xmm4
	movsd	%xmm3, %xmm6
	movsd	112(%rsp), %xmm7
	mulsd	128(%rsp), %xmm7	# rho_R v_R
	movsd	8(%rsp), %xmm5
	mulsd	24(%rsp), %xmm5		# rho_L v_L
	subsd	%xmm5, %xmm7
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm4
	divsd	%xmm0, %xmm4
	movsd	%xmm4, 280(%rsp)
	# z-momentum
	movsd	%xmm1, %xmm4
	mulsd	96(%rsp), %xmm4
	movsd	%xmm2, %xmm5
	mulsd	200(%rsp), %xmm5
	subsd	%xmm5, %xmm4
	movsd	%xmm3, %xmm6
	movsd	112(%rsp), %xmm7
	mulsd	136(%rsp), %xmm7	# rho_R w_R
	movsd	8(%rsp), %xmm5
	mulsd	32(%rsp), %xmm5		# rho_L w_L
	subsd	%xmm5, %xmm7
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm4
	divsd	%xmm0, %xmm4
	movsd	%xmm4, 288(%rsp)
	# energy
	movsd	%xmm1, %xmm4
	mulsd	104(%rsp), %xmm4
	movsd	%xmm2, %xmm5
	mulsd	208(%rsp), %xmm5
	subsd	%xmm5, %xmm4
	movsd	%xmm3, %xmm6
	movsd	168(%rsp), %xmm7
	subsd	64(%rsp), %xmm7		# E_R - E_L
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm4
	divsd	%xmm0, %xmm4
	movsd	%xmm4, 296(%rsp)
	jmp	.Lselect

.Lhlle_fl:			# F_HLLE = F_L
	movsd	72(%rsp), %xmm0
	movsd	%xmm0, 264(%rsp)
	movsd	80(%rsp), %xmm0
	movsd	%xmm0, 272(%rsp)
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 280(%rsp)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 288(%rsp)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 296(%rsp)
	jmp	.Lselect

.Lhlle_fr:			# F_HLLE = F_R
	movsd	176(%rsp), %xmm0
	movsd	%xmm0, 264(%rsp)
	movsd	184(%rsp), %xmm0
	movsd	%xmm0, 272(%rsp)
	movsd	192(%rsp), %xmm0
	movsd	%xmm0, 280(%rsp)
	movsd	200(%rsp), %xmm0
	movsd	%xmm0, 288(%rsp)
	movsd	208(%rsp), %xmm0
	movsd	%xmm0, 296(%rsp)

# ===========================================================================
# Select: F_HLLE if hybrid != 0 and (shock[f] | shock[f+1]) != 0, else F_HLLC
# ===========================================================================
.Lselect:
	test	%r8, %r8
	jz	.Lusehllc
	mov	(%r15,%rbx,8), %rax	# shock[f]   (flag of cell f-1)
	or	8(%r15,%rbx,8), %rax	# | shock[f+1] (flag of cell f)
	jz	.Lusehllc
	movups	264(%rsp), %xmm0
	movups	%xmm0, (%rbp)
	movups	280(%rsp), %xmm0
	movups	%xmm0, 16(%rbp)
	movsd	296(%rsp), %xmm0
	movsd	%xmm0, 32(%rbp)
	jmp	.Lnext
.Lusehllc:
	movups	304(%rsp), %xmm0
	movups	%xmm0, (%rbp)
	movups	320(%rsp), %xmm0
	movups	%xmm0, 16(%rbp)
	movsd	336(%rsp), %xmm0
	movsd	%xmm0, 32(%rbp)
.Lnext:
	add	$40, %rbp
	inc	%rbx
	cmp	%r12, %rbx
	jle	.Lface

	add	$352, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

# ---- degenerate case: flux = 0 for all five components ----
.Lzeroflux:
	pxor	%xmm0, %xmm0
	movups	%xmm0, (%rbp)
	movups	%xmm0, 16(%rbp)
	movsd	%xmm0, 32(%rbp)
	jmp	.Lnext

	.section .rodata
	.align 8
.Lhalf:
	.double 0.5
