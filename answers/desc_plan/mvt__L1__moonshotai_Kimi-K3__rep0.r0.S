/* mvt: x1 += A*y_1 ; x2 += A^T*y_2
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * System V AMD64: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 * A is row-major n x n. All arrays pairwise non-overlapping, n >= 1.
 * Uses AVX (256-bit packed double) only; no calls; leaf function.
 */
	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12
	leaq	0(,%rdi,8), %rbx	/* rbx = row stride = 8*n bytes */

	/* ============================================================
	 * Pass 1: x1[i] += sum_j A[i][j] * y_1[j]   (row dot products)
	 * ============================================================ */
	movq	%rdi, %r12
	andq	$-8, %r12		/* r12 = n & ~7 : 8-wide loop limit */

	xorl	%eax, %eax		/* rax = i = 0 */
	movq	%r9, %r11		/* r11 = &A[0][0] */
.Lp1_outer:
	cmpq	%rdi, %rax
	jae	.Lp1_done

	xorl	%r10d, %r10d		/* r10 = j = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator 0 */
	vxorpd	%ymm1, %ymm1, %ymm1	/* accumulator 1 */

	/* main loop: 8 doubles (64 bytes) per iteration */
.Lp1_vec8:
	cmpq	%r12, %r10
	jae	.Lp1_vec8_done
	vmovupd	(%r11,%r10,8), %ymm2
	vmulpd	(%rcx,%r10,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%r11,%r10,8), %ymm3
	vmulpd	32(%rcx,%r10,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %r10
	jmp	.Lp1_vec8
.Lp1_vec8_done:

	/* one 4-wide cleanup step iff (n & 4) != 0 */
	testq	$4, %rdi
	je	.Lp1_no_vec4
	vmovupd	(%r11,%r10,8), %ymm2
	vmulpd	(%rcx,%r10,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %r10
.Lp1_no_vec4:

	/* merge accumulators and reduce ymm0 to a scalar in xmm0 */
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	/* low 64 bits = partial sum */

	/* scalar tail: runs exactly n & 3 times */
.Lp1_tail:
	cmpq	%rdi, %r10
	jae	.Lp1_tail_done
	vmovsd	(%r11,%r10,8), %xmm3
	vmulsd	(%rcx,%r10,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	addq	$1, %r10
	jmp	.Lp1_tail
.Lp1_tail_done:

	/* x1[i] += dot product */
	vmovsd	(%rsi,%rax,8), %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)

	addq	%rbx, %r11		/* next row of A */
	addq	$1, %rax
	jmp	.Lp1_outer
.Lp1_done:

	/* ============================================================
	 * Pass 2: for each row i: x2[j] += A[i][j] * y_2[i]
	 * (loop interchange: contiguous saxpy instead of column dot)
	 * ============================================================ */
	movq	%rdi, %r12
	andq	$-4, %r12		/* r12 = n & ~3 : 4-wide loop limit */

	xorl	%eax, %eax		/* rax = i = 0 */
	movq	%r9, %r11		/* r11 = &A[0][0] */
.Lp2_outer:
	cmpq	%rdi, %rax
	jae	.Lp2_done

	vbroadcastsd	(%r8,%rax,8), %ymm2	/* y_2[i] in all 4 lanes */

	xorl	%r10d, %r10d		/* r10 = j = 0 */

	/* vector loop: 4 doubles (32 bytes) per iteration */
.Lp2_vec4:
	cmpq	%r12, %r10
	jae	.Lp2_vec4_done
	vmovupd	(%r11,%r10,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rdx,%r10,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%r10,8)
	addq	$4, %r10
	jmp	.Lp2_vec4
.Lp2_vec4_done:

	/* scalar tail: runs exactly n & 3 times */
.Lp2_tail:
	cmpq	%rdi, %r10
	jae	.Lp2_tail_done
	vmovsd	(%r11,%r10,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3	/* low lane of ymm2 = y_2[i] */
	vmovsd	(%rdx,%r10,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r10,8)
	addq	$1, %r10
	jmp	.Lp2_tail
.Lp2_tail_done:

	addq	%rbx, %r11		/* next row of A */
	addq	$1, %rax
	jmp	.Lp2_outer
.Lp2_done:

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
