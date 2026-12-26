	.text
	.globl spark_weno
	.type spark_weno, @function

/*
   void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres,
                   double *qm, double *qp)
   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
   rcx = qm, r8 = qp
*/

spark_weno:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$320, %rsp

	/* Save callee-saved registers */
	movq	%rbx, -8(%rbp)
	movq	%r12, -16(%rbp)
	movq	%r13, -24(%rbp)
	movq	%r14, -32(%rbp)
	movq	%r15, -40(%rbp)

	/* Save smalldens and smallpres on stack */
	movsd	%xmm0, -48(%rbp)
	movsd	%xmm1, -56(%rbp)

	movq	%rdi, %r14		/* n */
	testq	%r14, %r14
	jle	.Lend_all

	movq	%rdx, %r9		/* flat */

	xorq	%r15, %r15		/* i = 0 */

.Lloop_i:
	movsd	(%r9,%r15,8), %xmm15	/* flat[i] */

	xorl	%r12d, %r12d		/* v = 0 */

.Lloop_v:
	/* compute 7*i+v into rax */
	leaq	(%r15,%r15,4), %rax	/* 5*i */
	addq	%r15, %rax		/* 6*i */
	addq	%r15, %rax		/* 7*i */
	addq	%r12, %rax		/* 7*i+v */

	/* q pointer = q + 14 + (7*i+v) */
	leaq	14(%rsi,%rax,8), %rbx	/* rbx = &q[i][v] */

	/* load q[i-2], q[i-1], q[i], q[i+1], q[i+2] */
	movsd	-16(%rbx), %xmm0	/* q[i-2] */
	movsd	-8(%rbx), %xmm1		/* q[i-1] */
	movsd	(%rbx), %xmm2		/* q[i]   */
	movsd	8(%rbx), %xmm3		/* q[i+1] */
	movsd	16(%rbx), %xmm4		/* q[i+2] */

	/* save them */
	movsd	%xmm0, -64(%rbp)
	movsd	%xmm1, -72(%rbp)
	movsd	%xmm2, -80(%rbp)
	movsd	%xmm3, -88(%rbp)
	movsd	%xmm4, -96(%rbp)

	/* ---------- beta1 ---------- */
	movsd	-64(%rbp), %xmm0
	movsd	-72(%rbp), %xmm1
	movsd	-80(%rbp), %xmm2

	movsd	%xmm0, %xmm5
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.L_13_12(%rip), %xmm5

	movsd	%xmm0, %xmm7
	movsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm7
	movsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.L_0_25(%rip), %xmm7
	addsd	%xmm5, %xmm7
	movsd	%xmm7, -104(%rbp)

	/* ---------- beta2 ---------- */
	movsd	-72(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	movsd	-88(%rbp), %xmm2

	movsd	%xmm0, %xmm5
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.L_13_12(%rip), %xmm5

	movsd	%xmm0, %xmm7
	subsd	%xmm2, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.L_0_25(%rip), %xmm7
	addsd	%xmm5, %xmm7
	movsd	%xmm7, -112(%rbp)

	/* ---------- beta3 ---------- */
	movsd	-80(%rbp), %xmm0
	movsd	-88(%rbp), %xmm1
	movsd	-96(%rbp), %xmm2

	movsd	%xmm0, %xmm5
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.L_13_12(%rip), %xmm5

	movsd	%xmm0, %xmm7
	movsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm7
	addsd	%xmm2, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.L_0_25(%rip), %xmm7
	addsd	%xmm5, %xmm7
	movsd	%xmm7, -120(%rbp)

	/* ---------- tau5 = |beta1 - beta3| ---------- */
	movsd	-104(%rbp), %xmm0
	movsd	-120(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	andpd	.L_abs_mask(%rip), %xmm0
	movsd	%xmm0, -128(%rbp)

	/* ---------- weights plus ---------- */
	movsd	.L_eps(%rip), %xmm14

	movsd	-104(%rbp), %xmm0
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_1(%rip), %xmm1
	movsd	%xmm1, -136(%rbp)

	movsd	-112(%rbp), %xmm0
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_6(%rip), %xmm1
	movsd	%xmm1, -144(%rbp)

	movsd	-120(%rbp), %xmm0
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_3(%rip), %xmm1
	movsd	%xmm1, -152(%rbp)

	movsd	-136(%rbp), %xmm0
	addsd	-144(%rbp), %xmm0
	addsd	-152(%rbp), %xmm0
	movsd	%xmm0, -160(%rbp)

	movsd	-136(%rbp), %xmm0
	divsd	-160(%rbp), %xmm0
	movsd	%xmm0, -168(%rbp)

	movsd	-144(%rbp), %xmm0
	divsd	-160(%rbp), %xmm0
	movsd	%xmm0, -176(%rbp)

	movsd	-152(%rbp), %xmm0
	divsd	-160(%rbp), %xmm0
	movsd	%xmm0, -184(%rbp)

	/* ---------- weights minus ---------- */
	movsd	-104(%rbp), %xmm0
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_3(%rip), %xmm1
	movsd	%xmm1, -192(%rbp)

	movsd	-112(%rbp), %xmm0
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_6(%rip), %xmm1
	movsd	%xmm1, -200(%rbp)

	movsd	-120(%rbp), %xmm0
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_1(%rip), %xmm1
	movsd	%xmm1, -208(%rbp)

	movsd	-192(%rbp), %xmm0
	addsd	-200(%rbp), %xmm0
	addsd	-208(%rbp), %xmm0
	movsd	%xmm0, -216(%rbp)

	movsd	-192(%rbp), %xmm0
	divsd	-216(%rbp), %xmm0
	movsd	%xmm0, -224(%rbp)

	movsd	-200(%rbp), %xmm0
	divsd	-216(%rbp), %xmm0
	movsd	%xmm0, -232(%rbp)

	movsd	-208(%rbp), %xmm0
	divsd	-216(%rbp), %xmm0
	movsd	%xmm0, -240(%rbp)

	/* ---------- P1,P2,P3 ---------- */
	movsd	-64(%rbp), %xmm0
	mulsd	.L_1_3(%rip), %xmm0
	movsd	-72(%rbp), %xmm1
	mulsd	.L_7_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	.L_11_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -248(%rbp)

	/* P2 = -(1/6)q[i-1] + (5/6)q[i] + (1/3)q[i+1] */
	movsd	-72(%rbp), %xmm0
	mulsd	.L_1_6(%rip), %xmm0
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, %xmm1
	xorpd	%xmm0, %xmm0
	subsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	.L_5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	.L_1_3(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -256(%rbp)

	/* P3 = (1/3)q[i] + (5/6)q[i+1] - (1/6)q[i+2] */
	movsd	-80(%rbp), %xmm0
	mulsd	.L_1_3(%rip), %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	.L_5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1
	mulsd	.L_1_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -264(%rbp)

	/* ---------- M1,M2,M3 ---------- */
	/* M1 = -(1/6)q[i-2] + (5/6)q[i-1] + (1/3)q[i] */
	movsd	-64(%rbp), %xmm0
	mulsd	.L_1_6(%rip), %xmm0
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, %xmm1
	xorpd	%xmm0, %xmm0
	subsd	%xmm1, %xmm0
	movsd	-72(%rbp), %xmm1
	mulsd	.L_5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	.L_1_3(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -272(%rbp)

	/* M2 = (1/3)q[i-1] + (5/6)q[i] - (1/6)q[i+1] */
	movsd	-72(%rbp), %xmm0
	mulsd	.L_1_3(%rip), %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	.L_5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	.L_1_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -280(%rbp)

	/* M3 = (11/6)q[i] - (7/6)q[i+1] + (1/3)q[i+2] */
	movsd	-80(%rbp), %xmm0
	mulsd	.L_11_6(%rip), %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	.L_7_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1
	mulsd	.L_1_3(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -288(%rbp)

	/* ---------- uplus_raw, uminus_raw ---------- */
	movsd	-168(%rbp), %xmm0
	mulsd	-248(%rbp), %xmm0
	movsd	-176(%rbp), %xmm1
	mulsd	-256(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-184(%rbp), %xmm1
	mulsd	-264(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -296(%rbp)

	movsd	-224(%rbp), %xmm0
	mulsd	-272(%rbp), %xmm0
	movsd	-232(%rbp), %xmm1
	mulsd	-280(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-240(%rbp), %xmm1
	mulsd	-288(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -304(%rbp)

	/* ---------- apply flattening ---------- */
	movsd	%xmm15, %xmm5
	movsd	-296(%rbp), %xmm0
	mulsd	%xmm5, %xmm0
	movsd	.L_1_0(%rip), %xmm1
	subsd	%xmm5, %xmm1
	movsd	-80(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -312(%rbp)

	movsd	-304(%rbp), %xmm0
	mulsd	%xmm5, %xmm0
	movsd	-80(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -320(%rbp)

	/* ---------- limiting ---------- */
	movsd	-312(%rbp), %xmm0
	subsd	-80(%rbp), %xmm0
	movsd	-80(%rbp), %xmm1
	subsd	-320(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	comisd	.L_0_0(%rip), %xmm0
	ja	.Lno_limit

	movsd	-80(%rbp), %xmm0
	movsd	%xmm0, -312(%rbp)
	movsd	%xmm0, -320(%rbp)

.Lno_limit:
	/* write qm and qp */
	leaq	(%r15,%r15,4), %rax
	addq	%r15, %rax
	addq	%r15, %rax
	addq	%r12, %rax
	leaq	(%rcx,%rax,8), %rbx
	leaq	(%r8,%rax,8), %r13

	movsd	-312(%rbp), %xmm0
	movsd	-320(%rbp), %xmm1

	cmpq	$0, %r12
	je	.Lclamp_rho
	cmpq	$4, %r12
	je	.Lclamp_pressure
	jmp	.Lwrite_values

.Lclamp_rho:
	movsd	-48(%rbp), %xmm2
	maxsd	%xmm2, %xmm0
	maxsd	%xmm2, %xmm1
	jmp	.Lwrite_values

.Lclamp_pressure:
	movsd	-56(%rbp), %xmm2
	maxsd	%xmm2, %xmm0
	maxsd	%xmm2, %xmm1

.Lwrite_values:
	movsd	%xmm0, (%rbx)
	movsd	%xmm1, (%r13)

	incq	%r12
	cmpq	$7, %r12
	jl	.Lloop_v

	incq	%r15
	cmpq	%r14, %r15
	jl	.Lloop_i

.Lend_all:
	movq	-8(%rbp), %rbx
	movq	-16(%rbp), %r12
	movq	-24(%rbp), %r13
	movq	-32(%rbp), %r14
	movq	-40(%rbp), %r15
	leave
	ret

	.section .rodata
.L_1_3:	.double	0.3333333333333333
.L_5_6:	.double	0.8333333333333334
.L_7_6:	.double	1.1666666666666667
.L_11_6:	.double	1.8333333333333333
.L_1_6:	.double	0.16666666666666666
.L_13_12:	.double 1.0833333333333333
.L_0_25:	.double 0.25
.L_0_1:	.double	0.1
.L_0_3:	.double	0.3
.L_0_6:	.double	0.6
.L_1_0:	.double	1.0
.L_eps:	.double	1e-36
.L_0_0:	.double	0.0
.L_abs_mask:
	.quad	0x7fffffffffffffff

	.size	spark_weno, .-spark_weno
