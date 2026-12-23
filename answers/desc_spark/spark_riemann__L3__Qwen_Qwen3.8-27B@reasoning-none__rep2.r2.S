	.text
	.globl spark_riemann
	.type spark_riemann, @function
	.section .rodata
.Lhalf:
	.double 0.5
.Lzero:
	.double 0.0
.Lone:
	.double 1.0
.Lnegone:
	.double -1.0
.Lsignmask:
	.long 0
	.long 0x80000000
	.text

spark_riemann:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10
	movq    %rsp, %rbp
	subq    $256, %rsp

	# Args (System V):
	#   %rdi = n
	#   %rsi = qm
	#   %rdx = qp
	#   %rcx = shock
	#   %r8  = hybrid
	#   %xmm0 = tiny (double)
	#   [original_rsp+8] = flux
	# After prologue, [rsp+40] = original_rsp, so flux is at [rsp+48]
	# Wait, let me trace the stack:
	# On entry: rsp -> return_addr, [rsp+8] -> flux
	# push rbp: rsp -> rbp_saved, [rsp+8] -> return_addr, [rsp+16] -> flux
	# push rbx, r12, r13, r14, r15, r11, r10: 7 more pushes
	# rsp now: [rsp+0]..[rsp+55] are 7 saved regs
	# [rsp+56] = original rbp
	# [rsp+64] = return_addr
	# [rsp+72] = flux
	# After subq $256, rsp points to new stack frame
	# So flux is at [rsp + 256 + 72] = [rsp+328]? No.
	# Let me just save flux to a register at the very beginning.
	
	# Actually, simpler: save flux pointer before we clobber anything
	# On entry, flux is at [rsp+8] (since rsp points to return address)
	movq    8(%rsp), %r15       # flux = [orig_rsp+8]
	movq    %rdi, %r10          # n
	movq    %rsi, %r12          # qm
	movq    %rdx, %r13          # qp
	movq    %rcx, %r14          # shock
	movq    %r8, %rbx           # hybrid
	movsd   %xmm0, 8(%rsp)     # save tiny on stack at [rsp+8] (within our frame)
	# Wait, I just pushed 8 registers, so [rsp] through [rsp+63] are used.
	# Let me put tiny at [rsp+16] to be safe, or just use a different offset.
	# Actually, I'll store tiny at 240(%rsp) in the local area.
	movsd   %xmm0, 240(%rsp)   # tiny

	# Loop: f = 0 to n-1? No, f from 0 to n inclusive (n+1 faces)
	movq    $0, %rax            # f = 0

.Lface_loop:
	# f in %rax
	# Left state: right-face of cell f-1 -> qp[7*f .. 7*f+6]
	# Right state: left-face of cell f -> qm[7*(f+1) .. 7*(f+1)+6] = qm[7*f+7 .. 7*f+13]
	
	movq    %rax, %rdi
	imulq   $7, %rdi            # 7*f
	lea     (%r13,%rdi), %rsi   # left_ptr = qp + 7*f
	lea     7(%r12,%rdi), %rdi  # right_ptr = qm + 7*f + 7

	# Load left state into xmm0-xmm6
	movsd   (%rsi), %xmm0       # rhoL
	movsd   8(%rsi), %xmm1      # uL
	movsd   16(%rsi), %xmm2     # vL
	movsd   24(%rsi), %xmm3     # wL
	movsd   32(%rsi), %xmm4     # pL
	movsd   40(%rsi), %xmm5     # gammaL
	movsd   48(%rsi), %xmm6     # ieL

	# Load right state into xmm7-xmm13
	movsd   (%rdi), %xmm7       # rhoR
	movsd   8(%rdi), %xmm8      # uR
	movsd   16(%rdi), %xmm9     # vR
	movsd   24(%rdi), %xmm10    # wR
	movsd   32(%rdi), %xmm11    # pR
	movsd   40(%rdi), %xmm12    # gammaR
	movsd   48(%rdi), %xmm13    # ieR

	# Load tiny
	movsd   240(%rsp), %xmm14

	# Check if any of rhoL, rhoR, pL, pR is in (0, tiny)
	# We need to check: 0 < x < tiny
	# Using comparison approach without testpd (which doesn't exist)
	
	# Helper: check if x is in (0, tiny)
	# We'll use ucomisd and branch on sign/zero
	
	# Check rhoL
	movsd   %xmm0, %xmm15
	ucomisd %xmm14, %xmm15
	jp      .Lcheck_rhoR        # unordered
	movsd   %xmm0, %xmm15
	andpd   .Lsignmask, %xmm15
	# If x < 0, skip (not in (0,tiny))
	# If x == 0, skip
	# If 0 < x < tiny, trigger
	# From ucomisd: if CF=1, x < tiny. If ZF=1, x == tiny.
	# We need x > 0 AND x < tiny
	# Let's do it differently:
	# First check x > 0
	movsd   %xmm0, %xmm15
	# Check sign bit
	movd    $0x80000000, %xmm15  # sign mask for double
	# Actually, let me use a simpler approach:
	# Compare x with 0
	movsd   .Lzero, %xmm15
	ucomisd %xmm15, %xmm0       # compare rhoL with 0
	jp      .Lcheck_rhoR        # NaN
	jb      .Lcheck_rhoR        # rhoL < 0 (shouldn't happen, but skip)
	jz      .Lcheck_rhoR        # rhoL == 0 (skip, not in open interval)
	# Now rhoL > 0, check if rhoL < tiny
	movsd   %xmm0, %xmm15
	ucomisd %xmm14, %xmm15      # compare rhoL with tiny
	jp      .Lcheck_rhoR        # NaN
	jae     .Lcheck_rhoR        # rhoL >= tiny, ok
	# rhoL > 0 and rhoL < tiny -> zero flux
	jmp     .Lset_flux_zero

