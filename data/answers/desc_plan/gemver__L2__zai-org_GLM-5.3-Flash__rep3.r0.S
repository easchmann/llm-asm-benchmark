/* gemver.S — GNU assembler, AT&T syntax, x86-64 System V.
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Computes, in order:
 *   1) A = A + u1*v1^T + u2*v2^T            (rank-2 update)
 *   2) x = x + beta * A^T * y + z           (uses updated A)
 *   3) w = w + alpha * A * x                (uses updated A and x)
 *
 * Uses only SSE2/AVX/AVX2 (256-bit, 4 doubles per ymm). No calls, no AVX-512.
 */

	.text
	.globl gemver
	.type  gemver, @function
gemver:
	/* Save callee-saved integer registers. */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$56, %rsp		/* 6 pushes -> rsp%16==8; +56 -> aligned */

	/* Stack argument offsets (relative to current rsp):
	 * entry rsp+8  -> w  = [rsp+112]
	 * entry rsp+16 -> x  = [rsp+120]
	 * entry rsp+24 -> y  = [rsp+128]
	 * entry rsp+32 -> z  = [rsp+136]
	 * Frame slots: alpha=[rsp+0] beta=[rsp+8] w=[rsp+16] x=[rsp+24]
	 *              y=[rsp+32]     z=[rsp+40]     A=[rsp+48]
	 */
	vmovsd	%xmm0, (%rsp)		/* alpha */
	vmovsd	%xmm1, 8(%rsp)		/* beta */
	movq	112(%rsp), %rax
	movq	%rax, 16(%rsp)		/* w */
	movq	120(%rsp), %rax
	movq	%rax, 24(%rsp)		/* x */
	movq	128(%rsp), %rax
	movq	%rax, 32(%rsp)		/* y */
	movq	136(%rsp), %rax
	movq	%rax, 40(%rsp)		/* z */
	movq	%rsi, 48(%rsp)		/* save A base pointer */

	/* Register map:
	 * rbp = n, rsi = rowbytes = 8n, r11 = n4 = n & ~3
	 * rbx = current A row base, r10 = outer loop index
	 * r12/r13/r14/r15 = per-phase base pointers (rebuilt each phase)
	 */

	/* ================= Phase 1: A += u1*v1^T + u2*v2^T ================= */
	movq	%rsi, %rbx		/* A */
	movq	%rdx, %r12		/* u1 */
	movq	%rcx, %r13		/* v1 */
	movq	%r8,  %r14		/* u2 */
	movq	%r9,  %r15		/* v2 */
	movq	%rdi, %rbp		/* n */
	movq	%rdi, %rsi
	shlq	$3, %rsi		/* rowbytes = 8n */
	movq	%rdi, %r11
	andq	$-4, %r11		/* n4 = n & ~3 */
	xorl	%r10d, %r10d		/* i = 0 */

.Lp1_row:
	/* bcast_u1 = u1[i], bcast_u2 = u2[i] */
	vbroadcastsd	(%r12,%r10,8), %ymm0
	vbroadcastsd	(%r14,%r10,8), %ymm1

	xorl	%eax, %eax		/* k = 0 (element index) */
	cmpq	%r11, %rax
	jae	.Lp1_tail

.Lp1_vec:
	vmovupd	(%rbx,%rax,8), %ymm2	/* A[i][k..k+3] */
	vmovupd	(%r13,%rax,8), %ymm3	/* v1[k..k+3]   */
	vmovupd	(%r15,%rax,8), %ymm4	/* v2[k..k+3]   */
	vmulpd	%ymm0, %ymm3, %ymm3	/* v1 * u1[i]  */
	vmulpd	%ymm1, %ymm4, %ymm4	/* v2 * u2[i]  */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbx,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lp1_vec

.Lp1_tail:
	cmpq	%rbp, %rax
	jae	.Lp1_next
	vmovsd	(%rbx,%rax,8), %xmm2	/* A[i][k] */
	vmovsd	(%r13,%rax,8), %xmm3	/* v1[k]   */
	vmulsd	%xmm0, %xmm3, %xmm3	/* * u1[i] (low lane of ymm0) */
	vmovsd	(%r15,%rax,8), %xmm4	/* v2[k]   */
	vmulsd	%xmm1, %xmm4, %xmm4	/* * u2[i] (low lane of ymm1) */
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx,%rax,8)
	incq	%rax
	jmp	.Lp1_tail

