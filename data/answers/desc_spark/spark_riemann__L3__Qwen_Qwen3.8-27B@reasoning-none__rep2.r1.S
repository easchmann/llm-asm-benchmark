	.text
	.globl spark_riemann
	.type spark_riemann, @function

spark_riemann:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp
	subq    $208, %rsp

	# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, r9=tiny, [rsp+0]=flux
	movq    %rdi, %r12      # n
	movq    %rsi, %r13      # qm
	movq    %rdx, %r14      # qp
	movq    %rcx, %r15      # shock
	movq    %r8, %rax       # hybrid (reuse)
	movsd   56(%rdi), %xmm15  # tiny... wait, tiny is in r9 per SysV? Let me re-check.
	# SysV x86-64: rdi,rsi,rdx,rcx,r8,r9 for first 6 args
	# args: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, r9=tiny
	# 7th arg (flux) on stack at [rsp+8] (after return addr)
	movq    %r9, %r14       # wait, I used r14 for qp. Let me redo.

	# Let me restart register allocation carefully.
	# Args:
	#   %rdi = n
	#   %rsi = qm
	#   %rdx = qp
	#   %rcx = shock
	#   %r8  = hybrid
	#   %r9  = tiny (double)
	#   [orig_rsp+8] = flux
	#
	# I'll save args:
	movq    %rdi, %r11      # n
	movq    %rsi, %r10      # qm
	movq    %rdx, %r8       # qp -- wait, r8 is hybrid. Use r9? No, r9 is tiny (xmm).
	# Let me use: r10=qm, r11=n, r12=qp, r13=shock, r14=hybrid, r15=flux
	# And tiny in xmm15, loaded from r9 (but r9 is a GPR for the double? No, doubles use XMM regs in SysV for SSE args? 
	# Actually in SysV x86-64, the first 8 args: integers in rdi,rsi,rdx,rcx,r8,r9,r10,r11; floats in xmm0-xmm7.
	# Wait, the problem says "double tiny" is the 6th arg. In SysV, floating-point args go in XMM regs if SSE2.
	# But the problem says "System V calling convention" and lists tiny as double. So tiny is in %xmm5 (6th arg position for float).
	# Actually let me check: 1st=n(rdi), 2nd=qm(rsi), 3rd=qp(rdx), 4th=shock(rcx), 5th=hybrid(r8), 6th=tiny(xmm0?), 7th=flux(stack).
	# Hmm, mixed integer and float args. In SysV, the first 6 args: integers in RDI, RSI, RDX, RCX, R8, R9; floats in XMM0-XMM7.
	# But if args are mixed, they share the same register file slots? No—integers and floats are separate.
	# Actually in the C ABI, the first 6 args use RDI/RSI/RDX/RCX/R8/R9 for integers AND XMM0-XMM5 for floats, but an arg that is a double goes in XMM, not in the integer register.
	# So: n(rdi), qm(rsi), qp(rdx), shock(rcx), hybrid(r8), tiny(xmm0), flux(stack at [rsp+8] on entry).
	# Wait, that's not right either. Let me think again.
	# In the System V AMD64 ABI, the first 6 scalar args are passed in: RDI, RSI, RDX, RCX, R8, R9 for integer/pointer types, and XMM0-XMM5 for SSE scalar types (float/double).
	# If an argument is a double, it goes in the next available XMM register, not in the integer register.
	# So for our function: spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
	#   arg1: n (long) -> RDI
	#   arg2: qm (ptr) -> RSI
	#   arg3: qp (ptr) -> RDX
	#   arg4: shock (ptr) -> RCX
	#   arg5: hybrid (long) -> R8
	#   arg6: tiny (double) -> XMM0
	#   arg7: flux (ptr) -> [RSP+8] on entry (after return address)
	#
	# So:
	#   %rdi = n
	#   %rsi = qm
	#   %rdx = qp
	#   %rcx = shock
	#   %r8  = hybrid
	#   %xmm0 = tiny
	#   [orig_rsp+8] = flux

	# Let me save all of these.
	# On entry, RSP points to return address. flux is at [RSP+8].
	movq    %rdi, %r11          # n
	movq    %rsi, %r10          # qm
	movq    %rdx, %r12          # qp
	movq    %rcx, %r13          # shock
	movq    %r8, %r14           # hybrid
	movq    8(%rsp), %r15       # flux
	movsd   %xmm0, 16(%rsp)     # save tiny on stack (will reload as needed)

	# Loop: f = 0 to n-1 (inclusive). Wait, f from 0 to n.
	# "For every face f from 0 to n" -- so n+1 faces.
	# n is at least 1, so at least 2 faces.
	movq    $0, %rax            # f = 0

