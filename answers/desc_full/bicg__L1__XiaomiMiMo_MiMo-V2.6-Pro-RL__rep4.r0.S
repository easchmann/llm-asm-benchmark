/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is n x m row-major: A[i*m + j].  s,p have m doubles; q,r have n doubles.
 *
 *   for (j = 0; j < m; j++) s[j] = 0;
 *   for (i = 0; i < n; i++) {
 *       q[i] = 0;  for (j = 0; j < m; j++) q[i] += A[i][j] * p[j];
 *       for (j = 0; j < m; j++) s[j] += r[i] * A[i][j];
 *   }
 *
 * The accumulation order is kept identical to the scalar reference (terms are
 * added in increasing j, rows in increasing i), and multiply/add are kept
 * separate (no FMA), so the results are bit-for-bit reproducible.
 *
 * System V AMD64 ABI: m=%rdi n=%rsi A=%rdx s=%rcx q=%r8 p=%r9 r=8(%rsp)
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %rax		/* 7th argument: r (read before pushes) */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* m                                    */
	movq	%rsi, %r13		/* n  (rows still to do)                */
	movq	%rdx, %r14		/* ptr to current row of A              */
	movq	%rcx, %rbx		/* s (base, reused every row)           */
	movq	%r8,  %rsi		/* ptr to current q element             */
	movq	%r9,  %rbp		/* p (base, reused every row)           */
	movq	%rax, %r15		/* ptr to current r element             */

	/* ---------------- s[j] = 0 for j in [0, m) ---------------- */
	movq	%rbx, %rdi		/* walking s pointer                    */
	movq	%r12, %rcx		/* remaining elements                   */
	vxorpd	%ymm0, %ymm0, %ymm0
	cmpq	$4, %rcx
	jb	.Lz_tail
	.p2align 4
.Lz_vec:
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lz_vec
.Lz_tail:
	testq	%rcx, %rcx
	jz	.Lz_done
.Lz_scalar:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lz_scalar
.Lz_done:

	/* ------------------- row loop: i = 0 .. n-1 ---------------- */
	.p2align 4
.Lrow:
	/* q[i] = sum_j A[i][j] * p[j], terms added in increasing j  */
	movq	%r14, %rdx		/* row of A (walking)                   */
	movq	%rbp, %rdi		/* p (walking)                          */
	movq	%r12, %rcx		/* m                                    */
	vxorpd	%xmm0, %xmm0, %xmm0	/* accumulator starts at 0.0            */
	cmpq	$4, %rcx
	jb	.Lq_tail
	.p2align 4
.Lq_vec:
	vmovsd	  0(%rdx), %xmm1
	vmulsd	  0(%rdi), %xmm1, %xmm1
	vaddsd	  %xmm1, %xmm0, %xmm0
	vmovsd	  8(%rdx), %xmm2
	vmulsd	  8(%rdi), %xmm2, %xmm2
	vaddsd	  %xmm2, %xmm0, %xmm0
	vmovsd	 16(%rdx), %xmm3
	vmulsd	 16(%rdi), %xmm3, %xmm3
	vaddsd	  %xmm3, %xmm0, %xmm0
	vmovsd	 24(%rdx), %xmm4
	vmulsd	 24(%rdi), %xmm4, %xmm4
	vaddsd	  %xmm4, %xmm0, %xmm0
	addq	$32, %rdx
	addq	$32, %rdi
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lq_vec
.Lq_tail:
	testq	%rcx, %rcx
	jz	.Lq_done
.Lq_scalar:
	vmovsd	(%rdx), %xmm1
	vmulsd	(%rdi), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rdx
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lq_scalar
.Lq_done:
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi

	/* s[j] += r[i] * A[i][j]  (independent per j -> vectorised) */
	vbroadcastsd	(%r15), %ymm5		/* ymm5 = r[i] ------------------- */
	movq	%rbx, %rdi		/* walking s pointer                    */
	movq	%r14, %rdx		/* walking row of A                     */
	movq	%r12, %rcx		/* m                                    */
	cmpq	$4, %rcx
	jb	.Ls_tail
	.p2align 4
.Ls_vec:
	vmovupd	(%rdi), %ymm1		/* s[j..j+3]                            */
	vmovupd	(%rdx), %ymm2		/* A[i][j..j+3]                         */
	vmulpd	%ymm5, %ymm2, %ymm2	/* r[i]*A[i][j..]                       */
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rdi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Ls_vec
.Ls_tail:
	testq	%rcx, %rcx
	jz	.Ls_done
.Ls_scalar:
	vmovsd	(%rdi), %xmm1
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm5, %xmm2, %xmm2	/* low lane of ymm5 = r[i]              */
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ls_scalar
.Ls_done:

	leaq	(%r14,%r12,8), %r14	/* next row of A: A += m*8              */
	addq	$8, %r15		/* next r element                       */
	decq	%r13			/* --n                                  */
	jnz	.Lrow

	vzeroupper			/* clean up 256-bit state for caller    */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
