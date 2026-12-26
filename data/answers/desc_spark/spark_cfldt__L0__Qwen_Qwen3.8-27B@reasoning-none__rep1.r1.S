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
	movd	%xmm5, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movd	%rax, %xmm5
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
	# This is the largest finite double.
	# Bit pattern: 0x7FEFFFFFFFFFFFFF
	movl	$0x7FEFFFFF, %eax        # lower 32 bits
	movl	$0xFFFF, %ebx            # upper 32 bits: 0x7FE0
	# Wait, DBL_MAX is 0x7FEFFFFFFFFFFFFF
	# Let me construct it properly.
	# 0x7FEFFFFFFFFFFFFF
	# Lower 32: 0xFFFFFFFF
	# Upper 32: 0x7FE0
	movl	$0xFFFFFFFF, %eax
	movl	$0x7FE0, %ebx
	packssdw	%xmm5, %xmm5
	# This is getting complicated. Let me use a different approach.
	# Load from a constant in the data section.
	movq	$.LC0, %rax
	movq	(%rax), %xmm0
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

	.size spark_cfldt, .-spark_cfldt
	.section .note.GNU-stack,"",@progbits