.Lp1_next:
	addq	%rsi, %rbx		/* next A row */
	incq	%r10
	cmpq	%rbp, %r10
	jb	.Lp1_row

	/* ================= Phase 2: x = x + beta*A^T*y + z ================
	 * Column-strided access is avoided by reordering:
	 *   x[i] += (beta*y[j]) * A[j][i]   for j = 0..n-1
	 * Each pass streams over a contiguous A row plus contiguous x.
	 */
	movq	24(%rsp), %r12		/* x */
	movq	32(%rsp), %r13		/* y */
	movq	40(%rsp), %r14		/* z */
	movq	16(%rsp), %r15		/* w (kept for phase 3) */
	movq	48(%rsp), %rbx		/* A */
	xorl	%r10d, %r10d		/* j = 0 */

.Lp2_row:
	/* t = beta * y[j]; broadcast t */
	vmovsd	(%r13,%r10,8), %xmm0
	vmulsd	8(%rsp), %xmm0, %xmm0
	vbroadcastsd	%xmm0, %ymm0

	xorl	%eax, %eax
	cmpq	%r11, %rax
	jae	.Lp2_tail

.Lp2_vec:
	vmovupd	(%rbx,%rax,8), %ymm2	/* A[j][k..k+3] */
	vmulpd	%ymm0, %ymm2, %ymm2	/* t * A[j][k..] */
	vmovupd	(%r12,%rax,8), %ymm3	/* x[k..k+3] */
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r12,%rax,8)	/* x[k..] += t*A[j][k..] */
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lp2_vec

.Lp2_tail:
	cmpq	%rbp, %rax
	jae	.Lp2_next
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r12,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r12,%rax,8)
	incq	%rax
	jmp	.Lp2_tail

.Lp2_next:
	addq	%rsi, %rbx
	incq	%r10
	cmpq	%rbp, %r10
	jb	.Lp2_row

	/* x += z */
	xorl	%eax, %eax
	cmpq	%r11, %rax
	jae	.Lz_tail

.Lz_vec:
	vmovupd	(%r12,%rax,8), %ymm2
	vmovupd	(%r14,%rax,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r12,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lz_vec

.Lz_tail:
	cmpq	%rbp, %rax
	jae	.Lz_done
	vmovsd	(%r12,%rax,8), %xmm2
	vaddsd	(%r14,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r12,%rax,8)
	incq	%rax
	jmp	.Lz_tail

.Lz_done:

	/* ================= Phase 3: w = w + alpha*A*x =====================
	 * Per-row vector dot product + horizontal reduction.
	 * alpha kept in xmm0 throughout this phase.
	 */
	movq	48(%rsp), %rbx		/* A */
	movq	24(%rsp), %r12		/* x */
	vmovsd	(%rsp), %xmm0		/* alpha */
	xorl	%r10d, %r10d		/* i = 0 */

.Lp3_row:
	vpxor	%xmm2, %xmm2, %xmm2	/* accumulator (zeroes upper too) */

	xorl	%eax, %eax
	cmpq	%r11, %rax
	jae	.Lp3_hadd

.Lp3_vec:
	vmovupd	(%rbx,%rax,8), %ymm3	/* A[i][k..k+3] */
	vmovupd	(%r12,%rax,8), %ymm4	/* x[k..k+3] */
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lp3_vec

.Lp3_hadd:
	/* horizontal sum of 4 lanes: [a0 a1 a2 a3] -> lane0 = a0+a1+a2+a3 */
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	/* [a0+a2, a1+a3] */
	vhaddpd	%xmm2, %xmm2, %xmm2	/* lane0 = (a0+a2)+(a1+a3) */

.Lp3_tail:
	cmpq	%rbp, %rax
	jae	.Lp3_store
	vmovsd	(%rbx,%rax,8), %xmm3	/* A[i][k] */
	vmulsd	(%r12,%rax,8), %xmm3, %xmm3 /* * x[k] */
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Lp3_tail

.Lp3_store:
	vmulsd	%xmm0, %xmm2, %xmm2	/* * alpha */
	vaddsd	(%r15,%r10,8), %xmm2, %xmm2 /* + w[i] */
	vmovsd	%xmm2, (%r15,%r10,8)
	addq	%rsi, %rbx		/* next A row */
	incq	%r10
	cmpq	%rbp, %r10
	jb	.Lp3_row

	/* ================= Epilogue ================= */
	vzeroupper
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
