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

	// Save tiny in xmm15 (callee-saved? no, but we'll keep it in a register)
	movsd	%xmm0, %xmm15

	// n cells: loop i = 0 to n-1
	xorl	%r14d, %r14d		// i = 0

	// Load q base address
	movq	%rsi, %r13

	// Precompute loop end
	movq	%rdi, %r15
	decq	%r15			// n-1

	// Check if n==1 (edge case)
	cmpq	$1, %rdi
	jne	.Lloop_start
	// If n==1: only cell 0, requires cells -1 and 1, both exist in q (guards)
	// Process normally

.Lloop_start:
	cmpq	%r15, %r14
	jg	.Ldone

	// Compute indices for i-1, i, i+1
	// q offset = 7*(idx+1) * 8 bytes = 56*(idx+1)
	// For i-1: idx = i-1, q offset = 56*i
	// For i: idx = i, q offset = 56*(i+1)
	// For i+1: idx = i+1, q offset = 56*(i+2)

	leaq	(%r13,%r14,8), %rax	// base offset for i-1 (multiply by 8 later)
	shlq	$3, %rax		// 8*(i-1+1)*8? No, need careful
	// Better: compute offsets explicitly
	movq	%r14, %rcx
	shlq	$3, %rcx		// 8*i
	addq	%r13, %rcx		// q + 8*i = &q[7*(i-1+1)*?]
	// Wait: q layout: cell j data starts at q[7*(j+1)*8] bytes. So:
	// cell i-1 data: q + 7*i*8 = q + 56*i
	// cell i data:   q + 7*(i+1)*8 = q + 56*i + 56
	// cell i+1 data: q + 7*(i+2)*8 = q + 56*i + 112

	movq	%r14, %rbx
	imulq	$56, %rbx
	leaq	(%r13,%rbx), %r8	// base for cell i-1
	leaq	56(%r8), %r9		// base for cell i
	leaq	112(%r8), %r10		// base for cell i+1

	// Load pressures: p[i-1], p[i], p[i+1] (offset 4*8 = 32)
	movsd	32(%r8), %xmm0		// p[i-1]
	movsd	32(%r9), %xmm1		// p[i]
	movsd	32(%r10), %xmm2		// p[i+1]

	// Condition 1: |p[i+1] - p[i-1]| / 2 >= 0.5 * min(p[i-1], p[i], p[i+1])
	// Equivalent: |p[i+1] - p[i-1]| >= min(...)
	// Compute diff
	movsd	%xmm2, %xmm3
	subsd	%xmm0, %xmm3		// p[i+1] - p[i-1]
	// abs
	andpd	.Labs_mask(%rip), %xmm3	// use 64-bit sign mask

	// Compute min of three pressures
	movsd	%xmm0, %xmm4
	minsd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4

	// Compare diff >= min
	comisd	%xmm4, %xmm3
	jb	.Lsetzero		// if diff < min, condition1 fails

	// Condition 2:
	// |u[i+1] - u[i-1]| / 2 <= -0.1 * cmin
	// where u = x-velocity (offset 1*8 = 8), c = sound speed = sqrt(gamma*p/rho)
	// rho used = max(density, tiny)

	// Load densities: rho[i-1], rho[i], rho[i+1] (offset 0)
	movsd	0(%r8), %xmm5		// rho[i-1]
	movsd	0(%r9), %xmm6		// rho[i]
	movsd	0(%r10), %xmm7		// rho[i+1]

	// Load gamma: gamma[i-1], gamma[i], gamma[i+1] (offset 5*8 = 40)
	movsd	40(%r8), %xmm8		// gamma[i-1]
	movsd	40(%r9), %xmm9		// gamma[i]
	movsd	40(%r10), %xmm10	// gamma[i+1]

	// Compute rho_eff = max(rho, tiny) for each
	movsd	%xmm15, %xmm11
	maxsd	%xmm5, %xmm11		// rho_eff[i-1]
	movsd	%xmm15, %xmm12
	maxsd	%xmm6, %xmm12		// rho_eff[i]
	movsd	%xmm15, %xmm13
	maxsd	%xmm7, %xmm13		// rho_eff[i+1]

	// Compute c[i-1] = sqrt(gamma[i-1] * p[i-1] / rho_eff[i-1])
	mulsd	%xmm0, %xmm8		// gamma*p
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
	minsd	%xmm10, %xmm8

	// Compute (u[i+1] - u[i-1])/2 <= -0.1 * cmin
	// Load x-velocities (offset 8)
	movsd	8(%r8), %xmm0		// u[i-1]
	movsd	8(%r10), %xmm1		// u[i+1]
	subsd	%xmm0, %xmm1		// u[i+1] - u[i-1]
	// Divide by 2
	mulsd	.Lhalf(%rip), %xmm1	// (*0.5)

	// Compute -0.1 * cmin
	movsd	.Lneg0p1(%rip), %xmm0
	mulsd	%xmm0, %xmm8		// -0.1*cmin

	// Compare: if half_diff <= -0.1*cmin, condition2 true
	comisd	%xmm1, %xmm8
	jl	.Lsetzero		// if -0.1*cmin < half_diff, fail

	// Both conditions hold -> set shock[i] = 1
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
	.align 8
.Labs_mask:
	.quad	0x7fffffffffffffff
.Lhalf:
	.double	0.5
.Lneg0p1:
	.double	-0.1
	.text
