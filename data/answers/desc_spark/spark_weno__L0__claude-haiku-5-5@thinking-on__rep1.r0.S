/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * Scalar SSE2 implementation (GNU as, AT&T syntax, x86-64 SysV).
 * Operation order mirrors the C reference.
 */

	.section .rodata
	.balign 16
absmask:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
c_1:		.double 1.0
c_3:		.double 3.0
c_4:		.double 4.0
c_025:		.double 0.25
c_13_12:	.double 1.0833333333333333333
c_eps:		.double 1e-36
c_01:		.double 0.1
c_03:		.double 0.3
c_06:		.double 0.6
c_third:	.double 0.33333333333333333333
c_sixth:	.double 0.16666666666666666667
c_5s:		.double 0.83333333333333333333
c_7s:		.double 1.1666666666666666667
c_11s:		.double 1.8333333333333333333

	.text
	.globl	spark_weno
	.type	spark_weno, @function

/* FLOOR addr, lim : if (addr < lim) addr = lim;  (NaN-safe, like C) */
	.macro FLOOR addr, lim
	movsd	\lim, %xmm1
	movsd	\addr, %xmm0
	ucomisd	%xmm0, %xmm1
	jbe	1f
	movsd	%xmm1, \addr
1:
	.endm

spark_weno:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp
	movsd	%xmm0, 0(%rsp)		/* smalldens */
	movsd	%xmm1, 8(%rsp)		/* smallpres */

	movq	%rdi, %r12		/* n */
	testq	%r12, %r12
	jle	.Ldone
	movq	%rsi, %rbx		/* rbx -> cell i-2 (q + 56*i) */
	movq	%rdx, %r13		/* r13 -> flat[i] */
	movq	%rcx, %r14		/* r14 -> qm + 56*i */
	movq	%r8,  %r15		/* r15 -> qp + 56*i */
	xorl	%ebp, %ebp		/* i = 0 */

.Lcell:
	xorl	%r11d, %r11d		/* r11 = 8*v */

