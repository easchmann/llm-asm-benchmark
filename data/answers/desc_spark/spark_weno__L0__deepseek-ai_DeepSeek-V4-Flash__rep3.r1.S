	.globl spark_weno
	.text

spark_weno:
	# Save callee-saved registers
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp      # alignment

	# Arguments:
	# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres
	# rcx = qm, r8 = qp

	movq %rdi, %r15    # n in r15
	movq %rsi, %r12    # q in r12
	movq %rdx, %r13    # flat in r13
	movq %rcx, %r14    # qm in r14
	movq %r8, %rbx     # qp in rbx

	# Broadcast small constants
	movsd %xmm0, %xmm11   # smalldens in xmm11
	movsd %xmm1, %xmm12   # smallpres in xmm12

	# Set up constants
	movsd .LC0, %xmm0     # 2.0
	movsd .LC1, %xmm1     # -4.0
	movsd .LC2, %xmm2     # 3.0
	movsd .LC3, %xmm3     # 13.0/12.0
	movsd .LC4, %xmm4     # 0.25
	movsd .LC5, %xmm5     # 1.0
	movsd .LC6, %xmm6     # 1e-36
	movsd .LC7, %xmm7     # 0.1
	movsd .LC8, %xmm8     # 0.6
	movsd .LC9, %xmm9     # 0.3
	movsd .LC10, %xmm10   # 1.0/6.0
	movsd .LC11, %xmm15   # -1.0/6.0

	xorq %r9, %r9        # i = 0
.Louter_loop:
	cmpq %r15, %r9
	jge .Lend

	# Load flat[i] into xmm14
	movsd (%r13,%r9,8), %xmm14

	# For each variable v = 0..6
	xorl %r10d, %r10d    # v = 0