.Lcheck_rhoR:
	movsd   %xmm7, %xmm15
	ucomisd .Lzero, %xmm7       # compare rhoR with 0
	jp      .Lcheck_pL
	jb      .Lcheck_pL
	jz      .Lcheck_pL
	movsd   %xmm7, %xmm15
	ucomisd %xmm14, %xmm15      # compare rhoR with tiny
	jp      .Lcheck_pL
	jae     .Lcheck_pL
	jmp     .Lset_flux_zero

.Lcheck_pL:
	ucomisd .Lzero, %xmm4
	jp      .Lcheck_pR
	jb      .Lcheck_pR
	jz      .Lcheck_pR
	movsd   %xmm4, %xmm15
	ucomisd %xmm14, %xmm15
	jp      .Lcheck_pR
	jae     .Lcheck_pR
	jmp     .Lset_flux_zero

.Lcheck_pR:
	ucomisd .Lzero, %xmm11
	jp      .Ldo_solve
	jb      .Ldo_solve
	jz      .Ldo_solve
	movsd   %xmm11, %xmm15
	ucomisd %xmm14, %xmm15
	jp      .Ldo_solve
	jae     .Ldo_solve
	jmp     .Lset_flux_zero

.Lset_flux_zero:
	movq    %rax, %rdi
	imulq   $5, %rdi
	lea     (%r15,%rdi), %rsi
	movsd   .Lzero, %xmm14
	movsd   %xmm14, (%rsi)
	movsd   %xmm14, 8(%rsi)
	movsd   %xmm14, 16(%rsi)
	movsd   %xmm14, 24(%rsi)
	movsd   %xmm14, 32(%rsi)
	jmp     .Lnext_face

