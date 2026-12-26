	.text
	.globl ni_flattening
	.type ni_flattening, @function
ni_flattening:
	# rdi = n
	# rsi = q
	# rdx = flat
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rdi, %r12
	movq %rsi, %r13
	movq %rdx, %r14
	# r12 = n, r13 = q, r14 = flat

	# Load constants into XMM registers
	# 1e-99
	movsd .LCPI0, %xmm0
	# 0.85
	movsd .LCPI1, %xmm1
	# 0.10
	movsd .LCPI2, %xmm2
	# 0.75
	movsd .LCPI3, %xmm3
	# 0.50
	movsd .LCPI4, %xmm4
	# 1.0
	movsd .LCPI5, %xmm5

	movq %r12, %rcx
	jmp .Lloop_check

.Lloop_body:
	movq %r12, %rax
	# rax = i
	# Compute offsets into q
	# q + 7*(i+2)+v where v is the field index
	# We need:
	# p[i-1]: cell i-1, field 4 (pressure)
	# p[i+1]: cell i+1, field 4
	# p[i-2]: cell i-2, field 4
	# p[i+2]: cell i+2, field 4
	# gamma[i]: cell i, field 5
	# p[i]: cell i, field 4
	# u[i-1]: cell i-1, field 1 (x-velocity) -- wait, let me re-read
	# Actually the problem says:
	# d1 <- |p[i+1] - p[i-1]|
	# d2 <- |p[i+2] - p[i-2]|
	# b <- d1 / max(d2, 1e-99)
	# z <- d1 / (gamma[i] * p[i])
	# a <- max(0, min(1, (0.85 - b) / 0.10))
	# f <- 1
	# if u[i+1] < u[i]:
	#     f <- max(a, min(1, (0.75 - z) / 0.50))
	# flat[i] <- min(1, f)
	#
	# Wait, the problem says "u and gamma are the pressure, x-velocity and adiabatic index"
	# Let me re-read: "p, u and gamma are the pressure, x-velocity and adiabatic index of a cell."
	# So p = pressure (field 4), u = x-velocity (field 1), gamma = adiabatic index (field 5)
	#
	# Actually wait, let me re-read the field order:
	# density, x-velocity, y-velocity, z-velocity, pressure, adiabatic index (gamma), internal energy
	# So:
	# field 0: density
	# field 1: x-velocity (u)
	# field 2: y-velocity
	# field 3: z-velocity
	# field 4: pressure (p)
	# field 5: adiabatic index (gamma)
	# field 6: internal energy
	#
	# So:
	# p[i] = q[7*(i+2)+4]
	# u[i] = q[7*(i+2)+1]
	# gamma[i] = q[7*(i+2)+5]

	# Compute base offset for cell i: 7*(i+2)*8 = 56*(i+2)
	# For cell i: offset = 56*(i+2)
	# For cell i-1: offset = 56*(i+1)
	# For cell i+1: offset = 56*(i+3)
	# For cell i-2: offset = 56*i
	# For cell i+2: offset = 56*(i+4)

	# Let's compute these offsets
	# i is in %r12

	# offset for cell i: 56*(i+2)
	leaq 2(%r12), %rax
	imulq $56, %rax
	movq %rax, %rbx
	# rbx = 56*(i+2), base for cell i

	# p[i] at q + rbx + 32 (4*8)
	movsd 32(%r13, %rbx, 1), %xmm6
	# gamma[i] at q + rbx + 40 (5*8)
	movsd 40(%r13, %rbx, 1), %xmm7

	# offset for cell i-1: 56*(i+1)
	leaq 1(%r12), %rax
	imulq $56, %rax
	movq %rax, %r15
	# p[i-1] at q + r15 + 32
	movsd 32(%r13, %r15, 1), %xmm8
	# u[i] is not needed here, we need u[i+1] and u[i]
	# Actually we need u[i+1] < u[i]
	# u[i] at q + rbx + 8 (1*8)
	movsd 8(%r13, %rbx, 1), %xmm9

	# offset for cell i+1: 56*(i+3)
	leaq 3(%r12), %rax
	imulq $56, %rax
	movq %rax, %r15
	# p[i+1] at q + r15 + 32
	movsd 32(%r13, %r15, 1), %xmm10
	# u[i+1] at q + r15 + 8
	movsd 8(%r13, %r15, 1), %xmm11

	# offset for cell i-2: 56*i
	movq %r12, %rax
	imulq $56, %rax
	movq %rax, %r15
	# p[i-2] at q + r15 + 32
	movsd 32(%r13, %r15, 1), %xmm12

	# offset for cell i+2: 56*(i+4)
	leaq 4(%r12), %rax
	imulq $56, %rax
	movq %rax, %r15
	# p[i+2] at q + r15 + 32
	movsd 32(%r13, %r15, 1), %xmm13

	# Now compute:
	# d1 = |p[i+1] - p[i-1]|
	# xmm10 = p[i+1], xmm8 = p[i-1]
	subsd %xmm8, %xmm10
	movsd %xmm10, %xmm14
	# Take absolute value
	andpd .Labs_mask, %xmm14

	# d2 = |p[i+2] - p[i-2]|
	# xmm13 = p[i+2], xmm12 = p[i-2]
	subsd %xmm12, %xmm13
	movsd %xmm13, %xmm15
	andpd .Labs_mask, %xmm15

	# b = d1 / max(d2, 1e-99)
	# xmm0 = 1e-99
	maxsd %xmm0, %xmm15
	divsd %xmm15, %xmm14
	# xmm14 = b

	# z = d1 / (gamma[i] * p[i])
	# Need d1 again
	movsd %xmm10, %xmm14
	andpd .Labs_mask, %xmm14
	# gamma[i]*p[i]
	mulsd %xmm7, %xmm6
	# xmm6 = gamma[i] * p[i]
	divsd %xmm6, %xmm14
	# xmm14 = z

	# a = max(0, min(1, (0.85 - b) / 0.10))
	# b is in... we overwrote xmm14. Let me reorganize.
	# Let me restart with clearer register usage.

	# Clear and restart
	# I'll use a different approach - recompute as needed

	# Let me be more careful with register allocation
	# xmm6 = p[i]
	# xmm7 = gamma[i]
	# xmm8 = p[i-1]
	# xmm9 = u[i]
	# xmm10 = p[i+1]
	# xmm11 = u[i+1]
	# xmm12 = p[i-2]
	# xmm13 = p[i+2]

	# d1 = |p[i+1] - p[i-1]|
	subsd %xmm8, %xmm10
	movsd %xmm10, %xmm14
	andpd .Labs_mask, %xmm14
	# xmm14 = d1

	# d2 = |p[i+2] - p[i-2]|
	subsd %xmm12, %xmm13
	movsd %xmm13, %xmm15
	andpd .Labs_mask, %xmm15
	# xmm15 = d2

	# b = d1 / max(d2, 1e-99)
	movsd %xmm15, %xmm12
	maxsd %xmm0, %xmm12
	movsd %xmm14, %xmm13
	divsd %xmm12, %xmm13
	# xmm13 = b

	# z = d1 / (gamma[i] * p[i])
	movsd %xmm14, %xmm12
	mulsd %xmm7, %xmm6
	divsd %xmm6, %xmm12
	# xmm12 = z

	# a = max(0, min(1, (0.85 - b) / 0.10))
	# (0.85 - b) / 0.10
	movsd %xmm1, %xmm11
	subsd %xmm13, %xmm11
	movsd %xmm2, %xmm14
	divsd %xmm14, %xmm11
	# xmm11 = (0.85 - b) / 0.10

	# min(1, xmm11)
	movsd %xmm5, %xmm13
	minsd %xmm11, %xmm13
	# xmm13 = min(1, (0.85-b)/0.10)

	# max(0, xmm13)
	# Use andpd with a mask that has sign bit clear, or use max with 0
	# maxsd with 0: if xmm13 is negative, max(0, xmm13) = 0
	# We can use andpd with a mask that clears the sign bit, then if it was negative the result is 0
	# Actually, maxsd 0, xmm13: compare with 0
	# Simpler: use minsd and maxsd
	# max(0, x) can be done by: if x < 0 then 0 else x
	# Using SSE: maxsd %xmm5 (which is 1.0)... no we want 0
	# Let me load 0.0
	# Actually, I can use: 
	# movapd %xmm0, %xmm11  (0.0)
	# maxsd %xmm11, %xmm13
	# But xmm0 was 1e-99. Let me use a different approach.
	# I'll use the sign bit: andpd with 0x7FFFFFFFFFFFFFFF
	# If the number is negative, this makes it a small positive denormal or 0? No.
	# Better to just use maxsd with an explicit 0.

	# Let me save 0.0 somewhere
	# I'll just compute it
	movsd .LCPI6, %xmm11  # 0.0
	maxsd %xmm11, %xmm13
	# xmm13 = a

	# f = 1
	movsd %xmm5, %xmm10  # 1.0

	# if u[i+1] < u[i]:
	# u[i+1] in xmm11? No, I overwrote it. Let me reload.
	# Actually xmm9 = u[i], xmm11 was u[i+1] but I overwrote it.
	# Let me reload u[i+1]
	# u[i+1] is at the same location as before
	# r15 still has the offset for cell i+1? No, I reused it.
	# Let me just compare the original values. I still have xmm9 = u[i].
	# I need u[i+1]. Let me reload it.

	# Actually, let me check: I set xmm11 = u[i+1] initially, then overwrote it.
	# Let me reload.
	# The offset for cell i+1 is 56*(i+3). Let me recompute.
	leaq 3(%r12), %rax
	imulq $56, %rax
	movsd 8(%r13, %rax, 1), %xmm11

	# Compare u[i+1] < u[i]
	# xmm11 = u[i+1], xmm9 = u[i]
	# ucpd or comisd
	comisd %xmm9, %xmm11
	jae .Lno_update
	# u[i+1] < u[i] is true

	# f = max(a, min(1, (0.75 - z) / 0.50))
	# a is in xmm13
	# z is in xmm12
	# (0.75 - z) / 0.50
	movsd %xmm3, %xmm11
	subsd %xmm12, %xmm11
	movsd %xmm4, %xmm14
	divsd %xmm14, %xmm11
	# xmm11 = (0.75 - z) / 0.50

	# min(1, xmm11)
	movsd %xmm5, %xmm14
	minsd %xmm11, %xmm14
	# xmm14 = min(1, (0.75-z)/0.50)

	# max(a, xmm14)
	maxsd %xmm13, %xmm14
	# xmm14 = f
	movsd %xmm14, %xmm10

