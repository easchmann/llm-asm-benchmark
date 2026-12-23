	.text

# ============================================================================
# flatten(p = rdi, i = rsi) -> xmm0
#   p points to cell 0 (cell i is at p + 56*i)
# ============================================================================
flatten:
	imul	$56, %rsi, %rax
	add	%rdi, %rax
	movsd	88(%rax), %xmm0			# P(i+1)
	subsd	-24(%rax), %xmm0		# dp = P(i+1) - P(i-1)
	movsd	144(%rax), %xmm1		# P(i+2)
	subsd	-80(%rax), %xmm1		# dp2 = P(i+2) - P(i-2)
	xorpd	%xmm2, %xmm2
	comisd	%xmm0, %xmm2
	jbe	.Lf_dp_ok
	subsd	%xmm0, %xmm2
	movapd	%xmm2, %xmm0			# dp = abs(dp)
.Lf_dp_ok:
	xorpd	%xmm2, %xmm2
	comisd	%xmm1, %xmm2
	jbe	.Lf_dp2_ok
	subsd	%xmm1, %xmm2
	movapd	%xmm2, %xmm1			# dp2 = abs(dp2)
.Lf_dp2_ok:
	movapd	%xmm1, %xmm3
	maxsd	C_1e99(%rip), %xmm3		# max(dp2, 1e-99)
	movapd	%xmm0, %xmm5
	divsd	%xmm3, %xmm5			# b = dp / denom
	movsd	40(%rax), %xmm6			# GAMC(i)
	mulsd	32(%rax), %xmm6			# times PRES(i)
	movapd	%xmm0, %xmm7
	divsd	%xmm6, %xmm7			# z = dp / (gamc*pres)
	movsd	C_085(%rip), %xmm8
	subsd	%xmm5, %xmm8			# 0.85 - b
	divsd	C_010(%rip), %xmm8		# divide by 0.10
	minsd	C_1(%rip), %xmm8		# min(a, 1)
	xorpd	%xmm10, %xmm10
	maxsd	%xmm10, %xmm8			# max(a, 0)
	movsd	C_1(%rip), %xmm11		# f = 1.0
	movsd	64(%rax), %xmm13		# VELX(i+1)
	movsd	8(%rax), %xmm14			# VELX(i)
	comisd	%xmm13, %xmm14
	jbe	.Lf_done			# skip unless vx(i+1) < vx(i)
	movsd	C_075(%rip), %xmm9
	subsd	%xmm7, %xmm9			# 0.75 - z
	divsd	C_050(%rip), %xmm9		# fz
	minsd	C_1(%rip), %xmm9		# min(fz, 1)
	movapd	%xmm8, %xmm11
	maxsd	%xmm9, %xmm11			# f = max(a, fz)
.Lf_done:
	minsd	C_1(%rip), %xmm11		# min(f, 1)
	movapd	%xmm11, %xmm0
	ret

# ============================================================================
# reconstruct(p = rdi, i = rsi, f = xmm0, smalldens = xmm1, smallpres = xmm2,
#             qm = rdx, qp = rcx)
# Frame slots:
#   0 f, 8 smalldens, 16 smallpres, 24 qm, 32 qp
#   48..80 s0..s4, 88..104 cp1..cp3, 112..128 cm1..cm3
#   136..152 b1..b3, 160 tau, 168 up, 176 um
# r8 = byte offset of variable v, r9 = pointer to cell i
# ============================================================================
reconstruct:
	sub	$200, %rsp
	movsd	%xmm0, 0(%rsp)
	movsd	%xmm1, 8(%rsp)
	movsd	%xmm2, 16(%rsp)
	mov	%rdx, 24(%rsp)
	mov	%rcx, 32(%rsp)
	imul	$56, %rsi, %r9
	add	%rdi, %r9
	xor	%r8d, %r8d

