# spark_riemann: face-by-face HLLE/HLLC Riemann solver (scalar SSE2, double precision)
# void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#                    long hybrid, double tiny, double *flux)
# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

	.text

# ---------------------------------------------------------------------------
# Tiny-state check: if 0 < x < tiny, branch to .Ltiny
# ---------------------------------------------------------------------------
	.macro TCHK off
	movsd \off(%rsp), %xmm0
	comisd %xmm6, %xmm0          # flags: xmm0 vs 0
	jbe 2f                       # not (x > 0) -> skip
	comisd %xmm0, %xmm7          # flags: tiny vs x
	ja .Ltiny                    # tiny > x -> hit
2:
	.endm

# ---------------------------------------------------------------------------
# Per-side conservative and flux vectors and total energy.
#   st = state slot base (16 for L, 72 for R)
#   ub = U slot base, fb = F slot base, es = E slot
# ---------------------------------------------------------------------------
	.macro SIDE st, ub, fb, es
	movabs $0x3fe0000000000000, %rax   # 0.5
	movq %rax, %xmm15
	# E = 0.5*rho*(u^2+v^2+w^2) + re
	movsd \st+8(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd \st+16(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd \st+24(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd \st(%rsp), %xmm0
	mulsd %xmm15, %xmm0
	addsd \st+48(%rsp), %xmm0
	movsd %xmm0, \es(%rsp)
	# U = (rho, rho*u, rho*v, rho*w, E)
	movsd \st(%rsp), %xmm0
	movsd %xmm0, \ub(%rsp)
	movsd \st(%rsp), %xmm1
	mulsd \st+8(%rsp), %xmm1
	movsd %xmm1, \ub+8(%rsp)
	movsd \st(%rsp), %xmm2
	mulsd \st+16(%rsp), %xmm2
	movsd %xmm2, \ub+16(%rsp)
	movsd \st(%rsp), %xmm3
	mulsd \st+24(%rsp), %xmm3
	movsd %xmm3, \ub+24(%rsp)
	movsd \es(%rsp), %xmm4
	movsd %xmm4, \ub+32(%rsp)
	# F = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
	movsd \ub+8(%rsp), %xmm0            # mu = rho*u
	movsd %xmm0, \fb(%rsp)
	movsd %xmm0, %xmm1
	mulsd \st+8(%rsp), %xmm1
	addsd \st+32(%rsp), %xmm1
	movsd %xmm1, \fb+8(%rsp)
	movsd %xmm0, %xmm1
	mulsd \st+16(%rsp), %xmm1
	movsd %xmm1, \fb+16(%rsp)
	movsd %xmm0, %xmm1
	mulsd \st+24(%rsp), %xmm1
	movsd %xmm1, \fb+24(%rsp)
	movsd \es(%rsp), %xmm1
	addsd \st+32(%rsp), %xmm1
	mulsd \st+8(%rsp), %xmm1
	movsd %xmm1, \fb+32(%rsp)
	.endm

# ---------------------------------------------------------------------------
# HLLC star-state flux for the chosen side:
#   st = state base, sl = wave speed slot, fb = F_K slot, ub = U_K slot,
#   es = E_K slot. Uses qs at 336, ps at 344. Writes to (%r8).
# ---------------------------------------------------------------------------
	.macro HSTATE st, sl, fb, ub, es
	movsd \sl(%rsp), %xmm8
	subsd \st+8(%rsp), %xmm8             # S - u_K
	movsd \sl(%rsp), %xmm9
	subsd 336(%rsp), %xmm9               # d = S - qs
	movsd \st(%rsp), %xmm10
	mulsd %xmm8, %xmm10                  # rho*(S-u)
	movsd %xmm10, %xmm11
	divsd %xmm9, %xmm11                  # Us0
	movsd %xmm11, %xmm12
	mulsd 336(%rsp), %xmm12              # Us1 = t*qs
	movsd \st(%rsp), %xmm13
	mulsd \st+16(%rsp), %xmm13           # rho*v
	mulsd %xmm8, %xmm13
	divsd %xmm9, %xmm13                  # Us2
	movsd \st(%rsp), %xmm14
	mulsd \st+24(%rsp), %xmm14           # rho*w
	mulsd %xmm8, %xmm14
	divsd %xmm9, %xmm14                  # Us3
	movsd \es(%rsp), %xmm15
	mulsd %xmm8, %xmm15
	divsd %xmm9, %xmm15                  # E*(S-u)/d
	movsd 344(%rsp), %xmm0
	mulsd 336(%rsp), %xmm0               # ps*qs
	movsd \st+32(%rsp), %xmm1
	mulsd \st+8(%rsp), %xmm1             # p*u
	subsd %xmm1, %xmm0
	divsd %xmm9, %xmm0                   # (ps*qs - p*u)/d
	addsd %xmm0, %xmm15                  # Us4
	# F_i = F_K_i + S*(Us_i - U_K_i)
	movsd %xmm11, %xmm0
	subsd \ub(%rsp), %xmm0
	mulsd \sl(%rsp), %xmm0
	addsd \fb(%rsp), %xmm0
	movsd %xmm0, 0(%r8)
	movsd %xmm12, %xmm0
	subsd \ub+8(%rsp), %xmm0
	mulsd \sl(%rsp), %xmm0
	addsd \fb+8(%rsp), %xmm0
	movsd %xmm0, 8(%r8)
	movsd %xmm13, %xmm0
	subsd \ub+16(%rsp), %xmm0
	mulsd \sl(%rsp), %xmm0
	addsd \fb+16(%rsp), %xmm0
	movsd %xmm0, 16(%r8)
	movsd %xmm14, %xmm0
	subsd \ub+24(%rsp), %xmm0
	mulsd \sl(%rsp), %xmm0
	addsd \fb+24(%rsp), %xmm0
	movsd %xmm0, 24(%r8)
	movsd %xmm15, %xmm0
	subsd \ub+32(%rsp), %xmm0
	mulsd \sl(%rsp), %xmm0
	addsd \fb+32(%rsp), %xmm0
	movsd %xmm0, 32(%r8)
	.endm

# Copy 5 flux components from slot base fb to (%r8)
	.macro COPY fb
	xor %ecx, %ecx
1:
	movsd \fb(%rsp,%rcx,8), %xmm0
	movsd %xmm0, (%r8,%rcx,8)
	inc %rcx
	cmp $5, %rcx
	jne 1b
	.endm

# ---------------------------------------------------------------------------
	.globl spark_riemann
	.type spark_riemann, @function
spark_riemann:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $416, %rsp

	# Frame slots:
	#   0 hybrid, 8 tiny
	#   16..64 L state, 72..120 R state (rho,u,v,w,p,gamma,re)
	#   128 cL, 136 cR, 144 SL, 152 SR, 160 EL, 168 ER
	#   176..208 F_L, 216..248 F_R, 256..288 U_L, 296..328 U_R
	#   336 qs, 344 ps

	mov %rdi, %rbp            # n
	mov %rsi, %r12            # qm
	mov %rdx, %r13            # qp
	mov %rcx, %r14            # shock
	mov %r9, %r15             # flux
	mov %r8, (%rsp)           # hybrid
	movsd %xmm0, 8(%rsp)      # tiny
	xor %ebx, %ebx            # f = 0

.Lloop:
	cmp %rbp, %rbx
	jg .Ldone

	mov %rbx, %rax
	imul $56, %rax, %rax
	lea (%r13,%rax), %rsi            # L = qp + 56f  (cell f-1)
	lea 56(%r12,%rax), %rdi          # R = qm + 56(f+1) (cell f)
	mov %rbx, %rax
	imul $40, %rax, %rax
	lea (%r15,%rax), %r8             # dest = flux + 40f

	# load both states
	xor %ecx, %ecx
1:
	movsd (%rsi,%rcx,8), %xmm0
	movsd %xmm0, 16(%rsp,%rcx,8)
	movsd (%rdi,%rcx,8), %xmm0
	movsd %xmm0, 72(%rsp,%rcx,8)
	inc %rcx
	cmp $7, %rcx
	jne 1b

	# tiny check
	xorpd %xmm6, %xmm6
	movsd 8(%rsp), %xmm7
	TCHK 16
	TCHK 48
	TCHK 72
	TCHK 104

	# c_L, c_R
	movsd 56(%rsp), %xmm0
	mulsd 48(%rsp), %xmm0
	divsd 16(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 128(%rsp)
	movsd 112(%rsp), %xmm0
	mulsd 104(%rsp), %xmm0
	divsd 72(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 136(%rsp)

	# SL = min(uL-cL, uR-cR)
	movsd 24(%rsp), %xmm0
	subsd 128(%rsp), %xmm0
	movsd 80(%rsp), %xmm1
	subsd 136(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, 144(%rsp)

	# SR = max(uL+cL, uR+cR)
	movsd 24(%rsp), %xmm0
	addsd 128(%rsp), %xmm0
	movsd 80(%rsp), %xmm1
	addsd 136(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, 152(%rsp)

	# per-side E, U, F
	SIDE 16, 256, 176, 160
	SIDE 72, 296, 216, 168

	# choose solver
	cmpq $0, (%rsp)
	je .Lhllc
	movq (%r14,%rbx,8), %rax         # shock[f]   = shock of cell f-1
	test %rax, %rax
	jnz .Lhlle
	movq 8(%r14,%rbx,8), %rax        # shock[f+1] = shock of cell f
	test %rax, %rax
	jnz .Lhlle

# ---------------- HLLC ----------------
.Lhllc:
	movsd 144(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0              # SL vs 0
	jae .Lcopy_L                     # SL >= 0 -> F_L

	# numerator N = rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR
	movsd 72(%rsp), %xmm0
	mulsd 80(%rsp), %xmm0
	movsd 152(%rsp), %xmm1
	subsd 80(%rsp), %xmm1
	mulsd %xmm1, %xmm0               # A
	movsd 16(%rsp), %xmm2
	mulsd 24(%rsp), %xmm2
	movsd 144(%rsp), %xmm3
	subsd 24(%rsp), %xmm3
	mulsd %xmm3, %xmm2               # B
	subsd %xmm2, %xmm0
	addsd 48(%rsp), %xmm0
	subsd 104(%rsp), %xmm0

	# denominator D = rR*(SR-uR) - rL*(SL-uL)
	movsd 72(%rsp), %xmm4
	movsd 152(%rsp), %xmm5
	subsd 80(%rsp), %xmm5
	mulsd %xmm5, %xmm4
	movsd 16(%rsp), %xmm6
	movsd 144(%rsp), %xmm7
	subsd 24(%rsp), %xmm7
	mulsd %xmm7, %xmm6
	subsd %xmm6, %xmm4

	divsd %xmm4, %xmm0              # qs
	movsd %xmm0, 336(%rsp)

	# ps = rL*(SL-uL)*(qs-uL) + pL
	movsd 16(%rsp), %xmm1
	movsd 144(%rsp), %xmm2
	subsd 24(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	movsd 336(%rsp), %xmm3
	subsd 24(%rsp), %xmm3
	mulsd %xmm3, %xmm1
	addsd 48(%rsp), %xmm1
	movsd %xmm1, 344(%rsp)

	xorpd %xmm2, %xmm2
	comisd %xmm2, %xmm0             # qs vs 0
	jae .Lpick_L
	movsd 152(%rsp), %xmm3
	comisd %xmm2, %xmm3             # SR vs 0
	jae .Lpick_R
	jmp .Lcopy_R

.Lpick_L:
	HSTATE 16, 144, 176, 256, 160
	jmp .Lnext

.Lpick_R:
	HSTATE 72, 152, 216, 296, 168
	jmp .Lnext

# ---------------- HLLE ----------------
.Lhlle:
	movsd 144(%rsp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0             # SL vs 0
	ja .Lcopy_L
	movsd 152(%rsp), %xmm2
	comisd %xmm2, %xmm1             # 0 vs SR
	ja .Lcopy_R

	movsd 152(%rsp), %xmm4          # SR
	movsd 144(%rsp), %xmm5          # SL
	movsd %xmm4, %xmm6
	mulsd %xmm5, %xmm6              # SR*SL
	movsd %xmm4, %xmm7
	subsd %xmm5, %xmm7              # SR-SL
	xor %ecx, %ecx
2:
	movsd 176(%rsp,%rcx,8), %xmm0   # F_L_i
	mulsd %xmm4, %xmm0              # SR*F_L
	movsd 216(%rsp,%rcx,8), %xmm1   # F_R_i
	mulsd %xmm5, %xmm1              # SL*F_R
	subsd %xmm1, %xmm0
	movsd 296(%rsp,%rcx,8), %xmm2   # U_R_i
	subsd 256(%rsp,%rcx,8), %xmm2   # U_R - U_L
	mulsd %xmm6, %xmm2              # SR*SL*(U_R-U_L)
	addsd %xmm2, %xmm0
	divsd %xmm7, %xmm0
	movsd %xmm0, (%r8,%rcx,8)
	inc %rcx
	cmp $5, %rcx
	jne 2b
	jmp .Lnext

# ---------------- common exits ----------------
.Lcopy_L:
	COPY 176
	jmp .Lnext

.Lcopy_R:
	COPY 216
	jmp .Lnext

.Ltiny:
	xorpd %xmm0, %xmm0
	movsd %xmm0, 0(%r8)
	movsd %xmm0, 8(%r8)
	movsd %xmm0, 16(%r8)
	movsd %xmm0, 24(%r8)
	movsd %xmm0, 32(%r8)
	jmp .Lnext

.Lnext:
	inc %rbx
	jmp .Lloop

.Ldone:
	add $416, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

	.size spark_riemann, .-spark_riemann
	.section .note.GNU-stack,"",@progbits
