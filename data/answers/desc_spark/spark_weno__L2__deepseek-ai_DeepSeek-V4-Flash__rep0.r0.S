	.text
	.globl spark_weno
	.type spark_weno, @function

/* 
   void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres,
                   double *qm, double *qp)
   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
   rcx = qm, r8 = qp
   We use stack to save some registers and constants.
*/

spark_weno:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$64, %rsp

	/* Save callee-saved registers we use */
	movq	%rbx, -8(%rbp)
	movq	%r12, -16(%rbp)
	movq	%r13, -24(%rbp)
	movq	%r14, -32(%rbp)
	movq	%r15, -40(%rbp)

	/* Save smalldens and smallpres on stack */
	movsd	%xmm0, -48(%rbp)
	movsd	%xmm1, -56(%rbp)

	/* constants loaded later as needed */

	movq	%rdi, %r14		/* n */
	testq	%r14, %r14
	jle	.Lend_all		/* if n <= 0, return */

	/* r9 = flat pointer */
	movq	%rdx, %r9

	/* Main loop over cells i = 0..n-1 */
	xorq	%r15, %r15		/* i */
.Lloop_i:
	/* Load flat[i] into xmm15 */
	movsd	(%r9,%r15,8), %xmm15

	/* For each of 7 variables */
	xorl	%r12d, %r12d		/* v index */