.Lv_loop:
	# Compute base offset for q: 7*(i+2) + v
	movq %r9, %rax
	imulq $7, %rax
	addq $14, %rax
	addq %r10, %rax
	# Now rax = 7*(i+2)+v

	# Load s0, s1, s2, s3, s4
	# s0 = q[rax-14], s1 = q[rax-7], s2 = q[rax], s3 = q[rax+7], s4 = q[rax+14]
	leaq -14(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm0   # s0
	leaq -7(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm1   # s1
	leaq 0(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm2   # s2
	leaq 7(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm3   # s3
	leaq 14(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm4   # s4

	# Compute t1 = s0 - 2*s1 + s2
	movapd %xmm0, %xmm5
	movapd %xmm1, %xmm6
	addsd %xmm1, %xmm6          # 2*s1
	subsd %xmm6, %xmm5          # s0 - 2*s1
	addsd %xmm2, %xmm5          # t1 in xmm5

	# Compute u1 = s0 - 4*s1 + 3*s2
	movapd %xmm0, %xmm6
	movapd %xmm1, %xmm7
	mulsd .LC1, %xmm7           # -4*s1
	addsd %xmm7, %xmm6          # s0 - 4*s1
	movapd %xmm2, %xmm7
	mulsd .LC2, %xmm7           # 3*s2
	addsd %xmm7, %xmm6          # u1 in xmm6

	# Compute b1 = 13/12 * t1^2 + 0.25 * u1^2
	movapd %xmm5, %xmm7
	mulsd %xmm5, %xmm7          # t1^2
	mulsd .LC3, %xmm7           # 13/12 * t1^2
	movapd %xmm6, %xmm8
	mulsd %xmm6, %xmm8          # u1^2
	mulsd .LC4, %xmm8           # 0.25 * u1^2
	addsd %xmm7, %xmm8          # b1 in xmm8

	# Compute t2 = s1 - 2*s2 + s3
	movapd %xmm1, %xmm5
	movapd %xmm2, %xmm6
	addsd %xmm2, %xmm6          # 2*s2
	subsd %xmm6, %xmm5          # s1 - 2*s2
	addsd %xmm3, %xmm5          # t2 in xmm5

	# Compute u2 = s1 - s3
	movapd %xmm1, %xmm6
	subsd %xmm3, %xmm6          # u2 in xmm6

	# Compute b2 = 13/12 * t2^2 + 0.25 * u2^2
	movapd %xmm5, %xmm7
	mulsd %xmm5, %xmm7          # t2^2
	mulsd .LC3, %xmm7           # 13/12 * t2^2
	movapd %xmm6, %xmm8
	mulsd %xmm6, %xmm8          # u2^2
	mulsd .LC4, %xmm8           # 0.25 * u2^2
	addsd %xmm7, %xmm8          # b2 in xmm8

	# Compute t3 = s2 - 2*s3 + s4
	movapd %xmm2, %xmm5
	movapd %xmm3, %xmm6
	addsd %xmm3, %xmm6          # 2*s3
	subsd %xmm6, %xmm5          # s2 - 2*s3
	addsd %xmm4, %xmm5          # t3 in xmm5

	# Compute u3 = 3*s2 - 4*s3 + s4
	movapd %xmm2, %xmm6
	mulsd .LC2, %xmm6           # 3*s2
	movapd %xmm3, %xmm7
	mulsd .LC1, %xmm7           # -4*s3
	addsd %xmm7, %xmm6
	addsd %xmm4, %xmm6          # u3 in xmm6

	# Compute b3 = 13/12 * t3^2 + 0.25 * u3^2
	movapd %xmm5, %xmm7
	mulsd %xmm5, %xmm7          # t3^2
	mulsd .LC3, %xmm7           # 13/12 * t3^2
	movapd %xmm6, %xmm8
	mulsd %xmm6, %xmm8          # u3^2
	mulsd .LC4, %xmm8           # 0.25 * u3^2
	addsd %xmm7, %xmm8          # b3 in xmm8

	# Save b1, b2, b3 to stack for later
	movapd %xmm8, %xmm15        # save b3
	# Now b1 in xmm8 (from earlier), b2 in xmm8 (overwritten), need to keep
	# Actually redo: we have b1 in xmm8 from earlier (before b2 computation), but now overwritten
	# Let's store b1, b2, b3 to stack
	subq $24, %rsp
	movsd %xmm8, 0(%rsp)        # store b3 (since we just computed it)
	# Need to recompute b1 and b2 or store them earlier
	# Better: store each as we compute
	# This is getting messy; let's just recompute from scratch in a cleaner way

	# Cleaner approach: just recompute b1, b2, b3 without saving
	# We'll store temporary values on stack

	# Since we have all original s values in xmm0-xmm4 still intact
	# (we used xmm5-xmm15 for temps, xmm0-xmm4 untouched)

	# Recompute b1
	movapd %xmm0, %xmm5
	movapd %xmm1, %xmm6
	addsd %xmm1, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm2, %xmm5          # t1
	movapd %xmm0, %xmm6
	movapd %xmm1, %xmm7
	mulsd .LC1, %xmm7
	addsd %xmm7, %xmm6
	movapd %xmm2, %xmm7
	mulsd .LC2, %xmm7
	addsd %xmm7, %xmm6          # u1
	movapd %xmm5, %xmm7
	mulsd %xmm5, %xmm7
	mulsd .LC3, %xmm7
	movapd %xmm6, %xmm8
	mulsd %xmm6, %xmm8
	mulsd .LC4, %xmm8
	addsd %xmm7, %xmm8          # b1
	movsd %xmm8, 0(%rsp)        # store b1

	# Recompute b2
	movapd %xmm1, %xmm5
	movapd %xmm2, %xmm6
	addsd %xmm2, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm3, %xmm5          # t2
	movapd %xmm1, %xmm6
	subsd %xmm3, %xmm6          # u2
	movapd %xmm5, %xmm7
	mulsd %xmm5, %xmm7
	mulsd .LC3, %xmm7
	movapd %xmm6, %xmm8
	mulsd %xmm6, %xmm8
	mulsd .LC4, %xmm8
	addsd %xmm7, %xmm8          # b2
	movsd %xmm8, 8(%rsp)        # store b2

	# Recompute b3
	movapd %xmm2, %xmm5
	movapd %xmm3, %xmm6
	addsd %xmm3, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm4, %xmm5          # t3
	movapd %xmm2, %xmm6
	mulsd .LC2, %xmm6
	movapd %xmm3, %xmm7
	mulsd .LC1, %xmm7
	addsd %xmm7, %xmm6
	addsd %xmm4, %xmm6          # u3
	movapd %xmm5, %xmm7
	mulsd %xmm5, %xmm7
	mulsd .LC3, %xmm7
	movapd %xmm6, %xmm8
	mulsd %xmm6, %xmm8
	mulsd .LC4, %xmm8
	addsd %xmm7, %xmm8          # b3
	movsd %xmm8, 16(%rsp)       # store b3

	# Now load b1, b2, b3
	movsd 0(%rsp), %xmm0        # b1
	movsd 8(%rsp), %xmm1        # b2
	movsd 16(%rsp), %xmm2       # b3

	# Compute tau = |b1 - b3|
	movapd %xmm0, %xmm3
	subsd %xmm2, %xmm3
	movapd %xmm3, %xmm4
	andpd .LC_abs_mask(%rip), %xmm4   # tau in xmm4

	# Compute b1' = 1 + tau / (b1 + 1e-36)
	movapd %xmm0, %xmm5
	addsd .LC6, %xmm5
	movapd %xmm4, %xmm6
	divsd %xmm5, %xmm6
	addsd .LC5, %xmm6           # b1' in xmm6

	# Compute b2' = 1 + tau / (b2 + 1e-36)
	movapd %xmm1, %xmm5
	addsd .LC6, %xmm5
	movapd %xmm4, %xmm7
	divsd %xmm5, %xmm7
	addsd .LC5, %xmm7           # b2' in xmm7

	# Compute b3' = 1 + tau / (b3 + 1e-36)
	movapd %xmm2, %xmm5
	addsd .LC6, %xmm5
	movapd %xmm4, %xmm8
	divsd %xmm5, %xmm8
	addsd .LC5, %xmm8           # b3' in xmm8

	# Compute up
	# a1 = 0.1*b1', a2 = 0.6*b2', a3 = 0.3*b3'
	movapd %xmm6, %xmm0
	mulsd .LC7, %xmm0           # a1
	movapd %xmm7, %xmm1
	mulsd .LC8, %xmm1           # a2
	movapd %xmm8, %xmm2
	mulsd .LC9, %xmm2           # a3

	# inv = 1.0 / (a1+a2+a3)
	movapd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm2, %xmm3
	movapd %xmm3, %xmm4
	movapd .LC5, %xmm5
	divsd %xmm4, %xmm5          # inv in xmm5

	# Restore s0,s1,s2,s3,s4 from earlier (still in xmm0-xmm4? No, we clobbered)
	# We need to reload them from q
	# Recompute base offset
	movq %r9, %rax
	imulq $7, %rax
	addq $14, %rax
	addq %r10, %rax

	leaq -14(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm0  # s0
	leaq -7(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm1  # s1
	leaq 0(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm2  # s2
	leaq 7(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm3  # s3
	leaq 14(%rax), %rcx
	movsd (%r12,%rcx,8), %xmm4  # s4

	# Compute up = inv*a1*(2/6*s0 + -7/6*s1 + 11/6*s2)
	#          + inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3)
	#          + inv*a3*(2/6*s2 + 5/6*s3 + -1/6*s4)
	movapd %xmm0, %xmm9
	mulsd .LC10, %xmm9          # (2/6)*s0
	movapd %xmm1, %xmm10
	mulsd .LC11, %xmm10         # (-1/6)*s1  (we need -7/6, but we'll use -1/6*7)
	# Actually let's use 1/6 constants: -7/6 = -7*(1/6) = -7*.LC10
	movapd %xmm1, %xmm10
	mulsd .LC10, %xmm10         # (1/6)*s1
	mulsd .LC0, %xmm10          # 7*(1/6)*s1? No, .LC0=2.0, wrong
	# Let's use direct constants: we have 1/6 in xmm10, so -7/6 = -7*(1/6)
	# Need a constant for 7
	movsd .LC12, %xmm13         # 7.0
	movapd %xmm1, %xmm10
	mulsd .LC10, %xmm10         # (1/6)*s1
	mulsd %xmm13, %xmm10        # 7*(1/6)*s1 = (7/6)*s1
	# sign flip later

	# This is getting complex; let's just use literal numbers
	# Use 1/6 = .LC10
	movapd %xmm0, %xmm9
	mulsd .LC10, %xmm9
	addsd %xmm9, %xmm9          # 2/6*s0

	movapd %xmm1, %xmm10
	mulsd .LC10, %xmm10         # 1/6*s1
	mulsd .LC0, %xmm10          # 2/6*s1 (not -7/6)
	# For -7/6, do: (1/6)*(-7)*s1
	movsd .LC13, %xmm13         # -7.0
	movapd %xmm1, %xmm10
	mulsd .LC10, %xmm10         # 1/6*s1
	mulsd %xmm13, %xmm10        # -7/6*s1
	addsd %xmm10, %xmm9         # 2/6*s0 - 7/6*s1

	movapd %xmm2, %xmm10
	mulsd .LC10, %xmm10         # 1/6*s2
	movsd .LC14, %xmm13         # 11.0
	mulsd %xmm13, %xmm10        # 11/6*s2
	addsd %xmm10, %xmm9         # term1 = 2/6*s0 - 7/6*s1 + 11/6*s2

	mulsd %xmm5, %xmm9          # inv*term1
	mulsd %xmm0, %xmm9          # inv*a1*term1

	# term2 = -1/6*s1 + 5/6*s2 + 2/6*s3
	movapd %xmm1, %xmm10
	mulsd .LC11, %xmm10         # -1/6*s1
	movapd %xmm2, %xmm11
	mulsd .LC10, %xmm11         # 1/6*s2
	movsd .LC15, %xmm13         # 5.0
	mulsd %xmm13, %xmm11        # 5/6*s2
	addsd %xmm10, %xmm11
	movapd %xmm3, %xmm10
	mulsd .LC10, %xmm10         # 1/6*s3
	addsd %xmm10, %xmm11        # term2
	mulsd %xmm5, %xmm11
	mulsd %xmm1, %xmm11         # inv*a2*term2
	addsd %xmm11, %xmm9

	# term3 = 2/6*s2 + 5/6*s3 - 1/6*s4
	movapd %xmm2, %xmm10
	mulsd .LC10, %xmm10
	addsd %xmm10, %xmm10        # 2/6*s2
	movapd %xmm3, %xmm11
	mulsd .LC10, %xmm11
	movsd .LC15, %xmm13         # 5.0
	mulsd %xmm13, %xmm11        # 5/6*s3
	addsd %xmm10, %xmm11
	movapd %xmm4, %xmm10
	mulsd .LC11, %xmm10         # -1/6*s4
	addsd %xmm10, %xmm11        # term3
	mulsd %xmm5, %xmm11
	mulsd %xmm2, %xmm11         # inv*a3*term3
	addsd %xmm11, %xmm9         # up before blend

	# up = f*up + (1-f)*s2
	movapd %xmm9, %xmm10
	mulsd %xmm14, %xmm10        # f*up
	movapd .LC5, %xmm11
	subsd %xmm14, %xmm11        # 1-f
	mulsd %xmm2, %xmm11         # (1-f)*s2
	addsd %xmm10, %xmm11        # up in xmm11
	movapd %xmm11, %xmm12       # save up in xmm12

	# Now compute um similarly with a1=0.3*b1', a2=0.6*b2', a3=0.1*b3'
	movapd %xmm6, %xmm0
	mulsd .LC9, %xmm0           # 0.3*b1' -> a1
	movapd %xmm7, %xmm1
	mulsd .LC8, %xmm1           # 0.6*b2' -> a2
	movapd %xmm8, %xmm2
	mulsd .LC7, %xmm2           # 0.1*b3' -> a3

	movapd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm2, %xmm3
	movapd .LC5, %xmm5
	divsd %xmm3, %xmm5          # inv for um

	# um = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2)
	#    + inv*a2*(2/6*s1 + 5/6*s2 - 1/6*s3)
	#    + inv*a3*(11/6*s2 - 7/6*s3 + 2/6*s4)

	# term1
	movapd %xmm0, %xmm9         # s0 still in xmm0 (we haven't reloaded? We have s0 in xmm0 from earlier)
	# Actually we still have s0-s4 in xmm0-xmm4
	movapd %xmm0, %xmm9
	mulsd .LC11, %xmm9          # -1/6*s0
	movapd %xmm1, %xmm10
	mulsd .LC10, %xmm10         # 1/6*s1
	movsd .LC15, %xmm13         # 5.0
	mulsd %xmm13, %xmm10        # 5/6*s1
	addsd %xmm9, %xmm10
	movapd %xmm2, %xmm9
	mulsd .LC10, %xmm9          # 1/6*s2 (but xmm10=5/6*s1, we need 2/6*s2)
	addsd %xmm10, %xmm9         # but wrong: need 2/6*s2
	# Let's do term1 properly:
	movapd %xmm0, %xmm9
	mulsd .LC11, %xmm9          # -1/6*s0
	movapd %xmm1, %xmm10
	mulsd .LC10, %xmm10
	movsd .LC15, %xmm13
	mulsd %xmm13, %xmm10        # 5/6*s1
	addsd %xmm9, %xmm10
	movapd %xmm2, %xmm9
	mulsd .LC10, %xmm9
	addsd %xmm9, %xmm9          # 2/6*s2
	addsd %xmm10, %xmm9         # term1
	mulsd %xmm5, %xmm9
	mulsd %xmm0, %xmm9          # inv*a1*term1

	# term2
	movapd %xmm1, %xmm10
	mulsd .LC10, %xmm10
	addsd %xmm10, %xmm10        # 2/6*s1
	movapd %xmm2, %xmm11
	mulsd .LC10, %xmm11
	movsd .LC15, %xmm13
	mulsd %xmm13, %xmm11        # 5/6*s2
	addsd %xmm10, %xmm11
	movapd %xmm3, %xmm10
	mulsd .LC11, %xmm10         # -1/6*s3
	addsd %xmm10, %xmm11        # term2
	mulsd %xmm5, %xmm11
	mulsd %xmm1, %xmm11         # inv*a2*term2
	addsd %xmm11, %xmm9

	# term3
	movapd %xmm2, %xmm10
	mulsd .LC10, %xmm10
	movsd .LC14, %xmm13         # 11.0
	mulsd %xmm13, %xmm10        # 11/6*s2
	movapd %xmm3, %xmm11
	mulsd .LC10, %xmm11
	movsd .LC13, %xmm13         # -7.0
	mulsd %xmm13, %xmm11        # -7/6*s3
	addsd %xmm10, %xmm11
	movapd %xmm4, %xmm10
	mulsd .LC10, %xmm10
	addsd %xmm10, %xmm10        # 2/6*s4
	addsd %xmm10, %xmm11        # term3
	mulsd %xmm5, %xmm11
	mulsd %xmm2, %xmm11         # inv*a3*term3
	addsd %xmm11, %xmm9         # um before blend

	# um = f*um + (1-f)*s2
	movapd %xmm9, %xmm10
	mulsd %xmm14, %xmm10        # f*um
	movapd .LC5, %xmm11
	subsd %xmm14, %xmm11        # 1-f
	mulsd %xmm2, %xmm11         # (1-f)*s2
	addsd %xmm10, %xmm11        # um in xmm11

	# Check (up-s2)*(s2-um) <= 0
	movapd %xmm12, %xmm0        # up
	subsd %xmm2, %xmm0          # up-s2
	movapd %xmm2, %xmm1
	subsd %xmm11, %xmm1         # s2-um
	mulsd %xmm0, %xmm1          # product
	# Check if <=0
	xorps %xmm0, %xmm0
	comisd %xmm0, %xmm1
	jbe .Ldo_blend

	# If product <= 0
	movapd %xmm2, %xmm12        # up = s2
	movapd %xmm2, %xmm11        # um = s2

.Ldo_blend:
	# Store qp[7*i+v] = up, qm[7*i+v] = um
	movq %r9, %rax
	imulq $7, %rax
	addq %r10, %rax
	leaq (%rbx,%rax,8), %rcx
	movsd %xmm12, (%rcx)        # qp[7*i+v] = up
	leaq (%r14,%rax,8), %rcx
	movsd %xmm11, (%rcx)        # qm[7*i+v] = um

	# Restore stack space from b1,b2,b3 (24 bytes)
	addq $24, %rsp

	# Next v
	incl %r10d
	cmpl $7, %r10d
	jl .Lv_loop

	# Apply density/pressure clamps for cell i
	movq %r9, %rax
	imulq $7, %rax
	# DENS = 0, PRES = 4
	# qp[7*i+0]
	leaq (%rbx,%rax,8), %rcx
	movsd (%rcx), %xmm0
	comisd %xmm11, %xmm0        # compare with smalldens
	jae .Lskip_qp_dens
	movsd %xmm11, (%rcx)
.Lskip_qp_dens:
	# qp[7*i+4]
	leaq 4(%rbx,%rax,8), %rcx
	movsd (%rcx), %xmm0
	comisd %xmm12, %xmm0        # compare with smallpres
	jae .Lskip_qp_pres
	movsd %xmm12, (%rcx)
.Lskip_qp_pres:
	# qm[7*i+0]
	leaq (%r14,%rax,8), %rcx
	movsd (%rcx), %xmm0
	comisd %xmm11, %xmm0
	jae .Lskip_qm_dens
	movsd %xmm11, (%rcx)
.Lskip_qm_dens:
	# qm[7*i+4]
	leaq 4(%r14,%rax,8), %rcx
	movsd (%rcx), %xmm0
	comisd %xmm12, %xmm0
	jae .Lskip_qm_pres
	movsd %xmm12, (%rcx)
.Lskip_qm_pres:

	# Next i
	incq %r9
	jmp .Louter_loop

.Lend:
	# restore
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.section .rodata
.LC0: .double 2.0
.LC1: .double -4.0
.LC2: .double 3.0
.LC3: .double 1.0833333333333333
.LC4: .double 0.25
.LC5: .double 1.0
.LC6: .double 1e-36
.LC7: .double 0.1
.LC8: .double 0.6
.LC9: .double 0.3
.LC10: .double 0.16666666666666666
.LC11: .double -0.16666666666666666
.LC12: .double 7.0
.LC13: .double -7.0
.LC14: .double 11.0
.LC15: .double 5.0
.LC_abs_mask: .quad 0x7fffffffffffffff
