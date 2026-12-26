	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

// void spark_shockdetect(long n, const double *q, double tiny, long *shock)
// rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	// Save tiny in xmm15
	movsd	%xmm0, %xmm15

	// i = 0
	xorl	%r14d, %r14d

	// r13 = q base
	movq	%rsi, %r13

	// r15 = n-1
	movq	%rdi, %r15
	decq	%r15

.Lloop_start:
	cmpq	%r15, %r14
	jg	.Ldone

	// Compute base addresses
	// cell i-1: q + 56*i
	// cell i:   q + 56*i + 56
	// cell i+1: q + 56*i + 112
	movq	%r14, %rbx
	imulq	$56, %rbx
	leaq	(%r13,%rbx), %r8
	leaq	56(%r8), %r9
	leaq	112(%r8), %r10

	// Load pressures: offset 32
	movsd	32(%r8), %xmm0		// p[i-1]
	movsd	32(%r9), %xmm1		// p[i]
	movsd	32(%r10), %xmm2		// p[i+1]

	// Condition 1: |p[i+1]-p[i-1]| >= min(p[i-1],p[i],p[i+1])
	movsd	%xmm2, %xmm3
	subsd	%xmm0, %xmm3		// p[i+1] - p[i-1]
	andpd	.Labs_mask(%rip), %xmm3	// abs

	movsd	%xmm0, %xmm4
	minsd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4		// min pressure

	comisd	%xmm4, %xmm3
	jb	.Lsetzero		// if diff < min, condition1 fails

	// Condition 2:
	// (u[i+1] - u[i-1])/2 <= -0.1 * cmin
	// where cmin = min(sqrt(gamma*p/rho_eff)), rho_eff = max(rho, tiny)

	// Load densities (offset 0)
	movsd	0(%r8), %xmm5		// rho[i-1]
	movsd	0(%r9), %xmm6		// rho[i]
	movsd	0(%r10), %xmm7		// rho[i+1]

	// Load gammas (offset 40)
	movsd	40(%r8), %xmm8		// gamma[i-1]
	movsd	40(%r9), %xmm9		// gamma[i]
	movsd	40(%r10), %xmm10	// gamma[i+1]

	// rho_eff = max(rho, tiny)
	movsd	%xmm15, %xmm11
	maxsd	%xmm5, %xmm11		// rho_eff[i-1]
	movsd	%xmm15, %xmm12
	maxsd	%xmm6, %xmm12		// rho_eff[i]
	movsd	%xmm15, %xmm13
	maxsd	%xmm7, %xmm13		// rho_eff[i+1]

	// c[i-1] = sqrt(gamma[i-1]*p[i-1] / rho_eff[i-1])
	mulsd	%xmm0, %xmm8
	divsd	%xmm11, %xmm8
	sqrtsd	%xmm8, %xmm8		// c[i-1]

	// c[i]
	mulsd	%xmm1, %xmm9
	divsd	%xmm12, %xmm9
	sqrtsd	%xmm9, %xmm9		// c[i]

	// c[i+1]
	mulsd	%xmm2, %xmm10
	divsd	%xmm13, %xmm10
	sqrtsd	%xmm10, %xmm10		// c[i+1]

	// cmin = min(c[i-1], c[i], c[i+1])
	minsd	%xmm9, %xmm8
	minsd	%xmm10, %xmm8		// cmin in xmm8

	// Load x-velocities (offset 8)
	movsd	8(%r8), %xmm0		// u[i-1]
	movsd	8(%r10), %xmm1		// u[i+1]
	subsd	%xmm0, %xmm1		// u[i+1] - u[i-1]
	mulsd	.Lhalf(%rip), %xmm1	// half_diff = (u[i+1]-u[i-1])*0.5

	// -0.1 * cmin
	movsd	.Lneg0p1(%rip), %xmm0
	mulsd	%xmm0, %xmm8		// -0.1*cmin

	// Check half_diff <= -0.1*cmin -> if -0.1*cmin < half_diff, fail
	comisd	%xmm1, %xmm8
	jb	.Lsetzero		// jump if -0.1*cmin < half_diff

	// Both conditions hold -> shock[i] = 1
	movq	$1, (%rdx,%r14,8)
	jmp	.Lnext

.Lsetzero:
	movq	$0, (%rdx,%r14,8)

.Lnext:
	incq	%r14
	jmp	.Lloop_start

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
	.align 16
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lhalf:
	.double	0.5
.Lneg0p1:
	.double	-0.1
	.text
