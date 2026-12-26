	.text
	.globl gemver
	.type  gemver, @function

/* =====================================================================
   void gemver(long n, double alpha, double beta,
               double *A,
               const double *u1, const double *v1,
               const double *u2, const double *v2,
               double *w, double *x,
               const double *y, const double *z)

   SysV AMD64:
     rdi  = n
     xmm0 = alpha
     xmm1 = beta
     rsi  = A
     rdx  = u1
     rcx  = v1
     r8   = u2
     r9   = v2
     stack args on entry (above return address), in order: w, x, y, z

   Computation:
     (1) A[i][j]   += u1[i]*v1[j] + u2[i]*v2[j]
     (2) x[j]      += beta * sum_i A[i][j]*y[i] + z[j]
     (3) w[i]      += alpha * sum_j A[i][j]*x[j]
   ===================================================================== */

gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	movq	%rdi, 0(%rsp)		/* n */
	movsd	%xmm0, 8(%rsp)		/* alpha */
	movsd	%xmm1, 16(%rsp)		/* beta */
	movq	%rsi, 24(%rsp)		/* A */
	movq	%rdx, 32(%rsp)		/* u1 */
	movq	%rcx, 40(%rsp)		/* v1 */
	movq	%r8,  48(%rsp)		/* u2 */
	movq	%r9,  56(%rsp)		/* v2 */

	/* stack args start at rsp + 64 + ret_addr(8) + 5*8 = rsp + 112 */
	movq	112(%rsp), %r12		/* w */
	movq	120(%rsp), %r13		/* x */
	movq	128(%rsp), %r14		/* y */
	movq	136(%rsp), %r15		/* z */

	movq	0(%rsp), %rbx		/* rbx = n */

	/* =================================================================
	   PHASE 1 : A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	   ================================================================= */
	xorl	%r10d, %r10d		/* i = 0 */

.Lp1_row:
	cmpq	%rbx, %r10
	jge	.Lp1_done

	movq	%r10, %rsi
	imulq	%rbx, %rsi
	salq	$3, %rsi
	addq	24(%rsp), %rsi		/* rsi = &A[i][0] */

	movq	32(%rsp), %rax
	vbroadcastsd (%rax,%r10,8), %ymm4	/* u1[i] broadcast */
	movq	48(%rsp), %rax
	vbroadcastsd (%rax,%r10,8), %ymm5	/* u2[i] broadcast */

	movq	40(%rsp), %rdx		/* v1 base */
	movq	56(%rsp), %rcx		/* v2 base */

	/* scalar tail values for u1[i], u2[i] in xmm8, xmm9 */
	movq	32(%rsp), %rax
	movq	(%rax,%r10,8), %rax
	movq	%rax, %xmm8
	movq	48(%rsp), %rax
	movq	(%rax,%r10,8), %rax
	movq	%rax, %xmm9

	xorq	%rdi, %rdi

.Lp1_col4:
	leaq	4(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp1_col1

	vmovupd	(%rdx,%rdi,8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	(%rcx,%rdi,8), %ymm1
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rsi,%rdi,8), %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rdi,8)

	addq	$4, %rdi
	jmp	.Lp1_col4

.Lp1_col1:
	cmpq	%rbx, %rdi
	jge	.Lp1_next_row

	vmovsd	(%rdx,%rdi,8), %xmm0
	vmulsd	%xmm8, %xmm0, %xmm0		/* u1[i]*v1[j] */
	vmovsd	(%rcx,%rdi,8), %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1		/* u2[i]*v2[j] */
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	(%rsi,%rdi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rdi,8)

	addq	$1, %rdi
	jmp	.Lp1_col1

.Lp1_next_row:
	addq	$1, %r10
	jmp	.Lp1_row

.Lp1_done:

	/* =================================================================
	   PHASE 2a: x[j] += z[j]
	   ================================================================= */
	xorq	%rdi, %rdi
