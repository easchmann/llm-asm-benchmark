/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r);
 *
 *   q = A * p        (A is n x m, row-major: A[i][j] = A[i*m + j])
 *   s = A^T * r
 *
 * System V AMD64 ABI:  rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
 *
 * Only SSE2/AVX level instructions are used (no AVX2-only, no AVX-512),
 * so the code runs on any AVX-capable CPU.  No calls are made and rsp is
 * never modified, hence the 7th argument stays at 8(%rsp).
 */

	.file	"bicg.s"
	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	/* ------------------------------------------------------------
	 * s is output only -> zero-initialize it
	 * ------------------------------------------------------------ */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rcx, %r10		/* ptr = s */
	movq	%rdi, %rax		/* len = m */

.Lzero_8:
	cmpq	$8, %rax
	jb	.Lzero_4
	vmovupd	%ymm0, (%r10)
	vmovupd	%ymm0, 32(%r10)
	addq	$64, %r10
	subq	$8, %rax
	jmp	.Lzero_8

.Lzero_4:
	cmpq	$4, %rax
	jb	.Lzero_1
	vmovupd	%ymm0, (%r10)
	addq	$32, %r10
	subq	$4, %rax

.Lzero_1:
	testq	%rax, %rax
	jz	.Lzero_done
.Lzero_1_loop:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%rax
	jnz	.Lzero_1_loop
.Lzero_done:

	movq	8(%rsp), %r11		/* r11 = r (current row element) */

	/* ------------------------------------------------------------
	 * main row loop:  i = 0 .. n-1
	 *   for each row:  s[j] += A[i][j]*r[i]      (j = 0..m-1)
	 *                  q[i]  = sum_j A[i][j]*p[j]
	 * ------------------------------------------------------------
	 * registers:
	 *   rdi = m (invariant)
	 *   rsi = n counter
	 *   rdx = A -> current row
	 *   rcx = s base  (invariant)
	 *   r8  = q -> current element
	 *   r9  = p base  (invariant)
	 *   r11 = r -> current element
	 *   r10 = column index j
	 *   rax = scratch
	 *   ymm7 = r[i] broadcast, ymm3/ymm4 = lane-wise dot accumulators,
	 *   xmm5 = scalar tail dot accumulator
	 * ------------------------------------------------------------ */

	.p2align 4
.Lrow_loop:
	vmovddup	(%r11), %xmm7		/* [ri, ri] */
	vinsertf128	$1, %xmm7, %ymm7, %ymm7	/* ymm7 = [ri,ri,ri,ri] */

	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%xmm5, %xmm5, %xmm5
	xorq	%r10, %r10

	/* ---- 8 columns per iteration ---- */
	.p2align 4
.Lvec8:
	leaq	8(%r10), %rax
	cmpq	%rdi, %rax
	ja	.Lvec8_done

	vmovupd	(%rdx,%r10,8), %ymm0		/* A[i][j   :j+4] */
	vmovupd	32(%rdx,%r10,8), %ymm1		/* A[i][j+4 :j+8] */
	vmovupd	(%r9,%r10,8), %ymm2		/* p[j   :j+4] */
	vmovupd	32(%r9,%r10,8), %ymm6		/* p[j+4 :j+8] */

	vmulpd	%ymm2, %ymm0, %ymm2		/* row0 * p0 */
	vmulpd	%ymm6, %ymm1, %ymm6		/* row1 * p1 */
	vaddpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm4, %ymm6, %ymm4

	vmulpd	%ymm7, %ymm0, %ymm2		/* row0 * ri */
	vmulpd	%ymm7, %ymm1, %ymm6		/* row1 * ri */
	vaddpd	(%rcx,%r10,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%r10,8)		/* s[j:j+4]  */
	vaddpd	32(%rcx,%r10,8), %ymm6, %ymm6
	vmovupd	%ymm6, 32(%rcx,%r10,8)		/* s[j+4:j+8] */

	addq	$8, %r10
	jmp	.Lvec8
.Lvec8_done:

	/* ---- remaining 4 columns ---- */
	leaq	4(%r10), %rax
	cmpq	%rdi, %rax
	ja	.Ltail

	vmovupd	(%rdx,%r10,8), %ymm0
	vmovupd	(%r9,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm3
	vmulpd	%ymm7, %ymm0, %ymm2
	vaddpd	(%rcx,%r10,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%r10,8)
	addq	$4, %r10

	/* ---- remaining 0..3 columns (scalar) ---- */
.Ltail:
	cmpq	%rdi, %r10
	jae	.Lreduce
.Lscalar_loop:
	vmovsd	(%rdx,%r10,8), %xmm0		/* a = A[i][j] */
	vmovsd	(%r9,%r10,8), %xmm2		/* pj */
	vmulsd	%xmm2, %xmm0, %xmm2		/* a*pj */
	vaddsd	%xmm2, %xmm5, %xmm5		/* dot += */
	vmulsd	%xmm7, %xmm0, %xmm0		/* a*ri */
	vaddsd	(%rcx,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%r10,8)		/* s[j] += */
	addq	$1, %r10
	cmpq	%rdi, %r10
	jb	.Lscalar_loop

	/* ---- horizontal reduction of the dot product -> q[i] ---- */
.Lreduce:
	vaddpd	%ymm4, %ymm3, %ymm3		/* u0..u3 */
	vextractf128	$1, %ymm3, %xmm4	/* u2,u3   */
	vaddpd	%xmm4, %xmm3, %xmm3		/* u0+u2, u1+u3 */
	vhaddpd	%xmm3, %xmm3, %xmm3		/* total   */
	vaddsd	%xmm5, %xmm3, %xmm3		/* + scalar tail */
	vmovsd	%xmm3, (%r8)

	/* ---- next row ---- */
	addq	$8, %r8				/* q++ */
	addq	$8, %r11			/* r++ */
	leaq	(%rdx,%rdi,8), %rdx		/* A += m */
	subq	$1, %rsi
	jnz	.Lrow_loop

	vzeroupper
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
