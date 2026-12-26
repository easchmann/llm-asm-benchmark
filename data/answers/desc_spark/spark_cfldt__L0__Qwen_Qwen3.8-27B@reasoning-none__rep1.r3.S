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
	movsd	%xmm0, %xmm2
	movl	$0x3FF00000, %eax        # 1.0 as integer bits
	movd	%eax, %xmm0
	divsd	%xmm2, %xmm0
	# %xmm0 = inv

	# maxrate = 0.0
	pxor	%xmm3, %xmm3            # maxrate = 0.0

	movq	%rsi, %r12              # r12 = q
	movq	%rdi, %r13              # r13 = n
	cmpq	$0, %r13
	jle	.Lafter_loop

.Lloop:
	# c = q + 7*i
	# Load the needed doubles.
	# density at offset 0
	# x-velocity at offset 8
	# pressure at offset 32
	# gamma at offset 40

	movsd	0(%r12), %xmm4          # density
	movsd	8(%r12), %xmm5          # x-velocity
	movsd	32(%r12), %xmm6         # pressure
	movsd	40(%r12), %xmm7         # gamma

	# u = fabs(x-velocity)
	# Use the bit mask approach: AND with 0x7FFFFFFFFFFFFFFF
	movq	%xmm5, %rax
	andq	$-9223372036854775808, %rax   # 0x8000000000000000 in two's complement
	notq	%rax
	andq	%rax, %rax  # This is wrong, let me redo
	# Actually, let me use a different approach:
	# Just use the absolute value instruction or mask properly
	# Let me use: and with 0x7FFFFFFFFFFFFFFF
	movq	%xmm5, %rax
	# We need to mask off the sign bit (bit 63)
	# 0x7FFFFFFFFFFFFFFF = -1 in signed? No.
	# 0x7FFFFFFFFFFFFFFF as signed is 9223372036854775807
	andq	$9223372036854775807, %rax   # AND with 0x7FFFFFFFFFFFFFFF
	movq	%rax, %xmm5
	# %xmm5 = u (absolute value)

	# speed = sqrt(gamma * pressure / density)
	# %xmm7 = gamma, %xmm6 = pressure, %xmm4 = density
	mulsd	%xmm6, %xmm7            # gamma * pressure
	divsd	%xmm4, %xmm7            # (gamma * pressure) / density
	sqrtsd	%xmm7, %xmm7           # sqrt(...)

	# rate = (u + speed) * inv
	addsd	%xmm5, %xmm7            # u + speed
	mulsd	%xmm0, %xmm7            # * inv
	# %xmm7 = rate

	# Compare rate * cfl > maxrate * cfl
	# Since cfl > 0, this is equivalent to rate > maxrate
	# Let's just compare rate and maxrate directly.
	ucomisd	%xmm3, %xmm7          # maxrate vs rate
	jbe	.Lskip_update
	movsd	%xmm7, %xmm3            # maxrate = rate
.Lskip_update:

	addq	$56, %r12                # q += 7 * 8
	decq	%r13
	jne	.Lloop

.Lafter_loop:
	# return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
	# %xmm3 = maxrate
	# %xmm1 = cfl

	# Check if maxrate is 0.0
	ucomisd	%xmm3, %xmm3
	jp	.Lreturn_max
	movl	$0, %eax
	movd	%eax, %xmm4
	ucomisd	%xmm4, %xmm3
	je	.Lreturn_max

	# cfl / maxrate
	# %xmm1 = cfl, %xmm3 = maxrate
	divsd	%xmm3, %xmm1
	movsd	%xmm1, %xmm0
	jmp	.Lend

.Lreturn_max:
	# DBL_MAX = 1.7976931348623157e+308
	# Bit pattern: 0x7FEFFFFFFFFFFFFF
	movq	$.LC0, %rax
	movsd	(, %rax), %xmm0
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
	.align 8
.LC0:
	.long	0xFFFFFFFF
	.long	0x7FE00000

	.section .note.GNU-stack,"",@progbits
