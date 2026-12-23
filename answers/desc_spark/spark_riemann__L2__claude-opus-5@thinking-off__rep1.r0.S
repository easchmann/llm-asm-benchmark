	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

#================================================================
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny,
#                    double *flux)
#
#   rdi = n, rsi = qm, rdx = qp, rcx = shock,
#   r8  = hybrid, xmm0 = tiny, r9 = flux
#
# Face f (0..n):
#   L = qp + 7*f      (right face of cell f-1)
#   R = qm + 7*(f+1)  (left  face of cell f)
#   shock flags: shock[f] (cell f-1), shock[f+1] (cell f)
#   output: flux + 5*f, 5 doubles
#================================================================

# -------- frame offsets (rsp relative; frame is 32-byte aligned) --------
	.set	T_TINY,   0
	.set	T_HYBRID, 8
	.set	T_NF,     16
	.set	T_F,      24

	.set	T_SL,     32
	.set	T_SR,     40
	.set	T_QS,     48
	.set	T_PS,     56

	.set	T_RHOL,   64
	.set	T_UL,     72
	.set	T_VL,     80
	.set	T_WL,     88
	.set	T_PL,     96
	.set	T_EL,     104

	.set	T_RHOR,   112
	.set	T_UR,     120
	.set	T_VR,     128
	.set	T_WR,     136
	.set	T_PR,     144
	.set	T_ER,     152

	.set	T_UL0,    160		# U_L[0..4]
	.set	T_UR0,    200		# U_R[0..4]
	.set	T_FL0,    240		# F_L[0..4]
	.set	T_FR0,    280		# F_R[0..4]
	.set	T_US0,    320		# U*[0..4] of selected side

	.set	T_SIZE,   384

spark_riemann:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$T_SIZE, %rsp
	and	$-32, %rsp

	# ---------------- stash arguments ----------------
	mov	%rsi, %r13			# qm
	mov	%rdx, %r14			# qp
	mov	%rcx, %r15			# shock
	mov	%r9,  %rbx			# flux
	vmovsd	%xmm0, T_TINY(%rsp)		# tiny
	mov	%r8, T_HYBRID(%rsp)		# hybrid
	lea	1(%rdi), %rax			# nfaces = n + 1
	mov	%rax, T_NF(%rsp)
	movq	$0, T_F(%rsp)			# f = 0

