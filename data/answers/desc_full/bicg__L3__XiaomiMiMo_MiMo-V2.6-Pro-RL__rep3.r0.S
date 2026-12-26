/*
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r);
 *
 * A : n x m matrix, row major:  element (i,j) = A[i*m + j]
 * s : m doubles   ->  s[j] = sum_i A[i][j] * r[i]
 * q : n doubles   ->  q[i] = sum_j A[i][j] * p[j]
 * p : m doubles      r : n doubles
 *
 * System V AMD64:  rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
 *
 * Register usage:
 *   rdi  = m                     (never changed)
 *   rsi  = rows still to do      (n, n-1, ...)
 *   rdx  = byte ptr to current row of A
 *   rcx  = byte ptr to s[0]
 *   r8   = byte ptr to q[i]
 *   r9   = byte ptr to p[0]
 *   r10  = byte ptr to r[i]
 *   rax  = element index j inside the current row
 *   r11  = loop counter
 *   xmm11 = alpha = r[i] (scalar),  ymm7 = alpha broadcast
 *   ymm0/ymm1 = partial sums of q[i],  xmm12 = scalar tail sum of q[i]
 */

	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	movq	8(%rsp), %r10		/* &r[0] (7th argument) */

	.p2align 4
.Lrow:
	/* alpha = r[i] */
	vbroadcastsd	(%r10), %ymm7		/* broadcast for 4-wide work */
	vmovsd		(%r10), %xmm11		/* scalar copy for the tail */

	vxorpd		%ymm0, %ymm0, %ymm0	/* dot accumulators         */
	vxorpd		%ymm1, %ymm1, %ymm1
	vxorpd		%xmm12, %xmm12, %xmm12	/* tail dot accumulator     */

	movq		%rdi, %r11
	shrq		$3, %r11		/* vector iterations = m/8  */
	xorl		%eax, %eax		/* j = 0                    */
	testq		%r11, %r11
	jz		.Ltail

	.p2align 4
.Lvloop:
	/* load A[i][j..j+7] */
	vmovupd		(%rdx,%rax,8), %ymm2	/* A[i][j..j+3]     */
	vmovupd		32(%rdx,%rax,8), %ymm3	/* A[i][j+4..j+7]   */

	/* load p[j..j+7] */
	vmovupd		(%r9,%rax,8), %ymm4
	vmovupd		32(%r9,%rax,8), %ymm5

	/* s[j..j+7] += A[i][j..j+7] * alpha */
	vmovupd		(%rcx,%rax,8), %ymm8
	vmovupd		32(%rcx,%rax,8), %ymm9
	vmulpd		%ymm7, %ymm2, %ymm6
	vmulpd		%ymm7, %ymm3, %ymm10
	vaddpd		%ymm8, %ymm6, %ymm6
	vaddpd		%ymm9, %ymm10, %ymm10
	vmovupd		%ymm6, (%rcx,%rax,8)
	vmovupd		%ymm10, 32(%rcx,%rax,8)

	/* q[i] partial sums: A[i][j..j+7] * p[j..j+7] */
	vmulpd		%ymm4, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm0, %ymm0
	vmulpd		%ymm5, %ymm3, %ymm3
	vaddpd		%ymm3, %ymm1, %ymm1

	addq		$8, %rax
	decq		%r11
	jnz		.Lvloop

	/* ---- remaining 0..7 elements, scalar ---- */
.Ltail:
	movq		%rdi, %r11
	subq		%rax, %r11		/* m - j */
	jz		.Ltail_done

	.p2align 4
.Lscalar:
	vmovsd		(%rdx,%rax,8), %xmm2	/* a = A[i][j]          */
	vmulsd		%xmm11, %xmm2, %xmm3	/* a * alpha            */
	vmovsd		(%rcx,%rax,8), %xmm6
	vaddsd		%xmm6, %xmm3, %xmm3
	vmovsd		%xmm3, (%rcx,%rax,8)	/* s[j] += a * alpha    */
	vmovsd		(%r9,%rax,8), %xmm6	/* p[j]                 */
	vmulsd		%xmm6, %xmm2, %xmm6	/* a * p[j]             */
	vaddsd		%xmm12, %xmm6, %xmm12
	addq		$1, %rax
	decq		%r11
	jnz		.Lscalar

.Ltail_done:
	/* horizontal reduction of the dot accumulators -> q[i] */
	vaddpd		%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm0, %xmm1, %xmm0
	vhaddpd		%xmm0, %xmm0, %xmm0
	vaddsd		%xmm12, %xmm0, %xmm0
	vmovsd		%xmm0, (%r8)		/* q[i] = ...           */

	addq		$8, %r10		/* &r[i+1]              */
	addq		$8, %r8			/* &q[i+1]              */
	leaq		(%rdx,%rdi,8), %rdx	/* next row of A        */
	decq		%rsi			/* rows left            */
	jnz		.Lrow

	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
