/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   tmp = alpha * A * B        (ni x nk) * (nk x nj)  ->  (ni x nj)
 *   D   = beta  * D + tmp * C  (ni x nj) * (nj x nl)  ->  (ni x nl)
 *
 * Row-major storage, all sizes >= 1, no overlap between arrays.
 *
 * Register map (System V AMD64):
 *   entry:  rdi=ni  rsi=nj  rdx=nk  rcx=nl
 *           xmm0=alpha  xmm1=beta
 *           r8=tmp  r9=A  8(%rsp)=B  16(%rsp)=C  24(%rsp)=D
 *
 *   after the 6 pushes:  B=56(%rsp)  C=64(%rsp)  D=72(%rsp)
 *
 *   r12 = tmp      r13 = A / D      r14 = B      r15 = C
 *   rdi,rsi,rdx,rcx are the four sizes (rsi/rdx/rcx additionally
 *   used as row strides), rbp = vectorised column extent,
 *   r8 = i, r9 = j, rbx = k, rax/r10/r11 = running pointers.
 *
 * Every multiply and every add is done separately (no FMA) and in the
 * same order as the reference loops, so the results are bit-identical.
 */

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	56(%rsp), %r14		/* r14 = B */
	mov	64(%rsp), %r15		/* r15 = C */
	mov	%r8, %r12		/* r12 = tmp */
	mov	%r9, %r13		/* r13 = A */

/* ----------------------------------------------------------------------
 * part 1:  tmp[i][j] = sum_k (alpha * A[i][k]) * B[k][j]
 * ---------------------------------------------------------------------- */
	mov	%rsi, %rbp
	and	$-4, %rbp		/* rbp = nj & ~3 */

	xor	%r8, %r8		/* i = 0 */
.L1i:
	cmp	%rdi, %r8
	jae	.L1end

	mov	%r8, %rax
	imul	%rsi, %rax
	lea	(%r12,%rax,8), %r10	/* r10 = &tmp[i*nj + j] (running) */

	xor	%r9, %r9		/* j = 0 */

	.p2align 4
.L1j:
	cmp	%rbp, %r9
	jae	.L1jtail

	mov	%r8, %rax
	imul	%rdx, %rax
	lea	(%r13,%rax,8), %rax	/* rax = &A[i*nk + k] (running) */
	lea	(%r14,%r9,8), %r11	/* r11 = &B[k*nj + j] (running) */

	vpxor	%ymm2, %ymm2, %ymm2	/* acc = 0.0 */
	xor	%rbx, %rbx		/* k = 0 */

	.p2align 4
.L1k:
	cmp	%rdx, %rbx
	jae	.L1kend
	vmovsd	(%rax), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3	/* s = alpha * A[i*nk+k] */
	add	$8, %rax
	vbroadcastsd	%xmm3, %ymm4
	vmovupd	(%r11), %ymm5		/* B[k*nj+j .. j+3] */
	lea	(%r11,%rsi,8), %r11	/* next k, same columns */
	vmulpd	%ymm5, %ymm4, %ymm5	/* s * B */
	vaddpd	%ymm5, %ymm2, %ymm2	/* acc += product, k in order */
	inc	%rbx
	jmp	.L1k
.L1kend:
	vmovupd	%ymm2, (%r10)
	add	$32, %r10
	add	$4, %r9
	jmp	.L1j

.L1jtail:
	cmp	%rsi, %r9
	jae	.L1inext

	mov	%r8, %rax
	imul	%rdx, %rax
	lea	(%r13,%rax,8), %rax	/* &A[i*nk + k] */
	lea	(%r14,%r9,8), %r11	/* &B[k*nj + j] */

	vpxor	%xmm2, %xmm2, %xmm2	/* acc = 0.0 */
	xor	%rbx, %rbx
.L1tk:
	cmp	%rdx, %rbx
	jae	.L1tkend
	vmovsd	(%rax), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	add	$8, %rax
	vmovsd	(%r11), %xmm5
	lea	(%r11,%rsi,8), %r11
	vmulsd	%xmm5, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	inc	%rbx
	jmp	.L1tk
.L1tkend:
	vmovsd	%xmm2, (%r10)
	add	$8, %r10
	inc	%r9
	jmp	.L1jtail

.L1inext:
	inc	%r8
	jmp	.L1i
.L1end:

/* ----------------------------------------------------------------------
 * part 2:  D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
 * ---------------------------------------------------------------------- */
	mov	72(%rsp), %r13		/* r13 = D (A no longer needed) */
	mov	%rcx, %rbp
	and	$-4, %rbp		/* rbp = nl & ~3 */
	vbroadcastsd	%xmm1, %ymm4	/* ymm4 = beta */

	xor	%r8, %r8		/* i = 0 */
.L2i:
	cmp	%rdi, %r8
	jae	.L2end

	mov	%r8, %rax
	imul	%rcx, %rax
	lea	(%r13,%rax,8), %r10	/* r10 = &D[i*nl + j] (running) */

	xor	%r9, %r9		/* j = 0 */

	.p2align 4
.L2j:
	cmp	%rbp, %r9
	jae	.L2jtail

	mov	%r8, %rax
	imul	%rsi, %rax
	lea	(%r12,%rax,8), %rax	/* rax = &tmp[i*nj + k] (running) */
	lea	(%r15,%r9,8), %r11	/* r11 = &C[k*nl + j] (running) */

	vmovupd	(%r10), %ymm2
	vmulpd	%ymm4, %ymm2, %ymm2	/* acc = beta * D[i][j..j+3] */
	xor	%rbx, %rbx		/* k = 0 */

	.p2align 4
.L2k:
	cmp	%rsi, %rbx
	jae	.L2kend
	vmovsd	(%rax), %xmm3
	add	$8, %rax
	vbroadcastsd	%xmm3, %ymm5
	vmovupd	(%r11), %ymm6		/* C[k*nl+j .. j+3] */
	lea	(%r11,%rcx,8), %r11	/* next k, same columns */
	vmulpd	%ymm6, %ymm5, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2	/* acc += product, k in order */
	inc	%rbx
	jmp	.L2k
.L2kend:
	vmovupd	%ymm2, (%r10)
	add	$32, %r10
	add	$4, %r9
	jmp	.L2j

.L2jtail:
	cmp	%rcx, %r9
	jae	.L2inext

	mov	%r8, %rax
	imul	%rsi, %rax
	lea	(%r12,%rax,8), %rax	/* &tmp[i*nj + k] */
	lea	(%r15,%r9,8), %r11	/* &C[k*nl + j] */

	vmovsd	(%r10), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	/* acc = beta * D[i][j] */
	xor	%rbx, %rbx
.L2tk:
	cmp	%rsi, %rbx
	jae	.L2tkend
	vmovsd	(%rax), %xmm3
	add	$8, %rax
	vmovsd	(%r11), %xmm5
	lea	(%r11,%rcx,8), %r11
	vmulsd	%xmm5, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	inc	%rbx
	jmp	.L2tk
.L2tkend:
	vmovsd	%xmm2, (%r10)
	add	$8, %r10
	inc	%r9
	jmp	.L2jtail

.L2inext:
	inc	%r8
	jmp	.L2i
.L2end:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm2, .-mm2