.Ldo_solve:
	# Compute sound speeds
	# cL = sqrt(gammaL * pL / rhoL)
	movsd   %xmm5, %xmm14       # gammaL
	mulsd   %xmm4, %xmm14       # * pL
	divsd   %xmm0, %xmm14       # / rhoL
	sqrtsd  %xmm14, %xmm14      # cL
	movsd   %xmm14, 0(%rsp)     # store cL

	# cR = sqrt(gammaR * pR / rhoR)
	movsd   %xmm12, %xmm14      # gammaR
	mulsd   %xmm11, %xmm14      # * pR
	divsd   %xmm7, %xmm14       # / rhoR
	sqrtsd  %xmm14, %xmm14      # cR
	movsd   %xmm14, 8(%rsp)     # store cR

	# Compute total energy EL and ER
	# EL = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + ieL
	movsd   %xmm1, %xmm14       # uL
	mulsd   %xmm14, %xmm14      # uL^2
	movsd   %xmm2, %xmm15       # vL
	mulsd   %xmm15, %xmm15      # vL^2
	addsd   %xmm15, %xmm14      # uL^2 + vL^2
	movsd   %xmm3, %xmm15       # wL
	mulsd   %xmm15, %xmm15      # wL^2
	addsd   %xmm15, %xmm14      # uL^2 + vL^2 + wL^2
	mulsd   %xmm0, %xmm14       # * rhoL
	mulsd   .Lhalf, %xmm14      # * 0.5
	addsd   %xmm6, %xmm14       # + ieL
	movsd   %xmm14, 16(%rsp)    # EL

	# ER = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + ieR
	movsd   %xmm8, %xmm14
	mulsd   %xmm14, %xmm14
	movsd   %xmm9, %xmm15
	mulsd   %xmm15, %xmm15
	addsd   %xmm15, %xmm14
	movsd   %xmm10, %xmm15
	mulsd   %xmm15, %xmm15
	addsd   %xmm15, %xmm14
	mulsd   %xmm7, %xmm14
	mulsd   .Lhalf, %xmm14
	addsd   %xmm13, %xmm14
	movsd   %xmm14, 24(%rsp)    # ER

	# Wave speeds
	# SL = min(uL - cL, uR - cR)
	movsd   0(%rsp), %xmm14     # cL
	movsd   %xmm1, %xmm15       # uL
	subsd   %xmm14, %xmm15      # uL - cL
	movsd   %xmm15, 32(%rsp)

	movsd   8(%rsp), %xmm14     # cR
	movsd   %xmm8, %xmm15       # uR
	subsd   %xmm14, %xmm15      # uR - cR
	movsd   %xmm15, 40(%rsp)

	movsd   32(%rsp), %xmm14
	movsd   40(%rsp), %xmm15
	minsd   %xmm15, %xmm14
	movsd   %xmm14, 48(%rsp)    # SL

	# SR = max(uL + cL, uR + cR)
	movsd   0(%rsp), %xmm14     # cL
	movsd   %xmm1, %xmm15       # uL
	addsd   %xmm14, %xmm15      # uL + cL
	movsd   %xmm15, 56(%rsp)

	movsd   8(%rsp), %xmm14     # cR
	movsd   %xmm8, %xmm15       # uR
	addsd   %xmm14, %xmm15      # uR + cR
	movsd   %xmm15, 64(%rsp)

	movsd   56(%rsp), %xmm14
	movsd   64(%rsp), %xmm15
	maxsd   %xmm15, %xmm14
	movsd   %xmm14, 72(%rsp)    # SR

	# Conserved vectors
	# C_L = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
	movsd   %xmm0, 80(%rsp)     # C_L[0]
	movsd   %xmm0, %xmm14
	mulsd   %xmm1, %xmm14
	movsd   %xmm14, 88(%rsp)    # C_L[1]
	movsd   %xmm0, %xmm14
	mulsd   %xmm2, %xmm14
	movsd   %xmm14, 96(%rsp)    # C_L[2]
	movsd   %xmm0, %xmm14
	mulsd   %xmm3, %xmm14
	movsd   %xmm14, 104(%rsp)   # C_L[3]
	movsd   16(%rsp), %xmm14
	movsd   %xmm14, 112(%rsp)   # C_L[4]

	# C_R = (rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER)
	movsd   %xmm7, 120(%rsp)    # C_R[0]
	movsd   %xmm7, %xmm14
	mulsd   %xmm8, %xmm14
	movsd   %xmm14, 128(%rsp)   # C_R[1]
	movsd   %xmm7, %xmm14
	mulsd   %xmm9, %xmm14
	movsd   %xmm14, 136(%rsp)   # C_R[2]
	movsd   %xmm7, %xmm14
	mulsd   %xmm10, %xmm14
	movsd   %xmm14, 144(%rsp)   # C_R[3]
	movsd   24(%rsp), %xmm14
	movsd   %xmm14, 152(%rsp)   # C_R[4]

	# Physical flux left
	# F_L = (rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
	movsd   88(%rsp), %xmm14
	movsd   %xmm14, 160(%rsp)   # F_L[0]
	movsd   88(%rsp), %xmm14
	mulsd   %xmm1, %xmm14       # rhoL*uL*uL
	addsd   %xmm4, %xmm14       # + pL
	movsd   %xmm14, 168(%rsp)   # F_L[1]
	movsd   88(%rsp), %xmm14
	mulsd   %xmm2, %xmm14
	movsd   %xmm14, 176(%rsp)   # F_L[2]
	movsd   88(%rsp), %xmm14
	mulsd   %xmm3, %xmm14
	movsd   %xmm14, 184(%rsp)   # F_L[3]
	movsd   16(%rsp), %xmm14    # EL
	addsd   %xmm4, %xmm14       # + pL
	mulsd   %xmm1, %xmm14       # * uL
	movsd   %xmm14, 192(%rsp)   # F_L[4]

	# Physical flux right
	# F_R = (rhoR*uR, rhoR*uR^2+pR, rhoR*uR*vR, rhoR*uR*wR, (ER+pR)*uR)
	movsd   128(%rsp), %xmm14
	movsd   %xmm14, 200(%rsp)   # F_R[0]
	movsd   128(%rsp), %xmm14
	mulsd   %xmm8, %xmm14
	addsd   %xmm11, %xmm14
	movsd   %xmm14, 208(%rsp)   # F_R[1]
	movsd   128(%rsp), %xmm14
	mulsd   %xmm9, %xmm14
	movsd   %xmm14, 216(%rsp)   # F_R[2]
	movsd   128(%rsp), %xmm14
	mulsd   %xmm10, %xmm14
	movsd   %xmm14, 224(%rsp)   # F_R[3]
	movsd   24(%rsp), %xmm14    # ER
	addsd   %xmm11, %xmm14      # + pR
	mulsd   %xmm8, %xmm14       # * uR
	movsd   %xmm14, 232(%rsp)   # F_R[4]

	# Decide HLLE or HLLC
	testq   %rbx, %rbx
	jz      .Ldo_hllc

	# Check shock flags: shock[f] and shock[f+1]
	movq    %rax, %rdi
	movq    (%r14,%rdi,8), %rdi   # shock[f]
	testq   %rdi, %rdi
	jnz     .Ldo_hlle
	addq    $1, %rdi
	movq    (%r14,%rdi,8), %rdi   # shock[f+1]
	testq   %rdi, %rdi
	jnz     .Ldo_hlle
	jmp     .Ldo_hllc