.Lr_vloop:
	movsd	-112(%r9,%r8), %xmm0
	movsd	%xmm0, 48(%rsp)			# s0
	movsd	-56(%r9,%r8), %xmm0
	movsd	%xmm0, 56(%rsp)			# s1
	movsd	(%r9,%r8), %xmm0
	movsd	%xmm0, 64(%rsp)			# s2
	movsd	56(%r9,%r8), %xmm0
	movsd	%xmm0, 72(%rsp)			# s3
	movsd	112(%r9,%r8), %xmm0
	movsd	%xmm0, 80(%rsp)			# s4

	# cp1 = (2*s0 - 7*s1 + 11*s2)/6
	movsd	C_2(%rip), %xmm0
	mulsd	48(%rsp), %xmm0
	movsd	C_7(%rip), %xmm1
	mulsd	56(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	C_11(%rip), %xmm1
	mulsd	64(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	C_6(%rip), %xmm0
	movsd	%xmm0, 88(%rsp)

	# cp2 = (-s1 + 5*s2 + 2*s3)/6
	movsd	C_5(%rip), %xmm0
	mulsd	64(%rsp), %xmm0
	subsd	56(%rsp), %xmm0
	movsd	C_2(%rip), %xmm1
	mulsd	72(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	C_6(%rip), %xmm0
	movsd	%xmm0, 96(%rsp)

	# cp3 = (2*s2 + 5*s3 - s4)/6
	movsd	C_2(%rip), %xmm0
	mulsd	64(%rsp), %xmm0
	movsd	C_5(%rip), %xmm1
	mulsd	72(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	subsd	80(%rsp), %xmm0
	divsd	C_6(%rip), %xmm0
	movsd	%xmm0, 104(%rsp)

	# cm1 = (-s0 + 5*s1 + 2*s2)/6
	movsd	C_5(%rip), %xmm0
	mulsd	56(%rsp), %xmm0
	subsd	48(%rsp), %xmm0
	movsd	C_2(%rip), %xmm1
	mulsd	64(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	C_6(%rip), %xmm0
	movsd	%xmm0, 112(%rsp)

	# cm2 = (2*s1 + 5*s2 - s3)/6
	movsd	C_2(%rip), %xmm0
	mulsd	56(%rsp), %xmm0
	movsd	C_5(%rip), %xmm1
	mulsd	64(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	subsd	72(%rsp), %xmm0
	divsd	C_6(%rip), %xmm0
	movsd	%xmm0, 120(%rsp)

	# cm3 = (11*s2 - 7*s3 + 2*s4)/6
	movsd	C_11(%rip), %xmm0
	mulsd	64(%rsp), %xmm0
	movsd	C_7(%rip), %xmm1
	mulsd	72(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	C_2(%rip), %xmm1
	mulsd	80(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	C_6(%rip), %xmm0
	movsd	%xmm0, 128(%rsp)

	# b1 = 13/12*(t*t) + 0.25*(u*u), t = s0-2s1+s2, u = s0-4s1+3s2
	movsd	48(%rsp), %xmm0
	movsd	C_2(%rip), %xmm1
	mulsd	56(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	addsd	64(%rsp), %xmm0
	movapd	%xmm0, %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	C_13_12(%rip), %xmm1
	movsd	C_4(%rip), %xmm2
	mulsd	56(%rsp), %xmm2
	movsd	48(%rsp), %xmm3
	subsd	%xmm2, %xmm3
	movsd	C_3(%rip), %xmm2
	mulsd	64(%rsp), %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm3, %xmm3
	mulsd	C_025(%rip), %xmm3
	addsd	%xmm3, %xmm1
	movsd	%xmm1, 136(%rsp)

	# b2: t = s1-2s2+s3, u = s1-s3
	movsd	56(%rsp), %xmm0
	movsd	C_2(%rip), %xmm1
	mulsd	64(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	addsd	72(%rsp), %xmm0
	movapd	%xmm0, %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	C_13_12(%rip), %xmm1
	movsd	56(%rsp), %xmm2
	subsd	72(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	C_025(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 144(%rsp)

	# b3: t = s2-2s3+s4, u = 3s2-4s3+s4
	movsd	64(%rsp), %xmm0
	movsd	C_2(%rip), %xmm1
	mulsd	72(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	addsd	80(%rsp), %xmm0
	movapd	%xmm0, %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	C_13_12(%rip), %xmm1
	movsd	C_3(%rip), %xmm2
	mulsd	64(%rsp), %xmm2
	movsd	C_4(%rip), %xmm3
	mulsd	72(%rsp), %xmm3
	subsd	%xmm3, %xmm2
	addsd	80(%rsp), %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	C_025(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 152(%rsp)

	# tau = abs(b1 - b3)
	movsd	136(%rsp), %xmm0
	subsd	152(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm0, %xmm1
	jbe	.Lr_tau_ok
	subsd	%xmm0, %xmm1
	movapd	%xmm1, %xmm0
.Lr_tau_ok:
	movsd	%xmm0, 160(%rsp)

	# b1 = 1 + tau/(b1 + 1e-36)
	movsd	136(%rsp), %xmm0
	addsd	C_1e36(%rip), %xmm0
	movsd	160(%rsp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	C_1(%rip), %xmm1
	movsd	%xmm1, 136(%rsp)

	# b2 = 1 + tau/(b2 + 1e-36)
	movsd	144(%rsp), %xmm0
	addsd	C_1e36(%rip), %xmm0
	movsd	160(%rsp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	C_1(%rip), %xmm1
	movsd	%xmm1, 144(%rsp)

	# b3 = 1 + tau/(b3 + 1e-36)
	movsd	152(%rsp), %xmm0
	addsd	C_1e36(%rip), %xmm0
	movsd	160(%rsp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	C_1(%rip), %xmm1
	movsd	%xmm1, 152(%rsp)

	# up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3, w = (0.1,0.6,0.3)*b
	movsd	C_01(%rip), %xmm0
	mulsd	136(%rsp), %xmm0		# w1
	movsd	C_06(%rip), %xmm1
	mulsd	144(%rsp), %xmm1		# w2
	movsd	C_03(%rip), %xmm2
	mulsd	152(%rsp), %xmm2		# w3
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3			# sum
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	mulsd	88(%rsp), %xmm4
	movapd	%xmm1, %xmm5
	divsd	%xmm3, %xmm5
	mulsd	96(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movapd	%xmm2, %xmm5
	divsd	%xmm3, %xmm5
	mulsd	104(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, 168(%rsp)		# up

	# um = w1/sum*cm1 + w2/sum*cm2 + w3/sum*cm3, w = (0.3,0.6,0.1)*b
	movsd	C_03(%rip), %xmm0
	mulsd	136(%rsp), %xmm0
	movsd	C_06(%rip), %xmm1
	mulsd	144(%rsp), %xmm1
	movsd	C_01(%rip), %xmm2
	mulsd	152(%rsp), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4
	mulsd	112(%rsp), %xmm4
	movapd	%xmm1, %xmm5
	divsd	%xmm3, %xmm5
	mulsd	120(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movapd	%xmm2, %xmm5
	divsd	%xmm3, %xmm5
	mulsd	128(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, 176(%rsp)		# um

	# um = f*um + (1-f)*s2 and up = f*up + (1-f)*s2
	movsd	0(%rsp), %xmm6			# f
	movsd	C_1(%rip), %xmm7
	subsd	%xmm6, %xmm7			# 1 - f
	movsd	64(%rsp), %xmm8			# s2
	mulsd	%xmm8, %xmm7			# (1-f)*s2
	movsd	176(%rsp), %xmm9
	mulsd	%xmm6, %xmm9
	addsd	%xmm7, %xmm9			# um
	movsd	168(%rsp), %xmm10
	mulsd	%xmm6, %xmm10
	addsd	%xmm7, %xmm10			# up

	# reset to s2 when (up - s2)*(s2 - um) <= 0
	movapd	%xmm10, %xmm11
	subsd	%xmm8, %xmm11			# up - s2
	movapd	%xmm8, %xmm12
	subsd	%xmm9, %xmm12			# s2 - um
	mulsd	%xmm12, %xmm11
	xorpd	%xmm13, %xmm13
	comisd	%xmm11, %xmm13			# jae: 0 >= prod (false for NaN)
	jae	.Lr_reset
	jmp	.Lr_store
.Lr_reset:
	movapd	%xmm8, %xmm9
	movapd	%xmm8, %xmm10
.Lr_store:
	mov	24(%rsp), %rax
	movsd	%xmm9, (%rax,%r8)		# qm[v]
	mov	32(%rsp), %rax
	movsd	%xmm10, (%rax,%r8)		# qp[v]

	add	$8, %r8
	cmp	$56, %r8
	jne	.Lr_vloop

	# clamps
	mov	24(%rsp), %rax			# qm
	mov	32(%rsp), %rcx			# qp
	movsd	8(%rsp), %xmm1			# smalldens
	movsd	16(%rsp), %xmm2			# smallpres

	movsd	0(%rax), %xmm0
	comisd	%xmm0, %xmm1
	jbe	.Lc1
	movsd	%xmm1, 0(%rax)
.Lc1:
	movsd	32(%rax), %xmm0
	comisd	%xmm0, %xmm2
	jbe	.Lc2
	movsd	%xmm2, 32(%rax)
.Lc2:
	movsd	0(%rcx), %xmm0
	comisd	%xmm0, %xmm1
	jbe	.Lc3
	movsd	%xmm1, 0(%rcx)
.Lc3:
	movsd	32(%rcx), %xmm0
	comisd	%xmm0, %xmm2
	jbe	.Lc4
	movsd	%xmm2, 32(%rcx)
.Lc4:
	add	$200, %rsp
	ret

# ============================================================================
# cons(q = rdi, u = rsi)
# ============================================================================
cons:
	movsd	0(%rdi), %xmm0			# d
	movsd	8(%rdi), %xmm1			# vx
	movsd	16(%rdi), %xmm2			# vy
	movsd	24(%rdi), %xmm3			# vz
	movsd	%xmm0, 0(%rsi)
	movapd	%xmm0, %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, 8(%rsi)
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4
	movsd	%xmm4, 16(%rsi)
	movapd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, 24(%rsi)
	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5			# S = vx^2 + vy^2 + vz^2
	movsd	C_05(%rip), %xmm7
	mulsd	%xmm0, %xmm7			# 0.5*d
	mulsd	%xmm5, %xmm7			# (0.5*d)*S
	addsd	48(%rdi), %xmm7			# + rhoe
	movsd	%xmm7, 32(%rsi)
	ret

# ============================================================================
# phys(q = rdi, u = rsi, f = rdx)
# ============================================================================
phys:
	movsd	8(%rdi), %xmm0			# un
	movsd	32(%rdi), %xmm1			# P
	movsd	0(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 0(%rdx)
	movsd	8(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, 8(%rdx)
	movsd	16(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 16(%rdx)
	movsd	24(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 24(%rdx)
	movsd	32(%rsi), %xmm2
	addsd	%xmm1, %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, 32(%rdx)
	ret

# ============================================================================
# star(q = rdi, u = rsi, bound = xmm0, contact = xmm1, pstar = xmm2, us = rdx)
# ============================================================================
star:
	movsd	8(%rdi), %xmm3			# un
	movapd	%xmm0, %xmm4
	subsd	%xmm3, %xmm4			# numer = bound - un
	movapd	%xmm0, %xmm5
	subsd	%xmm1, %xmm5			# denom = bound - contact
	movsd	0(%rdi), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, 0(%rdx)			# us0
	movapd	%xmm6, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, 8(%rdx)			# us1 = us0*contact
	movsd	16(%rsi), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, 16(%rdx)			# us2
	movsd	24(%rsi), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, 24(%rdx)			# us3
	movsd	32(%rsi), %xmm6
	mulsd	%xmm4, %xmm6			# u4*numer
	movapd	%xmm2, %xmm7
	mulsd	%xmm1, %xmm7			# pstar*contact
	addsd	%xmm7, %xmm6
	movsd	32(%rdi), %xmm7			# P
	mulsd	%xmm3, %xmm7			# P*un
	subsd	%xmm7, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, 32(%rdx)			# us4
	ret

# ============================================================================
# riemann(L = rdi, R = rsi, hll = edx, tiny = xmm0, F = rcx)
# Frame: 0 ul, 40 ur, 80 fl, 120 fr, 160 us, 200 tiny, 208 al, 216 ar,
#        224 sl, 232 sr, 240 lm, 248 rm, 256 contact, 264 pstar
# Stack after 4 pushes + 296 is 16-byte aligned for calls.
# ============================================================================
riemann:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	sub	$296, %rsp
	mov	%rdi, %rbx
	mov	%rsi, %r12
	mov	%rcx, %r13
	mov	%edx, %r14d
	movsd	%xmm0, 200(%rsp)

	# m = min(L.d, R.d, L.p, R.p)
	movsd	0(%rbx), %xmm0
	movsd	0(%r12), %xmm1
	minsd	%xmm1, %xmm0
	movsd	32(%rbx), %xmm1
	minsd	%xmm1, %xmm0
	movsd	32(%r12), %xmm1
	minsd	%xmm1, %xmm0

	movsd	200(%rsp), %xmm1
	comisd	%xmm0, %xmm1			# tiny > m ?
	jbe	.Lr_nz
	xorpd	%xmm0, %xmm0
	xor	%eax, %eax
.Lr_zero:
	movsd	%xmm0, (%r13,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jne	.Lr_zero
	jmp	.Lr_ret
.Lr_nz:

	# al, ar
	movsd	40(%rbx), %xmm0
	mulsd	32(%rbx), %xmm0
	divsd	0(%rbx), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 208(%rsp)
	movsd	40(%r12), %xmm0
	mulsd	32(%r12), %xmm0
	divsd	0(%r12), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, 216(%rsp)

	# sl = min(Lvx-al, Rvx-ar)
	movsd	8(%rbx), %xmm0
	subsd	208(%rsp), %xmm0
	movsd	8(%r12), %xmm1
	subsd	216(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 224(%rsp)

	# sr = max(Lvx+al, Rvx+ar)
	movsd	8(%rbx), %xmm0
	addsd	208(%rsp), %xmm0
	movsd	8(%r12), %xmm1
	addsd	216(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 232(%rsp)

	# ul, ur, fl, fr
	mov	%rbx, %rdi
	lea	0(%rsp), %rsi
	call	cons
	mov	%r12, %rdi
	lea	40(%rsp), %rsi
	call	cons
	mov	%rbx, %rdi
	lea	0(%rsp), %rsi
	lea	80(%rsp), %rdx
	call	phys
	mov	%r12, %rdi
	lea	40(%rsp), %rsi
	lea	120(%rsp), %rdx
	call	phys

	test	%r14d, %r14d
	jz	.Lr_nonhll

	# ---- HLL ----
	movsd	224(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0			# sl > 0 ?
	ja	.Lr_copy_fl
	movsd	232(%rsp), %xmm0
	comisd	%xmm0, %xmm1			# sr < 0 ?
	ja	.Lr_copy_fr

	movsd	232(%rsp), %xmm8		# sr
	movsd	224(%rsp), %xmm9		# sl
	movapd	%xmm8, %xmm10
	mulsd	%xmm9, %xmm10			# sr*sl
	movapd	%xmm8, %xmm11
	subsd	%xmm9, %xmm11			# sr - sl
	xor	%eax, %eax
.Lr_hll_loop:
	movsd	80(%rsp,%rax,8), %xmm2		# fl
	mulsd	%xmm8, %xmm2			# sr*fl
	movsd	120(%rsp,%rax,8), %xmm3		# fr
	mulsd	%xmm9, %xmm3			# sl*fr
	subsd	%xmm3, %xmm2
	movsd	40(%rsp,%rax,8), %xmm4		# ur
	subsd	0(%rsp,%rax,8), %xmm4		# ur - ul
	mulsd	%xmm10, %xmm4			# (sr*sl)*(ur-ul)
	addsd	%xmm4, %xmm2
	divsd	%xmm11, %xmm2
	movsd	%xmm2, (%r13,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jne	.Lr_hll_loop
	jmp	.Lr_ret

	# ---- HLLC ----
.Lr_nonhll:
	movsd	224(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lr_copy_fl			# sl >= 0
	movsd	232(%rsp), %xmm0
	comisd	%xmm0, %xmm1
	ja	.Lr_copy_fr			# sr < 0

	# lm = Ld*(sl - Lvx)
	movsd	224(%rsp), %xmm0
	subsd	8(%rbx), %xmm0
	mulsd	0(%rbx), %xmm0
	movsd	%xmm0, 240(%rsp)
	# rm = Rd*(sr - Rvx)
	movsd	232(%rsp), %xmm0
	subsd	8(%r12), %xmm0
	mulsd	0(%r12), %xmm0
	movsd	%xmm0, 248(%rsp)

	# contact = (rm*Rvx - lm*Lvx + Lp - Rp)/(rm - lm)
	movsd	248(%rsp), %xmm0
	mulsd	8(%r12), %xmm0
	movsd	240(%rsp), %xmm1
	mulsd	8(%rbx), %xmm1
	subsd	%xmm1, %xmm0
	addsd	32(%rbx), %xmm0
	subsd	32(%r12), %xmm0
	movsd	248(%rsp), %xmm1
	subsd	240(%rsp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, 256(%rsp)

	# pstar = lm*(contact - Lvx) + Lp
	movsd	256(%rsp), %xmm0
	subsd	8(%rbx), %xmm0
	mulsd	240(%rsp), %xmm0
	addsd	32(%rbx), %xmm0
	movsd	%xmm0, 264(%rsp)

	movsd	256(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lr_contact_pos

	# contact < 0 : star(R, ur, sr, ...)
	mov	%r12, %rdi
	lea	40(%rsp), %rsi
	movsd	232(%rsp), %xmm0
	movsd	256(%rsp), %xmm1
	movsd	264(%rsp), %xmm2
	lea	160(%rsp), %rdx
	call	star
	movsd	232(%rsp), %xmm3
	xor	%eax, %eax
.Lr_neg_loop:
	movsd	160(%rsp,%rax,8), %xmm2
	subsd	40(%rsp,%rax,8), %xmm2		# us - ur
	mulsd	%xmm3, %xmm2			# times sr
	addsd	120(%rsp,%rax,8), %xmm2		# plus fr
	movsd	%xmm2, (%r13,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jne	.Lr_neg_loop
	jmp	.Lr_ret

.Lr_contact_pos:
	# contact >= 0 : star(L, ul, sl, ...)
	mov	%rbx, %rdi
	lea	0(%rsp), %rsi
	movsd	224(%rsp), %xmm0
	movsd	256(%rsp), %xmm1
	movsd	264(%rsp), %xmm2
	lea	160(%rsp), %rdx
	call	star
	movsd	224(%rsp), %xmm3
	xor	%eax, %eax
.Lr_pos_loop:
	movsd	160(%rsp,%rax,8), %xmm2
	subsd	0(%rsp,%rax,8), %xmm2		# us - ul
	mulsd	%xmm3, %xmm2			# times sl
	addsd	80(%rsp,%rax,8), %xmm2		# plus fl
	movsd	%xmm2, (%r13,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jne	.Lr_pos_loop
	jmp	.Lr_ret

# ---- copy helpers ----
.Lr_copy_fl:
	xor	%eax, %eax
.Lr_cfl_loop:
	movsd	80(%rsp,%rax,8), %xmm0
	movsd	%xmm0, (%r13,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jne	.Lr_cfl_loop
	jmp	.Lr_ret

.Lr_copy_fr:
	xor	%eax, %eax
.Lr_cfr_loop:
	movsd	120(%rsp,%rax,8), %xmm0
	movsd	%xmm0, (%r13,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jne	.Lr_cfr_loop
	jmp	.Lr_ret

.Lr_ret:
	add	$296, %rsp
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

# ============================================================================
# ni_faceflux(n = rdi, q = rsi, shock = rdx, hybrid = rcx, tiny = xmm0,
#             smalldens = xmm1, smallpres = xmm2, cvisc = xmm3, flux = r8)
# Frame: 0 tiny, 8 smalldens, 16 smallpres, 24 cvisc,
#        32 prevp[7], 88 qm[7], 144 qp[7], 200 ua[5], 240 ub[5], 280 nu
# Callee-saved: rbx=n, r12=cell0 ptr, r13=shock, r14=hybrid, r15=flux, rbp=c
# ============================================================================
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$296, %rsp
	mov	%rdi, %rbx
	lea	168(%rsi), %r12			# cell 0 = q + 21 doubles
	mov	%rdx, %r13
	mov	%rcx, %r14
	mov	%r8, %r15
	movsd	%xmm0, 0(%rsp)
	movsd	%xmm1, 8(%rsp)
	movsd	%xmm2, 16(%rsp)
	movsd	%xmm3, 24(%rsp)
	mov	$-1, %rbp

.Lmain_loop:
	mov	%r12, %rdi
	mov	%rbp, %rsi
	call	flatten

	mov	%r12, %rdi
	mov	%rbp, %rsi
	movsd	8(%rsp), %xmm1
	movsd	16(%rsp), %xmm2
	lea	88(%rsp), %rdx			# qm
	lea	144(%rsp), %rcx			# qp
	call	reconstruct

	test	%rbp, %rbp
	jl	.Lmain_copy

	# hll = hybrid and (shock[c] or shock[c+1])
	xor	%edx, %edx
	test	%r14, %r14
	jz	.Lmain_hll_done
	cmpq	$0, 0(%r13,%rbp,8)
	jne	.Lmain_hll_yes
	cmpq	$0, 8(%r13,%rbp,8)
	je	.Lmain_hll_done
.Lmain_hll_yes:
	mov	$1, %edx
.Lmain_hll_done:
	lea	32(%rsp), %rdi			# prevp (left)
	lea	88(%rsp), %rsi			# qm (right)
	movsd	0(%rsp), %xmm0			# tiny
	imul	$40, %rbp, %rcx
	add	%r15, %rcx			# F = flux + 5*c
	call	riemann

	# viscosity
	movsd	24(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jp	.Lmain_visc
	je	.Lmain_copy
.Lmain_visc:
	imul	$56, %rbp, %rax
	add	%r12, %rax			# rax = cell c
	movsd	-48(%rax), %xmm0		# a.vx (cell c-1)
	subsd	8(%rax), %xmm0			# d = a.vx - b.vx
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0			# max(d, 0)
	movsd	24(%rsp), %xmm1
	mulsd	%xmm1, %xmm0			# nu
	movsd	%xmm0, 280(%rsp)

	imul	$56, %rbp, %rax
	add	%r12, %rax
	lea	-56(%rax), %rdi			# a
	lea	200(%rsp), %rsi			# ua
	call	cons

	imul	$56, %rbp, %rax
	add	%r12, %rax
	mov	%rax, %rdi			# b
	lea	240(%rsp), %rsi			# ub
	call	cons

	imul	$40, %rbp, %rax
	add	%r15, %rax			# F
	movsd	280(%rsp), %xmm1
	xor	%ecx, %ecx
.Lmain_visc_loop:
	movsd	200(%rsp,%rcx,8), %xmm0
	subsd	240(%rsp,%rcx,8), %xmm0		# ua - ub
	mulsd	%xmm1, %xmm0			# nu*(ua-ub)
	addsd	(%rax,%rcx,8), %xmm0		# plus F[v]
	movsd	%xmm0, (%rax,%rcx,8)
	inc	%rcx
	cmp	$5, %rcx
	jne	.Lmain_visc_loop

.Lmain_copy:
	# prevp = qp
	xor	%ecx, %ecx
.Lmain_copy_loop:
	movsd	144(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, 32(%rsp,%rcx,8)
	inc	%rcx
	cmp	$7, %rcx
	jne	.Lmain_copy_loop

	inc	%rbp
	cmp	%rbx, %rbp
	jle	.Lmain_loop

	add	$296, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	ni_faceflux, .-ni_faceflux

# ============================================================================
# Constants
# ============================================================================
	.section .rodata
	.balign 8
C_1:		.double 1.0
C_2:		.double 2.0
C_3:		.double 3.0
C_4:		.double 4.0
C_5:		.double 5.0
C_6:		.double 6.0
C_7:		.double 7.0
C_11:		.double 11.0
C_05:		.double 0.5
C_025:		.double 0.25
C_13_12:	.double 1.0833333333333333	# 13/12 nearest double
C_1e36:		.double 1e-36
C_1e99:		.double 1e-99
C_01:		.double 0.1
C_03:		.double 0.3
C_06:		.double 0.6
C_085:		.double 0.85
C_010:		.double 0.10
C_075:		.double 0.75
C_050:		.double 0.50

	.section .note.GNU-stack,"",@progbits
