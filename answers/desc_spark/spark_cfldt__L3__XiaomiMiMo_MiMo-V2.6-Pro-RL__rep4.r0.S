/* spark_cfldt.S
 *
 *   double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * q[] holds n cells, 7 consecutive doubles per cell:
 *   +0  density, +8 x-velocity, +16 y-velocity, +24 z-velocity,
 *   +32 pressure, +40 gamma, +48 internal energy per unit volume
 *
 * For every cell:  rate = ( |u_x| + sqrt(gamma * p / rho) ) * (1/dx)
 * The function returns cfl / max(rate) over all cells, or DBL_MAX when
 * that maximum is 0.
 *
 * System V AMD64:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl, result in xmm0.
 * Uses SSE2/AVX scalar instructions only (no AVX-512), calls nothing.
 */

	.file	"spark_cfldt.S"
	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
	.p2align 4
spark_cfldt:
	# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
	vmovdqu	.LC_abs(%rip), %xmm9		# sign-clearing mask
	vmovsd	.LC_one(%rip), %xmm2
	vdivsd	%xmm0, %xmm2, %xmm2		# xmm2 = 1.0 / dx   (kept all the way)
	vxorpd	%xmm3, %xmm3, %xmm3		# max rate, cells 0,2,4,...
	vxorpd	%xmm4, %xmm4, %xmm4		# max rate, cells 1,3,5,...

	testq	%rdi, %rdi
	jle	.Lcombine			# n <= 0  ->  max rate stays 0
	movq	%rdi, %rcx
	shrq	$1, %rcx			# number of 2-cell chunks
	je	.Ltail

	.p2align 4
.Lloop:
	# ---- load the two cells first (good memory-level parallelism) ----
	vmovsd	  0(%rsi), %xmm5		# rho0
	vmovsd	 56(%rsi), %xmm10		# rho1
	vmovsd	  8(%rsi), %xmm6		# ux0
	vmovsd	 64(%rsi), %xmm11		# ux1
	vmovsd	 32(%rsi), %xmm7		# p0
	vmovsd	 88(%rsi), %xmm12		# p1
	vmovsd	 40(%rsi), %xmm8		# gamma0
	vmovsd	 96(%rsi), %xmm13		# gamma1

	# ---- cell 0 ----
	vmulsd	%xmm8, %xmm7, %xmm7		# gamma0 * p0
	vdivsd	%xmm5, %xmm7, %xmm7		# (gamma0 * p0) / rho0
	vsqrtsd	%xmm7, %xmm7, %xmm7		# sound speed c0
	vandpd	%xmm9, %xmm6, %xmm6		# |ux0|
	vaddsd	%xmm6, %xmm7, %xmm7		# |ux0| + c0
	vmulsd	%xmm2, %xmm7, %xmm7		# rate0
	vmaxsd	%xmm7, %xmm3, %xmm3		# max0

	# ---- cell 1 ----
	vmulsd	%xmm13, %xmm12, %xmm12		# gamma1 * p1
	vdivsd	%xmm10, %xmm12, %xmm12		# (gamma1 * p1) / rho1
	vsqrtsd	%xmm12, %xmm12, %xmm12		# sound speed c1
	vandpd	%xmm9, %xmm11, %xmm11		# |ux1|
	vaddsd	%xmm11, %xmm12, %xmm12		# |ux1| + c1
	vmulsd	%xmm2, %xmm12, %xmm12		# rate1
	vmaxsd	%xmm12, %xmm4, %xmm4		# max1

	addq	$112, %rsi			# two cells  ->  2 * 7 * 8 bytes
	decq	%rcx
	jnz	.Lloop

.Ltail:
	testq	$1, %rdi
	jz	.Lcombine

	# ---- one leftover cell at rsi ----
	vmovsd	  0(%rsi), %xmm5		# rho
	vmovsd	  8(%rsi), %xmm6		# ux
	vmovsd	 32(%rsi), %xmm7		# p
	vmovsd	 40(%rsi), %xmm8		# gamma
	vmulsd	%xmm8, %xmm7, %xmm7		# gamma * p
	vdivsd	%xmm5, %xmm7, %xmm7		# (gamma * p) / rho
	vsqrtsd	%xmm7, %xmm7, %xmm7		# c
	vandpd	%xmm9, %xmm6, %xmm6		# |ux|
	vaddsd	%xmm6, %xmm7, %xmm7		# |ux| + c
	vmulsd	%xmm2, %xmm7, %xmm7		# rate
	vmaxsd	%xmm7, %xmm3, %xmm3

.Lcombine:
	vmaxsd	%xmm4, %xmm3, %xmm3		# max rate over all cells
	vxorpd	%xmm5, %xmm5, %xmm5		# +0.0
	vucomisd %xmm5, %xmm3
	je	.Lzero				# max rate == 0  ->  DBL_MAX
	vdivsd	%xmm3, %xmm1, %xmm0		# cfl / max rate
	ret

.Lzero:
	vmovsd	.LC_max(%rip), %xmm0		# DBL_MAX
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.p2align 4
.LC_abs:					# sign bit cleared in both halves
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_one:
	.quad	0x3ff0000000000000		# 1.0
.LC_max:
	.quad	0x7fefffffffffffff		# DBL_MAX

	.section	.note.GNU-stack,"",@progbits