.Ldo_hlle:
	# HLLE
	# Check SL sign
	movsd   48(%rsp), %xmm14      # SL
	ucomisd .Lzero, %xmm14
	jp      .Lhlle_middle         # NaN (unlikely)
	jb      .Lhlle_middle         # SL < 0
	ja      .Lhlle_left           # SL > 0
	# SL == 0, check SR
	movsd   72(%rsp), %xmm14      # SR
	ucomisd .Lzero, %xmm14
	jp      .Lhlle_middle
	jb      .Lhlle_middle
	ja      .Lhlle_left
	# SR == 0 too, use middle formula (but SR-SL=0, undefined; fallback to middle anyway)
	jmp     .Lhlle_middle

.Lhlle_left:
	# flux = F_L
	movq    %rax, %rdi
	imulq   $5, %rdi
	lea     (%r15,%rdi), %rsi
	movsd   160(%rsp), %xmm14
	movsd   %xmm14, (%rsi)
	movsd   168(%rsp), %xmm14
	movsd   %xmm14, 8(%rsi)
	movsd   176(%rsp), %xmm14
	movsd   %xmm14, 16(%rsi)
	movsd   184(%rsp), %xmm14
	movsd   %xmm14, 24(%rsi)
	movsd   192(%rsp), %xmm14
	movsd   %xmm14, 32(%rsi)
	jmp     .Lnext_face