.Lno_update:
	# flat[i] = min(1, f)
	# f is in xmm10
	movsd %xmm5, %xmm11
	minsd %xmm10, %xmm11
	# xmm11 = flat[i]

	# Store to flat[i]
	# flat[i] is at flat + i*8
	movq %r12, %rax
	imulq $8, %rax
	movsd %xmm11, (%r14, %rax, 1)

.Lloop_check:
	# Increment i
	addq $1, %r12
	cmpq %rcx, %r12
	jl .Lloop_body

	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	popq %rbp
	ret

	.align 8
.LPI0:
	.long 0x0, 0x0
	.long 0x0, 0x4468B63BC009F7A0  # 1e-99
.LPI1:
	.long 0x0, 0x0
	.long 0x0, 0x3FE58B9000000000  # 0.85
.LPI2:
	.long 0x0, 0x0
	.long 0x0, 0x3FB999999999999A  # 0.10
.LPI3:
	.long 0x0, 0x0
	.long 0x0, 0x3FE8000000000000  # 0.75
.LPI4:
	.long 0x0, 0x0
	.long 0x0, 0x3FE0000000000000  # 0.50
.LPI5:
	.long 0x0, 0x0
	.long 0x0, 0x3FF0000000000000  # 1.0
.LPI6:
	.long 0x0, 0x0
	.long 0x0, 0x0              # 0.0
.Labs_mask:
	.long 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.size ni_flattening, .-ni_flattening

	.section .rodata
.LCPI0:
	.long 0x0, 0x0
	.long 0x0, 0x4468B63BC009F7A0
.LCPI1:
	.long 0x0, 0x0
	.long 0x0, 0x3FE58B9000000000
.LCPI2:
	.long 0x0, 0x0
	.long 0x0, 0x3FB999999999999A
.LCPI3:
	.long 0x0, 0x0
	.long 0x0, 0x3FE8000000000000
.LCPI4:
	.long 0x0, 0x0
	.long 0x0, 0x3FE0000000000000
.LCPI5:
	.long 0x0, 0x0
	.long 0x0, 0x3FF0000000000000
.LCPI6:
	.long 0x0, 0x0
	.long 0x0, 0x0
	.text