.Lvar:
	/* s0..s4 -> xmm8..xmm12 */
	movsd	(%rbx,%r11), %xmm8
	movsd	56(%rbx,%r11), %xmm9
	movsd	112(%rbx,%r11), %xmm10
	movsd	168(%rbx,%r11), %xmm11
	movsd	224(%rbx,%r11), %xmm12

	/* b1 -> xmm13 */
	movapd	%xmm8, %xmm0
	movapd	%xmm9, %xmm1
	addsd	%xmm1, %xmm1		/* 2*s1 */
	subsd	%xmm1, %xmm0		/* s0 - 2*s1 */
	addsd	%xmm10, %xmm0		/* t */
	mulsd	%xmm0, %xmm0
	mulsd	c_13_12(%rip), %xmm0
	movapd	%xmm8, %xmm1
	movapd	%xmm9, %xmm2
	mulsd	c_4(%rip), %xmm2	/* 4*s1 */
	subsd	%xmm2, %xmm1		/* s0 - 4*s1 */
	movapd	%xmm10, %xmm2
	mulsd	c_3(%rip), %xmm2	/* 3*s2 */
	addsd	%xmm2, %xmm1		/* u */
	mulsd	%xmm1, %xmm1
	mulsd	c_025(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm0, %xmm13

	/* b2 -> xmm14 */
	movapd	%xmm9, %xmm0
	movapd	%xmm10, %xmm1
	addsd	%xmm1, %xmm1		/* 2*s2 */
	subsd	%xmm1, %xmm0		/* s1 - 2*s2 */
	addsd	%xmm11, %xmm0		/* t */
	mulsd	%xmm0, %xmm0
	mulsd	c_13_12(%rip), %xmm0
	movapd	%xmm9, %xmm1
	subsd	%xmm11, %xmm1		/* u = s1 - s3 */
	mulsd	%xmm1, %xmm1
	mulsd	c_025(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm0, %xmm14

	/* b3 -> xmm15 */
	movapd	%xmm10, %xmm0
	movapd	%xmm11, %xmm1
	addsd	%xmm1, %xmm1		/* 2*s3 */
	subsd	%xmm1, %xmm0		/* s2 - 2*s3 */
	addsd	%xmm12, %xmm0		/* t */
	mulsd	%xmm0, %xmm0
	mulsd	c_13_12(%rip), %xmm0
	movapd	%xmm10, %xmm1
	mulsd	c_3(%rip), %xmm1	/* 3*s2 */
	movapd	%xmm11, %xmm2
	mulsd	c_4(%rip), %xmm2	/* 4*s3 */
	subsd	%xmm2, %xmm1		/* 3*s2 - 4*s3 */
	addsd	%xmm12, %xmm1		/* u */
	mulsd	%xmm1, %xmm1
	mulsd	c_025(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm0, %xmm15

	/* tau = |b1 - b3| -> xmm7 */
	movapd	%xmm13, %xmm0
	subsd	%xmm15, %xmm0
	andpd	absmask(%rip), %xmm0
	movapd	%xmm0, %xmm7

	/* B1 = 1 + tau/(b1+eps) -> xmm13 */
	movapd	%xmm13, %xmm0
	addsd	c_eps(%rip), %xmm0
	movapd	%xmm7, %xmm1
	divsd	%xmm0, %xmm1
	addsd	c_1(%rip), %xmm1
	movapd	%xmm1, %xmm13

	/* B2 -> xmm14 */
	movapd	%xmm14, %xmm0
	addsd	c_eps(%rip), %xmm0
	movapd	%xmm7, %xmm1
	divsd	%xmm0, %xmm1
	addsd	c_1(%rip), %xmm1
	movapd	%xmm1, %xmm14

	/* B3 -> xmm15 */
	movapd	%xmm15, %xmm0
	addsd	c_eps(%rip), %xmm0
	movapd	%xmm7, %xmm1
	divsd	%xmm0, %xmm1
	addsd	c_1(%rip), %xmm1
	movapd	%xmm1, %xmm15

	/* ---------- up (right face) ---------- */
	/* a1 = 0.1*B1, a2 = 0.6*B2, a3 = 0.3*B3 ; inv -> xmm4 */
	movapd	%xmm13, %xmm0
	mulsd	c_01(%rip), %xmm0
	movapd	%xmm14, %xmm1
	mulsd	c_06(%rip), %xmm1
	movapd	%xmm15, %xmm2
	mulsd	c_03(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movsd	c_1(%rip), %xmm4
	divsd	%xmm3, %xmm4

	/* P1 = (1/3)s0 - (7/6)s1 + (11/6)s2 -> xmm5 */
	movapd	%xmm8, %xmm5
	mulsd	c_third(%rip), %xmm5
	movapd	%xmm9, %xmm6
	mulsd	c_7s(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm10, %xmm6
	mulsd	c_11s(%rip), %xmm6
	addsd	%xmm6, %xmm5

	/* T1 = (inv*a1)*P1 -> xmm6 */
	movapd	%xmm4, %xmm6
	mulsd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm6

	/* P2 = -(1/6)s1 + (5/6)s2 + (1/3)s3 -> xmm7 */
	movapd	%xmm9, %xmm5
	mulsd	c_sixth(%rip), %xmm5
	movapd	%xmm10, %xmm7
	mulsd	c_5s(%rip), %xmm7
	subsd	%xmm5, %xmm7
	movapd	%xmm11, %xmm5
	mulsd	c_third(%rip), %xmm5
	addsd	%xmm5, %xmm7

	/* T2 = (inv*a2)*P2 ; acc += T2 */
	movapd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	mulsd	%xmm7, %xmm5
	addsd	%xmm5, %xmm6

	/* P3 = (1/3)s2 + (5/6)s3 - (1/6)s4 -> xmm7 */
	movapd	%xmm10, %xmm7
	mulsd	c_third(%rip), %xmm7
	movapd	%xmm11, %xmm5
	mulsd	c_5s(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movapd	%xmm12, %xmm5
	mulsd	c_sixth(%rip), %xmm5
	subsd	%xmm5, %xmm7

	/* T3 = (inv*a3)*P3 ; acc += T3 */
	movapd	%xmm4, %xmm5
	mulsd	%xmm2, %xmm5
	mulsd	%xmm7, %xmm5
	addsd	%xmm5, %xmm6

	/* up = f*acc + (1-f)*s2 */
	movsd	(%r13), %xmm5		/* f */
	mulsd	%xmm5, %xmm6
	movsd	c_1(%rip), %xmm7
	subsd	%xmm5, %xmm7
	mulsd	%xmm10, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, (%r15,%r11)	/* store up temporarily in qp */

	/* ---------- um (left face) ---------- */
	/* a1 = 0.3*B1, a2 = 0.6*B2, a3 = 0.1*B3 ; inv -> xmm4 */
	movapd	%xmm13, %xmm0
	mulsd	c_03(%rip), %xmm0
	movapd	%xmm14, %xmm1
	mulsd	c_06(%rip), %xmm1
	movapd	%xmm15, %xmm2
	mulsd	c_01(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movsd	c_1(%rip), %xmm4
	divsd	%xmm3, %xmm4

	/* Q1 = -(1/6)s0 + (5/6)s1 + (1/3)s2 -> xmm5 */
	movapd	%xmm9, %xmm5
	mulsd	c_5s(%rip), %xmm5
	movapd	%xmm8, %xmm6
	mulsd	c_sixth(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm10, %xmm6
	mulsd	c_third(%rip), %xmm6
	addsd	%xmm6, %xmm5

	/* T1 = (inv*a1)*Q1 -> xmm6 */
	movapd	%xmm4, %xmm6
	mulsd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm6

	/* Q2 = (1/3)s1 + (5/6)s2 - (1/6)s3 -> xmm7 */
	movapd	%xmm9, %xmm7
	mulsd	c_third(%rip), %xmm7
	movapd	%xmm10, %xmm5
	mulsd	c_5s(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movapd	%xmm11, %xmm5
	mulsd	c_sixth(%rip), %xmm5
	subsd	%xmm5, %xmm7

	/* T2 = (inv*a2)*Q2 ; acc += T2 */
	movapd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	mulsd	%xmm7, %xmm5
	addsd	%xmm5, %xmm6

	/* Q3 = (11/6)s2 - (7/6)s3 + (1/3)s4 -> xmm7 */
	movapd	%xmm10, %xmm7
	mulsd	c_11s(%rip), %xmm7
	movapd	%xmm11, %xmm5
	mulsd	c_7s(%rip), %xmm5
	subsd	%xmm5, %xmm7
	movapd	%xmm12, %xmm5
	mulsd	c_third(%rip), %xmm5
	addsd	%xmm5, %xmm7

	/* T3 = (inv*a3)*Q3 ; acc += T3 */
	movapd	%xmm4, %xmm5
	mulsd	%xmm2, %xmm5
	mulsd	%xmm7, %xmm5
	addsd	%xmm5, %xmm6

	/* um = f*acc + (1-f)*s2 */
	movsd	(%r13), %xmm5		/* f */
	mulsd	%xmm5, %xmm6
	movsd	c_1(%rip), %xmm7
	subsd	%xmm5, %xmm7
	mulsd	%xmm10, %xmm7
	addsd	%xmm7, %xmm6		/* um in xmm6 */

	/* if ((up - s2)*(s2 - um) <= 0) up = um = s2 */
	movsd	(%r15,%r11), %xmm5	/* up */
	subsd	%xmm10, %xmm5		/* up - s2 */
	movapd	%xmm10, %xmm7
	subsd	%xmm6, %xmm7		/* s2 - um */
	mulsd	%xmm7, %xmm5
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm5, %xmm7		/* jae: 0 >= product (ordered) */
	jae	.Lclamp

	movsd	%xmm6, (%r14,%r11)	/* qm = um */
	jmp	.Lnext

.Lclamp:
	movsd	%xmm10, (%r15,%r11)	/* qp = s2 */
	movsd	%xmm10, (%r14,%r11)	/* qm = s2 */

.Lnext:
	addq	$8, %r11
	cmpq	$56, %r11
	jne	.Lvar

	/* density and pressure floors for qp and qm of cell i */
	FLOOR	0(%r15), 0(%rsp)
	FLOOR	32(%r15), 8(%rsp)
	FLOOR	0(%r14), 0(%rsp)
	FLOOR	32(%r14), 8(%rsp)

	addq	$56, %rbx
	addq	$8, %r13
	addq	$56, %r14
	addq	$56, %r15
	incq	%rbp
	cmpq	%r12, %rbp
	jl	.Lcell

.Ldone:
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	spark_weno, .-spark_weno

	.section .note.GNU-stack,"",@progbits
