	.file	"gesummv.S"

/* void gesummv(long n, double alpha, double beta,
                 const double *A, const double *B,
                 double *tmp, const double *x, double *y)
 *
 * SysV AMD64:  rdi = n, xmm0 = alpha, xmm1 = beta,
 *              rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 */

	.text
	.p2align 4
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	vmovapd	%xmm0, %xmm12			/* xmm12 = alpha (kept) */
	vmovapd	%xmm1, %xmm13			/* xmm13 = beta  (kept) */

	mov	%rdi, %r11			/* rows remaining */
	test	%r11, %r11
	jz	.Ldone

	.p2align 5
.Lrow:
	mov	%r8, %rax			/* x cursor, reset per row */
	mov	%rdi, %r10			/* columns remaining = n */

	vxorpd	%ymm0, %ymm0, %ymm0		/* accA0 */
	vxorpd	%ymm1, %ymm1, %ymm1		/* accA1 */
	vxorpd	%ymm2, %ymm2, %ymm2		/* accB0 */
	vxorpd	%ymm3, %ymm3, %ymm3		/* accB1 */

	cmp	$8, %r10
	jb	.Lvec4

	/* ---- 8 columns (64 bytes) per iteration ---- */
	.p2align 5
.Lvec8:
	vmovupd	(%rsi), %ymm4			/* A chunk 0 */
	vmovupd	(%rax), %ymm6			/* x chunk 0 */
	vmulpd	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	(%rdx), %ymm5			/* B chunk 0 */
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	32(%rsi), %ymm4			/* A chunk 1 */
	vmovupd	32(%rax), %ymm6			/* x chunk 1 */
	vmulpd	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	32(%rdx), %ymm5			/* B chunk 1 */
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	add	$64, %rsi
	add	$64, %rdx
	add	$64, %rax
	sub	$8, %r10
	cmp	$8, %r10
	jae	.Lvec8

	/* ---- 4 columns (32 bytes) per iteration ---- */
	.p2align 5
.Lvec4:
	cmp	$4, %r10
	jb	.Lreduce

	vmovupd	(%rsi), %ymm4
	vmovupd	(%rax), %ymm6
	vmulpd	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	(%rdx), %ymm5
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	add	$32, %rsi
	add	$32, %rdx
	add	$32, %rax
	sub	$4, %r10
	cmp	$4, %r10
	jae	.Lvec4

	/* ---- horizontal reduction of the partial sums ---- */
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0		/* A: fold the two accumulators */
	vextractf128	$1, %ymm0, %xmm7
	vaddpd	%xmm7, %xmm0, %xmm0		/* 4 lanes -> 2 lanes */
	vpermilpd	$1, %xmm0, %xmm7		/* swap the two halves */
	vaddsd	%xmm7, %xmm0, %xmm0		/* xmm0[0] = sum_j A[i][j]*x[j] */

	vaddpd	%ymm3, %ymm2, %ymm2		/* B: fold the two accumulators */
	vextractf128	$1, %ymm2, %xmm7
	vaddpd	%xmm7, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm7
	vaddsd	%xmm7, %xmm2, %xmm2		/* xmm2[0] = sum_j B[i][j]*x[j] */

	/* ---- scalar tail: 0..3 columns left ---- */
	test	%r10, %r10
	jz	.Lcombine

	.p2align 5
.Lsloop:
	vmovsd	(%rsi), %xmm4
	vmulsd	(%rax), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmovsd	(%rdx), %xmm5
	vmulsd	(%rax), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	add	$8, %rsi
	add	$8, %rdx
	add	$8, %rax
	dec	%r10
	jnz	.Lsloop

	/* ---- store tmp[i] and y[i] ---- */
.Lcombine:
	vmovsd	%xmm0, (%rcx)			/* tmp[i] = sum A*x */
	vmulsd	%xmm12, %xmm0, %xmm4		/* alpha * tmp[i] */
	vmulsd	%xmm13, %xmm2, %xmm5		/* beta  * sum B*x */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9)			/* y[i] */

	add	$8, %rcx
	add	$8, %r9
	dec	%r11
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