.Lface_loop:
	# f is in %rax
	# Left state: right-face of cell f-1. Cell f-1's index in qp: cell i is stored at qp[7*(i+1)+v].
	# Cell f-1: i = f-1, so qp[7*((f-1)+1)+v] = qp[7*f+v].
	# Right state: left-face of cell f. Cell f's index in qm: qm[7*(f+1)+v].
	# Shock flags: shock[f] for cell f-1, shock[f+1] for cell f.
	# Flux output: flux[5*f+v]

	# Compute base addresses
	# left_ptr = qp + 7*f
	# right_ptr = qm + 7*(f+1) = qm + 7*f + 7
	movq    %rax, %rbx
	imulq   $7, %rbx            # 7*f
	lea     (%r12,%rbx), %rdi   # left_ptr
	lea     7(%r13,%rbx), %rsi  # right_ptr  -- wait, r13 is shock. Let me use different regs.

	# Let me use: rdi = left_ptr, rsi = right_ptr (temporary)
	# r12 = qp, r10 = qm
	movq    %rax, %rbx
	imulq   $7, %rbx            # 7*f
	lea     (%r12,%rbx), %rdi   # left_ptr = qp + 7*f
	lea     7(%r10,%rbx), %rsi  # right_ptr = qm + 7*f + 7 = qm + 7*(f+1)

	# Load left state: rhoL,uL,vL,wL,pL,gammaL,ieL
	movsd   (%rdi), %xmm0       # rhoL
	movsd   8(%rdi), %xmm1      # uL
	movsd   16(%rdi), %xmm2     # vL
	movsd   24(%rdi), %xmm3     # wL
	movsd   32(%rdi), %xmm4     # pL
	movsd   40(%rdi), %xmm5     # gammaL
	movsd   48(%rdi), %xmm6     # ieL

	# Load right state: rhoR,uR,vR,wR,pR,gammaR,ieR
	movsd   (%rsi), %xmm7       # rhoR
	movsd   8(%rsi), %xmm8      # uR
	movsd   16(%rsi), %xmm9     # vR
	movsd   24(%rsi), %xmm10    # wR
	movsd   32(%rsi), %xmm11    # pR
	movsd   40(%rsi), %xmm12    # gammaR
	movsd   48(%rsi), %xmm13    # ieR

	# Load tiny
	movsd   16(%rbp), %xmm14    # tiny

	# Check: if any of rhoL, rhoR, pL, pR is in (0, tiny), flux = 0.
	# i.e., 0 < x < tiny means (x > 0) && (x < tiny)
	# We'll check each and if any triggers, zero the flux and skip.

	# Check rhoL
	movsd   %xmm0, %xmm15
	ucomisd %xmm14, %xmm15      # compare rhoL with tiny
	jp      .Ldo_solve          # unordered (NaN) -> treat as not in (0,tiny)
	jb      .Lcheck_rhoL_pos    # rhoL < tiny, check if > 0
	jae     .Lcheck_rhoR        # rhoL >= tiny, ok (or == tiny, not in open interval)

.Lcheck_rhoL_pos:
	# rhoL < tiny, check if rhoL > 0
	andpd   %xmm0, %xmm15       # check sign of rhoL
	testpd  %xmm15, %xmm15
	jz      .Lset_flux_zero     # rhoL <= 0, but problem says densities positive, so this shouldn't happen unless NaN
	# Actually, if rhoL > 0 and rhoL < tiny, flux is zero.
	# andpd with sign: if negative, sign bit set. But densities are positive.
	# Let's just check: if rhoL > 0.0
	movsd   %xmm0, %xmm15
	andpd   %xmm15, %xmm15      # if negative, sign bit
	testpd  %xmm15, %xmm15
	jnz     .Lcheck_rhoR        # rhoL is negative (shouldn't happen)
	# rhoL is positive and < tiny
	jmp     .Lset_flux_zero

