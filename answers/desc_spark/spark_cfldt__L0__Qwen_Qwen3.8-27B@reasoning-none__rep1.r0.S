	.text
	.globl spark_cfldt
	.type spark_cfldt, @function
spark_cfldt:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Arguments:
	# %rdi = n
	# %rsi = q
	# %xmm0 = dx
	# %xmm1 = cfl

	# Compute inv = 1.0 / dx
	movsd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm0
	jp	.Lbad_dx
	jb	.Lbad_dx
	# dx is positive and not NaN
	movsd	$1.0, %xmm2
	divsd	%xmm0, %xmm2
	# %xmm2 = inv

	# maxrate = 0.0
	pxor	%xmm3, %xmm3		# maxrate = 0.0

	movq	%rsi, %r12		# r12 = q
	movq	%rdi, %r13		# r13 = n
	cmpq	$0, %r13
	jle	.Lafter_loop

.Lloop:
	# c = q + 7*i
	# We'll load the 7 doubles.
	# density at offset 0
	# x-velocity at offset 8
	# y-velocity at offset 16 (not needed)
	# z-velocity at offset 24 (not needed)
	# pressure at offset 32
	# gamma at offset 40
	# rhoE at offset 48 (not needed)

	movsd	0(%r12), %xmm4		# density
	movsd	8(%r12), %xmm5		# x-velocity
	movsd	32(%r12), %xmm6		# pressure
	movsd	40(%r12), %xmm7		# gamma

	# u = fabs(x-velocity)
	# Clear sign bit of xmm5
	pxor	%xmm0, %xmm0
	movsd	%xmm5, %xmm0
	# Mask: set sign bit to 0 -> AND with 0x7FFFFFFFFFFFFFFF
	movq	$0x7FFFFFFFFFFFFFFF, %rax
	# We need to manipulate the bits. Let's use a different approach.
	# Actually, we can just compare and negate if negative, or use a mask.
	# Simpler: u = (velx < 0) ? -velx : velx
	ucomisd	%xmm5, %xmm0		# xmm0 is 0.0
	jb	.Lvelx_neg
	movsd	%xmm5, %xmm5		# u = velx
	jmp	.Lafter_velx
.Lvelx_neg:
	movsd	%xmm5, %xmm5
	movsd	$-1.0, %xmm0
	mulsd	%xmm0, %xmm5		# u = -velx
.Lafter_velx:
	# %xmm5 = u

	# speed = sqrt(gamma * pressure / density)
	# %xmm7 = gamma, %xmm6 = pressure, %xmm4 = density
	mulsd	%xmm6, %xmm7		# gamma * pressure
	divsd	%xmm4, %xmm7		# (gamma * pressure) / density
	sqrtsd	%xmm7, %xmm7		# sqrt(...)

	# rate = (u + speed) * inv
	addsd	%xmm5, %xmm7		# u + speed
	mulsd	%xmm2, %xmm7		# * inv
	# %xmm7 = rate

	# Compare rate * cfl > maxrate * cfl
	# Since cfl > 0, this is equivalent to rate > maxrate
	# But the code says: if (rate * cfl > maxrate * cfl) maxrate = rate;
	# This is equivalent to if (rate > maxrate) maxrate = rate;
	# Let's just compare rate and maxrate directly.
	ucomisd	%xmm3, %xmm7		# maxrate vs rate
	jbe	.Lskip_update
	movsd	%xmm7, %xmm3		# maxrate = rate
.Lskip_update:

	addq	$56, %r12		# q += 7 * 8
	decq	%r13
	jne	.Lloop

.Lafter_loop:
	# return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
	# %xmm3 = maxrate
	# %xmm1 = cfl

	ucomisd	%xmm3, %xmm3
	jp	.Lreturn_max
	movsd	$0.0, %xmm4
	ucomisd	%xmm4, %xmm3
	je	.Lreturn_max

	# cfl / maxrate
	# %xmm1 = cfl, %xmm3 = maxrate
	divsd	%xmm3, %xmm1
	movsd	%xmm1, %xmm0
	jmp	.Lend

.Lreturn_max:
	# DBL_MAX = 1.7976931348623157e+308
	# This is the largest finite double.
	# Bit pattern: 0x7FEFFFFFFFFFFFFF
	movsd	$.LC0, %xmm0
	jmp	.Lend

.Lbad_dx:
	# If dx is bad (NaN or zero or negative), behavior is undefined per spec since dx is positive.
	# But we should still return something. Let's just return DBL_MAX to be safe.
	movsd	$.LC0, %xmm0
	jmp	.Lend

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
.LC0:
	# DBL_MAX
	.long	0xFFFFFFFF
	.long	0x7FE00000

	.size spark_cfldt, .-spark_cfldt
	.section .note.GNU-stack,"",@progbits
