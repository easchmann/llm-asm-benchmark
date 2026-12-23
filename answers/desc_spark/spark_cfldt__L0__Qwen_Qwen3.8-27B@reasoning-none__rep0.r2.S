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

	# Initialize pointer rbx = q
	movq	%r13, %rbx

	# Loop counter: use r14 as index, or we can just use a counter
	# Let's use r14 = n (decrementing counter) or just check i < n
	# We'll use r14 as the current index starting from 0
	movq	$0, %r14

.Lloop:
	cmpq	%r12, %r14
	jge	.Lendloop

	# Cell pointer is in rbx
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

	# if (rate * cfl > maxrate * cfl) maxrate = rate
	# Since cfl > 0, this is equivalent to rate > maxrate
	comisd	%xmm5, %xmm9
	jbe	.Lskip
	movsd	%xmm9, %xmm5        # maxrate = rate

.Lskip:
	# Advance pointer to next cell
	addq	$56, %rbx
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