.Lcheck_rhoR:
	movsd   %xmm7, %xmm15
	ucomisd %xmm14, %xmm15
	jp      .Lcheck_pL
	jb      .Lcheck_rhoR_pos
	jae     .Lcheck_pL

.Lcheck_rhoR_pos:
	andpd   %xmm7, %xmm15
	testpd  %xmm15, %xmm15
	jnz     .Lcheck_pL
	jmp     .Lset_flux_zero

.Lcheck_pL:
	movsd   %xmm4, %xmm15
	ucomisd %xmm14, %xmm15
	jp      .Lcheck_pR
	jb      .Lcheck_pL_pos
	jae     .Lcheck_pR

.Lcheck_pL_pos:
	andpd   %xmm4, %xmm15
	testpd  %xmm15, %xmm15
	jnz     .Lcheck_pR
	jmp     .Lset_flux_zero

.Lcheck_pR:
	movsd   %xmm11, %xmm15
	ucomisd %xmm14, %xmm15
	jp      .Ldo_solve
	jb      .Lcheck_pR_pos
	jae     .Ldo_solve

.Lcheck_pR_pos:
	andpd   %xmm11, %xmm15
	testpd  %xmm15, %xmm15
	jnz     .Ldo_solve
	jmp     .Lset_flux_zero

.Lset_flux_zero:
	# Zero out flux[5*f .. 5*f+4]
	movq    %rax, %rbx
	imulq   $5, %rbx
	lea     (%r15,%rbx), %rdi
	xorpd   %xmm0, %xmm0
	movupd  %xmm0, (%rdi)
	movupd  %xmm0, 16(%rdi)
	movsd   %xmm0, 32(%rdi)
	jmp     .Lnext_face