#================================================================
# main loop over faces
#================================================================
.Lface_loop:
	mov	T_F(%rsp), %rax
	cmp	T_NF(%rsp), %rax
	jge	.Ldone

	imul	$56, %rax, %rcx
	lea	(%r14,%rcx), %r10		# &L  = qp + 56*f
	lea	56(%r13,%rcx), %r11		# &R  = qm + 56*(f+1)

	lea	(%rax,%rax,4), %rcx		# 5*f
	lea	(%rbx,%rcx,8), %r12		# &flux[5*f]

	#------------------------------------------------------------
	# load primitive states
	#------------------------------------------------------------
	vmovsd	0(%r10),  %xmm0			# rhoL
	vmovsd	8(%r10),  %xmm1			# uL
	vmovsd	16(%r10), %xmm2			# vL
	vmovsd	24(%r10), %xmm3			# wL
	vmovsd	32(%r10), %xmm4			# pL
	vmovsd	40(%r10), %xmm5			# gammaL
	vmovsd	48(%r10), %xmm6			# epsL

	vmovsd	0(%r11),  %xmm7			# rhoR
	vmovsd	8(%r11),  %xmm8			# uR
	vmovsd	16(%r11), %xmm9			# vR
	vmovsd	24(%r11), %xmm10		# wR
	vmovsd	32(%r11), %xmm11		# pR
	vmovsd	40(%r11), %xmm12		# gammaR
	vmovsd	48(%r11), %xmm13		# epsR

	vmovsd	%xmm0,  T_RHOL(%rsp)
	vmovsd	%xmm1,  T_UL(%rsp)
	vmovsd	%xmm2,  T_VL(%rsp)
	vmovsd	%xmm3,  T_WL(%rsp)
	vmovsd	%xmm4,  T_PL(%rsp)
	vmovsd	%xmm7,  T_RHOR(%rsp)
	vmovsd	%xmm8,  T_UR(%rsp)
	vmovsd	%xmm9,  T_VR(%rsp)
	vmovsd	%xmm10, T_WR(%rsp)
	vmovsd	%xmm11, T_PR(%rsp)

	#------------------------------------------------------------
	# Zero-flux test:
	#   if (0 < rho_s < tau) || (0 < p_s < tau) for s in {L,R}
	# Build a mask: (x > 0) && (x < tau) for each of the four
	# quantities; if any holds, emit a zero flux.
	#------------------------------------------------------------
	vmovsd	T_TINY(%rsp), %xmm14		# tau
	vxorpd	%xmm15, %xmm15, %xmm15		# 0.0

	# rhoL
	vcmpltsd %xmm14, %xmm0, %xmm0		# rhoL < tau
	vcmpltsd %xmm1, %xmm15, %xmm1		# dummy? -> recomputed below
	# (xmm1 reloaded afterwards; see restore)
	vmovsd	T_RHOL(%rsp), %xmm1
	vcmpltsd %xmm1, %xmm15, %xmm1		# 0 < rhoL
	vandpd	%xmm1, %xmm0, %xmm0
	vmovmskpd %xmm0, %eax
	test	$1, %eax
	jnz	.Lzero

	# pL
	vmovsd	T_PL(%rsp), %xmm0
	vcmpltsd %xmm14, %xmm0, %xmm0		# pL < tau
	vmovsd	T_PL(%rsp), %xmm1
	vcmpltsd %xmm1, %xmm15, %xmm1		# 0 < pL
	vandpd	%xmm1, %xmm0, %xmm0
	vmovmskpd %xmm0, %eax
	test	$1, %eax
	jnz	.Lzero

	# rhoR
	vmovsd	T_RHOR(%rsp), %xmm0
	vcmpltsd %xmm14, %xmm0, %xmm0
	vmovsd	T_RHOR(%rsp), %xmm1
	vcmpltsd %xmm1, %xmm15, %xmm1
	vandpd	%xmm1, %xmm0, %xmm0
	vmovmskpd %xmm0, %eax
	test	$1, %eax
	jnz	.Lzero

	# pR
	vmovsd	T_PR(%rsp), %xmm0
	vcmpltsd %xmm14, %xmm0, %xmm0
	vmovsd	T_PR(%rsp), %xmm1
	vcmpltsd %xmm1, %xmm15, %xmm1
	vandpd	%xmm1, %xmm0, %xmm0
	vmovmskpd %xmm0, %eax
	test	$1, %eax
	jnz	.Lzero

	#------------------------------------------------------------
	# sound speeds and signal speeds
	#   cL = sqrt(gammaL*pL/rhoL), cR = sqrt(gammaR*pR/rhoR)
	#   SL = min(uL-cL, uR-cR),    SR = max(uL+cL, uR+cR)
	#------------------------------------------------------------
	vmovsd	T_PL(%rsp), %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0		# gammaL*pL
	vdivsd	T_RHOL(%rsp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0		# cL

	vmovsd	T_PR(%rsp), %xmm1
	vmulsd	%xmm12, %xmm1, %xmm1		# gammaR*pR
	vdivsd	T_RHOR(%rsp), %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1		# cR

	vmovsd	T_UL(%rsp), %xmm2
	vmovsd	T_UR(%rsp), %xmm3

	vsubsd	%xmm0, %xmm2, %xmm4		# uL - cL
	vsubsd	%xmm1, %xmm3, %xmm5		# uR - cR
	vminsd	%xmm5, %xmm4, %xmm4		# SL
	vmovsd	%xmm4, T_SL(%rsp)

	vaddsd	%xmm0, %xmm2, %xmm4		# uL + cL
	vaddsd	%xmm1, %xmm3, %xmm5		# uR + cR
	vmaxsd	%xmm5, %xmm4, %xmm4		# SR
	vmovsd	%xmm4, T_SR(%rsp)

	#------------------------------------------------------------
	# total energies
	#   E = 0.5*rho*(u^2+v^2+w^2) + eps
	#------------------------------------------------------------
	vmovsd	T_UL(%rsp), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vmovsd	T_VL(%rsp), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	T_WL(%rsp), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		# |uL|^2
	vmulsd	T_RHOL(%rsp), %xmm0, %xmm0
	vmulsd	.LC_half(%rip), %xmm0, %xmm0
	vaddsd	%xmm6, %xmm0, %xmm0		# + epsL
	vmovsd	%xmm0, T_EL(%rsp)

	vmovsd	T_UR(%rsp), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vmovsd	T_VR(%rsp), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	T_WR(%rsp), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		# |uR|^2
	vmulsd	T_RHOR(%rsp), %xmm0, %xmm0
	vmulsd	.LC_half(%rip), %xmm0, %xmm0
	vaddsd	%xmm13, %xmm0, %xmm0		# + epsR
	vmovsd	%xmm0, T_ER(%rsp)

	#------------------------------------------------------------
	# U_L, F_L
	#------------------------------------------------------------
	vmovsd	T_RHOL(%rsp), %xmm0		# rho
	vmovsd	T_UL(%rsp),   %xmm1		# u
	vmovsd	T_VL(%rsp),   %xmm2		# v
	vmovsd	T_WL(%rsp),   %xmm3		# w
	vmovsd	T_PL(%rsp),   %xmm4		# p
	vmovsd	T_EL(%rsp),   %xmm5		# E
	vmulsd	%xmm1, %xmm0, %xmm6		# m = rho*u

	vmovsd	%xmm0, T_UL0+0(%rsp)		# rho
	vmovsd	%xmm6, T_UL0+8(%rsp)		# rho*u
	vmulsd	%xmm2, %xmm0, %xmm7
	vmovsd	%xmm7, T_UL0+16(%rsp)		# rho*v
	vmulsd	%xmm3, %xmm0, %xmm7
	vmovsd	%xmm7, T_UL0+24(%rsp)		# rho*w
	vmovsd	%xmm5, T_UL0+32(%rsp)		# E

	vmovsd	%xmm6, T_FL0+0(%rsp)		# rho*u
	vmulsd	%xmm1, %xmm6, %xmm7		# rho*u*u
	vaddsd	%xmm4, %xmm7, %xmm7		# + p
	vmovsd	%xmm7, T_FL0+8(%rsp)
	vmulsd	%xmm2, %xmm6, %xmm7		# rho*u*v
	vmovsd	%xmm7, T_FL0+16(%rsp)
	vmulsd	%xmm3, %xmm6, %xmm7		# rho*u*w
	vmovsd	%xmm7, T_FL0+24(%rsp)
	vaddsd	%xmm4, %xmm5, %xmm7		# E + p
	vmulsd	%xmm1, %xmm7, %xmm7		# (E+p)*u
	vmovsd	%xmm7, T_FL0+32(%rsp)

	#------------------------------------------------------------
	# U_R, F_R
	#------------------------------------------------------------
	vmovsd	T_RHOR(%rsp), %xmm0
	vmovsd	T_UR(%rsp),   %xmm1
	vmovsd	T_VR(%rsp),   %xmm2
	vmovsd	T_WR(%rsp),   %xmm3
	vmovsd	T_PR(%rsp),   %xmm4
	vmovsd	T_ER(%rsp),   %xmm5
	vmulsd	%xmm1, %xmm0, %xmm6		# rho*u

	vmovsd	%xmm0, T_UR0+0(%rsp)
	vmovsd	%xmm6, T_UR0+8(%rsp)
	vmulsd	%xmm2, %xmm0, %xmm7
	vmovsd	%xmm7, T_UR0+16(%rsp)
	vmulsd	%xmm3, %xmm0, %xmm7
	vmovsd	%xmm7, T_UR0+24(%rsp)
	vmovsd	%xmm5, T_UR0+32(%rsp)

	vmovsd	%xmm6, T_FR0+0(%rsp)
	vmulsd	%xmm1, %xmm6, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vmovsd	%xmm7, T_FR0+8(%rsp)
	vmulsd	%xmm2, %xmm6, %xmm7
	vmovsd	%xmm7, T_FR0+16(%rsp)
	vmulsd	%xmm3, %xmm6, %xmm7
	vmovsd	%xmm7, T_FR0+24(%rsp)
	vaddsd	%xmm4, %xmm5, %xmm7
	vmulsd	%xmm1, %xmm7, %xmm7
	vmovsd	%xmm7, T_FR0+32(%rsp)

	#------------------------------------------------------------
	# choose HLLE (hybrid && shock) or HLLC
	#------------------------------------------------------------
	cmpq	$0, T_HYBRID(%rsp)
	je	.Lhllc
	mov	T_F(%rsp), %rax
	cmpq	$0, (%r15,%rax,8)		# shock[f]     (cell f-1)
	jne	.Lhlle
	cmpq	$0, 8(%r15,%rax,8)		# shock[f+1]   (cell f)
	jne	.Lhlle

#================================================================
# HLLC
#================================================================
.Lhllc:
	# N_L = SL - uL,  N_R = SR - uR
	vmovsd	T_SL(%rsp), %xmm0		# SL
	vsubsd	T_UL(%rsp), %xmm0, %xmm2	# NL
	vmovsd	T_SR(%rsp), %xmm1		# SR
	vsubsd	T_UR(%rsp), %xmm1, %xmm3	# NR

	vmulsd	T_RHOL(%rsp), %xmm2, %xmm4	# rhoL*NL
	vmulsd	T_RHOR(%rsp), %xmm3, %xmm5	# rhoR*NR

	# qstar numerator = rhoR*uR*NR - rhoL*uL*NL + pL - pR
	vmulsd	T_UR(%rsp), %xmm5, %xmm6	# rhoR*NR*uR
	vmulsd	T_UL(%rsp), %xmm4, %xmm7	# rhoL*NL*uL
	vsubsd	%xmm7, %xmm6, %xmm6
	vaddsd	T_PL(%rsp), %xmm6, %xmm6
	vsubsd	T_PR(%rsp), %xmm6, %xmm6
	# denominator = rhoR*NR - rhoL*NL
	vsubsd	%xmm4, %xmm5, %xmm7
	vdivsd	%xmm7, %xmm6, %xmm6		# qstar
	vmovsd	%xmm6, T_QS(%rsp)

	# pstar = rhoL*NL*(qstar - uL) + pL
	vsubsd	T_UL(%rsp), %xmm6, %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vaddsd	T_PL(%rsp), %xmm7, %xmm7
	vmovsd	%xmm7, T_PS(%rsp)

	# --- SL >= 0 ?  -> F_L
	vxorpd	%xmm15, %xmm15, %xmm15
	vmovsd	T_SL(%rsp), %xmm0
	vcmpnltsd %xmm15, %xmm0, %xmm0
	vmovmskpd %xmm0, %eax
	test	$1, %eax
	jnz	.Lout_FL

	# --- qstar >= 0 ? -> left star state
	vmovsd	T_QS(%rsp), %xmm0
	vcmpnltsd %xmm15, %xmm0, %xmm0
	vmovmskpd %xmm0, %eax
	test	$1, %eax
	jnz	.Lhllc_L

	# --- SR >= 0 ?  -> right star state
	vmovsd	T_SR(%rsp), %xmm0
	vcmpnltsd %xmm15, %xmm0, %xmm0
	vmovmskpd %xmm0, %eax
	test	$1, %eax
	jnz	.Lhllc_R

	jmp	.Lout_FR

#---------------- F_L + SL*(U*_L - U_L) ----------------
.Lhllc_L:
	vmovsd	T_SL(%rsp), %xmm0		# S  = SL
	vmovsd	T_QS(%rsp), %xmm1		# qstar
	vsubsd	T_UL(%rsp), %xmm0, %xmm2	# N  = SL - uL
	vsubsd	%xmm1, %xmm0, %xmm3		# D  = SL - qstar

	vmovsd	T_RHOL(%rsp), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4		# rho*N
	vdivsd	%xmm3, %xmm4, %xmm4		# r = rho*N/D

	vmovsd	%xmm4, T_US0+0(%rsp)		# r
	vmulsd	%xmm1, %xmm4, %xmm5
	vmovsd	%xmm5, T_US0+8(%rsp)		# r*qstar
	vmulsd	T_VL(%rsp), %xmm4, %xmm5
	vmovsd	%xmm5, T_US0+16(%rsp)		# r*v
	vmulsd	T_WL(%rsp), %xmm4, %xmm5
	vmovsd	%xmm5, T_US0+24(%rsp)		# r*w

	# (E*N + pstar*qstar - p*u)/D
	vmovsd	T_EL(%rsp), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5		# E*N
	vmovsd	T_PS(%rsp), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6		# pstar*qstar
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	T_PL(%rsp), %xmm6
	vmulsd	T_UL(%rsp), %xmm6, %xmm6	# p*u
	vsubsd	%xmm6, %xmm5, %xmm5
	vdivsd	%xmm3, %xmm5, %xmm5
	vmovsd	%xmm5, T_US0+32(%rsp)

	# flux = F_L + SL*(U* - U_L)
	vmovsd	T_SL(%rsp), %xmm0
	xor	%rcx, %rcx
.Lhllcl_loop:
	vmovsd	T_US0(%rsp,%rcx,8), %xmm1
	vsubsd	T_UL0(%rsp,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	T_FL0(%rsp,%rcx,8), %xmm1
	vmovsd	%xmm1, (%r12,%rcx,8)
	inc	%rcx
	cmp	$5, %rcx
	jl	.Lhllcl_loop
	jmp	.Lnext

#---------------- F_R + SR*(U*_R - U_R) ----------------
.Lhllc_R:
	vmovsd	T_SR(%rsp), %xmm0		# S = SR
	vmovsd	T_QS(%rsp), %xmm1		# qstar
	vsubsd	T_UR(%rsp), %xmm0, %xmm2	# N = SR - uR
	vsubsd	%xmm1, %xmm0, %xmm3		# D = SR - qstar

	vmovsd	T_RHOR(%rsp), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vdivsd	%xmm3, %xmm4, %xmm4		# r = rho*N/D

	vmovsd	%xmm4, T_US0+0(%rsp)
	vmulsd	%xmm1, %xmm4, %xmm5
	vmovsd	%xmm5, T_US0+8(%rsp)
	vmulsd	T_VR(%rsp), %xmm4, %xmm5
	vmovsd	%xmm5, T_US0+16(%rsp)
	vmulsd	T_WR(%rsp), %xmm4, %xmm5
	vmovsd	%xmm5, T_US0+24(%rsp)

	vmovsd	T_ER(%rsp), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5		# E*N
	vmovsd	T_PS(%rsp), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6		# pstar*qstar
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	T_PR(%rsp), %xmm6
	vmulsd	T_UR(%rsp), %xmm6, %xmm6	# p*u
	vsubsd	%xmm6, %xmm5, %xmm5
	vdivsd	%xmm3, %xmm5, %xmm5
	vmovsd	%xmm5, T_US0+32(%rsp)

	vmovsd	T_SR(%rsp), %xmm0
	xor	%rcx, %rcx
.Lhllcr_loop:
	vmovsd	T_US0(%rsp,%rcx,8), %xmm1
	vsubsd	T_UR0(%rsp,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	T_FR0(%rsp,%rcx,8), %xmm1
	vmovsd	%xmm1, (%r12,%rcx,8)
	inc	%rcx
	cmp	$5, %rcx
	jl	.Lhllcr_loop
	jmp	.Lnext

#================================================================
# HLLE
#================================================================
.Lhlle:
	vxorpd	%xmm15, %xmm15, %xmm15

	# SL > 0 -> F_L
	vmovsd	T_SL(%rsp), %xmm0
	vcmpltsd %xmm0, %xmm15, %xmm0		# 0 < SL
	vmovmskpd %xmm0, %eax
	test	$1, %eax
	jnz	.Lout_FL

	# SR < 0 -> F_R
	vmovsd	T_SR(%rsp), %xmm0
	vcmpltsd %xmm15, %xmm0, %xmm0		# SR < 0
	vmovmskpd %xmm0, %eax
	test	$1, %eax
	jnz	.Lout_FR

	# (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
	vmovsd	T_SL(%rsp), %xmm2		# SL
	vmovsd	T_SR(%rsp), %xmm3		# SR
	vmulsd	%xmm2, %xmm3, %xmm4		# SR*SL
	vsubsd	%xmm2, %xmm3, %xmm5		# SR - SL

	xor	%rcx, %rcx
.Lhlle_loop:
	vmovsd	T_FL0(%rsp,%rcx,8), %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0		# SR*FL
	vmovsd	T_FR0(%rsp,%rcx,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1		# SL*FR
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	T_UR0(%rsp,%rcx,8), %xmm1
	vsubsd	T_UL0(%rsp,%rcx,8), %xmm1	# UR - UL
	vmulsd	%xmm4, %xmm1, %xmm1		# SR*SL*(UR-UL)
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rcx,8)
	inc	%rcx
	cmp	$5, %rcx
	jl	.Lhlle_loop
	jmp	.Lnext

#================================================================
# emitters
#================================================================
.Lout_FL:
	vmovsd	T_FL0+0(%rsp),  %xmm0
	vmovsd	%xmm0, 0(%r12)
	vmovsd	T_FL0+8(%rsp),  %xmm0
	vmovsd	%xmm0, 8(%r12)
	vmovsd	T_FL0+16(%rsp), %xmm0
	vmovsd	%xmm0, 16(%r12)
	vmovsd	T_FL0+24(%rsp), %xmm0
	vmovsd	%xmm0, 24(%r12)
	vmovsd	T_FL0+32(%rsp), %xmm0
	vmovsd	%xmm0, 32(%r12)
	jmp	.Lnext

.Lout_FR:
	vmovsd	T_FR0+0(%rsp),  %xmm0
	vmovsd	%xmm0, 0(%r12)
	vmovsd	T_FR0+8(%rsp),  %xmm0
	vmovsd	%xmm0, 8(%r12)
	vmovsd	T_FR0+16(%rsp), %xmm0
	vmovsd	%xmm0, 16(%r12)
	vmovsd	T_FR0+24(%rsp), %xmm0
	vmovsd	%xmm0, 24(%r12)
	vmovsd	T_FR0+32(%rsp), %xmm0
	vmovsd	%xmm0, 32(%r12)
	jmp	.Lnext

.Lzero:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r12)
	vmovsd	%xmm0, 8(%r12)
	vmovsd	%xmm0, 16(%r12)
	vmovsd	%xmm0, 24(%r12)
	vmovsd	%xmm0, 32(%r12)

.Lnext:
	incq	T_F(%rsp)
	jmp	.Lface_loop

.Ldone:
	vzeroupper
	lea	-40(%rbp), %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	spark_riemann, .-spark_riemann

	.section	.rodata
	.align	8
.LC_half:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