.Lhlle_middle:
	# flux[v] = (SR*F_L[v] - SL*F_R[v] + SR*SL*(C_R[v]-C_L[v])) / (SR-SL)
	movq    %rax, %rdi
	imulq   $5, %rdi
	lea     (%r15,%rdi), %rsi

	# Compute SR - SL and SR * SL
	movsd   72(%rsp), %xmm14      # SR
	movsd   48(%rsp), %xmm15      # SL
	subsd   %xmm15, %xmm14
	movsd   %xmm14, 248(%rsp)     # SR - SL
	movsd   72(%rsp), %xmm14
	mulsd   48(%rsp), %xmm14
	movsd   %xmm14, 256(%rsp)     # SR * SL

	# v=0
	movsd   72(%rsp), %xmm14
	mulsd   160(%rsp), %xmm14     # SR * F_L[0]
	movsd   48(%rsp), %xmm15
	mulsd   200(%rsp), %xmm15     # SL * F_R[0]
	subsd   %xmm15, %xmm14
	movsd   120(%rsp), %xmm15
	movsd   80(%rsp), %xmm13
	subsd   %xmm13, %xmm15        # C_R[0] - C_L[0]
	mulsd   256(%rsp), %xmm15     # * SR*SL
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, (%rsi)

	# v=1
	movsd   72(%rsp), %xmm14
	mulsd   168(%rsp), %xmm14
	movsd   48(%rsp), %xmm15
	mulsd   208(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   128(%rsp), %xmm15
	movsd   88(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   256(%rsp), %xmm15
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, 8(%rsi)

	# v=2
	movsd   72(%rsp), %xmm14
	mulsd   176(%rsp), %xmm14
	movsd   48(%rsp), %xmm15
	mulsd   216(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   136(%rsp), %xmm15
	movsd   96(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   256(%rsp), %xmm15
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, 16(%rsi)

	# v=3
	movsd   72(%rsp), %xmm14
	mulsd   184(%rsp), %xmm14
	movsd   48(%rsp), %xmm15
	mulsd   224(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   144(%rsp), %xmm15
	movsd   104(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   256(%rsp), %xmm15
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, 24(%rsi)

	# v=4
	movsd   72(%rsp), %xmm14
	mulsd   192(%rsp), %xmm14
	movsd   48(%rsp), %xmm15
	mulsd   232(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   152(%rsp), %xmm15
	movsd   112(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   256(%rsp), %xmm15
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, 32(%rsi)
	jmp     .Lnext_face

.Lhlle_right:
	movq    %rax, %rdi
	imulq   $5, %rdi
	lea     (%r15,%rdi), %rsi
	movsd   200(%rsp), %xmm14
	movsd   %xmm14, (%rsi)
	movsd   208(%rsp), %xmm14
	movsd   %xmm14, 8(%rsi)
	movsd   216(%rsp), %xmm14
	movsd   %xmm14, 16(%rsi)
	movsd   224(%rsp), %xmm14
	movsd   %xmm14, 24(%rsi)
	movsd   232(%rsp), %xmm14
	movsd   %xmm14, 32(%rsi)
	jmp     .Lnext_face

.Ldo_hllc:
	# HLLC
	# Check SL >= 0
	movsd   48(%rsp), %xmm14      # SL
	ucomisd .Lzero, %xmm14
	jp      .Lhllc_SLneg          # NaN
	jb      .Lhllc_SLneg          # SL < 0
	ja      .Lhllc_SLpos          # SL > 0
	# SL == 0, treat as SL >= 0
	jmp     .Lhllc_SLpos

.Lhllc_SLpos:
	# flux = F_L
	movq    %rax, %rdi
	imulq   $5, %rdi
	lea     (%r15,%rdi), %rsi
	movsd   160(%rsp), %xmm14
	movsd   %xmm14, (%rsi)
	movsd   168(%rsp), %xmm14
	movsd   %xmm14, 8(%rsi)
	movsd   176(%rsp), %xmm14
	movsd   %xmm14, 16(%rsi)
	movsd   184(%rsp), %xmm14
	movsd   %xmm14, 24(%rsi)
	movsd   192(%rsp), %xmm14
	movsd   %xmm14, 32(%rsi)
	jmp     .Lnext_face

.Lhllc_SLneg:
	# Compute qs and ps
	# qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
	# ps = rhoL*(SL-uL)*(qs-uL) + pL
	
	# SR - uR
	movsd   72(%rsp), %xmm14      # SR
	movsd   %xmm8, %xmm15         # uR
	subsd   %xmm15, %xmm14
	movsd   %xmm14, 264(%rsp)

	# SL - uL
	movsd   48(%rsp), %xmm14      # SL
	movsd   %xmm1, %xmm15         # uL
	subsd   %xmm15, %xmm14
	movsd   %xmm14, 272(%rsp)

	# numerator = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
	movsd   128(%rsp), %xmm14     # rhoR*uR
	mulsd   264(%rsp), %xmm14
	movsd   88(%rsp), %xmm15      # rhoL*uL
	mulsd   272(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	addsd   %xmm4, %xmm14         # + pL
	subsd   %xmm11, %xmm14        # - pR
	movsd   %xmm14, 280(%rsp)

	# denominator = rhoR*(SR-uR) - rhoL*(SL-uL)
	movsd   %xmm7, %xmm14         # rhoR
	mulsd   264(%rsp), %xmm14
	movsd   %xmm0, %xmm15         # rhoL
	mulsd   272(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   %xmm14, 288(%rsp)

	# qs
	movsd   280(%rsp), %xmm14
	divsd   288(%rsp), %xmm14
	movsd   %xmm14, 296(%rsp)

	# ps = rhoL*(SL-uL)*(qs-uL) + pL
	movsd   296(%rsp), %xmm14     # qs
	movsd   %xmm1, %xmm15         # uL
	subsd   %xmm15, %xmm14        # qs - uL
	movsd   %xmm0, %xmm15         # rhoL
	mulsd   272(%rsp), %xmm15     # * (SL-uL)
	mulsd   %xmm14, %xmm15        # * (qs-uL)
	addsd   %xmm4, %xmm15         # + pL
	movsd   %xmm15, 304(%rsp)

	# Determine side
	# If qs >= 0: left side, S = SL
	# Else if SR >= 0: right side, S = SR
	# Else: right physical flux

	movsd   296(%rsp), %xmm14     # qs
	ucomisd .Lzero, %xmm14
	jp      .Lhllc_qs_neg         # NaN
	jb      .Lhllc_qs_neg         # qs < 0
	ja      .Lhllc_side_left      # qs > 0
	# qs == 0, left side
	jmp     .Lhllc_side_left

.Lhllc_qs_neg:
	# qs < 0, check SR
	movsd   72(%rsp), %xmm14      # SR
	ucomisd .Lzero, %xmm14
	jp      .Lhllc_right_phys     # NaN
	jb      .Lhllc_right_phys     # SR < 0 -> right physical
	ja      .Lhllc_side_right     # SR > 0 -> right side
	# SR == 0, right side (but S=SR=0, edge case)
	jmp     .Lhllc_side_right

.Lhllc_right_phys:
	# flux = F_R
	movq    %rax, %rdi
	imulq   $5, %rdi
	lea     (%r15,%rdi), %rsi
	movsd   200(%rsp), %xmm14
	movsd   %xmm14, (%rsi)
	movsd   208(%rsp), %xmm14
	movsd   %xmm14, 8(%rsi)
	movsd   216(%rsp), %xmm14
	movsd   %xmm14, 16(%rsi)
	movsd   224(%rsp), %xmm14
	movsd   %xmm14, 24(%rsi)
	movsd   232(%rsp), %xmm14
	movsd   %xmm14, 32(%rsi)
	jmp     .Lnext_face

.Lhllc_side_left:
	# Left side, S = SL
	movsd   48(%rsp), 312(%rsp)   # S = SL
	jmp     .Lhllc_compute

.Lhllc_side_right:
	# Right side, S = SR
	movsd   72(%rsp), 312(%rsp)   # S = SR
	# We need to handle right side separately
	movsd   72(%rsp), %xmm14      # S
	movsd   %xmm8, %xmm15         # uR
	subsd   %xmm15, %xmm14        # S - uR
	movsd   %xmm14, 320(%rsp)     # S - u
	movsd   72(%rsp), %xmm14
	movsd   296(%rsp), %xmm15     # qs
	subsd   %xmm15, %xmm14
	movsd   %xmm14, 328(%rsp)     # S - qs
	movsd   320(%rsp), %xmm14
	divsd   328(%rsp), %xmm14
	movsd   %xmm14, 336(%rsp)     # r

	# Star state (right side)
	movsd   %xmm7, %xmm15         # rhoR
	mulsd   336(%rsp), %xmm15
	movsd   %xmm15, 344(%rsp)     # rho*
	movsd   344(%rsp), %xmm14
	mulsd   296(%rsp), %xmm14     # * qs
	movsd   %xmm14, 352(%rsp)     # rho*qs
	movsd   %xmm9, %xmm14         # vR
	mulsd   344(%rsp), %xmm14
	movsd   %xmm14, 360(%rsp)     # rho*v*
	movsd   %xmm10, %xmm14        # wR
	mulsd   344(%rsp), %xmm14
	movsd   %xmm14, 368(%rsp)     # rho*w*

	# E* = ER*r + (ps*qs - pR*uR)/(S-qs)
	movsd   24(%rsp), %xmm14      # ER
	mulsd   336(%rsp), %xmm14     # * r
	movsd   304(%rsp), %xmm15     # ps
	mulsd   296(%rsp), %xmm15     # * qs
	movsd   %xmm11, %xmm13        # pR
	mulsd   %xmm8, %xmm13         # * uR
	subsd   %xmm13, %xmm15        # ps*qs - pR*uR
	movsd   328(%rsp), %xmm13     # S - qs
	divsd   %xmm13, %xmm15
	addsd   %xmm15, %xmm14
	movsd   %xmm14, 376(%rsp)     # E*

	# flux = F_R + S * (Star - C_R)
	movq    %rax, %rdi
	imulq   $5, %rdi
	lea     (%r15,%rdi), %rsi
	movsd   312(%rsp), %xmm14     # S

	# v=0
	movsd   344(%rsp), %xmm15
	movsd   120(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   200(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, (%rsi)

	# v=1
	movsd   352(%rsp), %xmm15
	movsd   128(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   208(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 8(%rsi)

	# v=2
	movsd   360(%rsp), %xmm15
	movsd   136(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   216(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 16(%rsi)

	# v=3
	movsd   368(%rsp), %xmm15
	movsd   144(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   224(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 24(%rsi)

	# v=4
	movsd   376(%rsp), %xmm15
	movsd   152(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   232(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 32(%rsi)
	jmp     .Lnext_face

.Lhllc_compute:
	# Left side, S = SL (at 312(%rsp))
	movsd   312(%rsp), %xmm14     # S
	movsd   %xmm1, %xmm15         # uL
	subsd   %xmm15, %xmm14        # S - uL
	movsd   %xmm14, 320(%rsp)     # S - u
	movsd   312(%rsp), %xmm14
	movsd   296(%rsp), %xmm15     # qs
	subsd   %xmm15, %xmm14
	movsd   %xmm14, 328(%rsp)     # S - qs
	movsd   320(%rsp), %xmm14
	divsd   328(%rsp), %xmm14
	movsd   %xmm14, 336(%rsp)     # r

	# Star state (left side)
	movsd   %xmm0, %xmm15         # rhoL
	mulsd   336(%rsp), %xmm15
	movsd   %xmm15, 344(%rsp)     # rho*
	movsd   344(%rsp), %xmm14
	mulsd   296(%rsp), %xmm14     # * qs
	movsd   %xmm14, 352(%rsp)     # rho*qs
	movsd   %xmm2, %xmm14         # vL
	mulsd   344(%rsp), %xmm14
	movsd   %xmm14, 360(%rsp)     # rho*v*
	movsd   %xmm3, %xmm14         # wL
	mulsd   344(%rsp), %xmm14
	movsd   %xmm14, 368(%rsp)     # rho*w*

	# E* = EL*r + (ps*qs - pL*uL)/(S-qs)
	movsd   16(%rsp), %xmm14      # EL
	mulsd   336(%rsp), %xmm14     # * r
	movsd   304(%rsp), %xmm15     # ps
	mulsd   296(%rsp), %xmm15     # * qs
	movsd   %xmm4, %xmm13         # pL
	mulsd   %xmm1, %xmm13         # * uL
	subsd   %xmm13, %xmm15        # ps*qs - pL*uL
	movsd   328(%rsp), %xmm13     # S - qs
	divsd   %xmm13, %xmm15
	addsd   %xmm15, %xmm14
	movsd   %xmm14, 376(%rsp)     # E*

	# flux = F_L + S * (Star - C_L)
	movq    %rax, %rdi
	imulq   $5, %rdi
	lea     (%r15,%rdi), %rsi
	movsd   312(%rsp), %xmm14     # S

	# v=0
	movsd   344(%rsp), %xmm15
	movsd   80(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   160(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, (%rsi)

	# v=1
	movsd   352(%rsp), %xmm15
	movsd   88(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   168(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 8(%rsi)

	# v=2
	movsd   360(%rsp), %xmm15
	movsd   96(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   176(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 16(%rsi)

	# v=3
	movsd   368(%rsp), %xmm15
	movsd   104(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   184(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 24(%rsi)

	# v=4
	movsd   376(%rsp), %xmm15
	movsd   112(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   192(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 32(%rsi)
	jmp     .Lnext_face

.Lnext_face:
	addq    $1, %rax
	cmpq    %r10, %rax
	jle     .Lface_loop

	# Epilogue
	addq    $256, %rsp
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size spark_riemann, .-spark_riemann