.Lp2a_col4:
	leaq	4(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp2a_col1

	vmovupd	(%r13,%rdi,8), %ymm0
	vmovupd	(%r15,%rdi,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rdi,8)

	addq	$4, %rdi
	jmp	.Lp2a_col4

.Lp2a_col1:
	cmpq	%rbx, %rdi
	jge	.Lp2a_done

	vmovsd	(%r15,%rdi,8), %xmm0
	vaddsd	(%r13,%rdi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rdi,8)

	addq	$1, %rdi
	jmp	.Lp2a_col1

.Lp2a_done:

	/* =================================================================
	   PHASE 2b: x[j] += (beta * y[i]) * A[i][j]   for each i
	   ================================================================= */
	movsd	16(%rsp), %xmm10
	vbroadcastsd %xmm10, %ymm10	/* ymm10 = beta */

	xorl	%r10d, %r10d

.Lp2b_row:
	cmpq	%rbx, %r10
	jge	.Lp2b_done

	/* ymm11 = beta * y[i] */
	vbroadcastsd (%r14,%r10,8), %ymm11
	vmulpd	%ymm10, %ymm11, %ymm11

	/* scalar tail coefficient: xmm12 = beta * y[i] (scalar) */
	vmovsd	(%r14,%r10,8), %xmm12
	vmulsd	%xmm10, %xmm12, %xmm12

	movq	%r10, %rsi
	imulq	%rbx, %rsi
	salq	$3, %rsi
	addq	24(%rsp), %rsi		/* rsi = &A[i][0] */

	xorq	%rdi, %rdi
.Lp2b_col4:
	leaq	4(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp2b_col1

	vmovupd	(%rsi,%rdi,8), %ymm0
	vmulpd	%ymm11, %ymm0, %ymm0
	vmovupd	(%r13,%rdi,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rdi,8)

	addq	$4, %rdi
	jmp	.Lp2b_col4

.Lp2b_col1:
	cmpq	%rbx, %rdi
	jge	.Lp2b_next_row

	vmovsd	(%rsi,%rdi,8), %xmm0
	vmulsd	%xmm12, %xmm0, %xmm0
	vaddsd	(%r13,%rdi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rdi,8)

	addq	$1, %rdi
	jmp	.Lp2b_col1

.Lp2b_next_row:
	addq	$1, %r10
	jmp	.Lp2b_row

.Lp2b_done:

	/* =================================================================
	   PHASE 3 : w[i] += alpha * sum_j A[i][j]*x[j]
	   ================================================================= */
	movsd	8(%rsp), %xmm12		/* alpha (scalar copy) */

	xorl	%r10d, %r10d

.Lp3_row:
	cmpq	%rbx, %r10
	jge	.Lp3_done

	movq	%r10, %rsi
	imulq	%rbx, %rsi
	salq	$3, %rsi
	addq	24(%rsp), %rsi		/* rsi = &A[i][0] */

	/* zero out four accumulators */
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4

	xorq	%rdi, %rdi

.Lp3_col16:
	leaq	16(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp3_col8

	vmovupd	(%rsi,%rdi,8), %ymm0
	vmulpd	(%r13,%rdi,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1

	vmovupd	32(%rsi,%rdi,8), %ymm0
	vmulpd	32(%r13,%rdi,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2

	vmovupd	64(%rsi,%rdi,8), %ymm0
	vmulpd	64(%r13,%rdi,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3

	vmovupd	96(%rsi,%rdi,8), %ymm0
	vmulpd	96(%r13,%rdi,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4

	addq	$16, %rdi
	jmp	.Lp3_col16

.Lp3_col8:
	leaq	8(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp3_col4

	vmovupd	(%rsi,%rdi,8), %ymm0
	vmulpd	(%r13,%rdi,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1

	vmovupd	32(%rsi,%rdi,8), %ymm0
	vmulpd	32(%r13,%rdi,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2

	addq	$8, %rdi
	jmp	.Lp3_col8

.Lp3_col4:
	leaq	4(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp3_col1

	vmovupd	(%rsi,%rdi,8), %ymm0
	vmulpd	(%r13,%rdi,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1

	addq	$4, %rdi

.Lp3_col1:
	cmpq	%rbx, %rdi
	jge	.Lp3_reduce

	vmovsd	(%rsi,%rdi,8), %xmm0
	vmulsd	(%r13,%rdi,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1

	addq	$1, %rdi
	jmp	.Lp3_col1

.Lp3_reduce:
	/* ymm1 has 4 partials, ymm2 has 4 partials */
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1

	/* reduce ymm1 horizontally */
	vextractf128 $1, %ymm1, %xmm0
	vaddpd	%xmm0, %xmm1, %xmm1		/* xmm1 = [a0+b0, a1+b1] */
	vhaddpd	%xmm1, %xmm1, %xmm1		/* xmm1[0] = sum */

	/* w[i] += alpha * dot */
	vmulsd	%xmm12, %xmm1, %xmm0
	vaddsd	(%r12,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%r10,8)

	addq	$1, %r10
	jmp	.Lp3_row

.Lp3_done:

	vzeroupper
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
