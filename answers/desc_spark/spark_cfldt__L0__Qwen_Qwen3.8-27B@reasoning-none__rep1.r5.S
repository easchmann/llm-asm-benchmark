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

	# Arguments (System V):
	# %rdi = n
	# %rsi = q
	# %xmm0 = dx
	# %xmm1 = cfl

	# Save cfl in a register we won't clobber
	movsd	%xmm1, %xmm2          # %xmm2 = cfl

	# Compute inv = 1.0 / dx
	movsd	%xmm0, %xmm3
	movl	$0x3FF00000, %eax      # 1.0 in double bit pattern
	movd	%eax, %xmm0
	divsd	%xmm3, %xmm0          # %xmm0 = inv

	# maxrate = 0.0
	pxor	%xmm1, %xmm1          # %xmm1 = maxrate = 0.0

	movq	%rsi, %r12            # r12 = q
	movq	%rdi, %r13            # r13 = n
	cmpq	$0, %r13
	jle	.Lafter_loop

.Lloop:
	# Load the needed doubles from cell
	# density at offset 0
	# x-velocity at offset 8
	# pressure at offset 32
	# gamma at offset 40

	movsd	0(%r12), %xmm4       # density
	movsd	8(%r12), %xmm5       # x-velocity
	movsd	32(%r12), %xmm6      # pressure
	movsd	40(%r12), %xmm7      # gamma

	# u = fabs(x-velocity)
	# Clear the sign bit of the double
	movq	%xmm5, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm5
	# %xmm5 = u (absolute value)

	# speed = sqrt(gamma * pressure / density)
	mulsd	%xmm6, %xmm7         # gamma * pressure
	divsd	%xmm4, %xmm7         # (gamma * pressure) / density
	sqrtsd	%xmm7, %xmm7        # sqrt(...)

	# rate = (u + speed) * inv
	addsd	%xmm5, %xmm7         # u + speed
	mulsd	%xmm0, %xmm7         # * inv
	# %xmm7 = rate

	# if (rate > maxrate) maxrate = rate
	ucomisd	%xmm1, %xmm7
	jbe	.Lskip_update
	movsd	%xmm7, %xmm1         # maxrate = rate
.Lskip_update:

	addq	$56, %r12            # q += 7 * 8 = 56
	decq	%r13
	jne	.Lloop

.Lafter_loop:
	# return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
	# %xmm1 = maxrate
	# %xmm2 = cfl

	# Check if maxrate is zero
	ucomisd	%xmm1, %xmm1
	jp	.Lreturn_max           # NaN check (shouldn't happen but safe)

	# Compare maxrate with 0.0
	pxor	%xmm3, %xmm3         # 0.0
	ucomisd	%xmm3, %xmm1
	je	.Lreturn_max

	# cfl / maxrate
	divsd	%xmm1, %xmm2         # %xmm2 = cfl / maxrate
	movsd	%xmm2, %xmm0
	jmp	.Lend

.Lreturn_max:
	# DBL_MAX = 1.7976931348623157e+308
	# Bit pattern: 0x7FEFFFFFFFFFFFFF
	movl	$0xFFFFFFFF, %eax
	movl	$0x7FE00000, %edx
	movq	%rax, %xmm0
	jmp	.Lend

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .note.GNU-stack,"",@progbits