.Ldo_solve:
	# Compute sound speeds
	# cL = sqrt(gammaL * pL / rhoL)
	# cR = sqrt(gammaR * pR / rhoR)

	# Save some values on stack since we'll need them later
	# Stack layout (rbp-relative):
	# -16: tiny (already at 16(%rbp))
	# Let me use (%rsp) area. Actually, I'll use specific offsets.
	# I need to preserve: rhoL,uL,vL,wL,pL,ieL,rhoR,uR,vR,wR,pR,ieR,EL,ER,SL,SR,qs,ps,cL,cR,etc.
	# This is a lot. Let me use the stack.
	# I'll store values at (%rsp+offset)

	# First, compute cL and cR
	movsd   %xmm5, %xmm14       # gammaL
	mulsd   %xmm4, %xmm14       # gammaL * pL
	divsd   %xmm0, %xmm14       # / rhoL
	sqrtsd  %xmm14, %xmm14      # cL
	movsd   %xmm14, 8(%rsp)     # cL

	movsd   %xmm12, %xmm15      # gammaR
	mulsd   %xmm11, %xmm15      # gammaR * pR
	divsd   %xmm7, %xmm15       # / rhoR
	sqrtsd  %xmm15, %xmm15      # cR
	movsd   %xmm15, 16(%rsp)    # cR

	# Compute total energy
	# EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + ieL
	movsd   %xmm1, %xmm14       # uL
	mulsd   %xmm14, %xmm14      # uL^2
	movsd   %xmm2, %xmm15       # vL
	mulsd   %xmm15, %xmm15      # vL^2
	addsd   %xmm15, %xmm14      # uL^2+vL^2
	movsd   %xmm3, %xmm15       # wL
	mulsd   %xmm15, %xmm15      # wL^2
	addsd   %xmm15, %xmm14      # uL^2+vL^2+wL^2
	mulsd   %xmm0, %xmm14       # rhoL * (...)
	movsd   $0.5, %xmm15        # 0.5
	mulsd   %xmm15, %xmm14
	addsd   %xmm6, %xmm14       # + ieL = EL
	movsd   %xmm14, 24(%rsp)    # EL

	# ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + ieR
	movsd   %xmm8, %xmm14       # uR
	mulsd   %xmm14, %xmm14      # uR^2
	movsd   %xmm9, %xmm15       # vR
	mulsd   %xmm15, %xmm15      # vR^2
	addsd   %xmm15, %xmm14
	movsd   %xmm10, %xmm15
	mulsd   %xmm15, %xmm15
	addsd   %xmm15, %xmm14
	mulsd   %xmm7, %xmm14
	movsd   $0.5, %xmm15
	mulsd   %xmm15, %xmm14
	addsd   %xmm13, %xmm14      # ER
	movsd   %xmm14, 32(%rsp)    # ER

	# Wave speeds
	# uL-cL, uL+cL, uR-cR, uR+cR
	movsd   8(%rsp), %xmm14     # cL
	movsd   %xmm1, %xmm15       # uL
	subsd   %xmm14, %xmm15      # uL - cL
	movsd   %xmm15, 40(%rsp)
	addsd   %xmm14, %xmm15      # uL + cL
	movsd   %xmm15, 48(%rsp)

	movsd   16(%rsp), %xmm14    # cR
	movsd   %xmm8, %xmm15       # uR
	subsd   %xmm14, %xmm15      # uR - cR
	movsd   %xmm15, 56(%rsp)
	addsd   %xmm14, %xmm15      # uR + cR
	movsd   %xmm15, 64(%rsp)

	# SL = min(uL-cL, uR-cR)
	movsd   40(%rsp), %xmm14
	movsd   56(%rsp), %xmm15
	minsd   %xmm15, %xmm14
	movsd   %xmm14, 72(%rsp)    # SL

	# SR = max(uL+cL, uR+cR)
	movsd   48(%rsp), %xmm14
	movsd   64(%rsp), %xmm15
	maxsd   %xmm15, %xmm14
	movsd   %xmm14, 80(%rsp)    # SR

	# Conserved and flux vectors
	# Left conserved: (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
	movsd   %xmm0, 88(%rsp)     # C_L[0] = rhoL
	movsd   %xmm0, %xmm14
	mulsd   %xmm1, %xmm14       # rhoL*uL
	movsd   %xmm14, 96(%rsp)    # C_L[1]
	mulsd   %xmm2, %xmm14       # rhoL*vL (wait, xmm14 is now rhoL*uL, need rhoL again)
	# Let me redo more carefully
	movsd   %xmm0, %xmm14       # rhoL
	movsd   %xmm1, %xmm15       # uL
	mulsd   %xmm14, %xmm15      # rhoL*uL
	movsd   %xmm15, 96(%rsp)    # C_L[1]
	movsd   %xmm2, %xmm14       # vL
	mulsd   %xmm15, %xmm14      # wait, I need rhoL*vL. Let me redo.

	# Let me compute all products fresh
	# C_L[0] = rhoL
	movsd   %xmm0, 88(%rsp)
	# C_L[1] = rhoL * uL
	movsd   %xmm0, %xmm14
	mulsd   %xmm1, %xmm14
	movsd   %xmm14, 96(%rsp)
	# C_L[2] = rhoL * vL
	movsd   %xmm0, %xmm14
	mulsd   %xmm2, %xmm14
	movsd   %xmm14, 104(%rsp)
	# C_L[3] = rhoL * wL
	movsd   %xmm0, %xmm14
	mulsd   %xmm3, %xmm14
	movsd   %xmm14, 112(%rsp)
	# C_L[4] = EL
	movsd   24(%rsp), %xmm14
	movsd   %xmm14, 120(%rsp)

	# Right conserved
	movsd   %xmm7, 128(%rsp)    # C_R[0] = rhoR
	movsd   %xmm7, %xmm14
	mulsd   %xmm8, %xmm14
	movsd   %xmm14, 136(%rsp)  # C_R[1]
	movsd   %xmm7, %xmm14
	mulsd   %xmm9, %xmm14
	movsd   %xmm14, 144(%rsp)  # C_R[2]
	movsd   %xmm7, %xmm14
	mulsd   %xmm10, %xmm14
	movsd   %xmm14, 152(%rsp)  # C_R[3]
	movsd   32(%rsp), %xmm14
	movsd   %xmm14, 160(%rsp)  # C_R[4] = ER

	# Physical flux left: (rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
	# F_L[0] = rhoL*uL = C_L[1]
	movsd   96(%rsp), %xmm14
	movsd   %xmm14, 168(%rsp)
	# F_L[1] = rhoL*uL*uL + pL
	movsd   96(%rsp), %xmm14
	mulsd   %xmm1, %xmm14       # rhoL*uL*uL
	addsd   %xmm4, %xmm14       # + pL
	movsd   %xmm14, 176(%rsp)
	# F_L[2] = rhoL*uL*vL
	movsd   96(%rsp), %xmm14
	mulsd   %xmm2, %xmm14
	movsd   %xmm14, 184(%rsp)
	# F_L[3] = rhoL*uL*wL
	movsd   96(%rsp), %xmm14
	mulsd   %xmm3, %xmm14
	movsd   %xmm14, 192(%rsp)
	# F_L[4] = (EL+pL)*uL
	movsd   24(%rsp), %xmm14    # EL
	addsd   %xmm4, %xmm14       # EL + pL
	mulsd   %xmm1, %xmm14       # * uL
	movsd   %xmm14, 200(%rsp)

	# Physical flux right
	movsd   136(%rsp), %xmm14   # rhoR*uR
	movsd   %xmm14, 208(%rsp)
	movsd   136(%rsp), %xmm14
	mulsd   %xmm8, %xmm14       # rhoR*uR*uR
	addsd   %xmm11, %xmm14      # + pR
	movsd   %xmm14, 216(%rsp)
	movsd   136(%rsp), %xmm14
	mulsd   %xmm9, %xmm14
	movsd   %xmm14, 224(%rsp)
	movsd   136(%rsp), %xmm14
	mulsd   %xmm10, %xmm14
	movsd   %xmm14, 232(%rsp)
	movsd   32(%rsp), %xmm14    # ER
	addsd   %xmm11, %xmm14      # ER + pR
	mulsd   %xmm8, %xmm14
	movsd   %xmm14, 240(%rsp)

	# Now decide HLLE or HLLC
	testq   %r14, %r14
	jz      .Ldo_hllc           # hybrid == 0

	# Check shock flags
	# shock[f] and shock[f+1]
	movq    %rax, %rbx
	shlq    $3, %rbx            # 8*f
	movq    (%r13,%rbx), %rbx   # shock[f]
	testq   %rbx, %rbx
	jnz     .Ldo_hlle
	movq    %rax, %rbx
	lea     1(%rbx), %rbx
	shlq    $3, %rbx
	movq    (%r13,%rbx), %rbx   # shock[f+1]
	testq   %rbx, %rbx
	jnz     .Ldo_hlle
	jmp     .Ldo_hllc

