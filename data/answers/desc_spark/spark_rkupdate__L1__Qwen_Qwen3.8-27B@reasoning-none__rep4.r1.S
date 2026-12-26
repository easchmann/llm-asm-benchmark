	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function

	.data
.LC_half:
	.quad 0x3fe0000000000000	# 0.5

	.text

spark_rkupdate:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r8
	push	%r9
	push	%r10
	push	%r11
	sub	$64, %rsp

	# Args:
	# rdi=n, rsi=s0, rdx=s, rcx=flux
	# xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

	mov	%rdi, %r12		# n
	mov	%rsi, %r13		# s0
	mov	%rdx, %r14		# s
	mov	%rcx, %r15		# flux

	# Save c1, c2, c3, smalldens, smalle, -dt/dx to stack
	# [rsp+0]  = c1
	# [rsp+8]  = c2
	# [rsp+16] = c3
	# [rsp+24] = smalldens
	# [rsp+32] = smalle
	# [rsp+40] = -dt/dx

	movsd	%xmm2, 0(%rsp)		# c1
	movsd	%xmm3, 8(%rsp)		# c2
	movsd	%xmm4, 16(%rsp)		# c3
	movsd	%xmm5, 24(%rsp)		# smalldens
	movsd	%xmm6, 32(%rsp)		# smalle

	# -dt/dx
	divsd	%xmm1, %xmm0		# dt/dx
	movapd	%xmm0, %xmm7
	movq	%xmm7, %rax
	xorq	$0x8000000000000000, %rax
	movq	%rax, %xmm7		# -dt/dx
	movsd	%xmm7, 40(%rsp)		# -dt/dx

	# 0.5
	movsd	.LC_half(%rip), %xmm7

	test	%r12, %r12
	je	.Ldone

	mov	$0, %rbx

