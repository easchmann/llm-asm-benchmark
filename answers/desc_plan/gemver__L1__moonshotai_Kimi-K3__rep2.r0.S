/* gemver - x86-64 implementation (System V AMD64, GNU as, AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 *   rdi = n               xmm0 = alpha        xmm1 = beta
 *   rsi = A   rdx = u1   rcx = v1   r8 = u2   r9 = v2
 *   stack at entry: [rsp+8]=w  [rsp+16]=x  [rsp+24]=y  [rsp+32]=z
 *   after push rbx; push r12:
 *             [rsp+24]=w  [rsp+32]=x  [rsp+40]=y  [rsp+48]=z
 *
 * Uses AVX/AVX2 only (no FMA, no AVX-512).  All memory accesses use
 * unaligned forms; no alignment is assumed on any array.
 */

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12

	/* ---- derived constants held for the whole function ---- */
	movq	%rdi, %r11
	shlq	$3, %r11		/* r11 = 8*n (row stride / array byte len) */

	movq	%rdi, %r12
	andq	$-4, %r12		/* n & ~3 */
	shlq	$3, %r12		/* r12 = 8*(n & ~3): vector-loop bound in bytes */

	vmovapd	%xmm0, %xmm15		/* xmm15 = alpha */
	vmovapd	%xmm1, %xmm14		/* xmm14 = beta  */

	/* ============================================================
	 * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	 *   (vectorized over j; ymm12 = bcast u1[i], ymm13 = bcast u2[i])
	 * ============================================================ */
	movq	%rsi, %r10		/* r10 = &A[0][0] */
	xorl	%eax, %eax		/* i = 0 */
.Lp1_outer:
	cmpq	%rdi, %rax
	jge	.Lp1_done
	vbroadcastsd (%rdx,%rax,8), %ymm12	/* u1[i] */
	vbroadcastsd (%r8,%rax,8), %ymm13	/* u2[i] */
	xorl	%ebx, %ebx		/* byte offset j*8 = 0 */
.Lp1_vec:
	cmpq	%r12, %rbx
	jge	.Lp1_tail
	vmovupd	(%r10,%rbx), %ymm0	/* A[i][j..j+3] */
	vmulpd	(%rcx,%rbx), %ymm12, %ymm1	/* u1[i]*v1[j..] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	(%r9,%rbx), %ymm13, %ymm1	/* u2[i]*v2[j..] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%rbx)
	addq	$32, %rbx
	jmp	.Lp1_vec
.Lp1_tail:
	cmpq	%r11, %rbx
	jge	.Lp1_next
	vmovsd	(%r10,%rbx), %xmm0	/* low lanes of xmm12/xmm13 hold */
	vmulsd	(%rcx,%rbx), %xmm12, %xmm1	/* the scalar coeffs        */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	(%r9,%rbx), %xmm13, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%rbx)
	addq	$8, %rbx
	jmp	.Lp1_tail
.Lp1_next:
	addq	%r11, %r10		/* next row of A */
	incq	%rax
	jmp	.Lp1_outer
.Lp1_done:

	/* ============================================================
	 * Phase 2: x[i] += beta * sum_j A[j][i]*y[j]   (x += beta*A^T y)
	 * Row-wise form: for j (outer), for i (inner):
	 *   x[i..i+3] += (beta*y[j]) * A[j][i..i+3]
	 * Both A and x are accessed unit-stride; each x[i] receives its
	 * contributions in increasing j order, as in the scalar code.
	 * ============================================================ */
	movq	32(%rsp), %rcx		/* rcx = x (kept through phases 3 and 4) */
	movq	40(%rsp), %rdx		/* rdx = y */
	movq	%rsi, %r10		/* r10 = &A[0][0] */
	xorl	%eax, %eax		/* j = 0 */
