/* void cross_accumulate(const double *b, double *v, long n,
 *                       const double *K, double *u, const double *c)
 *
 * Computes:  u += K * b      and      v += K^T * c
 * K is n x n, column-major: K(i,j) = K[j*n + i].
 *
 * System V AMD64 arguments:
 *   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c
 *
 * Strategy: walk K column by column (one outer-loop iteration per j).
 * For column j, stream once through K(:,j) and simultaneously do
 *   u[i] += K(i,j) * b[j]        (vector update of u)
 *   acc  += K(i,j) * c[i]        (dot product for v[j])
 * b[j] is broadcast once per column and kept in a register.
 * Only SSE2/AVX encodings are used (no FMA, no AVX-512).
 */
	.text
	.globl	cross_accumulate
	.type	cross_accumulate, @function
cross_accumulate:
	pushq	%rbx
	testq	%rdx, %rdx
	jle	.Ldone			/* nothing to do if n <= 0 */

	movq	%rdx, %rbx
	andq	$-8, %rbx		/* rbx = largest multiple of 8 <= n */
	movq	%rcx, %r10		/* r10 = &K(0,j), current column */
	xorl	%eax, %eax		/* rax = j = 0 */

.Lcolumn:
	vbroadcastsd (%rdi,%rax,8), %ymm1	/* ymm1 = b[j] in all lanes */
	vxorpd	%ymm0, %ymm0, %ymm0	/* dot-product acc, lanes i    */
	vxorpd	%ymm7, %ymm7, %ymm7	/* dot-product acc, lanes i+4  */
	vxorpd	%xmm5, %xmm5, %xmm5	/* dot-product acc, scalar tail */
	xorl	%r11d, %r11d		/* r11 = i = 0 */

	cmpq	%rbx, %r11
	jae	.Ltry4
.Lloop8:				/* process elements i .. i+7 */
	vmovupd	(%r10,%r11,8), %ymm2	/* K(i..i+3, j) */
	vmulpd	%ymm2, %ymm1, %ymm6	/* K * b[j] */
	vaddpd	(%r8,%r11,8), %ymm6, %ymm6	/* + u[i..i+3] */
	vmovupd	%ymm6, (%r8,%r11,8)
	vmulpd	(%r9,%r11,8), %ymm2, %ymm4	/* K * c[i..i+3] */
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%r10,%r11,8), %ymm2	/* K(i+4..i+7, j) */
	vmulpd	%ymm2, %ymm1, %ymm6
	vaddpd	32(%r8,%r11,8), %ymm6, %ymm6
	vmovupd	%ymm6, 32(%r8,%r11,8)
	vmulpd	32(%r9,%r11,8), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm7, %ymm7

	addq	$8, %r11
	cmpq	%rbx, %r11
	jb	.Lloop8

.Ltry4:
	testb	$4, %dl			/* one full group of 4 left? */
	je	.Ltail
	vmovupd	(%r10,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm6
	vaddpd	(%r8,%r11,8), %ymm6, %ymm6
	vmovupd	%ymm6, (%r8,%r11,8)
	vmulpd	(%r9,%r11,8), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %r11

.Ltail:					/* remaining 0..3 elements */
	cmpq	%rdx, %r11
	jae	.Lreduce
.Lloop1:
	vmovsd	(%r10,%r11,8), %xmm2	/* K(i,j) */
	vmulsd	%xmm2, %xmm1, %xmm3	/* K * b[j] */
	vaddsd	(%r8,%r11,8), %xmm3, %xmm3	/* + u[i] */
	vmovsd	%xmm3, (%r8,%r11,8)
	vmulsd	(%r9,%r11,8), %xmm2, %xmm4	/* K * c[i] */
	vaddsd	%xmm4, %xmm5, %xmm5
	addq	$1, %r11
	cmpq	%rdx, %r11
	jb	.Lloop1

.Lreduce:				/* v[j] += dot(K(:,j), c) */
	vaddpd	%ymm7, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	/* horizontal sum of lanes */
	vaddsd	%xmm5, %xmm0, %xmm0	/* + scalar-tail elements */
	vaddsd	(%rsi,%rax,8), %xmm0, %xmm0	/* + old v[j] */
	vmovsd	%xmm0, (%rsi,%rax,8)

	leaq	(%r10,%rdx,8), %r10	/* advance to column j+1 */
	addq	$1, %rax
	cmpq	%rdx, %rax
	jb	.Lcolumn

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	cross_accumulate, .-cross_accumulate

	.section	.note.GNU-stack,"",@progbits
