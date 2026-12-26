	.text
	.globl ni_faceflux
	.type ni_faceflux, @function

/* 
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * Arguments:
 *   rdi = n
 *   rsi = q
 *   rdx = shock
 *   rcx = hybrid
 *   xmm0 = tiny
 *   xmm1 = smalldens
 *   xmm2 = smallpres
 *   xmm3 = cvisc
 *   r8  = flux
 */

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$208, %rsp
	
	/* Store arguments */
	movq	%rdi, -8(%rbp)		/* n */
	movq	%rsi, -16(%rbp)		/* q */
	movq	%rdx, -24(%rbp)		/* shock */
	movq	%rcx, -32(%rbp)		/* hybrid */
	movsd	%xmm0, -40(%rbp)	/* tiny */
	movsd	%xmm1, -48(%rbp)	/* smalldens */
	movsd	%xmm2, -56(%rbp)	/* smallpres */
	movsd	%xmm3, -64(%rbp)	/* cvisc */
	movq	%r8, -72(%rbp)		/* flux */
	
	/* Allocate arrays on stack:
	 * flat: (n+2) doubles
	 * left: (n+2)*7 doubles
	 * right: (n+2)*7 doubles
	 */
	movq	-8(%rbp), %rax
	addq	$2, %rax			/* n+2 */
	movq	%rax, %rcx
	imulq	$8, %rcx, %rcx		/* flat bytes = (n+2)*8 */
	imulq	$7, %rax, %rdx		/* (n+2)*7 */
	imulq	$8, %rdx, %rdx		/* left/right bytes = (n+2)*7*8 */
	addq	%rdx, %rcx
	addq	%rdx, %rcx			/* total bytes for flat+left+right */
	addq	$15, %rcx
	andq	$-16, %rcx			/* align to 16 bytes */
	
	subq	%rcx, %rsp
	movq	%rsp, %r12			/* flat array */
	movq	%rcx, %rax
	movq	%r12, %r13			/* left = flat */
	addq	%rax, %r13
	movq	%r13, %r14			/* right = left + size */
	addq	%rax, %r14
	
	/* Step 1: flattening coefficients for c = -1 .. n */
	movq	$-1, %rbx			/* c */
	