.Lp2_outer:
	cmpq	%rdi, %rax
	jge	.Lp2_done
	vmovsd	(%rdx,%rax,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0	/* tmp = beta * y[j] */
	vbroadcastsd %xmm0, %ymm12	/* AVX2 broadcast */
	xorl	%ebx, %ebx
.Lp2_vec:
	cmpq	%r12, %rbx
	jge	.Lp2_tail
	vmovupd	(%rcx,%rbx), %ymm0	/* x[i..i+3] */
	vmulpd	(%r10,%rbx), %ymm12, %ymm1	/* tmp * A[j][i..i+3] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rbx)
	addq	$32, %rbx
	jmp	.Lp2_vec
.Lp2_tail:
	cmpq	%r11, %rbx
	jge	.Lp2_next
	vmovsd	(%rcx,%rbx), %xmm1
	vmulsd	(%r10,%rbx), %xmm12, %xmm2	/* low lane of xmm12 = tmp */
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rbx)
	addq	$8, %rbx
	jmp	.Lp2_tail
.Lp2_next:
	addq	%r11, %r10		/* next row of A */
	incq	%rax
	jmp	.Lp2_outer
.Lp2_done:

	/* ============================================================
	 * Phase 3: x[i] += z[i]
	 * ============================================================ */
	movq	48(%rsp), %rdx		/* rdx = z; rcx still = x */
	xorl	%ebx, %ebx
.Lp3_vec:
	cmpq	%r12, %rbx
	jge	.Lp3_tail
	vmovupd	(%rcx,%rbx), %ymm0
	vaddpd	(%rdx,%rbx), %ymm0, %ymm0	/* VEX m256: no alignment need */
	vmovupd	%ymm0, (%rcx,%rbx)
	addq	$32, %rbx
	jmp	.Lp3_vec
.Lp3_tail:
	cmpq	%r11, %rbx
	jge	.Lp3_done
	vmovsd	(%rcx,%rbx), %xmm0
	vaddsd	(%rdx,%rbx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rbx)
	addq	$8, %rbx
	jmp	.Lp3_tail
.Lp3_done:

	/* ============================================================
	 * Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
	 *   4-lane dot product per row, horizontal reduction, scalar tail.
	 * ============================================================ */
	movq	24(%rsp), %rdx		/* rdx = w; rcx still = x */
	movq	%rsi, %r10		/* r10 = &A[0][0] */
	xorl	%eax, %eax		/* i = 0 */
.Lp4_outer:
	cmpq	%rdi, %rax
	jge	.Lp4_done
	vxorpd	%ymm8, %ymm8, %ymm8	/* accumulator = 0 */
	xorl	%ebx, %ebx
.Lp4_vec:
	cmpq	%r12, %rbx
	jge	.Lp4_reduce
	vmovupd	(%r10,%rbx), %ymm0	/* A[i][j..j+3] */
	vmulpd	(%rcx,%rbx), %ymm0, %ymm0	/* * x[j..j+3] */
	vaddpd	%ymm0, %ymm8, %ymm8
	addq	$32, %rbx
	jmp	.Lp4_vec
.Lp4_reduce:
	vextractf128 $1, %ymm8, %xmm9	/* high half */
	vaddpd	%xmm9, %xmm8, %xmm8	/* two partial sums */
	vunpckhpd %xmm8, %xmm8, %xmm9	/* xmm9 low = xmm8 high */
	vaddsd	%xmm9, %xmm8, %xmm8	/* total sum in low of xmm8 */
.Lp4_tail:
	cmpq	%r11, %rbx
	jge	.Lp4_store
	vmovsd	(%r10,%rbx), %xmm0
	vmulsd	(%rcx,%rbx), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm8, %xmm8
	addq	$8, %rbx
	jmp	.Lp4_tail
.Lp4_store:
	vmulsd	%xmm15, %xmm8, %xmm8	/* alpha * sum */
	vaddsd	(%rdx,%rax,8), %xmm8, %xmm8	/* w[i] + alpha*sum */
	vmovsd	%xmm8, (%rdx,%rax,8)
	addq	%r11, %r10		/* next row of A */
	incq	%rax
	jmp	.Lp4_outer
.Lp4_done:

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
