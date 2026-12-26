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
     on entry-stack (above return address), in order: w, x, y, z

   Computation (compound):
     (1) A[i][j]   += u1[i]*v1[j] + u2[i]*v2[j]
     (2) x[j]      += beta * sum_i A[i][j]*y[i] + z[j]
     (3) w[i]      += alpha * sum_j A[i][j]*x[j]

   Phase 2 is evaluated as:
       x[j] += z[j]                (scalar/vector add of z)
       for each i: x[j] += (beta*y[i]) * A[i][j]
   which is algebraically identical because beta is constant.
   ===================================================================== */

gemver:
	/* 5 pushes (40 bytes) + 64 bytes of scratch keeps rsp 16-aligned. */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	/* Argument spill block, offsets from current rsp. */
	movq	%rdi, 0(%rsp)		/* n */
	movsd	%xmm0, 8(%rsp)		/* alpha */
	movsd	%xmm1, 16(%rsp)		/* beta */
	movq	%rsi, 24(%rsp)		/* A */
	movq	%rdx, 32(%rsp)		/* u1 */
	movq	%rcx, 40(%rsp)		/* v1 */
	movq	%r8,  48(%rsp)		/* u2 */
	movq	%r9,  56(%rsp)		/* v2 */

	/* Stack arguments.  Ret addr is at rsp + 64 + 5*8 = rsp + 104;
	   first stack arg is at rsp + 112. */
	movq	112(%rsp), %r12		/* w */
	movq	120(%rsp), %r13		/* x */
	movq	128(%rsp), %r14		/* y */
	movq	136(%rsp), %r15		/* z */

	movq	0(%rsp), %rbx		/* rbx = n (kept for whole function). */

	/* =================================================================
	   PHASE 1 : A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	   ================================================================= */
	xorl	%r10d, %r10d		/* i = 0 */

.Lp1_row:
	cmpq	%rbx, %r10
	jge	.Lp1_done

	/* %rsi = &A[i][0] (row base). */
	movq	%r10, %rsi
	imulq	%rbx, %rsi		/* rsi = i * n */
	salq	$3, %rsi
	addq	24(%rsp), %rsi

	/* ymm4 = u1[i], ymm5 = u2[i] (broadcast). */
	movq	32(%rsp), %rax
	movsd	(%rax,%r10,8), %xmm4
	vbroadcastsd %xmm4, %ymm4
	movq	48(%rsp), %rax
	movsd	(%rax,%r10,8), %xmm5
	vbroadcastsd %xmm5, %ymm5

	/* scalar copies of u1[i], u2[i] for the tail loop. */
	movq	32(%rsp), %rax
	movsd	(%rax,%r10,8), %xmm8
	movq	48(%rsp), %rax
	movsd	(%rax,%r10,8), %xmm9

	movq	40(%rsp), %rdx		/* rdx = v1 base */
	movq	56(%rsp), %rcx		/* rcx = v2 base */

	xorq	%rdi, %rdi		/* j = 0 */

.Lp1_col4:
	leaq	4(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp1_tail

	vmovupd	(%rdx,%rdi,8), %ymm0	/* v1[j..j+3] */
	vmulpd	%ymm4, %ymm0, %ymm0	/* u1[i] * v1 */
	vmovupd	(%rcx,%rdi,8), %ymm1	/* v2[j..j+3] */
	vmulpd	%ymm5, %ymm1, %ymm1	/* u2[i] * v2 */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rsi,%rdi,8), %ymm2	/* A[i][j..j+3] */
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rdi,8)

	addq	$4, %rdi
	jmp	.Lp1_col4

.Lp1_tail:
	cmpq	%rbx, %rdi
	jge	.Lp1_next_row

	movsd	(%rdx,%rdi,8), %xmm0
	mulsd	%xmm8, %xmm0		/* u1[i]*v1[j] */
	movsd	(%rcx,%rdi,8), %xmm1
	mulsd	%xmm9, %xmm1		/* u2[i]*v2[j] */
	addsd	%xmm1, %xmm0
	movsd	(%rsi,%rdi,8), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rsi,%rdi,8)

	addq	$1, %rdi
	jmp	.Lp1_tail

.Lp1_next_row:
	addq	$1, %r10
	jmp	.Lp1_row

