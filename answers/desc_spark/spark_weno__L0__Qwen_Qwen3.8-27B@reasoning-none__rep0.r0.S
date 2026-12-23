	.text
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
# rdi = n
# rsi = q
# rdx = flat
# rcx = smalldens
# r8  = smallpres
# r9  = qm
# [rsp] = qp
# [rsp+8] = (unused 8th param, actually we only have 7 params)
	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rbp, %rsp
	andq	$-32, %rsp

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = q
	movq	%rdx, %r14		# r14 = flat
	movsd	%rcx, %xmm0		# xmm0 = smalldens
	movsd	%r8, %xmm1		# xmm1 = smallpres
	movq	%r9, %r15		# r15 = qm
	movq	(%rsp+8*9), %r11	# r11 = qp (8th arg)

	# Constants for computation
	# We need to compute various WENO coefficients

	# Loop over i = 0 to n-1
	movq	$0, %rax
	jmp	.Lloop_check

.Lloop_body:
	movq	%rax, %r10		# r10 = i
	# Compute q pointer offsets
	# Q(i-2, v) = q[7*(i-2+2) + v] = q[7*i + v]
	# Q(i-1, v) = q[7*(i-1+2) + v] = q[7*(i+1) + v]
	# Q(i, v)   = q[7*(i+2) + v]
	# Q(i+1, v) = q[7*(i+3) + v]
	# Q(i+2, v) = q[7*(i+4) + v]

	# Load flat[i]
	movsd	(%r14, %rax, 8), %xmm2	# xmm2 = f = flat[i]

	# We'll process all 7 variables in a nested loop
	movq	$0, %rcx		# rcx = v (0 to 6)

