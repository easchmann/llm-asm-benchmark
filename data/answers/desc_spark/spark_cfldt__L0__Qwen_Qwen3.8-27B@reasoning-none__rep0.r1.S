	.text
	.globl spark_cfldt
	.p2align 4
spark_cfldt:
	# long n, const double *q, double dx, double cfl
	# System V: rdi=n, rsi=q, xmm0=dx, xmm1=cfl
	# Returns double in xmm0

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	movq	%rdi, %r12     # r12 = n
	movq	%rsi, %r13     # r13 = q

	# xmm0 = dx
	# Compute inv = 1.0 / dx
	movsd	%xmm0, %xmm2
	movsd	.LC_1(%rip), %xmm3
	divsd	%xmm2, %xmm3     # xmm3 = inv = 1.0/dx

	# xmm1 = cfl
	movsd	%xmm1, %xmm4     # xmm4 = cfl

	# maxrate = 0.0
	movsd	.LC_2(%rip), %xmm5   # xmm5 = maxrate = 0.0

	# i = 0
	movq	$0, %r14

.Lloop:
	cmpq	%r12, %r14
	jge	.Lendloop

	# Compute pointer to cell i: q + 7*i*8
	# Use 64-bit arithmetic carefully
	# Since n can be large, let's use a different approach
	# Actually, let's just increment a pointer by 56 each iteration

	# First iteration: set rbx = q
	# For subsequent iterations, we'll increment by 56
	# Let's restructure: use r15 as the current cell pointer

	# Actually, let's just compute it properly
	# 7 * i * 8 = 56 * i
	# We can use mul with immediate or use a loop that increments pointer

	# Let me restructure: keep a pointer in rbx
	# On first entry to loop, we need to set rbx = q

	# Better approach: use a pointer that we increment
	# Let's initialize rbx = q before the loop and increment by 56 each time

	# But we already have r14 as i. Let me just compute the offset properly.
	# 7 * i = i * 7, then * 8 for byte offset. So offset = i * 56

	# Use 64-bit multiply
	movq	%r14, %rax
	# We want rax * 56
	# 56 = 0x38
	# We can do: rax * 56 = rax * 56
	# Use imul with 32-bit immediate: imulq $56, %rax
	imulq	$56, %rax
	addq	%r13, %rax
	movq	%rax, %rbx    # rbx = &q[7*i]

	# u = |q[7*i + 1]|
	movsd	8(%rbx), %xmm6
	andpd	.LC_3(%rip), %xmm6   # xmm6 = |u|

	# soundspeed = sqrt(gamma * pres / dens)
	# dens = q[7*i + 0]
	# pres = q[7*i + 4]
	# gamma = q[7*i + 5]
	movsd	0(%rbx), %xmm7      # dens
	movsd	32(%rbx), %xmm8     # pres
	movsd	40(%rbx), %xmm9     # gamma

	mulsd	%xmm8, %xmm9        # gamma * pres
	divsd	%xmm7, %xmm9        # (gamma * pres) / dens
	sqrtsd	%xmm9, %xmm9      # soundspeed

	# rate = (u + soundspeed) * inv
	addsd	%xmm6, %xmm9        # u + soundspeed
	mulsd	%xmm3, %xmm9        # rate

	# if (rate > maxrate) maxrate = rate
	comisd	%xmm5, %xmm9
	jbe	.Lskip
	movsd	%xmm9, %xmm5        # maxrate = rate

.Lskip:
	addq	$1, %r14
	jmp	.Lloop

.Lendloop:
	# if (maxrate != 0.0) return cfl / maxrate; else return DBL_MAX
	# maxrate is always >= 0
	# Use comisd to compare maxrate with 0.0
	comisd	.LC_2(%rip), %xmm5
	jbe	.Luse_max              # if maxrate <= 0 (i.e., maxrate == 0)

	# return cfl / maxrate
	divsd	%xmm5, %xmm4
	movsd	%xmm4, %xmm0
	leave
	ret

.Luse_max:
	movsd	.LC_4(%rip), %xmm0
	leave
	ret

	.section .rodata
	.align 8
.LC_1:
	.double	1.0
.LC_2:
	.double	0.0
.LC_3:
	.long	0x7FFFFFFF
	.long	0x7FFFFFFF
.LC_4:
	.double	1.7976931348623157e+308
	.previous
