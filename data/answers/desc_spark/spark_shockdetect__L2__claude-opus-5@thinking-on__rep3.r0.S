/* call-id: 886443 */
/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q (base = cell -1), xmm0 = tiny, rdx = shock
 *
 * Cell layout (56 bytes / 7 doubles):
 *   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 eint
 * Cell i lives at  q + 56*(i+1).
 */

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
	.align	16
spark_shockdetect:
	testq	%rdi, %rdi
	jle	.Ldone

	movsd	.Lhalf(%rip),   %xmm9	/* 0.5  */
	movsd	.Lmtenth(%rip), %xmm10	/* -0.1 */

/* ---- cell -1  (the "prev" slot) : base = rsi ---- */
	movsd	32(%rsi), %xmm1		/* p_prev     */
	movsd	8(%rsi),  %xmm7		/* u_prev     */
	movsd	40(%rsi), %xmm11	/* gamma      */
	mulsd	%xmm1,    %xmm11	/* gamma*p    */
	movsd	(%rsi),   %xmm12	/* rho        */
	maxsd	%xmm0,    %xmm12	/* max(rho,tau) */
	divsd	%xmm12,   %xmm11
	sqrtsd	%xmm11,   %xmm4		/* c_prev     */

/* ---- cell 0  (the "cur" slot) : base = rsi+56 ---- */
	movsd	88(%rsi), %xmm2		/* p_cur      */
	movsd	64(%rsi), %xmm8		/* u_cur      */
	movsd	96(%rsi), %xmm11	/* gamma      */
	mulsd	%xmm2,    %xmm11
	movsd	56(%rsi), %xmm12	/* rho        */
	maxsd	%xmm0,    %xmm12
	divsd	%xmm12,   %xmm11
	sqrtsd	%xmm11,   %xmm5		/* c_cur      */

	leaq	112(%rsi), %rax		/* -> cell i+1, i = 0 */
	xorl	%ecx, %ecx		/* i = 0 */

	.align	16
.Lloop:
/* ---- new cell i+1 ---- */
	movsd	32(%rax), %xmm3		/* p_next     */
	movsd	8(%rax),  %xmm15	/* u_next     */
	movsd	40(%rax), %xmm11	/* gamma      */
	mulsd	%xmm3,    %xmm11
	movsd	(%rax),   %xmm12	/* rho        */
	maxsd	%xmm0,    %xmm12
	divsd	%xmm12,   %xmm11
	sqrtsd	%xmm11,   %xmm6		/* c_next     */

/* ---- p_min = min(p_{i-1}, p_i, p_{i+1}) ---- */
	movapd	%xmm1,  %xmm13
	minsd	%xmm2,  %xmm13
	minsd	%xmm3,  %xmm13
/* ---- c_min = min(c_{i-1}, c_i, c_{i+1}) ---- */
	movapd	%xmm4,  %xmm14
	minsd	%xmm5,  %xmm14
	minsd	%xmm6,  %xmm14

/* ---- D = 0.5*(u_{i+1} - u_{i-1}) ---- */
	movapd	%xmm15, %xmm12
	subsd	%xmm7,  %xmm12
	mulsd	%xmm9,  %xmm12
/* ---- G = |0.5*(p_{i+1} - p_{i-1})| ---- */
	movapd	%xmm3,  %xmm11
	subsd	%xmm1,  %xmm11
	mulsd	%xmm9,  %xmm11
	andpd	.Labs(%rip), %xmm11

/* ---- thresholds: 0.5*p_min and -0.1*c_min ---- */
	mulsd	%xmm9,  %xmm13		/* 0.5*p_min  */
	mulsd	%xmm10, %xmm14		/* -0.1*c_min */

	xorl	%r8d, %r8d
	comisd	%xmm13, %xmm11		/* G  vs 0.5*p_min  */
	jb	.Lstore			/* G < 0.5*p_min -> 0 */
	comisd	%xmm12, %xmm14		/* -0.1*c_min vs D  */
	jb	.Lstore			/* D > -0.1*c_min -> 0 */
	movl	$1, %r8d
.Lstore:
	movq	%r8, (%rdx,%rcx,8)

/* ---- roll the window: prev <- cur, cur <- next ---- */
	movapd	%xmm2,  %xmm1		/* p_prev <- p_cur */
	movapd	%xmm3,  %xmm2		/* p_cur  <- p_next */
	movapd	%xmm5,  %xmm4		/* c_prev <- c_cur */
	movapd	%xmm6,  %xmm5		/* c_cur  <- c_next */
	movapd	%xmm8,  %xmm7		/* u_prev <- u_cur */
	movapd	%xmm15, %xmm8		/* u_cur  <- u_next */

	addq	$56, %rax
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lloop

.Ldone:
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.align	16
.Labs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lhalf:
	.double	0.5
.Lmtenth:
	.double	-0.1

	.section .note.GNU-stack,"",@progbits