.Lloop_v:
	/* compute base pointers: q offset = 7*(i+2)+v, qm/qp offset = 7*i+v */
	leaq	(%r15,%r15,8), %rax	/* 9*i */
	addq	%r12, %rax		/* 9*i+v */
	leaq	(%r15,%r15,8), %rcx	/* 9*i */
	addq	%rcx, %rcx		/* 18*i */
	subq	%rcx, %rax		/* (9*i+v)-18*i = -9*i+v */
	/* Actually we want: offset = 7*i+v */

	/* Let's recompute cleanly: 
	   q index for cell i with var v: q + 7*(i+2)+v = q + 7*i + 14 + v
	   qm/qp index: qm + 7*i+v
	*/
	leaq	(%r15,%r15,8), %rax	/* 9*i */
	addq	%r12, %rax		/* 9*i+v */
	leaq	(%r15,%r15,8), %rcx	/* 9*i */
	addq	%rcx, %rcx, %rcx	/* 27*i -- wrong, just compute manually */
	
	/* simpler: use multiply by 7 using lea with scaling */
	leaq	(%r15,%r15,4), %rax	/* 5*i */
	addq	%r15, %rax		/* 6*i */
	addq	%r15, %rax		/* 7*i */
	addq	%r12, %rax		/* 7*i+v */

	/* Load the 5 needed q values: q[i-2], q[i-1], q[i], q[i+1], q[i+2] */
	/* but careful: q is offset by +14 for the guard cells. i from 0..n-1
	   so i-2..i+2 valid because i>=0 and n>=1, and guard cells exist.
	   We can compute pointer to q + 7*(i+2)+v = q + 14 + 7*i+v
	*/
	leaq	(%rax,%rax,2), %rcx	/* 3*(7i+v) = 21i+3v */
	/* actually simpler: we just want q + 7*(i+2)+v = q + 14 + 7i+v */
	leaq	(%rsi), %rbx		/* q base */
	leaq	14(%rbx,%rax,1), %rbx	/* q + 14 + (7i+v) */

	/* load q[i-2], q[i-1], q[i], q[i+1], q[i+2] */
	movsd	-16(%rbx), %xmm0	/* q[i-2] */
	movsd	-8(%rbx), %xmm1		/* q[i-1] */
	movsd	(%rbx), %xmm2		/* q[i]   */
	movsd	8(%rbx), %xmm3		/* q[i+1] */
	movsd	16(%rbx), %xmm4		/* q[i+2] */

	/* Save these for later use */
	movsd	%xmm0, -64(%rbp)	/* qim2 */
	movsd	%xmm1, -72(%rbp)	/* qim1 */
	movsd	%xmm2, -80(%rbp)	/* qi   */
	movsd	%xmm3, -88(%rbp)	/* qip1 */
	movsd	%xmm4, -96(%rbp)	/* qip2 */

	/* ---------- Compute beta1,beta2,beta3 ---------- */
	/* beta1 = 13/12*(qim2 - 2*qim1 + qi)^2 + 1/4*(qim2 - 4*qim1 + 3*qi)^2 */
	movsd	-64(%rbp), %xmm0	/* qim2 */
	movsd	-72(%rbp), %xmm1	/* qim1 */
	movsd	-80(%rbp), %xmm2	/* qi   */

	/* term1 = qim2 - 2*qim1 + qi */
	movsd	%xmm0, %xmm5
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5		/* square */
	movsd	.L_13_12(%rip), %xmm6
	mulsd	%xmm6, %xmm5		/* 13/12 * square */
	/* term2 = qim2 - 4*qim1 + 3*qi */
	movsd	%xmm0, %xmm7
	movsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm1		/* 4*qim1 */
	subsd	%xmm1, %xmm7
	movsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm2, %xmm1		/* 3*qi */
	addsd	%xmm1, %xmm7		/* = qim2-4*qim1+3*qi */
	mulsd	%xmm7, %xmm7
	movsd	.L_0_25(%rip), %xmm1
	mulsd	%xmm1, %xmm7		/* 0.25 * square */
	addsd	%xmm5, %xmm7		/* beta1 in xmm7 */
	movsd	%xmm7, -104(%rbp)	/* store beta1 */

	/* beta2 = 13/12*(qim1 - 2*qi + qip1)^2 + 1/4*(qim1 - qip1)^2 */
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
	addsd	%xmm5, %xmm7		/* beta2 in xmm7 */
	movsd	%xmm7, -112(%rbp)

	/* beta3 = 13/12*(qi - 2*qip1 + qip2)^2 + 1/4*(3*qi - 4*qip1 + qip2)^2 */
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
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm1		/* 4*qip1 */
	subsd	%xmm1, %xmm7
	addsd	%xmm2, %xmm7		/* 3*qi - 4*qip1 + qip2 */
	mulsd	%xmm7, %xmm7
	mulsd	.L_0_25(%rip), %xmm7
	addsd	%xmm5, %xmm7		/* beta3 */
	movsd	%xmm7, -120(%rbp)

	/* tau5 = |beta1 - beta3| */
	movsd	-104(%rbp), %xmm0
	movsd	-120(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	andpd	.L_abs_mask(%rip), %xmm0
	movsd	%xmm0, -128(%rbp)	/* tau5 */

	/* -------- compute weights for plus and minus -------- 
	   We will compute alpha_k = gamma_k * (1 + tau5/(beta_k+eps))
	   Then omega_k = alpha_k / (alpha1+alpha2+alpha3)
	   Do for plus and minus separately because gamma differs.
	*/

	/* Load eps = 1e-36 */
	movsd	.L_eps(%rip), %xmm14

	/* ----- Plus weights ----- */
	/* gamma+ = {0.1,0.6,0.3} */
	/* alpha1p = 0.1 * (1 + tau5/(beta1+eps)) */
	movsd	-104(%rbp), %xmm0	/* beta1 */
	addsd	%xmm14, %xmm0		/* beta1+eps */
	movsd	-128(%rbp), %xmm1	/* tau5 */
	divsd	%xmm0, %xmm1		/* tau5/(beta1+eps) */
	addsd	.L_1_0(%rip), %xmm1	/* 1 + ... */
	mulsd	.L_0_1(%rip), %xmm1	/* *0.1 */
	movsd	%xmm1, -136(%rbp)	/* alpha1p */

	movsd	-112(%rbp), %xmm0	/* beta2 */
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_6(%rip), %xmm1	/* *0.6 */
	movsd	%xmm1, -144(%rbp)	/* alpha2p */

	movsd	-120(%rbp), %xmm0	/* beta3 */
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_3(%rip), %xmm1	/* *0.3 */
	movsd	%xmm1, -152(%rbp)	/* alpha3p */

	/* sum_p = alpha1p+alpha2p+alpha3p */
	movsd	-136(%rbp), %xmm0
	addsd	-144(%rbp), %xmm0
	addsd	-152(%rbp), %xmm0
	movsd	%xmm0, -160(%rbp)	/* sum_p */

	/* omega1p = alpha1p/sum_p, etc */
	movsd	-136(%rbp), %xmm0
	divsd	-160(%rbp), %xmm0
	movsd	%xmm0, -168(%rbp)	/* omega1p */

	movsd	-144(%rbp), %xmm0
	divsd	-160(%rbp), %xmm0
	movsd	%xmm0, -176(%rbp)	/* omega2p */

	movsd	-152(%rbp), %xmm0
	divsd	-160(%rbp), %xmm0
	movsd	%xmm0, -184(%rbp)	/* omega3p */

	/* ----- Minus weights ----- */
	/* gamma- = {0.3,0.6,0.1} */
	movsd	-104(%rbp), %xmm0	/* beta1 */
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_3(%rip), %xmm1	/* *0.3 */
	movsd	%xmm1, -192(%rbp)	/* alpha1m */

	movsd	-112(%rbp), %xmm0
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_6(%rip), %xmm1	/* *0.6 */
	movsd	%xmm1, -200(%rbp)	/* alpha2m */

	movsd	-120(%rbp), %xmm0
	addsd	%xmm14, %xmm0
	movsd	-128(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	addsd	.L_1_0(%rip), %xmm1
	mulsd	.L_0_1(%rip), %xmm1	/* *0.1 */
	movsd	%xmm1, -208(%rbp)	/* alpha3m */

	movsd	-192(%rbp), %xmm0
	addsd	-200(%rbp), %xmm0
	addsd	-208(%rbp), %xmm0
	movsd	%xmm0, -216(%rbp)	/* sum_m */

	movsd	-192(%rbp), %xmm0
	divsd	-216(%rbp), %xmm0
	movsd	%xmm0, -224(%rbp)	/* omega1m */

	movsd	-200(%rbp), %xmm0
	divsd	-216(%rbp), %xmm0
	movsd	%xmm0, -232(%rbp)	/* omega2m */

	movsd	-208(%rbp), %xmm0
	divsd	-216(%rbp), %xmm0
	movsd	%xmm0, -240(%rbp)	/* omega3m */

	/* ----- compute P1,P2,P3 and M1,M2,M3 ----- */
	/* P1 = (1/3)*qim2 - (7/6)*qim1 + (11/6)*qi */
	movsd	-64(%rbp), %xmm0
	mulsd	.L_1_3(%rip), %xmm0
	movsd	-72(%rbp), %xmm1
	mulsd	.L_7_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	.L_11_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -248(%rbp)	/* P1 */

	/* P2 = -(1/6)*qim1 + (5/6)*qi + (1/3)*qip1 */
	movsd	-72(%rbp), %xmm0
	mulsd	.L_1_6(%rip), %xmm0
	xorpd	%xmm0, %xmm0		/* not needed, we use sub */
	movsd	%xmm0, %xmm1
	/* Use: 0 - (1/6)*qim1 */
	xorpd	%xmm0, %xmm0
	subsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	.L_5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	.L_1_3(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -256(%rbp)	/* P2 */

	/* P3 = (1/3)*qi + (5/6)*qip1 - (1/6)*qip2 */
	movsd	-80(%rbp), %xmm0
	mulsd	.L_1_3(%rip), %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	.L_5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1
	mulsd	.L_1_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -264(%rbp)	/* P3 */

	/* M1 = -(1/6)*qim2 + (5/6)*qim1 + (1/3)*qi */
	movsd	-64(%rbp), %xmm0
	mulsd	.L_1_6(%rip), %xmm0
	xorpd	%xmm0, %xmm0		/* start from 0 */
	subsd	%xmm0, %xmm0		/* 0 - (1/6)*qim2 */
	movsd	-72(%rbp), %xmm1
	mulsd	.L_5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	.L_1_3(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -272(%rbp)	/* M1 */

	/* M2 = (1/3)*qim1 + (5/6)*qi - (1/6)*qip1 */
	movsd	-72(%rbp), %xmm0
	mulsd	.L_1_3(%rip), %xmm0
	movsd	-80(%rbp), %xmm1
	mulsd	.L_5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	.L_1_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, -280(%rbp)	/* M2 */

	/* M3 = (11/6)*qi - (7/6)*qip1 + (1/3)*qip2 */
	movsd	-80(%rbp), %xmm0
	mulsd	.L_11_6(%rip), %xmm0
	movsd	-88(%rbp), %xmm1
	mulsd	.L_7_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-96(%rbp), %xmm1
	mulsd	.L_1_3(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -288(%rbp)	/* M3 */

	/* ----- compute uplus and uminus (before flaten) ----- */
	/* uplus_raw = omega1p*P1 + omega2p*P2 + omega3p*P3 */
	movsd	-168(%rbp), %xmm0
	mulsd	-248(%rbp), %xmm0
	movsd	-176(%rbp), %xmm1
	mulsd	-256(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-184(%rbp), %xmm1
	mulsd	-264(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -296(%rbp)	/* uplus_raw */

	/* uminus_raw = omega1m*M1 + omega2m*M2 + omega3m*M3 */
	movsd	-224(%rbp), %xmm0
	mulsd	-272(%rbp), %xmm0
	movsd	-232(%rbp), %xmm1
	mulsd	-280(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-240(%rbp), %xmm1
	mulsd	-288(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -304(%rbp)	/* uminus_raw */

	/* apply flattening factor f = flat[i] in xmm15 */
	movsd	%xmm15, %xmm5
	/* uplus = f*uplus_raw + (1-f)*qi */
	movsd	-296(%rbp), %xmm0
	mulsd	%xmm5, %xmm0
	movsd	.L_1_0(%rip), %xmm1
	subsd	%xmm5, %xmm1		/* 1-f */
	movsd	-80(%rbp), %xmm2	/* qi */
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -312(%rbp)	/* uplus */

	/* uminus = f*uminus_raw + (1-f)*qi */
	movsd	-304(%rbp), %xmm0
	mulsd	%xmm5, %xmm0
	movsd	-80(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, -320(%rbp)	/* uminus */

	/* Check condition: (uplus - qi)*(qi - uminus) <= 0 */
	movsd	-312(%rbp), %xmm0
	subsd	-80(%rbp), %xmm0	/* uplus - qi */
	movsd	-80(%rbp), %xmm1
	subsd	-320(%rbp), %xmm1	/* qi - uminus */
	mulsd	%xmm1, %xmm0		/* product */
	xorpd	%xmm0, %xmm0		/* clear sign manually? 
	Actually we compare <=0, so if product <= 0 -> set both to qi */
	comisd	.L_0_0(%rip), %xmm0
	ja	.Lno_limit		/* if >0, jump, else set to qi */

	/* set uplus = uminus = qi */
	movsd	-80(%rbp), %xmm0
	movsd	%xmm0, -312(%rbp)
	movsd	%xmm0, -320(%rbp)
.Lno_limit:

	/* Now write into qm and qp with clamping for rho and p */
	/* Compute ptr_qm = qm + 7*i+v, ptr_qp = qp + 7*i+v */
	leaq	(%r15,%r15,4), %rax	/* 5*i */
	addq	%r15, %rax		/* 6*i */
	addq	%r15, %rax		/* 7*i */
	addq	%r12, %rax		/* 7*i+v */
	leaq	(%rcx,%rax,8), %rbx	/* qm + offset*8 */
	leaq	(%r8,%rax,8), %r13	/* qp + offset*8 */

	/* Load uplus, uminus, and apply clamps */
	movsd	-312(%rbp), %xmm0	/* uplus */
	movsd	-320(%rbp), %xmm1	/* uminus */

	/* check if v==0 (rho) or v==4 (pressure) */
	cmpq	$0, %r12
	je	.Lclamp_rho
	cmpq	$4, %r12
	je	.Lclamp_pressure
	jmp	.Lwrite_values

.Lclamp_rho:
	/* max with smalldens */
	movsd	-48(%rbp), %xmm2	/* smalldens */
	maxsd	%xmm2, %xmm0
	maxsd	%xmm2, %xmm1
	jmp	.Lwrite_values

.Lclamp_pressure:
	movsd	-56(%rbp), %xmm2	/* smallpres */
	maxsd	%xmm2, %xmm0
	maxsd	%xmm2, %xmm1

.Lwrite_values:
	movsd	%xmm0, (%rbx)		/* qm = uminus (left face) */
	movsd	%xmm1, (%r13)		/* qp = uplus  (right face) */

	/* next v */
	incq	%r12
	cmpq	$7, %r12
	jl	.Lloop_v

	/* next i */
	incq	%r15
	cmpq	%r14, %r15
	jl	.Lloop_i

.Lend_all:
	/* Restore callee-saved */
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
	.size spark_weno, .-spark_weno