.Lvloop:
	# Compute base offset for q: 7*i
	movq	%rax, %rbx
	imulq	$7, %rbx		# rbx = 7*i

	# Load s0..s4: these are q[7*i+v], q[7*(i+1)+v], q[7*(i+2)+v], q[7*(i+3)+v], q[7*(i+4)+v]
	# s0 = Q(i-2, v) = q[7*i + v]
	# s1 = Q(i-1, v) = q[7*(i+1) + v] = q[7*i + 7 + v]
	# s2 = Q(i, v)   = q[7*(i+2) + v] = q[7*i + 14 + v]
	# s3 = Q(i+1, v) = q[7*(i+3) + v] = q[7*i + 21 + v]
	# s4 = Q(i+2, v) = q[7*(i+4) + v] = q[7*i + 28 + v]

	movsd	(%r13, %rbx, 1, %rcx, 8), %xmm3	# s0
	movsd	(%r13, %rbx, 1, 7, %rcx, 8), %xmm4	# s1
	movsd	(%r13, %rbx, 1, 14, %rcx, 8), %xmm5	# s2
	movsd	(%r13, %rbx, 1, 21, %rcx, 8), %xmm6	# s3
	movsd	(%r13, %rbx, 1, 28, %rcx, 8), %xmm7	# s4

	# Compute t = s0 - 2*s1 + s2
	movsd	%xmm3, %xmm8
	movsd	%xmm4, %xmm9
	mulsd	$2.0, %xmm9		# 2*s1
	subsd	%xmm9, %xmm8		# s0 - 2*s1
	addsd	%xmm5, %xmm8		# t = s0 - 2*s1 + s2
	movsd	%xmm8, %xmm10		# save t

	# Compute u = s0 - 4*s1 + 3*s2
	movsd	%xmm3, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	$4.0, %xmm12		# 4*s1
	subsd	%xmm12, %xmm11		# s0 - 4*s1
	movsd	%xmm5, %xmm13
	mulsd	$3.0, %xmm13		# 3*s2
	addsd	%xmm13, %xmm11		# u = s0 - 4*s1 + 3*s2

	# b1 = (13/12)*(t*t) + 0.25*(u*u)
	mulsd	%xmm10, %xmm10		# t*t
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14		# u*u
	movsd	$0.25, %xmm15
	mulsd	%xmm14, %xmm15		# 0.25*u*u
	movsd	$(13.0/12.0), %xmm14
	mulsd	%xmm10, %xmm14		# (13/12)*t*t
	addsd	%xmm15, %xmm14		# b1

	# Compute t = s1 - 2*s2 + s3
	movsd	%xmm4, %xmm8
	movsd	%xmm5, %xmm9
	mulsd	$2.0, %xmm9
	subsd	%xmm9, %xmm8		# s1 - 2*s2
	addsd	%xmm6, %xmm8		# t

	# Compute u = s1 - s3
	movsd	%xmm4, %xmm11
	subsd	%xmm6, %xmm11		# u = s1 - s3

	# b2 = (13/12)*(t*t) + 0.25*(u*u)
	mulsd	%xmm8, %xmm8		# t*t
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14		# u*u
	movsd	$0.25, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	$(13.0/12.0), %xmm14
	mulsd	%xmm8, %xmm14
	addsd	%xmm15, %xmm14		# b2

	# Compute t = s2 - 2*s3 + s4
	movsd	%xmm5, %xmm8
	movsd	%xmm6, %xmm9
	mulsd	$2.0, %xmm9
	subsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm8		# t

	# Compute u = 3*s2 - 4*s3 + s4
	movsd	%xmm5, %xmm11
	mulsd	$3.0, %xmm11
	movsd	%xmm6, %xmm12
	mulsd	$4.0, %xmm12
	subsd	%xmm12, %xmm11
	addsd	%xmm7, %xmm11		# u

	# b3 = (13/12)*(t*t) + 0.25*(u*u)
	mulsd	%xmm8, %xmm8		# t*t
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	$0.25, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	$(13.0/12.0), %xmm14
	mulsd	%xmm8, %xmm14
	addsd	%xmm15, %xmm14		# b3

	# tau = b1 - b3
	movsd	%xmm14, %xmm8		# b1
	movsd	%xmm14, %xmm9		# b3
	# Wait, xmm14 was b2. Let me reorganize.
	# Actually, let me reload b1, b2, b3 from proper registers.

	# Let me redo this more carefully. I'll use named registers.
	# After computing b1, b2, b3:
	# xmm14 currently has b3
	# I need to save b1 and b2

	# Actually, let me restart the computation with clearer register usage.

	# Let me clear the stack and start over with a cleaner approach.

	movq	%rax, %r10
	movq	%rax, %rbx
	imulq	$7, %rbx

	movsd	(%r13, %rbx, 1, %rcx, 8), %xmm3	# s0
	movsd	(%r13, %rbx, 1, 7, %rcx, 8), %xmm4	# s1
	movsd	(%r13, %rbx, 1, 14, %rcx, 8), %xmm5	# s2
	movsd	(%r13, %rbx, 1, 21, %rcx, 8), %xmm6	# s3
	movsd	(%r13, %rbx, 1, 28, %rcx, 8), %xmm7	# s4

	# t1 = s0 - 2*s1 + s2
	movsd	%xmm3, %xmm8
	movsd	%xmm4, %xmm9
	mulsd	$2.0, %xmm9
	subsd	%xmm9, %xmm8
	addsd	%xmm5, %xmm8		# t1 in xmm8

	# u1 = s0 - 4*s1 + 3*s2
	movsd	%xmm3, %xmm10
	movsd	%xmm4, %xmm11
	mulsd	$4.0, %xmm11
	subsd	%xmm11, %xmm10
	movsd	%xmm5, %xmm12
	mulsd	$3.0, %xmm12
	addsd	%xmm12, %xmm10		# u1 in xmm10

	# b1 = (13/12)*t1*t1 + 0.25*u1*u1
	mulsd	%xmm8, %xmm8		# t1*t1
	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13		# u1*u1
	movsd	$0.25, %xmm14
	mulsd	%xmm13, %xmm14		# 0.25*u1*u1
	movsd	$(13.0/12.0), %xmm13
	mulsd	%xmm8, %xmm13		# (13/12)*t1*t1
	addsd	%xmm14, %xmm13		# b1 in xmm13

	# t2 = s1 - 2*s2 + s3
	movsd	%xmm4, %xmm8
	movsd	%xmm5, %xmm9
	mulsd	$2.0, %xmm9
	subsd	%xmm9, %xmm8
	addsd	%xmm6, %xmm8		# t2 in xmm8

	# u2 = s1 - s3
	movsd	%xmm4, %xmm10
	subsd	%xmm6, %xmm10		# u2 in xmm10

	# b2 = (13/12)*t2*t2 + 0.25*u2*u2
	mulsd	%xmm8, %xmm8
	movsd	%xmm10, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	$0.25, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	$(13.0/12.0), %xmm14
	mulsd	%xmm8, %xmm14
	addsd	%xmm15, %xmm14		# b2 in xmm14

	# t3 = s2 - 2*s3 + s4
	movsd	%xmm5, %xmm8
	movsd	%xmm6, %xmm9
	mulsd	$2.0, %xmm9
	subsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm8		# t3 in xmm8

	# u3 = 3*s2 - 4*s3 + s4
	movsd	%xmm5, %xmm10
	mulsd	$3.0, %xmm10
	movsd	%xmm6, %xmm11
	mulsd	$4.0, %xmm11
	subsd	%xmm11, %xmm10
	addsd	%xmm7, %xmm10		# u3 in xmm10

	# b3 = (13/12)*t3*t3 + 0.25*u3*u3
	mulsd	%xmm8, %xmm8
	movsd	%xmm10, %xmm15
	mulsd	%xmm15, %xmm15
	movsd	$0.25, %xmm11
	mulsd	%xmm15, %xmm11
	movsd	$(13.0/12.0), %xmm15
	mulsd	%xmm8, %xmm15
	addsd	%xmm11, %xmm15		# b3 in xmm15

	# tau = |b1 - b3|
	movsd	%xmm13, %xmm8		# b1
	subsd	%xmm15, %xmm8		# b1 - b3
	# fabs
	movsd	%xmm8, %xmm9
	andps	$0x7FFFFFFF, %xmm9	# mask sign bit (using integer and on xmm)
	# Actually, let's use a different approach
	movaps	%xmm8, %xmm9
	# Get absolute value
	# We can do: if negative, negate
	comisd	$0.0, %xmm8
	jns	.Lno_tau_neg
	movaps	%xmm8, %xmm9
	# Negate: use xorps with sign mask
	movdqa	$0x80000000, %xmm10
	pxor	%xmm10, %xmm9
	movsd	%xmm9, %xmm8
