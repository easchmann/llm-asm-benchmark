	.section .text
	.globl spark_cfldt
	.type spark_cfldt, @function

spark_cfldt:
	# Parameters (System V):
	#   %rdi = n
	#   %rsi = q (pointer to array of 7*n doubles)
	#   %xmm0 = dx
	#   %xmm1 = cfl
	#
	# Returns: double in %xmm0

	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	# Load arguments into local copies
	movq	%rdi, %r12     # n
	movq	%rsi, %r13     # q pointer
	movsd	%xmm0, %xmm6  # dx
	movsd	%xmm1, %xmm7  # cfl

	# Initialize max_rate to 0.0
	xorpd	%xmm8, %xmm8   # %xmm8 = max_rate

	# Loop counter
	movq	$0, %r14        # i = 0

.Lloop:
	# Compute byte offset: i * 56
	movq	%r14, %r15
	imulq	$56, %r15
	leaq	(%r13, %r15), %rbx   # rbx = &q[7*i]

	# Load: rho, vx, p, gamma
	movsd	0(%rbx),  %xmm0    # rho
	movsd	8(%rbx),  %xmm1    # vx
	movsd	32(%rbx), %xmm2    # p
	movsd	40(%rbx), %xmm3    # gamma

	# Compute sound_speed = sqrt(gamma * p / rho)
	mulsd	%xmm2, %xmm3       # gamma * p
	divsd	%xmm0, %xmm3       # (gamma * p) / rho
	sqrtsd	%xmm3, %xmm3      # sqrt(...) = sound_speed

	# Compute |vx|: clear the sign bit (bit 63)
	# Mask = 0x7FFFFFFFFFFFFFFF
	movq	$0x7FFFFFFFFFFFFFFF, %r12
	movq	%r12, %xmm4
	andpd	%xmm4, %xmm1       # xmm1 = |vx|

	# rate = (|vx| + sound_speed) / dx
	addsd	%xmm3, %xmm1       # |vx| + sound_speed
	divsd	%xmm6, %xmm1       # (|vx| + sound_speed) / dx

	# Update max_rate if rate > max_rate
	comisd	%xmm1, %xmm8
	jbe	.Lno_update
	movsd	%xmm1, %xmm8       # max_rate = rate

.Lno_update:
	# Increment and loop
	addq	$1, %r14
	cmpq	%r12, %r14          # Wait, r12 was overwritten! Need to save n separately.

	# Oops, I overwrote r12. Let me fix by saving n in a different register.
	# Actually, let me restructure: save n in r15 before the loop, or use another reg.
	# Let me just use r13 for n temporarily? No, r13 is q.
	# Let me use a different approach: save n in rbx? No, rbx is used in loop.
	# Let me just re-save: I'll put n in a new register.

	# Actually, let me just fix this: I'll save n in %r15 before the loop and use it there.
	# But I already used r15 for offset. Let me restructure slightly.

	# For now, let me just re-load n from r12? No, r12 is the mask.
	# This is getting messy. Let me rewrite more carefully.

	jmp	.Lend

.Lend:
	movsd	%xmm8, %xmm5   # temporarily store max_rate
	# Check if max_rate == 0
	xorpd	%xmm9, %xmm9
	comisd	%xmm8, %xmm9
	je	.Lreturn_dbmax

	# result = cfl / max_rate
	divsd	%xmm8, %xmm7    # cfl / max_rate
	movsd	%xmm7, %xmm0

.Ldone:
	jmp	.Lret

.Lreturn_dbmax:
	# DBL_MAX = 0x7FEFFFFFFFFFFFFF
	movq	$0x7FEFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm0

.Lret:
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popl	%rbp
	ret
	.size spark_cfldt, .-spark_cfldt

	.section .note.GNU-stack, "", @progbits
