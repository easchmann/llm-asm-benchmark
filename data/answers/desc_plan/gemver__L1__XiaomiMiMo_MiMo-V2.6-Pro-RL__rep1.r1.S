	.file	"gemver.S"

/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64:  rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1,
 *                  rcx=v1, r8=u2, r9=v2, [rsp+8]=w, [rsp+16]=x,
 *                  [rsp+24]=y, [rsp+32]=z
 *
 * A is n x n, row major, A[i*n+j].
 *
 * Register map after the prologue:
 *   rdi = n          rbx = q = n & ~3        rsi = A
 *   r12 = x          r13 = w                 r14 = y      r15 = z
 *   xmm14 = alpha    xmm15 = beta
 *   rcx  = 8*n (row stride of A) once phase 1 is over
 *   scratch: rax, r10, r11, rdx, r8, r9, ymm0..ymm13
 *
 * NOTE: the callee-saved registers must be pushed *before* the stack
 * arguments are copied into r12..r15, so that the pushed values are the
 * caller's original ones.  After the 5 pushes the stack arguments that
 * originally lived at 8/16/24/32(%rsp) are found at 48/56/64/72(%rsp)
 * (40 bytes of pushes).
 */

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	/* ---------- prologue ---------- */
	vmovapd	%xmm0, %xmm14			/* alpha */
	vmovapd	%xmm1, %xmm15			/* beta  */

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %r13			/* w */
	movq	56(%rsp), %r12			/* x */
	movq	64(%rsp), %r14			/* y */
	movq	72(%rsp), %r15			/* z */

	movq	%rdi, %rbx
	andq	$-4, %rbx			/* q = n & ~3  (vector limit) */

	/* ============================================================
	 * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	 * ============================================================ */
	xorq	%rax, %rax			/* i = 0 */
	movq	%rsi, %r11			/* cursor = &A[0][0] */
.p2align 4
.L1_row:
	cmpq	%rdi, %rax
	jge	.L1_done

	vmovsd	(%rdx,%rax,8), %xmm2		/* u1[i] */
	vbroadcastsd	%xmm2, %ymm2		/* su1 broadcast */
	vmovsd	(%r8,%rax,8), %xmm3		/* u2[i] */
	vbroadcastsd	%xmm3, %ymm3		/* su2 broadcast */

	xorq	%r10, %r10			/* j = 0 */
.p2align 4
.L1_vec:
	cmpq	%rbx, %r10
	jge	.L1_tail
	vmovupd	(%rcx,%r10,8), %ymm4		/* v1[j..j+3] */
	vmovupd	(%r9,%r10,8), %ymm5		/* v2[j..j+3] */
	vmulpd	%ymm2, %ymm4, %ymm4		/* su1*v1 */
	vmulpd	%ymm3, %ymm5, %ymm5		/* su2*v2 */
	vmovupd	(%r11), %ymm6			/* A[i][j..j+3] */
	vaddpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r11)
	addq	$32, %r11
	addq	$4, %r10
	jmp	.L1_vec

.L1_tail:
	cmpq	%rdi, %r10
	jge	.L1_nextrow
	vmovsd	(%rcx,%r10,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4		/* su1*v1[j] */
	vmovsd	(%r9,%r10,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5		/* su2*v2[j] */
	vmovsd	(%r11), %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r11)
	addq	$8, %r11			/* cursor moved n doubles per row */
	addq	$1, %r10
	jmp	.L1_tail

.L1_nextrow:
	incq	%rax
	jmp	.L1_row
.L1_done:

	/* ============================================================
	 * Phase 2:  x[i] += beta * sum_j A[j][i]*y[j]
	 *           ==  for row j:  x[i] += (beta*y[j]) * A[j][i]
	 * ============================================================ */
	movq	%rdi, %rcx
	shlq	$3, %rcx			/* rcx = 8*n = row stride of A */

	xorq	%rax, %rax			/* row j = 0 */
	movq	%rsi, %r11			/* cursor = &A[0][0] */
.p2align 4
.L2_row:
	cmpq	%rdi, %rax
	jge	.L2_done

	vmulsd	(%r14,%rax,8), %xmm15, %xmm0	/* s = beta*y[j] */
	vbroadcastsd	%xmm0, %ymm0

	xorq	%r10, %r10			/* i = 0 */
.p2align 4
.L2_vec:
	cmpq	%rbx, %r10
	jge	.L2_tail
	vmovupd	(%r12,%r10,8), %ymm4		/* x[i..i+3] */
	vmovupd	(%r11,%r10,8), %ymm5		/* A[j][i..i+3] */
	vmulpd	%ymm0, %ymm5, %ymm5		/* s*A */
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r12,%r10,8)
	addq	$4, %r10
	jmp	.L2_vec