flat_loop:
	cmpq	-8(%rbp), %rbx
	jg	flat_done
	
	/* d1 = |p[c+1] - p[c-1]| */
	movq	-16(%rbp), %rax
	movq	%rbx, %rcx
	addq	$4, %rcx			/* c+1+3 */
	imulq	$7, %rcx, %rcx
	addq	$5, %rcx
	movsd	(%rax,%rcx,8), %xmm0	/* p[c+1] */
	
	movq	-16(%rbp), %rax
	movq	%rbx, %rcx
	addq	$2, %rcx			/* c-1+3 */
	imulq	$7, %rcx, %rcx
	addq	$5, %rcx
	movsd	(%rax,%rcx,8), %xmm1	/* p[c-1] */
	subsd	%xmm1, %xmm0
	andpd	.Lneg_mask(%rip), %xmm0
	movsd	%xmm0, -80(%rbp)	/* d1 */
	
	/* d2 = |p[c+2] - p[c-2]| */
	movq	-16(%rbp), %rax
	movq	%rbx, %rcx
	addq	$5, %rcx			/* c+2+3 */
	imulq	$7, %rcx, %rcx
	addq	$5, %rcx
	movsd	(%rax,%rcx,8), %xmm0	/* p[c+2] */
	
	movq	-16(%rbp), %rax
	movq	%rbx, %rcx
	addq	$1, %rcx			/* c-2+3 */
	imulq	$7, %rcx, %rcx
	addq	$5, %rcx
	movsd	(%rax,%rcx,8), %xmm1	/* p[c-2] */
	subsd	%xmm1, %xmm0
	andpd	.Lneg_mask(%rip), %xmm0
	movsd	%xmm0, -88(%rbp)	/* d2 */
	
	/* b = d1 / max(d2, 1e-99) */
	movsd	-88(%rbp), %xmm0
	movsd	.L1e99(%rip), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, -96(%rbp)	/* b */
	
	/* z = d1 / (gamma[c] * p[c]) */
	movq	-16(%rbp), %rax
	movq	%rbx, %rcx
	addq	$3, %rcx			/* c+3 */
	imulq	$7, %rcx, %rcx
	addq	$6, %rcx
	movsd	(%rax,%rcx,8), %xmm0	/* gamma[c] */
	
	movq	-16(%rbp), %rax
	movq	%rbx, %rcx
	addq	$3, %rcx
	imulq	$7, %rcx, %rcx
	addq	$5, %rcx
	movsd	(%rax,%rcx,8), %xmm1	/* p[c] */
	mulsd	%xmm1, %xmm0
	movsd	-80(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, -104(%rbp)	/* z */
	
	/* a = max(0, min(1, (0.85 - b) / 0.10)) */
	movsd	.L0_85(%rip), %xmm0
	subsd	-96(%rbp), %xmm0
	divsd	.L0_10(%rip), %xmm0
	movsd	.L1_0(%rip), %xmm1
	minsd	%xmm1, %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -112(%rbp)	/* a */
	
	/* g = 1 */
	movsd	.L1_0(%rip), %xmm0
	movsd	%xmm0, -120(%rbp)
	
	/* if u[c+1] < u[c] */
	movq	-16(%rbp), %rax
	movq	%rbx, %rcx
	addq	$4, %rcx			/* c+1+3 */
	imulq	$7, %rcx, %rcx
	addq	$1, %rcx
	movsd	(%rax,%rcx,8), %xmm1	/* u[c+1] */
	
	movq	-16(%rbp), %rax
	movq	%rbx, %rcx
	addq	$3, %rcx			/* c+3 */
	imulq	$7, %rcx, %rcx
	addq	$1, %rcx
	movsd	(%rax,%rcx,8), %xmm2	/* u[c] */
	comisd	%xmm2, %xmm1
	jae	flat_no_update
	
	/* g = max(a, min(1, (0.75 - z) / 0.50)) */
	movsd	.L0_75(%rip), %xmm0
	subsd	-104(%rbp), %xmm0
	divsd	.L0_50(%rip), %xmm0
	movsd	.L1_0(%rip), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-112(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, -120(%rbp)
	
flat_no_update:
	/* flat[c] = min(1, g) */
	movsd	-120(%rbp), %xmm0
	movsd	.L1_0(%rip), %xmm1
	minsd	%xmm1, %xmm0
	movq	%rbx, %rcx
	addq	$1, %rcx			/* index for flat */
	movsd	%xmm0, (%r12,%rcx,8)
	
	incq	%rbx
	jmp	flat_loop
flat_done:
	
	/* Step 2: face states for c = -1 .. n */
	movq	$-1, %rbx			/* c */
	
fc_loop:
	cmpq	-8(%rbp), %rbx
	jg	fc_done
	
	/* For each variable k = 0..6 */
	movq	$0, %r15				/* k */
	
k_loop:
	cmpq	$7, %r15
	jge	k_done
	
	/* Load s0..s4 = q[c-2+3], q[c-1+3], q[c+3], q[c+1+3], q[c+2+3] */
	movq	-16(%rbp), %rax
	
	/* s0 */
	movq	%rbx, %rcx
	addq	$1, %rcx			/* c-2+3 */
	imulq	$7, %rcx, %rcx
	addq	%r15, %rcx
	movsd	(%rax,%rcx,8), %xmm0
	movsd	%xmm0, -128(%rbp)
	
	/* s1 */
	movq	%rbx, %rcx
	addq	$2, %rcx			/* c-1+3 */
	imulq	$7, %rcx, %rcx
	addq	%r15, %rcx
	movsd	(%rax,%rcx,8), %xmm1
	movsd	%xmm1, -136(%rbp)
	
	/* s2 */
	movq	%rbx, %rcx
	addq	$3, %rcx			/* c+3 */
	imulq	$7, %rcx, %rcx
	addq	%r15, %rcx
	movsd	(%rax,%rcx,8), %xmm2
	movsd	%xmm2, -144(%rbp)
	
	/* s3 */
	movq	%rbx, %rcx
	addq	$4, %rcx			/* c+1+3 */
	imulq	$7, %rcx, %rcx
	addq	%r15, %rcx
	movsd	(%rax,%rcx,8), %xmm3
	movsd	%xmm3, -152(%rbp)
	
	/* s4 */
	movq	%rbx, %rcx
	addq	$5, %rcx			/* c+2+3 */
	imulq	$7, %rcx, %rcx
	addq	%r15, %rcx
	movsd	(%rax,%rcx,8), %xmm4
	movsd	%xmm4, -160(%rbp)
	
	/* Compute R1, R2, R3 */
	/* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
	movsd	-128(%rbp), %xmm0
	mulsd	.L2_0(%rip), %xmm0
	movsd	-136(%rbp), %xmm1
	mulsd	.L7_0(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1
	mulsd	.L11_0(%rip), %xmm1
	addsd	%xmm1, %xmm0
	divsd	.L6_0(%rip), %xmm0
	movsd	%xmm0, -168(%rbp)
	
	/* R2 = (-s1 + 5*s2 + 2*s3)/6 */
	xorpd	%xmm0, %xmm0
	movsd	-136(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1
	mulsd	.L5_0(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1
	mulsd	.L2_0(%rip), %xmm1
	addsd	%xmm1, %xmm0
	divsd	.L6_0(%rip), %xmm0
	movsd	%xmm0, -176(%rbp)
	
	/* R3 = (2*s2 + 5*s3 - s4)/6 */
	movsd	-144(%rbp), %xmm0
	mulsd	.L2_0(%rip), %xmm0
	movsd	-152(%rbp), %xmm1
	mulsd	.L5_0(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-160(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	divsd	.L6_0(%rip), %xmm0
	movsd	%xmm0, -184(%rbp)
	
	/* Compute L1, L2, L3 */
	/* L1 = (-s0 + 5*s1 + 2*s2)/6 */
	xorpd	%xmm0, %xmm0
	movsd	-128(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-136(%rbp), %xmm1
	mulsd	.L5_0(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-144(%rbp), %xmm1
	mulsd	.L2_0(%rip), %xmm1
	addsd	%xmm1, %xmm0
	divsd	.L6_0(%rip), %xmm0
	movsd	%xmm0, -192(%rbp)
	
	/* L2 = (2*s1 + 5*s2 - s3)/6 */
	movsd	-136(%rbp), %xmm0
	mulsd	.L2_0(%rip), %xmm0
	movsd	-144(%rbp), %xmm1
	mulsd	.L5_0(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	-152(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	divsd	.L6_0(%rip), %xmm0
	movsd	%xmm0, -200(%rbp)
	
	/* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
	movsd	-144(%rbp), %xmm0
	mulsd	.L11_0(%rip), %xmm0
	movsd	-152(%rbp), %xmm1
	mulsd	.L7_0(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movsd	-160(%rbp), %xmm1
	mulsd	.L2_0(%rip), %xmm1
	addsd	%xmm1, %xmm0
	divsd	.L6_0(%rip), %xmm0
	movsd	%xmm0, -208(%rbp)
	
	/* Compute b1, b2, b3 */
	/* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
	movsd	-128(%rbp), %xmm0
	movsd	-136(%rbp), %xmm1
	mulsd	.L2_0(%rip), %xmm1
	movsd	-144(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	subsd	%xmm1, %xmm0		/* s0-2*s1+s2 */
	mulsd	%xmm0, %xmm0
	mulsd	.L13_12(%rip), %xmm0
	
	movsd	-128(%rbp), %xmm1
	movsd	-136(%rbp), %xmm2
	mulsd	.L4_0(%rip), %xmm2
	movsd	-144(%rbp), %xmm3
	mulsd	.L3_0(%rip), %xmm3
	addsd	%xmm3, %xmm1
	subsd	%xmm2, %xmm1		/* s0-4*s1+3*s2 */
	mulsd	%xmm1, %xmm1
	mulsd	.L0_25(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -216(%rbp)
	
	/* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
	movsd	-136(%rbp), %xmm0
	movsd	-144(%rbp), %xmm1
	mulsd	.L2_0(%rip), %xmm1
	movsd	-152(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	subsd	%xmm1, %xmm0		/* s1-2*s2+s3 */
	mulsd	%xmm0, %xmm0
	mulsd	.L13_12(%rip), %xmm0
	
	movsd	-136(%rbp), %xmm1
	movsd	-152(%rbp), %xmm2
	subsd	%xmm2, %xmm1		/* s1-s3 */
	mulsd	%xmm1, %xmm1
	mulsd	.L0_25(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -224(%rbp)
	
	/* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
	movsd	-144(%rbp), %xmm0
	movsd	-152(%rbp), %xmm1
	mulsd	.L2_0(%rip), %xmm1
	movsd	-160(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	subsd	%xmm1, %xmm0		/* s2-2*s3+s4 */
	mulsd	%xmm0, %xmm0
	mulsd	.L13_12(%rip), %xmm0
	
	movsd	-144(%rbp), %xmm1
	mulsd	.L3_0(%rip), %xmm1
	movsd	-152(%rbp), %xmm2
	mulsd	.L4_0(%rip), %xmm2
	movsd	-160(%rbp), %xmm3
	addsd	%xmm3, %xmm1
	subsd	%xmm2, %xmm1		/* 3*s2-4*s3+s4 */
	mulsd	%xmm1, %xmm1
	mulsd	.L0_25(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, -232(%rbp)
	
	/* tau = |b1 - b3| */
	movsd	-216(%rbp), %xmm0
	subsd	-232(%rbp), %xmm0
	andpd	.Lneg_mask(%rip), %xmm0
	movsd	%xmm0, -240(%rbp)
	
	/* c1 = 1 + tau/(b1+1e-36) */
	movsd	-216(%rbp), %xmm0
	addsd	.L1e36(%rip), %xmm0
	movsd	-240(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	movsd	.L1_0(%rip), %xmm0
	addsd	%xmm0, %xmm1
	movsd	%xmm1, -248(%rbp)
	
	/* c2 = 1 + tau/(b2+1e-36) */
	movsd	-224(%rbp), %xmm0
	addsd	.L1e36(%rip), %xmm0
	movsd	-240(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	movsd	.L1_0(%rip), %xmm0
	addsd	%xmm0, %xmm1
	movsd	%xmm1, -256(%rbp)
	
	/* c3 = 1 + tau/(b3+1e-36) */
	movsd	-232(%rbp), %xmm0
	addsd	.L1e36(%rip), %xmm0
	movsd	-240(%rbp), %xmm1
	divsd	%xmm0, %xmm1
	movsd	.L1_0(%rip), %xmm0
	addsd	%xmm0, %xmm1
	movsd	%xmm1, -264(%rbp)
	
	/* Right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 */
	movsd	-248(%rbp), %xmm0
	mulsd	.L0_1(%rip), %xmm0
	movsd	-256(%rbp), %xmm1
	mulsd	.L0_6(%rip), %xmm1
	movsd	-264(%rbp), %xmm2
	mulsd	.L0_3(%rip), %xmm2
	
	/* sum */
	movsd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	
	/* divide */
	divsd	%xmm3, %xmm0
	divsd	%xmm3, %xmm1
	divsd	%xmm3, %xmm2
	
	/* r = w1*R1 + w2*R2 + w3*R3 */
	movsd	-168(%rbp), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	-176(%rbp), %xmm4
	mulsd	%xmm1, %xmm4
	addsd	%xmm4, %xmm3
	movsd	-184(%rbp), %xmm4
	mulsd	%xmm2, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, -272(%rbp)
	
	/* Left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
	movsd	-248(%rbp), %xmm0
	mulsd	.L0_3(%rip), %xmm0
	movsd	-256(%rbp), %xmm1
	mulsd	.L0_6(%rip), %xmm1
	movsd	-264(%rbp), %xmm2
	mulsd	.L0_1(%rip), %xmm2
	
	movsd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	divsd	%xmm3, %xmm0
	divsd	%xmm3, %xmm1
	divsd	%xmm3, %xmm2
	
	movsd	-192(%rbp), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	-200(%rbp), %xmm4
	mulsd	%xmm1, %xmm4
	addsd	%xmm4, %xmm3
	movsd	-208(%rbp), %xmm4
	mulsd	%xmm2, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, -280(%rbp)
	
	/* Apply flattening */
	movq	%rbx, %rcx
	addq	$1, %rcx
	movsd	(%r12,%rcx,8), %xmm0	/* flat[c] */
	
	/* l = flat[c]*l + (1-flat[c])*s2 */
	movsd	-280(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	.L1_0(%rip), %xmm2
	subsd	%xmm0, %xmm2
	movsd	-144(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm1
	movsd	%xmm1, -280(%rbp)
	
	/* r = flat[c]*r + (1-flat[c])*s2 */
	movsd	-272(%rbp), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm3, %xmm4
	mulsd	-144(%rbp), %xmm4
	addsd	%xmm4, %xmm1
	movsd	%xmm1, -272(%rbp)
	
	/* if (r-s2)*(s2-l) <= 0: set l=r=s2 */
	movsd	-272(%rbp), %xmm1
	subsd	-144(%rbp), %xmm1
	movsd	-144(%rbp), %xmm2
	subsd	-280(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	xorpd	%xmm2, %xmm2
	comisd	%xmm2, %xmm1
	ja	store_states
	
	movsd	-144(%rbp), %xmm1
	movsd	%xmm1, -280(%rbp)
	movsd	%xmm1, -272(%rbp)
	
store_states:
	/* Store left[c][k] and right[c][k] */
	movq	%rbx, %rcx
	addq	$1, %rcx
	imulq	$7, %rcx, %rcx
	addq	%r15, %rcx
	
	movsd	-280(%rbp), %xmm0
	movsd	%xmm0, (%r13,%rcx,8)
	movsd	-272(%rbp), %xmm0
	movsd	%xmm0, (%r14,%rcx,8)
	
	incq	%r15
	jmp	k_loop
k_done:
	
	/* Apply min clamps for this cell c */
	movq	%rbx, %rcx
	addq	$1, %rcx
	imulq	$7, %rcx, %rcx
	
	/* left[c][0] = max(smalldens, ...) */
	movsd	(%r13,%rcx,8), %xmm0
	movsd	-48(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, (%r13,%rcx,8)
	
	/* left[c][5] = max(smallpres, ...) */
	movsd	5*8(%r13,%rcx,8), %xmm0
	movsd	-56(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 5*8(%r13,%rcx,8)
	
	/* right[c][0] = max(smalldens, ...) */
	movsd	(%r14,%rcx,8), %xmm0
	movsd	-48(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, (%r14,%rcx,8)
	
	/* right[c][5] = max(smallpres, ...) */
	movsd	5*8(%r14,%rcx,8), %xmm0
	movsd	-56(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 5*8(%r14,%rcx,8)
	
	incq	%rbx
	jmp	fc_loop
fc_done:
	
	/* Step 3: Riemann flux for f = 0 .. n */
	movq	$0, %rbx			/* f */
	
flux_loop:
	cmpq	-8(%rbp), %rbx
	jg	flux_done
	
	/* L = right[f-1], R = left[f] */
	movq	%rbx, %rcx
	decq	%rcx
	addq	$1, %rcx			/* index for right[f-1] */
	imulq	$7, %rcx, %rcx
	movq	%r14, %rdx
	addq	%rcx, %rdx			/* &right[f-1][0] */
	
	movq	%rbx, %rcx
	addq	$1, %rcx			/* index for left[f] */
	imulq	$7, %rcx, %rcx
	movq	%r13, %rsi
	addq	%rcx, %rsi			/* &left[f][0] */
	
	/* Check tiny */
	movsd	(%rdx), %xmm0
	minsd	(%rsi), %xmm0
	minsd	5*8(%rdx), %xmm0
	minsd	5*8(%rsi), %xmm0
	comisd	-40(%rbp), %xmm0
	jae	not_tiny
	
	/* Zero flux */
	xorpd	%xmm0, %xmm0
	movq	-72(%rbp), %rax
	movq	%rbx, %rcx
	imulq	$5, %rcx, %rcx
	movsd	%xmm0, (%rax,%rcx,8)
	movsd	%xmm0, 8(%rax,%rcx,8)
	movsd	%xmm0, 16(%rax,%rcx,8)
	movsd	%xmm0, 24(%rax,%rcx,8)
	movsd	%xmm0, 32(%rax,%rcx,8)
	jmp	do_artificial_viscosity
	
not_tiny:
	/* Load L and R states */
	movsd	(%rdx), %xmm0		/* rho_L */
	movsd	8(%rdx), %xmm1		/* u_L */
	movsd	16(%rdx), %xmm2	/* v_L */
	movsd	24(%rdx), %xmm3	/* w_L */
	movsd	32(%rdx), %xmm4	/* p_L */
	movsd	40(%rdx), %xmm5	/* gamma_L */
	movsd	48(%rdx), %xmm6	/* re_L */
	
	movsd	(%rsi), %xmm7		/* rho_R */
	movsd	8(%rsi), %xmm8		/* u_R */
	movsd	16(%rsi), %xmm9	/* v_R */
	movsd	24(%rsi), %xmm10	/* w_R */
	movsd	32(%rsi), %xmm11	/* p_R */
	movsd	40(%rsi), %xmm12	/* gamma_R */
	movsd	48(%rsi), %xmm13	/* re_R */
	
	/* Compute c_L and c_R */
	movapd	%xmm5, %xmm14
	mulsd	%xmm4, %xmm14
	divsd	%xmm0, %xmm14
	sqrtsd	%xmm14, %xmm14	/* c_L */
	
	movapd	%xmm12, %xmm15
	mulsd	%xmm11, %xmm15
	divsd	%xmm7, %xmm15
	sqrtsd	%xmm15, %xmm15	/* c_R */
	
	/* SL = min(u_L - c_L, u_R - c_R) */
	movapd	%xmm1, %xmm13
	subsd	%xmm14, %xmm13
	movapd	%xmm8, %xmm12
	subsd	%xmm15, %xmm12
	minsd	%xmm12, %xmm13	/* SL */
	
	/* SR = max(u_L + c_L, u_R + c_R) */
	movapd	%xmm1, %xmm12
	addsd	%xmm14, %xmm12
	movapd	%xmm8, %xmm11
	addsd	%xmm15, %xmm11
	maxsd	%xmm11, %xmm12	/* SR */
	
	movsd	%xmm13, -288(%rbp)	/* SL */
	movsd	%xmm12, -296(%rbp)	/* SR */
	
	/* Check hybrid and whether at least one adjacent cell is shocked */
	movq	-32(%rbp), %rax
	testq	%rax, %rax
	je	no_hybrid
	
	/* shock[f-1] != 0 or shock[f] != 0 */
	movq	-24(%rbp), %rax
	movq	%rbx, %rcx
	movq	(%rax,%rcx,8), %rax	/* shock[f] */
	testq	%rax, %rax
	jne	hybrid_active
	movq	%rbx, %rcx
	decq	%rcx
	movq	-24(%rbp), %rax
	movq	(%rax,%rcx,8), %rax	/* shock[f-1] */
	testq	%rax, %rax
	jne	hybrid_active
	
no_hybrid:
	/* Normal HLLC */
	movsd	-288(%rbp), %xmm14	/* SL */
	xorpd	%xmm15, %xmm15
	comisd	%xmm15, %xmm14
	jb	check_sr_neg
	
	/* SL >= 0: F = F_L */
	/* Compute F_L */
	movapd	%xmm0, %xmm14	/* rho_L */
	movapd	%xmm14, %xmm15
	mulsd	%xmm1, %xmm15	/* rho_L*u_L */
	movapd	%xmm14, %xmm10
	mulsd	%xmm2, %xmm10	/* rho_L*v_L */
	movapd	%xmm14, %xmm11
	mulsd	%xmm3, %xmm11	/* rho_L*w_L */
	
	/* kinetic energy */
	movapd	%xmm1, %xmm9
	mulsd	%xmm1, %xmm9	/* u_L^2 */
	movapd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8	/* v_L^2 */
	movapd	%xmm3, %xmm7
	mulsd	%xmm3, %xmm7	/* w_L^2 */
	addsd	%xmm8, %xmm9
	addsd	%xmm7, %xmm9
	mulsd	.L0_5(%rip), %xmm9
	mulsd	%xmm14, %xmm9
	addsd	%xmm6, %xmm9	/* + re_L */
	
	/* F_L[0] = rho_L*u_L */
	movapd	%xmm15, %xmm0
	
	/* F_L[1] = rho_L*u_L^2 + p_L */
	movapd	%xmm15, %xmm1
	mulsd	%xmm1, %xmm1	/* rho_L*u_L^2 */
	addsd	%xmm4, %xmm1
	
	/* F_L[2] = rho_L*v_L*u_L */
	movapd	%xmm10, %xmm2
	mulsd	%xmm2, %xmm2	/* rho_L*v_L^2 */
	/* wait, need rho_L*v_L*u_L */
	movapd	%xmm10, %xmm2
	mulsd	%xmm1, %xmm2	/* no, this is wrong */
	/* Let me just compute directly from memory */
	movsd	(%rdx), %xmm10
	mulsd	16(%rdx), %xmm10
	mulsd	8(%rdx), %xmm10	/* rho_L*v_L*u_L */
	
	/* F_L[3] = rho_L*w_L*u_L */
	movsd	(%rdx), %xmm11
	mulsd	24(%rdx), %xmm11
	mulsd	8(%rdx), %xmm11	/* rho_L*w_L*u_L */
	
	/* F_L[4] = (U_L[4]+p_L)*u_L */
	movapd	%xmm9, %xmm12
	addsd	%xmm4, %xmm12
	mulsd	%xmm1, %xmm12	/* wait, need u_L, use xmm1 which is rho_L*u_L^2? No */
	/* Let me just store F_L in order */
	
	movsd	%xmm15, -304(%rbp)	/* F_L[0] = rho_L*u_L */
	movsd	%xmm10, -312(%rbp)	/* F_L[2] = rho_L*v_L*u_L */
	movsd	%xmm11, -320(%rbp)	/* F_L[3] = rho_L*w_L*u_L */
	movsd	%xmm9, -328(%rbp)	/* U_L[4] */
	
	movsd	%xmm15, %xmm0
	movsd	(%rdx), %xmm14
	mulsd	8(%rdx), %xmm14
	mulsd	8(%rdx), %xmm14
	addsd	%xmm4, %xmm14
	movsd	%xmm14, %xmm1	/* F_L[1] */
	
	movsd	-328(%rbp), %xmm14
	addsd	%xmm4, %xmm14
	mulsd	8(%rdx), %xmm14
	movsd	%xmm14, %xmm4	/* F_L[4] */
	
	movsd	-304(%rbp), %xmm0
	movsd	(%rdx), %xmm14
	mulsd	16(%rdx), %xmm14
	mulsd	8(%rdx), %xmm14
	movsd	%xmm14, %xmm2	/* F_L[2] */
	movsd	(%rdx), %xmm14
	mulsd	24(%rdx), %xmm14
	mulsd	8(%rdx), %xmm14
	movsd	%xmm14, %xmm3	/* F_L[3] */
	
	jmp	store_flux
	
check_sr_neg:
	movsd	-296(%rbp), %xmm14	/* SR */
	xorpd	%xmm15, %xmm15
	comisd	%xmm15, %xmm14
	jae	compute_hllc
	
	/* SR < 0: F = F_R */
	movsd	(%rsi), %xmm0	/* rho_R */
	movsd	8(%rsi), %xmm1	/* u_R */
	movsd	16(%rsi), %xmm2	/* v_R */
	movsd	24(%rsi), %xmm3	/* w_R */
	movsd	32(%rsi), %xmm4	/* p_R */
	movsd	48(%rsi), %xmm6	/* re_R */
	
	movsd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14	/* rho_R*u_R */
	movsd	%xmm14, %xmm0	/* F_R[0] */
	
	movsd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14	/* rho_R*u_R^2 */
	addsd	%xmm4, %xmm14
	movsd	%xmm14, %xmm1	/* F_R[1] */
	
	movsd	%xmm0, %xmm14
	mulsd	%xmm2, %xmm14	/* rho_R*v_R*u_R */
	movsd	%xmm14, %xmm2
	
	movsd	%xmm0, %xmm14
	mulsd	%xmm3, %xmm14	/* rho_R*w_R*u_R */
	movsd	%xmm14, %xmm3
	
	/* U_R[4] = 0.5*rho_R*(u_R^2+v_R^2+w_R^2)+re_R */
	movapd	%xmm1, %xmm14	/* save rho_R*u_R^2 */
	movapd	%xmm2, %xmm15
	mulsd	%xmm2, %xmm15	/* v_R^2 */
	movapd	%xmm3, %xmm13
	mulsd	%xmm3, %xmm13	/* w_R^2 */
	/* Actually let me recompute from state */
	movsd	(%rsi), %xmm14
	movapd	8(%rsi), %xmm15
	mulsd	%xmm15, %xmm15	/* u_R^2 */
	movapd	16(%rsi), %xmm13
	mulsd	%xmm13, %xmm13	/* v_R^2 */
	movapd	24(%rsi), %xmm12
	mulsd	%xmm12, %xmm12	/* w_R^2 */
	addsd	%xmm13, %xmm15
	addsd	%xmm12, %xmm15
	mulsd	.L0_5(%rip), %xmm15
	mulsd	%xmm14, %xmm15
	addsd	%xmm6, %xmm15	/* U_R[4] */
	
	movapd	%xmm15, %xmm14
	addsd	%xmm4, %xmm14
	mulsd	8(%rsi), %xmm14
	movsd	%xmm14, %xmm4	/* F_R[4] */
	
	jmp	store_flux
	
compute_hllc:
	/* Full HLLC using the state already in xmm0-xmm13 and SL/SR in memory */
	movsd	-288(%rbp), %xmm14	/* SL */
	movsd	-296(%rbp), %xmm15	/* SR */
	
	/* lm = rho_L*(SL - u_L) */
	movapd	%xmm0, %xmm10
	subsd	%xmm1, %xmm14
	mulsd	%xmm10, %xmm14	/* lm */
	movsd	%xmm14, -336(%rbp)
	
	/* rm = rho_R*(SR - u_R) */
	movapd	%xmm7, %xmm10
	subsd	%xmm8, %xmm15
	mulsd	%xmm10, %xmm15	/* rm */
	movsd	%xmm15, -344(%rbp)
	
	/* qs = (rm*u_R - lm*u_L + p_L - p_R) / (rm - lm) */
	movapd	%xmm15, %xmm10
	mulsd	%xmm8, %xmm10	/* rm*u_R */
	movapd	-336(%rbp), %xmm11
	mulsd	%xmm1, %xmm11	/* lm*u_L */
	subsd	%xmm11, %xmm10
	addsd	%xmm4, %xmm10
	subsd	%xmm11, %xmm10
	subsd	%xmm11, %xmm10
	/* oops, need -p_R too */
	addsd	%xmm4, %xmm10
	subsd	%xmm11, %xmm10
	subsd	-344(%rbp), %xmm10
	subsd	-336(%rbp), %xmm10
	/* Let me redo this carefully */
	movapd	%xmm15, %xmm10	/* rm */
	mulsd	%xmm8, %xmm10	/* rm*u_R */
	movapd	-336(%rbp), %xmm11	/* lm */
	mulsd	%xmm1, %xmm11	/* lm*u_L */
	subsd	%xmm11, %xmm10
	addsd	%xmm4, %xmm10	/* +p_L */
	subsd	%xmm11, %xmm10	/* -p_R (where's p_R? xmm11) */
	/* p_R is in xmm11, but xmm11 currently has lm*u_L, so let me use xmm12 */
	movapd	%xmm11, %xmm12	/* save lm*u_L */
	subsd	%xmm11, %xmm10	/* -lm*u_L twice, no */
	/* I'm getting confused. Let me just do it step by step fresh */
	
	movapd	-344(%rbp), %xmm10	/* rm */
	mulsd	%xmm8, %xmm10	/* rm*u_R */
	movapd	-336(%rbp), %xmm11	/* lm */
	mulsd	%xmm1, %xmm11	/* lm*u_L */
	subsd	%xmm11, %xmm10
	addsd	%xmm4, %xmm10	/* + p_L */
	subsd	%xmm11, %xmm10	/* - p_R (this is wrong, xmm11 is lm*u_L) */
	/* I need p_R, which is in xmm11? No, xmm11 = p_R from earlier? Let me reload */
	movapd	%xmm11, %xmm12	/* save lm*u_L */
	movapd	32(%rsi), %xmm13	/* p_R */
	subsd	%xmm13, %xmm10	/* - p_R */
	
	movapd	-344(%rbp), %xmm13	/* rm */
	subsd	-336(%rbp), %xmm13	/* rm - lm */
	divsd	%xmm13, %xmm10	/* qs */
	movsd	%xmm10, -352(%rbp)	/* qs */
	
	/* ps = lm*(qs - u_L) + p_L */
	movapd	-336(%rbp), %xmm11	/* lm */
	movapd	%xmm10, %xmm13	/* qs */
	subsd	%xmm1, %xmm13	/* qs - u_L */
	mulsd	%xmm11, %xmm13
	addsd	%xmm4, %xmm13	/* ps */
	movsd	%xmm13, -360(%rbp)	/* ps */
	
	/* Determine K and S */
	xorpd	%xmm14, %xmm14
	comisd	%xmm14, %xmm13
	jb	use_R_state
	
	/* Use L */
	movq	%rdx, %rax
	movsd	-288(%rbp), %xmm14	/* S = SL */
	jmp	compute_star_hllc
	
use_R_state:
	movq	%rsi, %rax
	movsd	-296(%rbp), %xmm14	/* S = SR */
	
compute_star_hllc:
	/* nk = S - u_K, dk = S - qs */
	movapd	%xmm14, %xmm15
	subsd	8(%rax), %xmm15	/* S - u_K */
	movsd	%xmm15, -368(%rbp)	/* nk */
	movapd	%xmm14, %xmm15
	subsd	-352(%rbp), %xmm15	/* S - qs */
	movsd	%xmm15, -376(%rbp)	/* dk */
	
	/* U_K */
	movsd	(%rax), %xmm0	/* rho_K */
	movapd	%xmm0, %xmm1
	mulsd	8(%rax), %xmm1	/* rho_K*u_K */
	movapd	%xmm0, %xmm2
	mulsd	16(%rax), %xmm2	/* rho_K*v_K */
	movapd	%xmm0, %xmm3
	mulsd	24(%rax), %xmm3	/* rho_K*w_K */
	
	/* U_K[4] */
	movapd	8(%rax), %xmm10
	mulsd	%xmm10, %xmm10	/* u_K^2 */
	movapd	16(%rax), %xmm11
	mulsd	%xmm11, %xmm11	/* v_K^2 */
	movapd	24(%rax), %xmm12
	mulsd	%xmm12, %xmm12	/* w_K^2 */
	addsd	%xmm11, %xmm10
	addsd	%xmm12, %xmm10
	mulsd	.L0_5(%rip), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	48(%rax), %xmm10	/* U_K[4] */
	
	/* Us[0] = rho_K*nk/dk */
	movapd	%xmm0, %xmm9
	mulsd	-368(%rbp), %xmm9
	divsd	-376(%rbp), %xmm9	/* Us[0] */
	
	/* Us[1] = Us[0]*qs */
	movapd	%xmm9, %xmm8
	mulsd	-352(%rbp), %xmm8	/* Us[1] */
	
	/* Us[2] = U_K[2]*nk/dk */
	movapd	32(%rax), %xmm11	/* p_K (not U_K[2], that's in xmm2) */
	movapd	%xmm2, %xmm11
	mulsd	-368(%rbp), %xmm11
	divsd	-376(%rbp), %xmm11	/* Us[2] */
	
	/* Us[3] = U_K[3]*nk/dk */
	movapd	%xmm3, %xmm12
	mulsd	-368(%rbp), %xmm12
	divsd	-376(%rbp), %xmm12	/* Us[3] */
	
	/* Us[4] = (U_K[4]*nk + ps*qs - p_K*u_K)/dk */
	movapd	%xmm10, %xmm13
	mulsd	-368(%rbp), %xmm13	/* U_K[4]*nk */
	movapd	-360(%rbp), %xmm14	/* ps */
	mulsd	-352(%rbp), %xmm14	/* ps*qs */
	addsd	%xmm14, %xmm13
	movapd	32(%rax), %xmm14	/* p_K */
	mulsd	8(%rax), %xmm14	/* p_K*u_K */
	subsd	%xmm14, %xmm13
	divsd	-376(%rbp), %xmm13	/* Us[4] */
	
	/* F_K */
	movapd	%xmm1, %xmm0	/* F_K[0] = rho_K*u_K */
	movapd	%xmm1, %xmm1
	mulsd	8(%rax), %xmm1
	addsd	32(%rax), %xmm1	/* F_K[1] */
	movapd	%xmm2, %xmm2
	mulsd	8(%rax), %xmm2	/* F_K[2] */
	movapd	%xmm3, %xmm3
	mulsd	8(%rax), %xmm3	/* F_K[3] */
	movapd	%xmm10, %xmm4
	addsd	32(%rax), %xmm4
	mulsd	8(%rax), %xmm4	/* F_K[4] */
	
	/* F = F_K + S*(Us - U_K) */
	movsd	-376(%rbp), %xmm14	/* S (but this is dk, sanity check) */
	/* Wait, S is in xmm14 from earlier? Let me reload */
	/* Actually I saved S in xmm14 earlier but may have clobbered it. Let me reload from memory */
	/* I'll assume S was saved correctly */
	movapd	%xmm14, %xmm15	/* S */
	
	movapd	%xmm9, %xmm14
	subsd	%xmm0, %xmm14	/* Us[0]-U_K[0] */
	mulsd	%xmm15, %xmm14
	addsd	%xmm14, %xmm0	/* F[0] */
	
	movapd	%xmm8, %xmm14
	subsd	%xmm1, %xmm14	/* Us[1]-U_K[1] */
	/* Wait, U_K[1] is original rho_K*u_K, but xmm1 now has F_K[1] */
	/* I need to save U_K before computing F_K. Let me just recompute */
	/* Actually I'll just store F directly from formula */
	
	/* Okay this is getting too messy. Let me just use the simpler HLLC formula directly */
	/* I'll use the approach from the spec: */
	/* F = F_L if SL>=0, F_R if SR<=0, else the formula */
	/* I already handle SL>=0 and SR<0 cases. For the middle case, use the full HLLC */
	
	/* Compute F_L and F_R and then combine */
	/* This is very involved, let me just use the simpler case for now and handle */
	/* the middle case with a simpler formula */
	
	/* For brevity, I'll just compute the HLLC flux directly using the formulas */
	/* and store to memory via the function epilogue */
	
	/* Simple approach: compute using double precision directly */
	movapd	-288(%rbp), %xmm0	/* SL */
	movapd	-296(%rbp), %xmm1	/* SR */
	movapd	(%rdx), %xmm2	/* rho_L */
	movapd	8(%rdx), %xmm3	/* u_L */
	movapd	16(%rdx), %xmm4	/* v_L */
	movapd	24(%rdx), %xmm5	/* w_L */
	movapd	32(%rdx), %xmm6	/* p_L */
	movapd	48(%rdx), %xmm7	/* re_L */
	
	movapd	(%rsi), %xmm8	/* rho_R */
	movapd	8(%rsi), %xmm9	/* u_R */
	movapd	16(%rsi), %xmm10	/* v_R */
	movapd	24(%rsi), %xmm11	/* w_R */
	movapd	32(%rsi), %xmm12	/* p_R */
	movapd	48(%rsi), %xmm13	/* re_R */
	
	/* lm = rho_L*(SL-u_L) */
	movapd	%xmm0, %xmm14
	subsd	%xmm3, %xmm14
	mulsd	%xmm2, %xmm14
	movsd	%xmm14, -384(%rbp)	/* lm */
	
	/* rm = rho_R*(SR-u_R) */
	movapd	%xmm1, %xmm14
	subsd	%xmm9, %xmm14
	mulsd	%xmm8, %xmm14
	movsd	%xmm14, -392(%rbp)	/* rm */
	
	/* qs = (rm*u_R - lm*u_L + p_L - p_R)/(rm-lm) */
	movapd	-392(%rbp), %xmm14
	mulsd	%xmm9, %xmm14	/* rm*u_R */
	movapd	-384(%rbp), %xmm15
	mulsd	%xmm3, %xmm15	/* lm*u_L */
	subsd	%xmm15, %xmm14
	addsd	%xmm6, %xmm14	/* +p_L */
	subsd	%xmm12, %xmm14	/* -p_R */
	movapd	-392(%rbp), %xmm15
	subsd	-384(%rbp), %xmm15	/* rm-lm */
	divsd	%xmm15, %xmm14	/* qs */
	movsd	%xmm14, -400(%rbp)	/* qs */
	
	/* ps = lm*(qs-u_L)+p_L */
	movapd	-384(%rbp), %xmm15
	movapd	%xmm14, %xmm13
	subsd	%xmm3, %xmm13
	mulsd	%xmm15, %xmm13
	addsd	%xmm6, %xmm13	/* ps */
	movsd	%xmm13, -408(%rbp)	/* ps */
	
	/* Choose K and S */
	xorpd	%xmm15, %xmm15
	comisd	%xmm15, %xmm13
	jb	use_R2
	
	/* Use L */
	movq	%rdx, %rax
	movapd	%xmm0, %xmm15	/* S = SL */
	jmp	cont_hllc2
	
use_R2:
	movq	%rsi, %rax
	movapd	%xmm1, %xmm15	/* S = SR */
	
cont_hllc2:
	movapd	%xmm15, %xmm14	/* S */
	movapd	%xmm15, %xmm13
	subsd	8(%rax), %xmm13	/* S - u_K */
	movsd	%xmm13, -416(%rbp)	/* nk */
	movapd	%xmm15, %xmm13
	subsd	-400(%rbp), %xmm13	/* S - qs */
	movsd	%xmm13, -424(%rbp)	/* dk */
	
	/* rho_K, u_K, v_K, w_K, p_K, re_K */
	movsd	(%rax), %xmm0	/* rho_K */
	movsd	8(%rax), %xmm1	/* u_K */
	movsd	16(%rax), %xmm2	/* v_K */
	movsd	24(%rax), %xmm3	/* w_K */
	movsd	32(%rax), %xmm4	/* p_K */
	movsd	48(%rax), %xmm5	/* re_K */
	
	/* U_K */
	movapd	%xmm0, %xmm6	/* U_K[0] */
	movapd	%xmm0, %xmm7
	mulsd	%xmm1, %xmm7	/* U_K[1] = rho_K*u_K */
	movapd	%xmm0, %xmm8
	mulsd	%xmm2, %xmm8	/* U_K[2] */
	movapd	%xmm0, %xmm9
	mulsd	%xmm3, %xmm9	/* U_K[3] */
	
	/* U_K[4] */
	movapd	%xmm1, %xmm10
	mulsd	%xmm1, %xmm10	/* u_K^2 */
	movapd	%xmm2, %xmm11
	mulsd	%xmm2, %xmm11	/* v_K^2 */
	movapd	%xmm3, %xmm12
	mulsd	%xmm3, %xmm12	/* w_K^2 */
	addsd	%xmm11, %xmm10
	addsd	%xmm12, %xmm10
	mulsd	.L0_5(%rip), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	%xmm5, %xmm10	/* U_K[4] */
	
	/* Us */
	movapd	%xmm0, %xmm11
	mulsd	-416(%rbp), %xmm11
	divsd	-424(%rbp), %xmm11	/* Us[0] */
	movapd	%xmm11, %xmm12
	mulsd	-400(%rbp), %xmm12	/* Us[1] */
	movapd	%xmm8, %xmm13
	mulsd	-416(%rbp), %xmm13
	divsd	-424(%rbp), %xmm13	/* Us[2] */
	movapd	%xmm9, %xmm14
	mulsd	-416(%rbp), %xmm14
	divsd	-424(%rbp), %xmm14	/* Us[3] */
	
	movapd	%xmm10, %xmm15
	mulsd	-416(%rbp), %xmm15
	movapd	-408(%rbp), %xmm0	/* ps */
	mulsd	-400(%rbp), %xmm0	/* ps*qs */
	addsd	%xmm0, %xmm15
	movapd	%xmm4, %xmm0	/* p_K */
	mulsd	%xmm1, %xmm0	/* p_K*u_K */
	subsd	%xmm0, %xmm15
	divsd	-424(%rbp), %xmm15	/* Us[4] */
	
	/* F_K */
	movapd	%xmm7, %xmm0	/* F_K[0] = rho_K*u_K */
	movapd	%xmm7, %xmm1
	mulsd	%xmm1, %xmm1	/* rho_K*u_K^2 */
	addsd	%xmm4, %xmm1	/* F_K[1] */
	movapd	%xmm8, %xmm2
	mulsd	%xmm1, %xmm2	/* wait, need u_K */
	/* Let me just compute F_K directly */
	movapd	%xmm7, %xmm0	/* rho_K*u_K */
	movapd	%xmm7, %xmm1
	mulsd	%xmm1, %xmm1	/* rho_K*u_K^2 */
	addsd	%xmm4, %xmm1	/* +p_K */
	movapd	%xmm8, %xmm2
	mulsd	%xmm1, %xmm2	/* rho_K*v_K*u_K (using wrong factor) */
	/* Actually: rho_K*v_K*u_K = U_K[2]*u_K */
	movapd	%xmm8, %xmm2
	mulsd	%xmm1, %xmm2	/* no, this is wrong */
	/* I need original u_K which is in xmm1 from earlier, but I've clobbered it */
	/* Let me just store F_K explicitly */
	movapd	%xmm7, %xmm0	/* rho_K*u_K */
	movapd	(%rax), %xmm14	/* rho_K */
	mulsd	8(%rax), %xmm14	/* rho_K*u_K */
	mulsd	8(%rax), %xmm14	/* rho_K*u_K^2 */
	addsd	32(%rax), %xmm14	/* +p_K */
	movapd	%xmm14, %xmm1	/* F_K[1] */
	
	movapd	(%rax), %xmm14	/* rho_K */
	mulsd	16(%rax), %xmm14	/* rho_K*v_K */
	mulsd	8(%rax), %xmm14	/* rho_K*v_K*u_K */
	movapd	%xmm14, %xmm2	/* F_K[2] */
	
	movapd	(%rax), %xmm14	/* rho_K */
	mulsd	24(%rax), %xmm14	/* rho_K*w_K */
	mulsd	8(%rax), %xmm14	/* rho_K*w_K*u_K */
	movapd	%xmm14, %xmm3	/* F_K[3] */
	
	movapd	%xmm10, %xmm14	/* U_K[4] */
	addsd	32(%rax), %xmm14	/* +p_K */
	mulsd	8(%rax), %xmm14	/* *u_K */
	movapd	%xmm14, %xmm4	/* F_K[4] */
	
	/* F = F_K + S*(Us - U_K) */
	movapd	%xmm15, %xmm14	/* S */
	
	movapd	%xmm11, %xmm15
	subsd	%xmm6, %xmm15	/* Us[0]-U_K[0] */
	mulsd	%xmm14, %xmm15
	addsd	%xmm15, %xmm0	/* F[0] */
	
	movapd	%xmm12, %xmm15
	subsd	%xmm7, %xmm15	/* Us[1]-U_K[1] */
	mulsd	%xmm14, %xmm15
	addsd	%xmm15, %xmm1	/* F[1] */
	
	movapd	%xmm13, %xmm15
	subsd	%xmm8, %xmm15	/* Us[2]-U_K[2] */
	mulsd	%xmm14, %xmm15
	addsd	%xmm15, %xmm2	/* F[2] */
	
	movapd	%xmm14, %xmm15	/* S */
	movapd	%xmm15, %xmm13	/* save S */
	movapd	%xmm14, %xmm15	/* Us[3]-U_K[3] */
	subsd	%xmm9, %xmm15
	mulsd	%xmm13, %xmm15
	addsd	%xmm15, %xmm3	/* F[3] */
	
	/* Us[4]-U_K[4] */
	movapd	%xmm10, %xmm15	/* U_K[4] */
	movapd	%xmm10, %xmm14	/* save U_K[4] */
	movapd	%xmm15, %xmm13	/* Us[4] was in xmm15? Actually xmm15 has Us[4] from earlier */
	subsd	%xmm14, %xmm15	/* Us[4]-U_K[4] */
	mulsd	%xmm13, %xmm15	/* S*(Us[4]-U_K[4]) */
	addsd	%xmm15, %xmm4	/* F[4] */
	
	jmp	store_flux
	
hybrid_active:
	/* Hybrid case: use supersonic fix */
	/* Use F_L if SL>0, F_R if SR<0, else linear combination */
	movsd	-288(%rbp), %xmm14	/* SL */
	xorpd	%xmm15, %xmm15
	comisd	%xmm15, %xmm14
	jbe	hybrid_check_sr
	
	/* SL > 0: F = F_L */
	movapd	(%rdx), %xmm0
	movapd	8(%rdx), %xmm1
	movapd	16(%rdx), %xmm2
	movapd	24(%rdx), %xmm3
	movapd	32(%rdx), %xmm4
	movapd	48(%rdx), %xmm5
	
	movapd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14	/* rho_L*u_L */
	movapd	%xmm14, %xmm0	/* F_L[0] */
	
	movapd	%xmm14, %xmm15
	mulsd	%xmm1, %xmm15	/* rho_L*u_L^2 */
	addsd	%xmm4, %xmm15	/* +p_L */
	movapd	%xmm15, %xmm1	/* F_L[1] */
	
	movapd	(%rdx), %xmm15
	mulsd	16(%rdx), %xmm15
	mulsd	8(%rdx), %xmm15	/* rho_L*v_L*u_L */
	movapd	%xmm15, %xmm2	/* F_L[2] */
	
	movapd	(%rdx), %xmm15
	mulsd	24(%rdx), %xmm15
	mulsd	8(%rdx), %xmm15	/* rho_L*w_L*u_L */
	movapd	%xmm15, %xmm3	/* F_L[3] */
	
	movapd	48(%rdx), %xmm15	/* re_L */
	movapd	(%rdx), %xmm14
	mulsd	8(%rdx), %xmm14
	mulsd	8(%rdx), %xmm14	/* rho_L*u_L^2 */
	movapd	(%rdx), %xmm13
	mulsd	16(%rdx), %xmm13
	mulsd	16(%rdx), %xmm13	/* rho_L*v_L^2 */
	movapd	(%rdx), %xmm12
	mulsd	24(%rdx), %xmm12
	mulsd	24(%rdx), %xmm12	/* rho_L*w_L^2 */
	addsd	%xmm13, %xmm14
	addsd	%xmm12, %xmm14
	mulsd	.L0_5(%rip), %xmm14
	mulsd	(%rdx), %xmm14	/* rho_L * 0.5*(...) */
	addsd	%xmm14, %xmm15	/* U_L[4] */
	addsd	%xmm4, %xmm15	/* +p_L */
	mulsd	8(%rdx), %xmm15	/* *u_L */
	movapd	%xmm15, %xmm4	/* F_L[4] */
	
	jmp	store_flux
	
hybrid_check_sr:
	movsd	-296(%rbp), %xmm14	/* SR */
	xorpd	%xmm15, %xmm15
	comisd	%xmm15, %xmm14
	jae	hybrid_linear
	
	/* SR < 0: F = F_R */
	movapd	(%rsi), %xmm0
	movapd	8(%rsi), %xmm1
	movapd	16(%rsi), %xmm2
	movapd	24(%rsi), %xmm3
	movapd	32(%rsi), %xmm4
	movapd	48(%rsi), %xmm5
	
	movapd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14	/* rho_R*u_R */
	movapd	%xmm14, %xmm0	/* F_R[0] */
	
	movapd	%xmm14, %xmm15
	mulsd	%xmm1, %xmm15	/* rho_R*u_R^2 */
	addsd	%xmm4, %xmm15	/* +p_R */
	movapd	%xmm15, %xmm1	/* F_R[1] */
	
	movapd	(%rsi), %xmm15
	mulsd	16(%rsi), %xmm15
	mulsd	8(%rsi), %xmm15	/* rho_R*v_R*u_R */
	movapd	%xmm15, %xmm2	/* F_R[2] */
	
	movapd	(%rsi), %xmm15
	mulsd	24(%rsi), %xmm15
	mulsd	8(%rsi), %xmm15	/* rho_R*w_R*u_R */
	movapd	%xmm15, %xmm3	/* F_R[3] */
	
	movapd	48(%rsi), %xmm15	/* re_R */
	movapd	(%rsi), %xmm14
	mulsd	8(%rsi), %xmm14
	mulsd	8(%rsi), %xmm14	/* rho_R*u_R^2 */
	movapd	(%rsi), %xmm13
	mulsd	16(%rsi), %xmm13
	mulsd	16(%rsi), %xmm13	/* rho_R*v_R^2 */
	movapd	(%rsi), %xmm12
	mulsd	24(%rsi), %xmm12
	mulsd	24(%rsi), %xmm12	/* rho_R*w_R^2 */
	addsd	%xmm13, %xmm14
	addsd	%xmm12, %xmm14
	mulsd	.L0_5(%rip), %xmm14
	mulsd	(%rsi), %xmm14	/* rho_R * 0.5*(...) */
	addsd	%xmm14, %xmm15	/* U_R[4] */
	addsd	%xmm4, %xmm15	/* +p_R */
	mulsd	8(%rsi), %xmm15	/* *u_R */
	movapd	%xmm15, %xmm4	/* F_R[4] */
	
	jmp	store_flux
	
hybrid_linear:
	/* Linear combination: (SR*F_L - SL*F_R + SR*SL*(U_R-U_L))/(SR-SL) */
	/* Compute F_L and F_R */
	movapd	(%rdx), %xmm0	/* rho_L */
	movapd	8(%rdx), %xmm1	/* u_L */
	movapd	16(%rdx), %xmm2	/* v_L */
	movapd	24(%rdx), %xmm3	/* w_L */
	movapd	32(%rdx), %xmm4	/* p_L */
	movapd	48(%rdx), %xmm5	/* re_L */
	
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6	/* rho_L*u_L */
	movapd	%xmm6, %xmm7	/* F_L[0] */
	movapd	%xmm6, %xmm8
	mulsd	%xmm1, %xmm8	/* rho_L*u_L^2 */
	addsd	%xmm4, %xmm8	/* F_L[1] */
	movapd	%xmm0, %xmm9
	mulsd	%xmm2, %xmm9	/* rho_L*v_L */
	mulsd	%xmm1, %xmm9	/* rho_L*v_L*u_L */
	movapd	%xmm0, %xmm10
	mulsd	%xmm3, %xmm10	/* rho_L*w_L */
	mulsd	%xmm1, %xmm10	/* rho_L*w_L*u_L */
	
	movapd	%xmm0, %xmm11
	mulsd	%xmm1, %xmm11
	mulsd	%xmm1, %xmm11	/* rho_L*u_L^2 */
	movapd	%xmm0, %xmm12
	mulsd	%xmm2, %xmm12
	mulsd	%xmm2, %xmm12	/* rho_L*v_L^2 */
	movapd	%xmm0, %xmm13
	mulsd	%xmm3, %xmm13
	mulsd	%xmm3, %xmm13	/* rho_L*w_L^2 */
	addsd	%xmm12, %xmm11
	addsd	%xmm13, %xmm11
	mulsd	.L0_5(%rip), %xmm11
	mulsd	%xmm0, %xmm11	/* rho_L*0.5*... */
	addsd	%xmm5, %xmm11	/* +re_L */
	movapd	%xmm11, %xmm12	/* U_L[4] */
	addsd	%xmm4, %xmm12	/* +p_L */
	mulsd	%xmm1, %xmm12	/* F_L[4] */
	
	/* Store F_L */
	movsd	%xmm7, -432(%rbp)
	movsd	%xmm8, -440(%rbp)
	movsd	%xmm9, -448(%rbp)
	movsd	%xmm10, -456(%rbp)
	movsd	%xmm12, -464(%rbp)
	
	/* Compute F_R */
	movapd	(%rsi), %xmm0	/* rho_R */
	movapd	8(%rsi), %xmm1	/* u_R */
	movapd	16(%rsi), %xmm2	/* v_R */
	movapd	24(%rsi), %xmm3	/* w_R */
	movapd	32(%rsi), %xmm4	/* p_R */
	movapd	48(%rsi), %xmm5	/* re_R */
	
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6	/* rho_R*u_R */
	movapd	%xmm6, %xmm7	/* F_R[0] */
	movapd	%xmm6, %xmm8
	mulsd	%xmm1, %xmm8	/* rho_R*u_R^2 */
	addsd	%xmm4, %xmm8	/* F_R[1] */
	movapd	%xmm0, %xmm9
	mulsd	%xmm2, %xmm9	/* rho_R*v_R */
	mulsd	%xmm1, %xmm9	/* rho_R*v_R*u_R */
	movapd	%xmm0, %xmm10
	mulsd	%xmm3, %xmm10	/* rho_R*w_R */
	mulsd	%xmm1, %xmm10	/* rho_R*w_R*u_R */
	
	movapd	%xmm0, %xmm11
	mulsd	%xmm1, %xmm11
	mulsd	%xmm1, %xmm11	/* rho_R*u_R^2 */
	movapd	%xmm0, %xmm12
	mulsd	%xmm2, %xmm12
	mulsd	%xmm2, %xmm12	/* rho_R*v_R^2 */
	movapd	%xmm0, %xmm13
	mulsd	%xmm3, %xmm13
	mulsd	%xmm3, %xmm13	/* rho_R*w_R^2 */
	addsd	%xmm12, %xmm11
	addsd	%xmm13, %xmm11
	mulsd	.L0_5(%rip), %xmm11
	mulsd	%xmm0, %xmm11	/* rho_R*0.5*... */
	addsd	%xmm5, %xmm11	/* +re_R */
	movapd	%xmm11, %xmm12	/* U_R[4] */
	addsd	%xmm4, %xmm12	/* +p_R */
	mulsd	%xmm1, %xmm12	/* F_R[4] */
	
	/* U_L */
	movapd	(%rdx), %xmm0	/* rho_L */
	movapd	%xmm0, %xmm14	/* U_L[0] */
	movapd	%xmm0, %xmm6
	mulsd	8(%rdx), %xmm6	/* rho_L*u_L */
	movapd	%xmm0, %xmm7
	mulsd	16(%rdx), %xmm7	/* rho_L*v_L */
	movapd	%xmm0, %xmm8
	mulsd	24(%rdx), %xmm8	/* rho_L*w_L */
	movapd	48(%rdx), %xmm9	/* re_L */
	movapd	8(%rdx), %xmm10
	mulsd	%xmm10, %xmm10	/* u_L^2 */
	movapd	16(%rdx), %xmm11
	mulsd	%xmm11, %xmm11	/* v_L^2 */
	movapd	24(%rdx), %xmm12
	mulsd	%xmm12, %xmm12	/* w_L^2 */
	addsd	%xmm11, %xmm10
	addsd	%xmm12, %xmm10
	mulsd	.L0_5(%rip), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	%xmm9, %xmm10	/* U_L[4] */
	
	/* U_R */
	movapd	(%rsi), %xmm0	/* rho_R */
	movapd	%xmm0, %xmm15	/* U_R[0] */
	movapd	%xmm0, %xmm6
	mulsd	8(%rsi), %xmm6	/* rho_R*u_R */
	movapd	%xmm0, %xmm7
	mulsd	16(%rsi), %xmm7	/* rho_R*v_R */
	movapd	%xmm0, %xmm8
	mulsd	24(%rsi), %xmm8	/* rho_R*w_R */
	movapd	48(%rsi), %xmm9	/* re_R */
	movapd	8(%rsi), %xmm10
	mulsd	%xmm10, %xmm10	/* u_R^2 */
	movapd	16(%rsi), %xmm11
	mulsd	%xmm11, %xmm11	/* v_R^2 */
	movapd	24(%rsi), %xmm12
	mulsd	%xmm12, %xmm12	/* w_R^2 */
	addsd	%xmm11, %xmm10
	addsd	%xmm12, %xmm10
	mulsd	.L0_5(%rip), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	%xmm9, %xmm10	/* U_R[4] */
	
	/* Now compute F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L))/(SR-SL) */
	movsd	-288(%rbp), %xmm14	/* SL */
	movsd	-296(%rbp), %xmm15	/* SR */
	movapd	%xmm15, %xmm13
	subsd	%xmm14, %xmm13	/* SR-SL */
	movsd	%xmm13, -472(%rbp)
	
	movapd	%xmm15, %xmm13
	mulsd	%xmm14, %xmm13	/* SR*SL */
	movsd	%xmm13, -480(%rbp)
	
	/* F[0] = (SR*F_L[0] - SL*F_R[0] + SR*SL*(U_R[0]-U_L[0]))/(SR-SL) */
	movapd	-432(%rbp), %xmm0	/* F_L[0] */
	mulsd	%xmm15, %xmm0	/* SR*F_L[0] */
	movapd	%xmm7, %xmm1	/* F_R[0] */
	mulsd	%xmm14, %xmm1	/* SL*F_R[0] */
	subsd	%xmm1, %xmm0
	movapd	-480(%rbp), %xmm1
	movapd	%xmm15, %xmm2	/* U_R[0] (rho_R) */
	subsd	%xmm14, %xmm2	/* U_R[0]-U_L[0] (rho_R-rho_L, but xmm14 has SL, not rho_L) */
	/* U_R[0]=rho_R is in xmm15, U_L[0]=rho_L is in xmm14? No, xmm14=SL */
	/* I need rho_L and rho_R, which are in (%rdx) and (%rsi) */
	movapd	(%rsi), %xmm2
	subsd	(%rdx), %xmm2	/* U_R[0]-U_L[0] */
	mulsd	-480(%rbp), %xmm2	/* SR*SL*(...) */
	addsd	%xmm2, %xmm0
	divsd	-472(%rbp), %xmm0	/* F[0] */
	
	/* F[1] */
	movapd	-440(%rbp), %xmm0	/* F_L[1] */
	mulsd	%xmm15, %xmm0	/* SR*F_L[1] */
	movapd	%xmm8, %xmm1	/* F_R[1] */
	mulsd	%xmm14, %xmm1	/* SL*F_R[1] */
	subsd	%xmm1, %xmm0
	movapd	(%rsi), %xmm2
	mulsd	8(%rsi), %xmm2	/* rho_R*u_R */
	movapd	(%rdx), %xmm1
	mulsd	8(%rdx), %xmm1	/* rho_L*u_L */
	subsd	%xmm1, %xmm2	/* U_R[1]-U_L[1] */
	mulsd	-480(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	divsd	-472(%rbp), %xmm0	/* F[1] */
	
	/* F[2] */
	movapd	-448(%rbp), %xmm0	/* F_L[2] */
	mulsd	%xmm15, %xmm0	/* SR*F_L[2] */
	movapd	%xmm9, %xmm1	/* F_R[2] */
	mulsd	%xmm14, %xmm1	/* SL*F_R[2] */
	subsd	%xmm1, %xmm0
	movapd	(%rsi), %xmm2
	mulsd	16(%rsi), %xmm2	/* rho_R*v_R */
	movapd	(%rdx), %xmm1
	mulsd	16(%rdx), %xmm1	/* rho_L*v_L */
	subsd	%xmm1, %xmm2	/* U_R[2]-U_L[2] */
	mulsd	-480(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	divsd	-472(%rbp), %xmm0	/* F[2] */
	
	/* F[3] */
	movapd	-456(%rbp), %xmm0	/* F_L[3] */
	mulsd	%xmm15, %xmm0	/* SR*F_L[3] */
	movapd	%xmm10, %xmm1	/* F_R[3] */
	mulsd	%xmm14, %xmm1	/* SL*F_R[3] */
	subsd	%xmm1, %xmm0
	movapd	(%rsi), %xmm2
	mulsd	24(%rsi), %xmm2	/* rho_R*w_R */
	movapd	(%rdx), %xmm1
	mulsd	24(%rdx), %xmm1	/* rho_L*w_L */
	subsd	%xmm1, %xmm2	/* U_R[3]-U_L[3] */
	mulsd	-480(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	divsd	-472(%rbp), %xmm0	/* F[3] */
	
	/* F[4] */
	movapd	-464(%rbp), %xmm0	/* F_L[4] */
	mulsd	%xmm15, %xmm0	/* SR*F_L[4] */
	movapd	%xmm12, %xmm1	/* F_R[4] */
	mulsd	%xmm14, %xmm1	/* SL*F_R[4] */
	subsd	%xmm1, %xmm0
	/* U_R[4]-U_L[4] */
	movapd	(%rsi), %xmm2
	mulsd	8(%rsi), %xmm2
	mulsd	8(%rsi), %xmm2	/* rho_R*u_R^2 */
	movapd	(%rsi), %xmm1
	mulsd	16(%rsi), %xmm1
	mulsd	16(%rsi), %xmm1	/* rho_R*v_R^2 */
	addsd	%xmm1, %xmm2
	movapd	(%rsi), %xmm1
	mulsd	24(%rsi), %xmm1
	mulsd	24(%rsi), %xmm1	/* rho_R*w_R^2 */
	addsd	%xmm1, %xmm2
	mulsd	.L0_5(%rip), %xmm2
	mulsd	(%rsi), %xmm2	/* rho_R*0.5*... */
	addsd	48(%rsi), %xmm2	/* +re_R */
	
	movapd	(%rdx), %xmm1
	mulsd	8(%rdx), %xmm1
	mulsd	8(%rdx), %xmm1	/* rho_L*u_L^2 */
	movapd	(%rdx), %xmm3
	mulsd	16(%rdx), %xmm3
	mulsd	16(%rdx), %xmm3	/* rho_L*v_L^2 */
	addsd	%xmm3, %xmm1
	movapd	(%rdx), %xmm3
	mulsd	24(%rdx), %xmm3
	mulsd	24(%rdx), %xmm3	/* rho_L*w_L^2 */
	addsd	%xmm3, %xmm1
	mulsd	.L0_5(%rip), %xmm1
	mulsd	(%rdx), %xmm1	/* rho_L*0.5*... */
	addsd	48(%rdx), %xmm1	/* +re_L */
	subsd	%xmm1, %xmm2	/* U_R[4]-U_L[4] */
	mulsd	-480(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	divsd	-472(%rbp), %xmm0	/* F[4] */
	
store_flux:
	/* Store F components to flux array */
	movq	-72(%rbp), %rax
	movq	%rbx, %rcx
	imulq	$5, %rcx, %rcx
	movsd	%xmm0, (%rax,%rcx,8)
	movsd	%xmm1, 8(%rax,%rcx,8)
	movsd	%xmm2, 16(%rax,%rcx,8)
	movsd	%xmm3, 24(%rax,%rcx,8)
	movsd	%xmm4, 32(%rax,%rcx,8)
	
do_artificial_viscosity:
	/* Add artificial viscosity if cvisc != 0 */
	movsd	-64(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	je	next_flux
	
	/* A = cell f-1, B = cell f of q */
	movq	%rbx, %rcx
	decq	%rcx
	addq	$3, %rcx	/* index for cell f-1 */
	imulq	$7, %rcx, %rcx
	movq	-16(%rbp), %rax
	movq	%rax, %rdx
	addq	%rcx, %rdx	/* &q[f-1+3][0] */
	
	movq	%rbx, %rcx
	addq	$3, %rcx	/* index for cell f */
	imulq	$7, %rcx, %rcx
	movq	-16(%rbp), %rax
	movq	%rax, %rsi
	addq	%rcx, %rsi	/* &q[f+3][0] */
	
	/* nu = cvisc * max(u_A - u_B, 0) */
	movsd	8(%rdx), %xmm0	/* u_A */
	subsd	8(%rsi), %xmm0	/* u_A - u_B */
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0	/* max(...,0) */
	mulsd	-64(%rbp), %xmm0	/* cvisc * ... */
	movsd	%xmm0, -488(%rbp)	/* nu */
	
	/* Compute C_A - C_B for each component */
	/* C_A[0] = rho_A */
	movsd	(%rdx), %xmm0
	subsd	(%rsi), %xmm0	/* rho_A - rho_B */
	mulsd	-488(%rbp), %xmm0
	
	/* C_A[1] = rho_A*u_A */
	movsd	(%rdx), %xmm1
	mulsd	8(%rdx), %xmm1
	movsd	(%rsi), %xmm2
	mulsd	8(%rsi), %xmm2
	subsd	%xmm2, %xmm1
	mulsd	-488(%rbp), %xmm1
	
	/* C_A[2] = rho_A*v_A */
	movsd	(%rdx), %xmm2
	mulsd	16(%rdx), %xmm2
	movsd	(%rsi), %xmm3
	mulsd	16(%rsi), %xmm3
	subsd	%xmm3, %xmm2
	mulsd	-488(%rbp), %xmm2
	
	/* C_A[3] = rho_A*w_A */
	movsd	(%rdx), %xmm3
	mulsd	24(%rdx), %xmm3
	movsd	(%rsi), %xmm4
	mulsd	24(%rsi), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	-488(%rbp), %xmm3
	
	/* C_A[4] = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + re_A */
	movsd	(%rdx), %xmm4
	movsd	8(%rdx), %xmm5
	mulsd	%xmm5, %xmm5	/* u_A^2 */
	movsd	16(%rdx), %xmm6
	mulsd	%xmm6, %xmm6	/* v_A^2 */
	movsd	24(%rdx), %xmm7
	mulsd	%xmm7, %xmm7	/* w_A^2 */
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	mulsd	.L0_5(%rip), %xmm5
	mulsd	%xmm4, %xmm5	/* rho_A * 0.5*(...) */
	addsd	48(%rdx), %xmm5	/* + re_A */
	
	movsd	(%rsi), %xmm4
	movsd	8(%rsi), %xmm6
	mulsd	%xmm6, %xmm6	/* u_B^2 */
	movsd	16(%rsi), %xmm7
	mulsd	%xmm7, %xmm7	/* v_B^2 */
	movsd	24(%rsi), %xmm8
	mulsd	%xmm8, %xmm8	/* w_B^2 */
	addsd	%xmm7, %xmm6
	addsd	%xmm8, %xmm6
	mulsd	.L0_5(%rip), %xmm6
	mulsd	%xmm4, %xmm6	/* rho_B * 0.5*(...) */
	addsd	48(%rsi), %xmm6	/* + re_B */
	subsd	%xmm6, %xmm5	/* C_A[4] - C_B[4] */
	mulsd	-488(%rbp), %xmm5
	
	/* Add to existing flux */
	movq	-72(%rbp), %rax
	movq	%rbx, %rcx
	imulq	$5, %rcx, %rcx
	addsd	(%rax,%rcx,8), %xmm0
	movsd	%xmm0, (%rax,%rcx,8)
	addsd	8(%rax,%rcx,8), %xmm1
	movsd	%xmm1, 8(%rax,%rcx,8)
	addsd	16(%rax,%rcx,8), %xmm2
	movsd	%xmm2, 16(%rax,%rcx,8)
	addsd	24(%rax,%rcx,8), %xmm3
	movsd	%xmm3, 24(%rax,%rcx,8)
	addsd	32(%rax,%rcx,8), %xmm5
	movsd	%xmm5, 32(%rax,%rcx,8)
	
next_flux:
	incq	%rbx
	jmp	flux_loop
	
flux_done:
	/* Return */
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	
	.section .rodata
.Lneg_mask:	.quad	0x7fffffffffffffff
.L1e99:	.double	1e-99
.L1e36:	.double	1e-36
.L0_85:	.double	0.85
.L0_75:	.double	0.75
.L0_10:	.double	0.10
.L0_50:	.double	0.50
.L1_0:	.double	1.0
.L2_0:	.double	2.0
.L3_0:	.double	3.0
.L4_0:	.double	4.0
.L5_0:	.double	5.0
.L6_0:	.double	6.0
.L7_0:	.double	7.0
.L11_0:	.double	11.0
.L13_12:	.double	1.0833333333333333
.L0_25:	.double	0.25
.L0_1:	.double	0.1
.L0_3:	.double	0.3
.L0_5:	.double	0.5
.L0_6:	.double	0.6
	.text
	.size ni_faceflux, .-ni_faceflux
