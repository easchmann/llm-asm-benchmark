/* bicg: s = A^T r, q = A p
 *
 *   void bicg(long m, long n, const double *A, double *s, double *q,
 *             const double *p, const double *r)
 *
 * System V AMD64 argument locations:
 *   %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p,
 *   r (7th argument) at 8(%rsp) on entry.
 *
 * A is n x m, row-major: A[i,j] = A[i*m + j].
 *
 * One fused pass over A: for each row i, broadcast r[i], walk the row,
 * accumulate q[i] = dot(A[i,:], p) and update s[j] += A[i,j] * r[i].
 *
 * Register use:
 *   %rdi = m, %rsi = n, %rdx = i, %rcx = s, %r8 = q, %r9 = p,
 *   %r10 = r, %r11 = &A[i,0] (advanced by 8*m per row),
 *   %rax = j, %rbx = scratch (j+8 / j+4; saved/restored).
 *   ymm4 = broadcast r[i], ymm0/ymm1 = q accumulators,
 *   ymm2/ymm3 = A row loads, ymm5-ymm7 = temporaries, ymm15 = zero.
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		/* r base pointer (7th argument) */
	pushq	%rbx			/* need one scratch GPR; keep ABI */
	movq	%rdx, %r11		/* running row pointer = &A[0,0] */

	/* ---- zero s[0 .. m-1] ---- */
	vxorpd	%ymm15, %ymm15, %ymm15
	xorl	%eax, %eax		/* j = 0 */
.Lzs_vec_test:
	leaq	4(%rax), %rbx
	cmpq	%rdi, %rbx
	jg	.Lzs_scalar_test	/* while j+4 <= m */
	vmovupd	%ymm15, (%rcx,%rax,8)
	movq	%rbx, %rax
	jmp	.Lzs_vec_test
.Lzs_scalar_test:
	cmpq	%rdi, %rax
	jge	.Lzs_done		/* while j < m */
	vmovsd	%xmm15, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzs_scalar_test
.Lzs_done:

	/* ---- outer loop over rows: i = 0 .. n-1 (n >= 1) ---- */
	xorl	%edx, %edx		/* i = 0 */
.Louter:
	vbroadcastsd (%r10,%rdx,8), %ymm4   /* all lanes = r[i] */
	vxorpd	%ymm0, %ymm0, %ymm0	/* q accumulator 1 */
	vxorpd	%ymm1, %ymm1, %ymm1	/* q accumulator 2 */
	xorl	%eax, %eax		/* j = 0 */

	/* main loop: 8 doubles per iteration, while j+8 <= m */
.Lloop8_test:
	leaq	8(%rax), %rbx
	cmpq	%rdi, %rbx
	jg	.Lloop8_done
	vmovupd	(%r11,%rax,8), %ymm2	/* a0 = A[i, j   .. j+3] */
	vmovupd	32(%r11,%rax,8), %ymm3	/* a1 = A[i, j+4 .. j+7] */
	vmulpd	(%r9,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0	/* acc1 += a0 * p[j..j+3]   */
	vmulpd	32(%r9,%rax,8), %ymm3, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1	/* acc2 += a1 * p[j+4..j+7] */
	vmulpd	%ymm4, %ymm2, %ymm5	/* a0 * r[i] */
	vmovupd	(%rcx,%rax,8), %ymm6
	vaddpd	%ymm6, %ymm5, %ymm7
	vmovupd	%ymm7, (%rcx,%rax,8)	/* s[j..j+3]   += a0*r[i] */
	vmulpd	%ymm4, %ymm3, %ymm5	/* a1 * r[i] */
	vmovupd	32(%rcx,%rax,8), %ymm6
	vaddpd	%ymm6, %ymm5, %ymm7
	vmovupd	%ymm7, 32(%rcx,%rax,8)	/* s[j+4..j+7] += a1*r[i] */
	movq	%rbx, %rax		/* j += 8 */
	jmp	.Lloop8_test
.Lloop8_done:

	/* one optional 4-wide step if j+4 <= m (0 or 1 iterations) */
	leaq	4(%rax), %rbx
	cmpq	%rdi, %rbx
	jg	.Lreduce
	vmovupd	(%r11,%rax,8), %ymm2
	vmulpd	(%r9,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0	/* acc1 += a * p[j..j+3] */
	vmulpd	%ymm4, %ymm2, %ymm5
	vmovupd	(%rcx,%rax,8), %ymm6
	vaddpd	%ymm6, %ymm5, %ymm7
	vmovupd	%ymm7, (%rcx,%rax,8)	/* s[j..j+3] += a*r[i] */
	movq	%rbx, %rax		/* j += 4 */
.Lreduce:

	/* horizontal sum of accumulators -> scalar in low lane of xmm0 */
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* scalar tail: while j < m (0..3 iterations) */
.Ltail_test:
	cmpq	%rdi, %rax
	jge	.Ltail_done
	vmovsd	(%r11,%rax,8), %xmm2	/* a = A[i,j] */
	vmulsd	(%r9,%rax,8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0	/* qi += a * p[j] */
	vmulsd	%xmm4, %xmm2, %xmm5	/* a * r[i] (low lane of ymm4) */
	vmovsd	(%rcx,%rax,8), %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	/* s[j] += a * r[i] */
	incq	%rax
	jmp	.Ltail_test
.Ltail_done:

	vmovsd	%xmm0, (%r8,%rdx,8)	/* q[i] = qi */

	leaq	(%r11,%rdi,8), %r11	/* row pointer += 8*m bytes */
	incq	%rdx			/* i++ */
	cmpq	%rsi, %rdx
	jl	.Louter			/* while i < n */

	vzeroupper
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
