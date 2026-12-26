	.file	"spark_cfldt.S"
	.globl spark_cfldt
	.type spark_cfldt, @function

spark_cfldt:
	# Args: %rdi=n, %rsi=q, %xmm0=dx, %xmm1=cfl
	# Return: %xmm0

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save n and q
	movq	%rdi, %rbx
	movq	%rsi, %r12

	# Save cfl and compute lambda * cfl
	movsd	%xmm1, %xmm2		# %xmm2 = cfl
	movsd	%xmm0, %xmm3		# %xmm3 = dx
	movsd	.LC_1, %xmm4		# 1.0
	divsd	%xmm3, %xmm4		# %xmm4 = 1/dx
	mulsd	%xmm2, %xmm4		# %xmm4 = cfl / dx

	# R_star = 0.0
	pxor	%xmm1, %xmm1

	# Loop
	movq	$0, %r13
	jmp	.Ltest

.Lbody:
	# r13 = i
	movq	%r13, %r15
	shlq	$3, %r15
	subq	%r13, %r15		# r15 = 7*i
	leaq	(%r12, %r15, 8), %r14	# &q[7*i]

	movsd	(%r14), %xmm5		# rho
	movsd	8(%r14), %xmm6		# u
	movsd	32(%r14), %xmm7		# p
	movsd	40(%r14), %xmm0		# gamma

	# |u|
	movsd	%xmm6, %xmm8
	andpd	.Lmask_abs, %xmm8

	# a^2 = gamma * p / rho
	mulsd	%xmm7, %xmm0
	divsd	%xmm5, %xmm0

	# a = sqrt(a^2)
	sqrtsd	%xmm0, %xmm0

	# s = |u| + a
	addsd	%xmm0, %xmm8

	# R = s * (cfl/dx)
	mulsd	%xmm4, %xmm8		# %xmm8 = R

	# if R > R_star: R_star = R
	ucomisd	%xmm1, %xmm8
	jbe	.Lnext

	movsd	%xmm8, %xmm1

.Lnext:
	addq	$1, %r13

.Ltest:
	cmpq	%rbx, %r13
	jne	.Lbody

	# Check if R_star == 0
	pxor	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm1
	jz	.Lret_max

	# return cfl / R_star
	divsd	%xmm1, %xmm2
	movsd	%xmm2, %xmm0
	jmp	.Lend

.Lret_max:
	movsd	.Ldbl_max, %xmm0

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_cfldt, .-spark_cfldt

	.section .rodata
	.align 8
.LC_1:
	.long	0x00000000
	.long	0x3ff00000
.Lmask_abs:
	.long	0x7fffffffffffffff
	.long	0xffffffff
	.align 8
.Ldbl_max:
	.long	0xffffffff
	.long	0x7fefffff

	.text