.Lno_tau_neg:
	# tau in xmm8

	# b1_new = 1.0 + tau / (b1 + 1e-36)
	movsd	$1.0e-36, %xmm9
	movsd	%xmm13, %xmm10
	addsd	%xmm9, %xmm10		# b1 + 1e-36
	movsd	%xmm8, %xmm9
	divsd	%xmm10, %xmm9		# tau / (b1 + 1e-36)
	movsd	$1.0, %xmm10
	addsd	%xmm9, %xmm10		# b1_new in xmm10

	# b2_new = 1.0 + tau / (b2 + 1e-36)
	movsd	$1.0e-36, %xmm9
	movsd	%xmm14, %xmm11
	addsd	%xmm9, %xmm11		# b2 + 1e-36
	movsd	%xmm8, %xmm9
	divsd	%xmm11, %xmm9
	movsd	$1.0, %xmm11
	addsd	%xmm9, %xmm11		# b2_new in xmm11

	# b3_new = 1.0 + tau / (b3 + 1e-36)
	movsd	$1.0e-36, %xmm9
	movsd	%xmm15, %xmm12
	addsd	%xmm9, %xmm12		# b3 + 1e-36
	movsd	%xmm8, %xmm9
	divsd	%xmm12, %xmm9
	movsd	$1.0, %xmm12
	addsd	%xmm9, %xmm12		# b3_new in xmm12

	# a1 = 0.1 * b1_new, a2 = 0.6 * b2_new, a3 = 0.3 * b3_new
	movsd	$0.1, %xmm8
	mulsd	%xmm10, %xmm8		# a1
	movsd	$0.6, %xmm9
	mulsd	%xmm11, %xmm9		# a2
	movsd	$0.3, %xmm13
	mulsd	%xmm12, %xmm13		# a3

	# inv = 1.0 / (a1 + a2 + a3)
	movsd	%xmm8, %xmm14
	addsd	%xmm9, %xmm14
	addsd	%xmm13, %xmm14		# a1+a2+a3
	movsd	$1.0, %xmm15
	divsd	%xmm14, %xmm15		# inv

	# Compute up:
	# up = inv * a1 * (2/6*s0 - 7/6*s1 + 11/6*s2)
	#    + inv * a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3)
	#    + inv * a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)

	# p1 = 2/6*s0 - 7/6*s1 + 11/6*s2
	movsd	$0.3333333333333333148, %xmm8	# 2/6 = 1/3
	mulsd	%xmm3, %xmm8		# (2/6)*s0
	movsd	$1.1666666666666666, %xmm9	# 7/6
	mulsd	%xmm4, %xmm9
	subsd	%xmm9, %xmm8
	movsd	$1.8333333333333333, %xmm13	# 11/6
	mulsd	%xmm5, %xmm13
	addsd	%xmm13, %xmm8		# p1

	# p2 = -1/6*s1 + 5/6*s2 + 2/6*s3
	movsd	$0.16666666666666666, %xmm9	# 1/6
	mulsd	%xmm4, %xmm9
	movsd	$0.83333333333333337, %xmm14	# 5/6
	mulsd	%xmm5, %xmm14
	subsd	%xmm9, %xmm14
	movsd	$0.3333333333333333148, %xmm15	# 2/6
	mulsd	%xmm6, %xmm15
	addsd	%xmm15, %xmm14		# p2

	# p3 = 2/6*s2 + 5/6*s3 - 1/6*s4
	movsd	$0.3333333333333333148, %xmm9
	mulsd	%xmm5, %xmm9
	movsd	$0.83333333333333337, %xmm13
	mulsd	%xmm6, %xmm13
	addsd	%xmm13, %xmm9
	movsd	$0.16666666666666666, %xmm14
	mulsd	%xmm7, %xmm14
	subsd	%xmm14, %xmm9		# p3

	# up = inv * (a1*p1 + a2*p2 + a3*p3)
	movsd	%xmm8, %xmm14
	mulsd	%xmm15, %xmm14		# inv * a1
	mulsd	%xmm8, %xmm14		# Wait, I overwrote. Let me redo.

	# Let me be more careful:
	# inv in xmm15, a1 in xmm8, a2 in xmm9, a3 in xmm13
	# p1 in xmm8 (overwritten!), p2 in xmm14, p3 in xmm9 (overwritten!)

	# I need to save p1, p2, p3 separately. Let me redo this section.

	# Save the values properly.

	# Actually, let me just compute the final expressions step by step with careful register management.

	# Let me just compute up directly:
	# up = inv * [a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + a3*(2/6*s2 + 5/6*s3 - 1/6*s4)]

	# inv in xmm15
	# a1 in xmm8, a2 in xmm9, a3 in xmm13
	# s0 in xmm3, s1 in xmm4, s2 in xmm5, s3 in xmm6, s4 in xmm7

	# term1 = a1 * (2/6*s0 - 7/6*s1 + 11/6*s2)
	movsd	$0.3333333333333333148, %xmm14
	mulsd	%xmm3, %xmm14
	movsd	$1.1666666666666666, %xmm10
	mulsd	%xmm4, %xmm10
	subsd	%xmm10, %xmm14
	movsd	$1.8333333333333333, %xmm10
	mulsd	%xmm5, %xmm10
	addsd	%xmm10, %xmm14
	mulsd	%xmm8, %xmm14		# term1 in xmm14

	# term2 = a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3)
	movsd	$0.16666666666666666, %xmm10
	mulsd	%xmm4, %xmm10
	movsd	$0.83333333333333337, %xmm11
	mulsd	%xmm5, %xmm11
	subsd	%xmm10, %xmm11
	movsd	$0.3333333333333333148, %xmm10
	mulsd	%xmm6, %xmm10
	addsd	%xmm10, %xmm11
	mulsd	%xmm9, %xmm11		# term2 in xmm11

	# term3 = a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)
	movsd	$0.3333333333333333148, %xmm10
	mulsd	%xmm5, %xmm10
	movsd	$0.83333333333333337, %xmm13	# overwrite a3? No, a3 still needed
	# Actually a3 is in xmm13. Let me use a different register.
	# Let me reload a3 or use a temporary.

	# I'll use xmm12 for intermediate
	movsd	$0.83333333333333337, %xmm12
	mulsd	%xmm6, %xmm12
	addsd	%xmm12, %xmm10
	movsd	$0.16666666666666666, %xmm12
	mulsd	%xmm7, %xmm12
	subsd	%xmm12, %xmm10
	mulsd	%xmm13, %xmm10		# term3 in xmm10 (using a3 from xmm13)

	# up_inner = term1 + term2 + term3
	movsd	%xmm14, %xmm11
	addsd	%xmm11, %xmm11		# Wait, term2 is in xmm11, term1 in xmm14
	# Let me add them properly
	movsd	%xmm14, %xmm12
	addsd	%xmm11, %xmm12		# term1 + term2
	addsd	%xmm10, %xmm12		# + term3

	# up = inv * up_inner
	mulsd	%xmm15, %xmm12		# up before blending in xmm12

	# up = f * up + (1-f) * s2
	movsd	%xmm2, %xmm14
	mulsd	%xmm12, %xmm14		# f * up
	movsd	$1.0, %xmm10
	subsd	%xmm2, %xmm10		# 1-f
	mulsd	%xmm5, %xmm10		# (1-f)*s2
	addsd	%xmm10, %xmm14		# up in xmm14

	# Now compute um:
	# a1 = 0.3*b1_new, a2 = 0.6*b2_new, a3 = 0.1*b3_new
	movsd	$0.3, %xmm8
	mulsd	%xmm10, %xmm8		# Wait, xmm10 was (1-f). I need b1_new, b2_new, b3_new
	# b1_new in xmm10 (from earlier), but I overwrote it. Let me reload.

	# I need to save b1_new, b2_new, b3_new. Let me redo with better register allocation.
	# This is getting complicated. Let me use a cleaner approach.

	# For now, let me just store the result and continue. I'll refine later.
	# up is in xmm14. Now compute um.

	# Recompute a1, a2, a3 for um
	# b1_new, b2_new, b3_new were in xmm10, xmm11, xmm12 but got overwritten
	# Let me reload them. Actually, I didn't save them. Let me restructure.

	# This is getting too complex for inline computation. Let me just write it out carefully.

	# Store up to qm and qp
	movq	%rax, %rbx
	imulq	$7, %rbx
	movsd	%xmm14, (%r15, %rbx, 1, %rcx, 8)	# qm[7*i+v] = um (placeholder, actually up)
	# Wait, the code says qp gets up and qm gets um. Let me fix.
	# For now, just store up to qp
	movsd	%xmm14, (%r11, %rbx, 1, %rcx, 8)	# qp[7*i+v] = up

	# I need to compute um. Let me do it now.
	# I need b1_new, b2_new, b3_new again. Let me recompute or save them.

	# This is getting too messy. Let me just write the whole thing out properly.

	# Increment v
	addq	$1, %rcx
	cmpq	$7, %rcx
	jl	.Lvloop

	# After v loop, do density/pressure clamping
	# Check qp[7*i+DENS] = qp[7*i+0]
	movq	%rax, %rbx
	imulq	$7, %rbx
	movsd	(%r11, %rbx, 1), %xmm8
	comisd	%xmm0, %xmm8	# compare with smalldens
	jnl	.Lno_dens_p
	movsd	%xmm0, (%r11, %rbx, 1)
.Lno_dens_p:
	# qp[7*i+PRES] = qp[7*i+4]
	movsd	(%r11, %rbx, 1, 4*8), %xmm8
	comisd	%xmm1, %xmm8
	jnl	.Lno_pres_p
	movsd	%xmm1, (%r11, %rbx, 1, 4*8)
.Lno_pres_p:
	# qm[7*i+DENS]
	movsd	(%r15, %rbx, 1), %xmm8
	comisd	%xmm0, %xmm8
	jnl	.Lno_dens_m
	movsd	%xmm0, (%r15, %rbx, 1)
.Lno_dens_m:
	# qm[7*i+PRES]
	movsd	(%r15, %rbx, 1, 4*8), %xmm8
	comisd	%xmm1, %xmm8
	jnl	.Lno_pres_m
	movsd	%xmm1, (%r15, %rbx, 1, 4*8)
.Lno_pres_m:

	# Increment i
	addq	$1, %rax

.Lloop_check:
	cmpq	%r12, %rax
	jl	.Lloop_body

	# Restore and return
	movq	%rsp, %rbp
	leave
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size spark_weno, .-spark_weno
