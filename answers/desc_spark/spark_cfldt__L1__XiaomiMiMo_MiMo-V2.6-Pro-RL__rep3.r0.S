/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * System V AMD64 calling convention:
 *   %rdi  = n
 *   %rsi  = q                 (7 doubles per cell)
 *   %xmm0 = dx
 *   %xmm1 = cfl
 *   result returned in %xmm0
 *
 * Per cell i the 7 doubles are:
 *   [7i+0] rho   [7i+1] u_x   [7i+2] u_y   [7i+3] u_z
 *   [7i+4] p     [7i+5] gamma [7i+6] e
 *
 * Byte offsets inside a cell (cell size = 56 bytes):
 *   rho @ 0,  u_x @ 8,  p @ 32,  gamma @ 40
 *
 * rate(i) = (|u_x| + sqrt(gamma*p/rho)) * (1/dx)
 * result  = (maxrate != 0) ? cfl/maxrate : DBL_MAX
 */

	.file	"spark_cfldt.S"

	.section	.rodata
	.align	16
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.Lone:
	.double	1.0
.Ldbl_max:
	.quad	0x7fefffffffffffff		/* DBL_MAX */

	.text
	.p2align 4
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	movsd	%xmm1, %xmm7			# %xmm7 = cfl
	movsd	.Lone(%rip), %xmm1
	divsd	%xmm0, %xmm1			# %xmm1 = 1 / dx
	pxor	%xmm2, %xmm2			# %xmm2 = maxrate = 0
	movq	%rsi, %rax			# %rax = running pointer over q
	movq	%rdi, %rdx			# %rdx = remaining cells

	testq	%rdx, %rdx
	jle	.Ldone				# n <= 0 -> maxrate stays 0
	cmpq	$2, %rdx
	jl	.Ltail

	.p2align 4
.Lloop2:
	/* ---- first cell of the pair ---- */
	movsd	(%rax), %xmm3			# rho
	movsd	8(%rax), %xmm4			# u_x
	movsd	32(%rax), %xmm5			# p
	movsd	40(%rax), %xmm6			# gamma
	mulsd	%xmm5, %xmm6			# gamma * p
	divsd	%xmm3, %xmm6			# gamma * p / rho
	sqrtsd	%xmm6, %xmm6			# sqrt(gamma*p/rho)
	andpd	.Labs_mask(%rip), %xmm4		# |u_x|
	addsd	%xmm4, %xmm6			# |u_x| + sqrt(...)
	mulsd	%xmm1, %xmm6			# rate = ... * (1/dx)
	maxsd	%xmm6, %xmm2			# maxrate = max(maxrate, rate)

	/* ---- second cell of the pair ---- */
	movsd	56(%rax), %xmm3			# rho
	movsd	64(%rax), %xmm4			# u_x
	movsd	88(%rax), %xmm5			# p
	movsd	96(%rax), %xmm6			# gamma
	mulsd	%xmm5, %xmm6
	divsd	%xmm3, %xmm6
	sqrtsd	%xmm6, %xmm6
	andpd	.Labs_mask(%rip), %xmm4
	addsd	%xmm4, %xmm6
	mulsd	%xmm1, %xmm6
	maxsd	%xmm6, %xmm2

	addq	$112, %rax			# 2 cells * 56 bytes
	subq	$2, %rdx
	cmpq	$2, %rdx
	jge	.Lloop2

	testq	%rdx, %rdx
	jle	.Ldone

	.p2align 4
.Ltail:
	movsd	(%rax), %xmm3			# rho
	movsd	8(%rax), %xmm4			# u_x
	movsd	32(%rax), %xmm5			# p
	movsd	40(%rax), %xmm6			# gamma
	mulsd	%xmm5, %xmm6			# gamma * p
	divsd	%xmm3, %xmm6			# gamma * p / rho
	sqrtsd	%xmm6, %xmm6			# sqrt(...)
	andpd	.Labs_mask(%rip), %xmm4		# |u_x|
	addsd	%xmm4, %xmm6			# |u_x| + sqrt(...)
	mulsd	%xmm1, %xmm6			# * (1/dx)
	maxsd	%xmm6, %xmm2			# maxrate = max(maxrate, rate)

	addq	$56, %rax
	decq	%rdx
	jg	.Ltail

.Ldone:
	movq	%xmm2, %rcx
	testq	%rcx, %rcx			# maxrate == 0 (accounting for -0.0)?
	je	.Lzero_rate
	divsd	%xmm2, %xmm7			# cfl / maxrate
	movapd	%xmm7, %xmm0
	ret

.Lzero_rate:
	movsd	.Ldbl_max(%rip), %xmm0		# DBL_MAX
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.note.GNU-stack,"",@progbits