.Lp1_done:

	/* =================================================================
	   PHASE 2 : x += beta * A' * y + z

	     (2a) x[j] += z[j]
	     (2b) for i:  for j:  x[j] += (beta*y[i]) * A[i][j]
	   ================================================================= */

	/* (2a) */
	xorq	%rdi, %rdi
.Lp2a_col4:
	leaq	4(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp2a_tail

	vmovupd	(%r13,%rdi,8), %ymm0
	vmovupd	(%r15,%rdi,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rdi,8)

	addq	$4, %rdi
	jmp	.Lp2a_col4

.Lp2a_tail:
	cmpq	%rbx, %rdi
	jge	.Lp2a_done

	movsd	(%r13,%rdi,8), %xmm0
	movsd	(%r15,%rdi,8), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r13,%rdi,8)

	addq	$1, %rdi
	jmp	.Lp2a_tail

.Lp2a_done:

	/* (2b) */
	movsd	16(%rsp), %xmm10
	vbroadcastsd %xmm10, %ymm10	/* ymm10 = beta */

	xorl	%r10d, %r10d		/* i = 0 */

.Lp2b_row:
	cmpq	%rbx, %r10
	jge	.Lp2b_done

	/* ymm11 = beta * y[i] */
	movsd	(%r14,%r10,8), %xmm11
	vbroadcastsd %xmm11, %ymm11
	vmulpd	%ymm10, %ymm11, %ymm11

	/* %rsi = &A[i][0] */
	movq	%r10, %rsi
	imulq	%rbx, %rsi
	salq	$3, %rsi
	addq	24(%rsp), %rsi

	xorq	%rdi, %rdi
.Lp2b_col4:
	leaq	4(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp2b_tail

	vmovupd	(%rsi,%rdi,8), %ymm0
	vmulpd	%ymm11, %ymm0, %ymm0
	vmovupd	(%r13,%rdi,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rdi,8)

	addq	$4, %rdi
	jmp	.Lp2b_col4

.Lp2b_tail:
	cmpq	%rbx, %rdi
	jge	.Lp2b_next_row

	movsd	(%rsi,%rdi,8), %xmm0
	mulsd	%xmm11, %xmm0		/* (beta*y[i]) * A[i][j] */
	movsd	(%r13,%rdi,8), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r13,%rdi,8)

	addq	$1, %rdi
	jmp	.Lp2b_tail

.Lp2b_next_row:
	addq	$1, %r10
	jmp	.Lp2b_row

.Lp2b_done:

	/* =================================================================
	   PHASE 3 : w[i] += alpha * sum_j A[i][j]*x[j]
	   ================================================================= */
	xorl	%r10d, %r10d		/* i = 0 */

.Lp3_row:
	cmpq	%rbx, %r10
	jge	.Lp3_done

	/* %rsi = &A[i][0] */
	movq	%r10, %rsi
	imulq	%rbx, %rsi
	salq	$3, %rsi
	addq	24(%rsp), %rsi

	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2

	xorq	%rdi, %rdi
.Lp3_col8:
	leaq	8(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp3_col4

	vmovupd	(%rsi,%rdi,8), %ymm0
	vmovupd	(%r13,%rdi,8), %ymm3
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1

	vmovupd	32(%rsi,%rdi,8), %ymm0
	vmovupd	32(%r13,%rdi,8), %ymm3
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2

	addq	$8, %rdi
	jmp	.Lp3_col8

.Lp3_col4:
	leaq	4(%rdi), %rax
	cmpq	%rbx, %rax
	jg	.Lp3_scalar

	vmovupd	(%rsi,%rdi,8), %ymm0
	vmovupd	(%r13,%rdi,8), %ymm3
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1

	addq	$4, %rdi

.Lp3_scalar:
	cmpq	%rbx, %rdi
	jge	.Lp3_reduce

	movsd	(%rsi,%rdi,8), %xmm0
	movsd	(%r13,%rdi,8), %xmm3
	mulsd	%xmm3, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1

	addq	$1, %rdi
	jmp	.Lp3_scalar

.Lp3_reduce:
	vaddpd	%ymm2, %ymm1, %ymm1
	vextractf128 $1, %ymm1, %xmm0
	vaddpd	%xmm0, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1	/* xmm1[0] = dot */

	movsd	8(%rsp), %xmm2		/* alpha */
	mulsd	%xmm1, %xmm2
	movsd	(%r12,%r10,8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r12,%r10,8)

	addq	$1, %r10
	jmp	.Lp3_row

.Lp3_done:

	/* --- epilogue --- */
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