.L2_tail:
	cmpq	%rdi, %r10
	jge	.L2_nextrow
	vmovsd	(%r12,%r10,8), %xmm4
	vmulsd	(%r11,%r10,8), %xmm0, %xmm5	/* s*A[j][i] */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%r10,8)
	addq	$1, %r10
	jmp	.L2_tail

.L2_nextrow:
	addq	%rcx, %r11			/* next row of A */
	incq	%rax
	jmp	.L2_row
.L2_done:

	/* ============================================================
	 * Phase 3:  x[i] += z[i]
	 * ============================================================ */
	xorq	%r10, %r10
.p2align 4
.L3_vec:
	cmpq	%rbx, %r10
	jge	.L3_tail
	vmovupd	(%r12,%r10,8), %ymm4
	vaddpd	(%r15,%r10,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r12,%r10,8)
	addq	$4, %r10
	jmp	.L3_vec

.L3_tail:
	cmpq	%rdi, %r10
	jge	.L3_done
	vmovsd	(%r12,%r10,8), %xmm4
	vaddsd	(%r15,%r10,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%r10,8)
	addq	$1, %r10
	jmp	.L3_tail
.L3_done:

	/* ============================================================
	 * Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]
	 * ============================================================ */
	movq	%rbx, %rdx
	andq	$-16, %rdx			/* rdx = q & ~15 (bulk loop limit) */

	xorq	%rax, %rax			/* i = 0 */
	movq	%rsi, %r11			/* cursor = &A[0][0] */

.p2align 4
.L4_row:
	cmpq	%rdi, %rax
	jge	.L4_done

	vxorpd	%ymm6, %ymm6, %ymm6		/* 4 vector accumulators */
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10		/* scalar accumulator (tail) */

	xorq	%r10, %r10			/* j = 0 */
.p2align 4
.L4_bulk:					/* 4 unrolled 4-wide blocks */
	cmpq	%rdx, %r10
	jge	.L4_vec
	vmovupd	(%r11,%r10,8), %ymm4
	vmovupd	(%r12,%r10,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	32(%r11,%r10,8), %ymm4
	vmovupd	32(%r12,%r10,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm7, %ymm7
	vmovupd	64(%r11,%r10,8), %ymm4
	vmovupd	64(%r12,%r10,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8
	vmovupd	96(%r11,%r10,8), %ymm4
	vmovupd	96(%r12,%r10,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm9, %ymm9
	addq	$16, %r10
	jmp	.L4_bulk

.p2align 4
.L4_vec:					/* remaining 4-wide blocks */
	cmpq	%rbx, %r10
	jge	.L4_tail
	vmovupd	(%r11,%r10,8), %ymm4
	vmovupd	(%r12,%r10,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	addq	$4, %r10
	jmp	.L4_vec

.L4_tail:					/* 0..3 scalar terms */
	cmpq	%rdi, %r10
	jge	.L4_sum
	vmovsd	(%r11,%r10,8), %xmm4
	vmulsd	(%r12,%r10,8), %xmm4, %xmm4	/* A[i][j]*x[j] */
	vaddsd	%xmm4, %xmm10, %xmm10
	addq	$1, %r10
	jmp	.L4_tail

.L4_sum:					/* horizontal reduction */
	vaddpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm6, %ymm6
	vextractf128	$1, %ymm6, %xmm5
	vaddpd	%xmm5, %xmm6, %xmm6
	vpermilpd	$1, %xmm6, %xmm5
	vaddsd	%xmm5, %xmm6, %xmm6		/* sum in xmm6[0] */
	vaddsd	%xmm10, %xmm6, %xmm6		/* + scalar tail */
	vmulsd	%xmm14, %xmm6, %xmm6		/* alpha * sum */
	vaddsd	(%r13,%rax,8), %xmm6, %xmm6	/* + w[i] */
	vmovsd	%xmm6, (%r13,%rax,8)

	addq	%rcx, %r11			/* next row of A */
	incq	%rax
	jmp	.L4_row
.L4_done:

	/* ---------- epilogue ---------- */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