.Lloop:
	# s0[i] at r13 + rbx*48
	# s[i] at r14 + rbx*48
	# flux face i at r15 + rbx*40
	# flux face i+1 at r15 + rbx*40 + 40

	lea	(%r13,%rbx,48), %rax		# s0_i
	lea	(%r14,%rbx,48), %rcx		# s_i
	lea	(%r15,%rbx,40), %r8		# flux_i
	lea	40(%r15,%rbx,40), %r9		# flux_i1

	# Load s0[i]: rho0, vx0, vy0, vz0, E0
	movsd	0(%rax), %xmm0		# rho0
	movsd	8(%rax), %xmm1		# vx0
	movsd	16(%rax), %xmm2		# vy0
	movsd	24(%rax), %xmm3		# vz0
	movsd	32(%rax), %xmm4		# E0

	# Load s[i]: rho, vx, vy, vz, E
	movsd	0(%rcx), %xmm5		# rho
	movsd	8(%rcx), %xmm6		# vx
	movsd	16(%rcx), %xmm7		# vy
	movsd	24(%rcx), %xmm1		# vz (reuse xmm1)
	movsd	32(%rcx), %xmm2		# E (reuse xmm2)

	# ---- W[0] = c1*rho0^2 + c2*rho^2 + c3*(-dt/dx)*(flux_i1[0]-flux_i[0]) ----
	# c1*rho0^2
	mulsd	%xmm0, %xmm0		# rho0^2
	mulsd	0(%rsp), %xmm0		# c1*rho0^2
	# c2*rho^2
	movapd	%xmm5, %xmm3
	mulsd	%xmm3, %xmm3		# rho^2
	mulsd	8(%rsp), %xmm3		# c2*rho^2
	addsd	%xmm3, %xmm0		# c1*rho0^2 + c2*rho^2
	# c3*(-dt/dx)*(flux_i1[0]-flux_i[0])
	movsd	0(%r9), %xmm3		# flux_i1[0]
	movsd	0(%r8), %xmm4		# flux_i[0]
	subsd	%xmm4, %xmm3		# flux_i1[0] - flux_i[0]
	mulsd	40(%rsp), %xmm3		# (-dt/dx)*(flux_diff)
	mulsd	16(%rsp), %xmm3		# c3 * above
	addsd	%xmm3, %xmm0		# W[0]

	# rho' = max(W[0], smalldens)
	movapd	%xmm0, %xmm1
	movsd	24(%rsp), %xmm2		# smalldens
	maxpd	%xmm2, %xmm1		# xmm1 low = max(W[0], smalldens)
	movsd	%xmm1, 48(%rsp)		# store rho'

	# ---- W[1] = c1*rho0*vx0 + c2*rho*vx + c3*(-dt/dx)*(flux_i1[1]-flux_i[1]) ----
	# c1*rho0*vx0
	movapd	%xmm0, %xmm3		# rho0
	mulsd	8(%rax), %xmm3		# rho0*vx0
	mulsd	0(%rsp), %xmm3		# c1*rho0*vx0
	# c2*rho*vx
	movapd	%xmm5, %xmm4		# rho
	mulsd	8(%rcx), %xmm4		# rho*vx
	mulsd	8(%rsp), %xmm4		# c2*rho*vx
	addsd	%xmm4, %xmm3		# c1*rho0*vx0 + c2*rho*vx
	# c3*(-dt/dx)*(flux_i1[1]-flux_i[1])
	movsd	8(%r9), %xmm4		# flux_i1[1]
	movsd	8(%r8), %xmm5		# flux_i[1]
	subsd	%xmm5, %xmm4		# flux_i1[1] - flux_i[1]
	mulsd	40(%rsp), %xmm4
	mulsd	16(%rsp), %xmm4
	addsd	%xmm4, %xmm3		# W[1]
	# vx' = W[1]/rho'
	movsd	48(%rsp), %xmm5		# rho'
	divsd	%xmm5, %xmm3		# vx'
	movsd	%xmm3, 56(%rsp)		# store vx'

	# ---- W[2] = c1*rho0*vy0 + c2*rho*vy + c3*(-dt/dx)*(flux_i1[2]-flux_i[2]) ----
	# c1*rho0*vy0
	movapd	%xmm0, %xmm4		# rho0
	mulsd	16(%rax), %xmm4		# rho0*vy0
	mulsd	0(%rsp), %xmm4		# c1*rho0*vy0
	# c2*rho*vy
	movapd	%xmm5, %xmm5		# rho (already in xmm5? no, xmm5 was rho'... wait)
	# Hmm, I need rho. Let me reload.
	movsd	0(%rcx), %xmm5		# rho
	mulsd	16(%rcx), %xmm5		# rho*vy
	mulsd	8(%rsp), %xmm5		# c2*rho*vy
	addsd	%xmm5, %xmm4		# c1*rho0*vy0 + c2*rho*vy
	# c3*(-dt/dx)*(flux_i1[2]-flux_i[2])
	movsd	16(%r9), %xmm5		# flux_i1[2]
	movsd	16(%r8), %xmm6		# flux_i[2]
	subsd	%xmm6, %xmm5
	mulsd	40(%rsp), %xmm5
	mulsd	16(%rsp), %xmm5
	addsd	%xmm5, %xmm4		# W[2]
	# vy' = W[2]/rho'
	movsd	48(%rsp), %xmm6		# rho'
	divsd	%xmm6, %xmm4		# vy'
	movsd	%xmm4, 64(%rsp)		# store vy'

	# ---- W[3] = c1*rho0*vz0 + c2*rho*vz + c3*(-dt/dx)*(flux_i1[3]-flux_i[3]) ----
	# c1*rho0*vz0
	movapd	%xmm0, %xmm5		# rho0
	mulsd	24(%rax), %xmm5		# rho0*vz0
	mulsd	0(%rsp), %xmm5		# c1*rho0*vz0
	# c2*rho*vz
	movsd	0(%rcx), %xmm6		# rho
	mulsd	24(%rcx), %xmm6		# rho*vz
	mulsd	8(%rsp), %xmm6		# c2*rho*vz
	addsd	%xmm6, %xmm5
	# c3*(-dt/dx)*(flux_i1[3]-flux_i[3])
	movsd	24(%r9), %xmm6
	movsd	24(%r8), %xmm7
	subsd	%xmm7, %xmm6
	mulsd	40(%rsp), %xmm6
	mulsd	16(%rsp), %xmm6
	addsd	%xmm6, %xmm5		# W[3]
	# vz' = W[3]/rho'
	movsd	48(%rsp), %xmm7		# rho'
	divsd	%xmm7, %xmm5		# vz'
	movsd	%xmm5, 72(%rsp)		# store vz'

	# ---- W[4] = c1*rho0*E0 + c2*rho*E + c3*(-dt/dx)*(flux_i1[4]-flux_i[4]) ----
	# c1*rho0*E0
	movapd	%xmm0, %xmm6		# rho0
	mulsd	32(%rax), %xmm6		# rho0*E0
	mulsd	0(%rsp), %xmm6		# c1*rho0*E0
	# c2*rho*E
	movsd	0(%rcx), %xmm7		# rho
	mulsd	32(%rcx), %xmm7		# rho*E
	mulsd	8(%rsp), %xmm7		# c2*rho*E
	addsd	%xmm7, %xmm6
	# c3*(-dt/dx)*(flux_i1[4]-flux_i[4])
	movsd	32(%r9), %xmm7
	movsd	32(%r8), %xmm1
	subsd	%xmm1, %xmm7
	mulsd	40(%rsp), %xmm7
	mulsd	16(%rsp), %xmm7
	addsd	%xmm7, %xmm6		# W[4]
	# E' = max(W[4]/rho', smalle)
	movsd	48(%rsp), %xmm1		# rho'
	divsd	%xmm1, %xmm6		# W[4]/rho'
	movsd	32(%rsp), %xmm1		# smalle
	movapd	%xmm6, %xmm2
	maxpd	%xmm1, %xmm2		# E'
	movsd	%xmm2, 80(%rsp)		# store E'

	# e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
	# Load vx', vy', vz'
	movsd	56(%rsp), %xmm3		# vx'
	mulsd	%xmm3, %xmm3		# vx'^2
	movsd	64(%rsp), %xmm4		# vy'
	mulsd	%xmm4, %xmm4		# vy'^2
	addsd	%xmm4, %xmm3		# vx'^2+vy'^2
	movsd	72(%rsp), %xmm5		# vz'
	mulsd	%xmm5, %xmm5		# vz'^2
	addsd	%xmm5, %xmm3		# sum
	mulsd	.LC_half(%rip), %xmm3		# 0.5*sum

	# E' - 0.5*sum
	movsd	80(%rsp), %xmm4		# E'
	subsd	%xmm3, %xmm4		# E' - 0.5*sum
	# max(E'-0.5*sum, smalle)
	movsd	32(%rsp), %xmm5		# smalle
	movapd	%xmm4, %xmm6
	maxpd	%xmm5, %xmm6		# e'

	# Store to s[i]
	movsd	48(%rsp), %xmm5		# rho'
	movsd	%xmm5, 0(%rcx)
	movsd	56(%rsp), %xmm5		# vx'
	movsd	%xmm5, 8(%rcx)
	movsd	64(%rsp), %xmm5		# vy'
	movsd	%xmm5, 16(%rcx)
	movsd	72(%rsp), %xmm5		# vz'
	movsd	%xmm5, 24(%rcx)
	movsd	80(%rsp), %xmm5		# E'
	movsd	%xmm5, 32(%rcx)
	movsd	%xmm6, 40(%rcx)		# e'

	# Next
	incq	%rbx
	cmpq	%r12, %rbx
	jne	.Lloop

.Ldone:
	add	$64, %rsp
	pop	%r11
	pop	%r10
	pop	%r9
	pop	%r8
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size spark_rkupdate, .-spark_rkupdate
