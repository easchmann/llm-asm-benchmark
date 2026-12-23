/* spark_shockdetect.S
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny (tau), rdx = shock
 *
 * Cell j (j >= -1) occupies q + 56*(j+1); field offsets within a cell:
 *   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e
 *
 * c_j = sqrt(gamma_j * p_j / max(rho_j, tau))
 * shock[i] = 1 iff |0.5*(p_{i+1}-p_{i-1})| >= 0.5*min(p's)
 *               && 0.5*(u_{i+1}-u_{i-1}) <= -0.1*min(c's)
 *
 * Leaf function; only caller-saved registers are used; no calls.
 */
	.text
	.p2align	4
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	vmovsd	.LChalf(%rip), %xmm14	# 0.5
	vmovsd	.LCneg01(%rip), %xmm13	# -0.1 (as double)
	vmovaps	%xmm0, %xmm15		# tau = tiny
	movq	%rsi, %r8		# r8 -> cell i-1; starts at cell -1

	# c[-1] -> xmm8
	vmovsd	0(%r8), %xmm1		# rho
	vmaxsd	%xmm15, %xmm1, %xmm1	# max(rho, tau)
	vmovsd	32(%r8), %xmm2		# p
	vmovsd	40(%r8), %xmm3		# gamma
	vmulsd	%xmm3, %xmm2, %xmm2	# gamma*p
	vdivsd	%xmm1, %xmm2, %xmm2
	vsqrtsd	%xmm2, %xmm2, %xmm8

	# c[0] -> xmm9
	vmovsd	56(%r8), %xmm1
	vmaxsd	%xmm15, %xmm1, %xmm1
	vmovsd	88(%r8), %xmm2
	vmovsd	96(%r8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vdivsd	%xmm1, %xmm2, %xmm2
	vsqrtsd	%xmm2, %xmm2, %xmm9

	xorl	%ecx, %ecx		# i = 0
	.p2align	4
.Lloop:
	# r8 points at cell i-1: cell i at +56, cell i+1 at +112
	# c[i+1] -> xmm10  (rho +112, p +144, gamma +152)
	vmovsd	112(%r8), %xmm1
	vmaxsd	%xmm15, %xmm1, %xmm1
	vmovsd	144(%r8), %xmm2
	vmovsd	152(%r8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vdivsd	%xmm1, %xmm2, %xmm2
	vsqrtsd	%xmm2, %xmm2, %xmm10

	# p_min = min(p[i-1], p[i], p[i+1]) -> xmm4
	vmovsd	32(%r8), %xmm4
	vminsd	88(%r8), %xmm4, %xmm4
	vminsd	144(%r8), %xmm4, %xmm4

	# c_min = min(c[i-1], c[i], c[i+1]) -> xmm5
	vmovaps	%xmm8, %xmm5
	vminsd	%xmm9, %xmm5, %xmm5
	vminsd	%xmm10, %xmm5, %xmm5

	# D = 0.5*(u[i+1] - u[i-1]) -> xmm7
	vmovsd	120(%r8), %xmm7
	vsubsd	8(%r8), %xmm7, %xmm7
	vmulsd	%xmm14, %xmm7, %xmm7

	# G = |0.5*(p[i+1] - p[i-1])| -> xmm11
	vmovsd	144(%r8), %xmm11
	vsubsd	32(%r8), %xmm11, %xmm11
	vmulsd	%xmm14, %xmm11, %xmm11
	vandpd	.LCabs(%rip), %xmm11, %xmm11

	# thresholds
	vmulsd	%xmm14, %xmm4, %xmm12	# 0.5 * p_min
	vmulsd	%xmm13, %xmm5, %xmm1	# -0.1 * c_min

	xorl	%eax, %eax
	vcomisd	%xmm12, %xmm11		# G >= 0.5*p_min ?
	setae	%al
	xorl	%r9d, %r9d
	vcomisd	%xmm1, %xmm7		# D <= -0.1*c_min ?
	setbe	%r9b
	andq	%r9, %rax		# both conditions -> 1, else 0
	movq	%rax, (%rdx,%rcx,8)

	# slide the c window and advance
	vmovaps	%xmm9, %xmm8
	vmovaps	%xmm10, %xmm9
	addq	$56, %r8
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lloop
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	4
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align	3
.LChalf:
	.quad	0x3fe0000000000000	#  0.5
.LCneg01:
	.quad	0xbfb999999999999a	# -0.1

	.section	.note.GNU-stack,"",@progbits
