/* bicg: BiCG kernel (x86-64, AT&T syntax, AVX/AVX2)
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
 *
 *   s[0..m-1] = 0
 *   for i in 0..n-1:
 *       q[i] = sum_j A[i*m+j] * p[j]
 *       for j in 0..m-1: s[j] += r[i] * A[i*m+j]
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	movq	32(%rsp), %r10		/* r  (ret + 3 pushes = 32) */

	movq	%rdi, %r12
	shlq	$3, %r12		/* row stride of A in bytes = m*8 */
	movq	%rdi, %r13
	andq	$-4, %r13		/* m rounded down to multiple of 4 */
	movq	%rdi, %rbx
	andq	$-8, %rbx		/* m rounded down to multiple of 8 */

/* ---------------- s[0..m-1] = 0 ---------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
	testq	%r13, %r13
	je	.Lzero_tail
.Lzero_vec:
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%r13, %rax
	jb	.Lzero_vec
.Lzero_tail:
	cmpq	%rdi, %rax
	jae	.Lzero_done
.Lzero_s:
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lzero_s
.Lzero_done:

/* ---------------- row loop ---------------- */
	xorq	%r11, %r11		/* i = 0 */
.Lrow:
	vbroadcastsd (%r10,%r11,8), %ymm3	/* r[i] in all lanes */
	vxorpd	%ymm0, %ymm0, %ymm0		/* dot accumulator 0 */
	vxorpd	%ymm6, %ymm6, %ymm6		/* dot accumulator 1 */
	xorq	%rax, %rax			/* j = 0 */

	testq	%rbx, %rbx
	je	.Lblk8_done
.Lblk8:
	vmovupd	(%rdx,%rax,8), %ymm1		/* A[i][j..j+3]   */
	vmovupd	32(%rdx,%rax,8), %ymm4		/* A[i][j+4..j+7] */
	vmovupd	(%r9,%rax,8), %ymm2		/* p[j..j+3]      */
	vmovupd	32(%r9,%rax,8), %ymm5		/* p[j+4..j+7]    */
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm6, %ymm6
	vmulpd	%ymm1, %ymm3, %ymm1		/* r[i]*A */
	vmulpd	%ymm4, %ymm3, %ymm4
	vmovupd	(%rcx,%rax,8), %ymm2		/* s[j..j+3]      */
	vmovupd	32(%rcx,%rax,8), %ymm5		/* s[j+4..j+7]    */
	vaddpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm2, (%rcx,%rax,8)
	vmovupd	%ymm5, 32(%rcx,%rax,8)
	addq	$8, %rax
	cmpq	%rbx, %rax
	jb	.Lblk8
.Lblk8_done:
	vaddpd	%ymm6, %ymm0, %ymm0

	cmpq	%r13, %rax
	jae	.Lblk4_done
.Lblk4:
	vmovupd	(%rdx,%rax,8), %ymm1
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm3, %ymm1
	vmovupd	(%rcx,%rax,8), %ymm5
	vaddpd	%ymm1, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%r13, %rax
	jb	.Lblk4
.Lblk4_done:

	/* horizontal reduction of ymm0 -> xmm0 (scalar) */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%rdi, %rax
	jae	.Lscal_done
.Lscal:
	vmovsd	(%rdx,%rax,8), %xmm1		/* A[i][j] */
	vmovsd	(%r9,%rax,8), %xmm2		/* p[j]    */
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm3, %xmm1		/* r[i]*A[i][j] */
	vmovsd	(%rcx,%rax,8), %xmm5
	vaddsd	%xmm1, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lscal
.Lscal_done:

	vmovsd	%xmm0, (%r8,%r11,8)		/* q[i] = dot */

	addq	%r12, %rdx			/* A += m */
	incq	%r11
	cmpq	%rsi, %r11
	jb	.Lrow

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