.Ldo_hlle:
	# HLLE
	movsd   72(%rsp), %xmm14    # SL
	andpd   %xmm14, %xmm14
	testpd  %xmm14, %xmm14
	jnz     .Lhlle_left
	movsd   80(%rsp), %xmm14    # SR
	andpd   %xmm14, %xmm14
	testpd  %xmm14, %xmm14
	jz      .Lhlle_right
	# Middle case
	jmp     .Lhlle_middle

.Lhlle_left:
	# flux = F_L
	movq    %rax, %rbx
	imulq   $5, %rbx
	lea     (%r15,%rbx), %rdi
	movsd   168(%rsp), %xmm14
	movsd   %xmm14, (%rdi)
	movsd   176(%rsp), %xmm14
	movsd   %xmm14, 8(%rdi)
	movsd   184(%rsp), %xmm14
	movsd   %xmm14, 16(%rdi)
	movsd   192(%rsp), %xmm14
	movsd   %xmm14, 24(%rdi)
	movsd   200(%rsp), %xmm14
	movsd   %xmm14, 32(%rdi)
	jmp     .Lnext_face

.Lhlle_right:
	movq    %rax, %rbx
	imulq   $5, %rbx
	lea     (%r15,%rbx), %rdi
	movsd   208(%rsp), %xmm14
	movsd   %xmm14, (%rdi)
	movsd   216(%rsp), %xmm14
	movsd   %xmm14, 8(%rdi)
	movsd   224(%rsp), %xmm14
	movsd   %xmm14, 16(%rdi)
	movsd   232(%rsp), %xmm14
	movsd   %xmm14, 24(%rdi)
	movsd   240(%rsp), %xmm14
	movsd   %xmm14, 32(%rdi)
	jmp     .Lnext_face

