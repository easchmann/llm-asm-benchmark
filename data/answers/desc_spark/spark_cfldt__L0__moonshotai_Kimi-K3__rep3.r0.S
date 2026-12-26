	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   n   : %rdi
#   q   : %rsi
#   dx  : %xmm0
#   cfl : %xmm1
#
# Cell layout (7 doubles = 56 bytes):
#   +0  DENS, +8 VELX, +16 VELY, +24 VELZ, +32 PRES, +40 GAMC, +48 RHOE

spark_cfldt:
	movsd	.Lone(%rip), %xmm2	# xmm2 = 1.0
	divsd	%xmm0, %xmm2		# xmm2 = inv = 1.0 / dx
	xorpd	%xmm3, %xmm3		# xmm3 = maxrate = 0.0
	xorpd	%xmm4, %xmm4		# xmm4 = maxrate * cfl = 0.0
	testq	%rdi, %rdi
	jle	.Lfinish		# degenerate n <= 0
	movq	%rdi, %rcx		# rcx = remaining cell count
	movsd	.Labsmask(%rip), %xmm8	# low-lane absolute-value mask

.Lcell_loop:
	movsd	8(%rsi), %xmm5		# xmm5 = velx
	andpd	%xmm8, %xmm5		# xmm5 = u = |velx|

	movsd	40(%rsi), %xmm6		# xmm6 = gamma
	mulsd	32(%rsi), %xmm6		# xmm6 = gamma * pres
	divsd	(%rsi), %xmm6		# xmm6 = gamma * pres / dens
	sqrtsd	%xmm6, %xmm6		# xmm6 = sound speed
	addsd	%xmm5, %xmm6		# xmm6 = u + sound speed
	mulsd	%xmm2, %xmm6		# xmm6 = rate = (...) * inv

	movapd	%xmm6, %xmm7
	mulsd	%xmm1, %xmm7		# xmm7 = rate * cfl

	ucomisd	%xmm4, %xmm7		# compare (rate*cfl) vs (maxrate*cfl)
	jbe	.Lno_update		# not strictly greater (or NaN): keep old
	movapd	%xmm6, %xmm3		# maxrate = rate
	movapd	%xmm7, %xmm4		# cached maxrate * cfl
.Lno_update:
	addq	$56, %rsi		# advance to next cell
	decq	%rcx
	jne	.Lcell_loop

.Lfinish:
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm3		# maxrate != 0.0 ?
	jp	.Ldivide		# NaN counts as != 0.0 (C semantics)
	je	.Lret_dblmax		# maxrate == 0.0
.Ldivide:
	movapd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0		# return cfl / maxrate
	ret
.Lret_dblmax:
	movsd	.Ldblmax(%rip), %xmm0	# return DBL_MAX
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.p2align	3
.Lone:
	.double	1.0
.Labsmask:
	.quad	0x7fffffffffffffff
.Ldblmax:
	.quad	0x7fefffffffffffff	# DBL_MAX

	.section	.note.GNU-stack,"",@progbits
