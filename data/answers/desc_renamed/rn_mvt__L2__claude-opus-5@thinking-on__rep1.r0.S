/* call-id: 809621 */
/*
 * void cross_accumulate(const double *b, double *v, long n,
 *                       const double *K, double *u, const double *c)
 *
 *   u = u + K*b          (u[i] += sum_j K[j*n+i]*b[j])
 *   v = v + K^T*c        (v[j] += sum_i K[j*n+i]*c[i])
 *
 * K is column-major: column j occupies K[j*n .. j*n+n-1] contiguously.
 *
 * Strategy: one pass over the columns of K.  For column j we simultaneously
 *   - do an AXPY into u with scalar b[j]  (u += b[j] * K[:,j])
 *   - accumulate a DOT product with c     (v[j] += K[:,j] . c)
 * so each element of K is loaded only once.
 *
 * Register usage inside the loop:
 *   rdi = b, rsi = v, rcx = &K[j*n] (current column), r8 = u, r9 = c
 *   rbx = n, rbp = n & ~7, r12 = n & ~3, rdx = 8*n (column stride)
 *   r10 = j, r11 = i
 */

	.text
	.globl	cross_accumulate
	.type	cross_accumulate, @function
cross_accumulate:
	testq	%rdx, %rdx
	jle	.Lret

	pushq	%rbx
	pushq	%rbp
	pushq	%r12

	movq	%rdx, %rbx		/* n            */
	movq	%rdx, %rbp
	andq	$-8, %rbp		/* n8 = n & ~7  */
	movq	%rdx, %r12
	andq	$-4, %r12		/* n4 = n & ~3  */
	shlq	$3, %rdx		/* column stride in bytes */
	xorl	%r10d, %r10d		/* j = 0 */

	.p2align 4
.Lcol:
	vbroadcastsd	(%rdi,%r10,8), %ymm3	/* b[j] broadcast */
	vxorpd	%ymm4, %ymm4, %ymm4		/* dot accumulator 0 */
	vxorpd	%ymm6, %ymm6, %ymm6		/* dot accumulator 1 */
	xorl	%r11d, %r11d			/* i = 0 */

	testq	%rbp, %rbp
	je	.Lmid

	.p2align 4
.Linner8:
	vmovupd	(%rcx,%r11,8), %ymm0		/* K[i..i+3 , j] */
	vmovupd	32(%rcx,%r11,8), %ymm7		/* K[i+4..i+7, j] */

	vmovupd	(%r8,%r11,8), %ymm1		/* u[i..i+3]  */
	vmovupd	32(%r8,%r11,8), %ymm8		/* u[i+4..i+7]*/

	vmulpd	%ymm3, %ymm0, %ymm2
	vmulpd	%ymm3, %ymm7, %ymm9
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm9, %ymm8, %ymm8
	vmovupd	%ymm1, (%r8,%r11,8)
	vmovupd	%ymm8, 32(%r8,%r11,8)

	vmulpd	(%r9,%r11,8), %ymm0, %ymm0	/* * c[i..i+3]  */
	vmulpd	32(%r9,%r11,8), %ymm7, %ymm7	/* * c[i+4..i+7]*/
	vaddpd	%ymm0, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm6, %ymm6

	addq	$8, %r11
	cmpq	%rbp, %r11
	jb	.Linner8

.Lmid:
	vaddpd	%ymm6, %ymm4, %ymm4
	cmpq	%r12, %r11
	jae	.Lhsum

	/* at most one 4-wide block remains before the scalar tail */
	vmovupd	(%rcx,%r11,8), %ymm0
	vmovupd	(%r8,%r11,8), %ymm1
	vmulpd	%ymm3, %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%r11,8)
	vmulpd	(%r9,%r11,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	addq	$4, %r11

.Lhsum:
	/* horizontal sum of ymm4 -> xmm0 (scalar) */
	vextractf128	$1, %ymm4, %xmm0
	vaddpd	%xmm0, %xmm4, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%rbx, %r11
	jae	.Lstorev

	.p2align 4
.Lrem:
	vmovsd	(%rcx,%r11,8), %xmm1		/* K[i,j] */
	vmovsd	(%r8,%r11,8), %xmm2		/* u[i]   */
	vmulsd	%xmm3, %xmm1, %xmm5		/* K*b[j] */
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r11,8)
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1	/* K*c[i] */
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %r11
	cmpq	%rbx, %r11
	jb	.Lrem

.Lstorev:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0	/* v[j] += dot */
	vmovsd	%xmm0, (%rsi,%r10,8)

	addq	%rdx, %rcx			/* next column */
	addq	$1, %r10
	cmpq	%rbx, %r10
	jb	.Lcol

	vzeroupper
	popq	%r12
	popq	%rbp
	popq	%rbx
.Lret:
	ret
	.size	cross_accumulate, .-cross_accumulate
	.section	.note.GNU-stack,"",@progbits