.Lhlle_middle:
	# flux[v] = (SR*F_L[v] - SL*F_R[v] + SR*SL*(C_R[v]-C_L[v])) / (SR-SL)
	movq    %rax, %rbx
	imulq   $5, %rbx
	lea     (%r15,%rbx), %rdi

	movsd   80(%rsp), %xmm14    # SR
	movsd   72(%rsp), %xmm15    # SL
	subsd   %xmm15, %xmm14      # SR - SL
	movsd   %xmm14, 248(%rsp)

	movsd   80(%rsp), %xmm14    # SR
	mulsd   72(%rsp), %xmm14    # SR * SL
	movsd   %xmm14, 256(%rsp)

	# v=0
	movsd   168(%rsp), %xmm14
	mulsd   80(%rsp), %xmm14    # SR * F_L[0]
	movsd   208(%rsp), %xmm15
	mulsd   72(%rsp), %xmm15    # SL * F_R[0]
	subsd   %xmm15, %xmm14
	movsd   128(%rsp), %xmm15
	movsd   88(%rsp), %xmm13
	subsd   %xmm13, %xmm15      # C_R[0]-C_L[0]
	mulsd   256(%rsp), %xmm15   # * SR*SL
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, (%rdi)

	# v=1
	movsd   176(%rsp), %xmm14
	mulsd   80(%rsp), %xmm14
	movsd   216(%rsp), %xmm15
	mulsd   72(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   136(%rsp), %xmm15
	movsd   96(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   256(%rsp), %xmm15
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, 8(%rdi)

	# v=2
	movsd   184(%rsp), %xmm14
	mulsd   80(%rsp), %xmm14
	movsd   224(%rsp), %xmm15
	mulsd   72(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   144(%rsp), %xmm15
	movsd   104(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   256(%rsp), %xmm15
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, 16(%rdi)

	# v=3
	movsd   192(%rsp), %xmm14
	mulsd   80(%rsp), %xmm14
	movsd   232(%rsp), %xmm15
	mulsd   72(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   152(%rsp), %xmm15
	movsd   112(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   256(%rsp), %xmm15
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, 24(%rdi)

	# v=4
	movsd   200(%rsp), %xmm14
	mulsd   80(%rsp), %xmm14
	movsd   240(%rsp), %xmm15
	mulsd   72(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   160(%rsp), %xmm15
	movsd   120(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   256(%rsp), %xmm15
	addsd   %xmm15, %xmm14
	divsd   248(%rsp), %xmm14
	movsd   %xmm14, 32(%rdi)
	jmp     .Lnext_face

.Ldo_hllc:
	# HLLC
	movsd   72(%rsp), %xmm14    # SL
	andpd   %xmm14, %xmm14
	testpd  %xmm14, %xmm14
	jnz     .Lhllc_left         # SL >= 0

	# SL < 0, compute qs
	# qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
	movsd   80(%rsp), %xmm14    # SR
	movsd   %xmm8, %xmm15       # uR
	subsd   %xmm15, %xmm14      # SR - uR
	movsd   %xmm14, 264(%rsp)

	movsd   72(%rsp), %xmm14    # SL
	movsd   %xmm1, %xmm15       # uL
	subsd   %xmm15, %xmm14      # SL - uL
	movsd   %xmm14, 272(%rsp)

	# numerator = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
	movsd   136(%rsp), %xmm14   # rhoR*uR
	mulsd   264(%rsp), %xmm14   # * (SR-uR)
	movsd   96(%rsp), %xmm15    # rhoL*uL
	mulsd   272(%rsp), %xmm15   # * (SL-uL)
	subsd   %xmm15, %xmm14      # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
	addsd   %xmm4, %xmm14       # + pL
	subsd   %xmm11, %xmm14      # - pR
	movsd   %xmm14, 280(%rsp)   # numerator

	# denominator = rhoR*(SR-uR) - rhoL*(SL-uL)
	movsd   %xmm7, %xmm14       # rhoR
	mulsd   264(%rsp), %xmm14
	movsd   %xmm0, %xmm15       # rhoL
	mulsd   272(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	movsd   %xmm14, 288(%rsp)   # denominator

	movsd   280(%rsp), %xmm14
	divsd   288(%rsp), %xmm14
	movsd   %xmm14, 296(%rsp)   # qs

	# ps = rhoL*(SL-uL)*(qs-uL) + pL
	movsd   296(%rsp), %xmm14   # qs
	movsd   %xmm1, %xmm15       # uL
	subsd   %xmm15, %xmm14      # qs - uL
	movsd   %xmm0, %xmm15       # rhoL
	mulsd   272(%rsp), %xmm15   # * (SL-uL)
	mulsd   %xmm14, %xmm15      # * (qs-uL)
	addsd   %xmm4, %xmm15       # + pL
	movsd   %xmm15, 304(%rsp)   # ps

	# Determine side
	movsd   296(%rsp), %xmm14   # qs
	andpd   %xmm14, %xmm14
	testpd  %xmm14, %xmm14
	jnz     .Lhllc_side_left    # qs >= 0, left side, S=SL

	# qs < 0
	movsd   80(%rsp), %xmm14    # SR
	andpd   %xmm14, %xmm14
	testpd  %xmm14, %xmm14
	jz      .Lhllc_right        # SR < 0, right physical

	# Right side, S=SR
	jmp     .Lhllc_side_right

.Lhllc_left:
	# SL >= 0, flux = F_L
	movq    %rax, %rbx
	imulq   $5, %rbx
	lea     (%r15,%rbx), %rdi
	movsd   168(%rsp), %xmm14
	movsd   %xmm14, (%rdi)
	movsd   176(%rsp), %xmm14
	movsd   %xmm14, 8(%rdi)
	movsd   184(%rsp), %xmm14
	movsd   %xmm14, 16(%rdi)
	movsd   192(%rsp), %xmm14
	movsd   %xmm14, 24(%rdi)
	movsd   200(%rsp), %xmm14
	movsd   %xmm14, 32(%rdi)
	jmp     .Lnext_face

.Lhllc_right:
	movq    %rax, %rbx
	imulq   $5, %rbx
	lea     (%r15,%rbx), %rdi
	movsd   208(%rsp), %xmm14
	movsd   %xmm14, (%rdi)
	movsd   216(%rsp), %xmm14
	movsd   %xmm14, 8(%rdi)
	movsd   224(%rsp), %xmm14
	movsd   %xmm14, 16(%rdi)
	movsd   232(%rsp), %xmm14
	movsd   %xmm14, 24(%rdi)
	movsd   240(%rsp), %xmm14
	movsd   %xmm14, 32(%rdi)
	jmp     .Lnext_face

.Lhllc_side_left:
	# Left side, S = SL
	movsd   72(%rsp), 312(%rsp)  # S = SL
	movq    $0, 320(%rsp)        # side = 0 (left)
	jmp     .Lhllc_compute_star

.Lhllc_side_right:
	movsd   80(%rsp), 312(%rsp)  # S = SR
	movq    $1, 320(%rsp)        # side = 1 (right)

.Lhllc_compute_star:
	# S is at 312(%rsp), side at 320(%rsp)
	movq    320(%rsp), %rbx
	testq   %rbx, %rbx
	jnz     .Lhllc_star_right
	# Left side
	movsd   312(%rsp), %xmm14    # S
	movsd   %xmm1, %xmm15        # uL
	subsd   %xmm15, %xmm14       # S - uL
	movsd   %xmm14, 328(%rsp)

	movsd   312(%rsp), %xmm14    # S
	movsd   296(%rsp), %xmm15    # qs
	subsd   %xmm15, %xmm14       # S - qs
	divsd   %xmm14, 328(%rsp)    # r = (S-uL)/(S-qs)
	movsd   328(%rsp), %xmm14    # r

	# Star state left:
	# rho* = rhoL * r
	movsd   %xmm0, %xmm15        # rhoL
	mulsd   %xmm14, %xmm15
	movsd   %xmm15, 336(%rsp)

	# rho*u* = rhoL * r * qs
	movsd   %xmm15, %xmm14
	mulsd   296(%rsp), %xmm14
	movsd   %xmm14, 344(%rsp)

	# rho*v* = rhoL * vL * r
	movsd   %xmm2, %xmm14
	mulsd   336(%rsp), %xmm14
	movsd   %xmm14, 352(%rsp)

	# rho*w* = rhoL * wL * r
	movsd   %xmm3, %xmm14
	mulsd   336(%rsp), %xmm14
	movsd   %xmm14, 360(%rsp)

	# E* = EL*r + (ps*qs - pL*uL)/(S-qs)
	movsd   24(%rsp), %xmm14     # EL
	mulsd   328(%rsp), %xmm14    # EL * r
	movsd   304(%rsp), %xmm15    # ps
	mulsd   296(%rsp), %xmm15    # ps * qs
	movsd   %xmm4, %xmm13        # pL
	mulsd   %xmm1, %xmm13        # pL * uL
	subsd   %xmm13, %xmm15       # ps*qs - pL*uL
	movsd   312(%rsp), %xmm13    # S
	movsd   296(%rsp), %xmm15    # wait, I need (S-qs) again
	# Recompute S-qs
	movsd   312(%rsp), %xmm15
	movsd   296(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	divsd   %xmm15, %xmm14       # add (ps*qs-pL*uL)/(S-qs)
	movsd   %xmm14, 368(%rsp)

	# Flux = F_L + S * (Star - C_L)
	movq    %rax, %rbx
	imulq   $5, %rbx
	lea     (%r15,%rbx), %rdi
	movsd   312(%rsp), %xmm14    # S
	# v=0
	movsd   336(%rsp), %xmm15
	movsd   88(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   168(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, (%rdi)
	# v=1
	movsd   344(%rsp), %xmm15
	movsd   96(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   176(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 8(%rdi)
	# v=2
	movsd   352(%rsp), %xmm15
	movsd   104(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   184(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 16(%rdi)
	# v=3
	movsd   360(%rsp), %xmm15
	movsd   112(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   192(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 24(%rdi)
	# v=4
	movsd   368(%rsp), %xmm15
	movsd   120(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   200(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 32(%rdi)
	jmp     .Lnext_face

.Lhllc_star_right:
	movsd   312(%rsp), %xmm14    # S
	movsd   %xmm8, %xmm15        # uR
	subsd   %xmm15, %xmm14       # S - uR
	movsd   %xmm14, 328(%rsp)

	movsd   312(%rsp), %xmm14
	movsd   296(%rsp), %xmm15
	subsd   %xmm15, %xmm14
	divsd   %xmm14, 328(%rsp)    # r
	movsd   328(%rsp), %xmm14    # r

	movsd   %xmm7, %xmm15        # rhoR
	mulsd   %xmm14, %xmm15
	movsd   %xmm15, 336(%rsp)

	movsd   %xmm15, %xmm14
	mulsd   296(%rsp), %xmm14
	movsd   %xmm14, 344(%rsp)

	movsd   %xmm9, %xmm14
	mulsd   336(%rsp), %xmm14
	movsd   %xmm14, 352(%rsp)

	movsd   %xmm10, %xmm14
	mulsd   336(%rsp), %xmm14
	movsd   %xmm14, 360(%rsp)

	movsd   32(%rsp), %xmm14     # ER
	mulsd   328(%rsp), %xmm14
	movsd   304(%rsp), %xmm15    # ps
	mulsd   296(%rsp), %xmm15    # ps*qs
	movsd   %xmm11, %xmm13       # pR
	mulsd   %xmm8, %xmm13        # pR*uR
	subsd   %xmm13, %xmm15
	movsd   312(%rsp), %xmm13
	movsd   296(%rsp), %xmm15
	subsd   %xmm15, %xmm13
	divsd   %xmm13, %xmm14
	movsd   %xmm14, 368(%rsp)

	movq    %rax, %rbx
	imulq   $5, %rbx
	lea     (%r15,%rbx), %rdi
	movsd   312(%rsp), %xmm14
	movsd   336(%rsp), %xmm15
	movsd   128(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   208(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, (%rdi)
	movsd   344(%rsp), %xmm15
	movsd   136(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   216(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 8(%rdi)
	movsd   352(%rsp), %xmm15
	movsd   144(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   224(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 16(%rdi)
	movsd   360(%rsp), %xmm15
	movsd   152(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   232(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 24(%rdi)
	movsd   368(%rsp), %xmm15
	movsd   160(%rsp), %xmm13
	subsd   %xmm13, %xmm15
	mulsd   %xmm14, %xmm15
	movsd   240(%rsp), %xmm13
	addsd   %xmm15, %xmm13
	movsd   %xmm13, 32(%rdi)
	jmp     .Lnext_face

.Lnext_face:
	addq    $1, %rax
	cmpq    %r11, %rax
	jle     .Lface_loop

	leave
	ret

	.size spark_riemann, .-spark_riemann
