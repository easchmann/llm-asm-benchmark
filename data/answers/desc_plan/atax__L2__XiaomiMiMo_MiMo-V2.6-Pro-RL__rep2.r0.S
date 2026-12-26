/*
 * atax:  y = A^T (A x)
 *
 *   A   : m x n matrix, row-major (element (i,j) at A[i*n + j])
 *   x   : n elements
 *   y   : n elements (output only, fully overwritten)
 *   tmp : m elements (scratch: holds the intermediate A x)
 *
 * System V AMD64 ABI:
 *   %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
 *
 * Algorithm:
 *   pass 1 : tmp[i] = sum_j A[i][j] * x[j]                (i = 0..m-1)
 *   zero   : y[j] = 0                                     (j = 0..n-1)
 *   pass 2 : y[j] += tmp[i] * A[i][j]                     (i = 0..m-1)
 *
 * Only SSE2 / AVX / AVX2 instructions are used (no AVX-512, no FMA),
 * all accesses are unaligned-safe, no function is called.
 */

	.text
	.globl	atax
	.type	atax, @function
atax:
	/* ---------------- prologue ---------------- */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %rbx		/* %rbx = n   */
	movq	%rdx, %r12		/* %r12 = A   */
	movq	%rcx, %r13		/* %r13 = x   */
	movq	%r8,  %r14		/* %r14 = y   */
	movq	%r9,  %r15		/* %r15 = tmp */
					/* %rdi = m   (kept untouched) */

	/* =================================================================
	 * PASS 1 :  tmp[i] = A row i  .  x        (dot products, length n)
	 * =================================================================
	 *   %rax = A cursor,  %rcx = x cursor,  %rdx = tmp cursor,
	 *   %rsi = row counter,  %r10 = # of 8-wide blocks,  %r11 = n mod 8
	 *   ymm0/ymm1 = 4-wide accumulators, xmm4 = 2-wide tail accumulator,
	 *   xmm5 = scalar tail accumulator
	 */
	movq	%r12, %rax		/* A cursor   */
	movq	%r15, %rdx		/* tmp cursor */
	movq	%rdi, %rsi		/* rows left  */
	testq	%rsi, %rsi
	je	.Lzero_y

.Lp1_row:
	movq	%rbx, %r10
	shrq	$3, %r10		/* %r10 = n / 8  */
	movq	%rbx, %r11
	andq	$7, %r11		/* %r11 = n % 8  */
	movq	%r13, %rcx		/* x cursor = x  */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5

	testq	%r10, %r10
	je	.Lp1_r4

	/* 8 elements per iteration (64 bytes), two independent accumulators */
.Lp1_b8:
	vmovupd	(%rax), %ymm2
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%rax), %ymm2
	vmovupd	32(%rcx), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$64, %rax
	addq	$64, %rcx
	decq	%r10
	jne	.Lp1_b8

	/* 4 elements (32 bytes) when bit 2 of n is set */
.Lp1_r4:
	testb	$4, %r11b
	je	.Lp1_r2
	vmovupd	(%rax), %ymm2
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %rcx

	/* 2 elements (16 bytes) when bit 1 of n is set */
.Lp1_r2:
	testb	$2, %r11b
	je	.Lp1_r1
	vmovupd	(%rax), %xmm2
	vmovupd	(%rcx), %xmm3
	vmulpd	%xmm3, %xmm2, %xmm2
	vaddpd	%xmm2, %xmm4, %xmm4
	addq	$16, %rax
	addq	$16, %rcx

	/* 1 element (8 bytes) when bit 0 of n is set */
.Lp1_r1:
	testb	$1, %r11b
	je	.Lp1_red
	vmovsd	(%rax), %xmm2
	vmovsd	(%rcx), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm5, %xmm5
	addq	$8, %rax
	addq	$8, %rcx

	/* horizontal reduction of the accumulators -> scalar result */
.Lp1_red:
	vaddpd	%ymm1, %ymm0, %ymm0	/* 4 lanes          */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* 2 lanes          */
	vpermilpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* 1 lane  (8-wide) */
	vpermilpd $1, %xmm4, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* + 2-wide partial */
	vaddsd	%xmm5, %xmm0, %xmm0	/* + scalar partial */
	vmovsd	%xmm0, (%rdx)		/* tmp[i] = ...     */
	addq	$8, %rdx		/* advance tmp cursor */

	decq	%rsi
	jne	.Lp1_row

	/* =================================================================
	 * ZERO y   (y is output only, its old contents are undefined)
	 * ================================================================= */
.Lzero_y:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r14, %rcx		/* y cursor     */
	movq	%rbx, %rax
	shrq	$2, %rax		/* n / 4        */
	movq	%rbx, %r11
	andq	$3, %r11		/* n % 4        */
	testq	%rax, %rax
	je	.Lz_tail
.Lz_b4:
	vmovupd	%ymm0, (%rcx)
	addq	$32, %rcx
	decq	%rax
	jne	.Lz_b4
.Lz_tail:
	testq	%r11, %r11
	je	.Lp2_start
.Lz_s:
	vmovsd	%xmm0, (%rcx)
	addq	$8, %rcx
	decq	%r11
	jne	.Lz_s

	/* =================================================================
	 * PASS 2 :  y[j] += tmp[i] * A[i][j]        (rows outer, cols inner)
	 * =================================================================
	 *   %rax = A cursor, %rcx = y cursor, %rdx = tmp cursor,
	 *   %rsi = row counter, %r10 = n/8, %r11 = n%8,
	 *   ymm0 = broadcast tmp[i]
	 */
.Lp2_start:
	movq	%r12, %rax		/* A cursor   */
	movq	%r15, %rdx		/* tmp cursor */
	movq	%rdi, %rsi		/* rows left  */
	testq	%rsi, %rsi
	je	.Ldone

.Lp2_row:
	vbroadcastsd (%rdx), %ymm0	/* all 4 lanes = tmp[i] */
	addq	$8, %rdx		/* advance tmp cursor   */
	movq	%r14, %rcx		/* y cursor = y         */
	movq	%rbx, %r10
	shrq	$3, %r10
	movq	%rbx, %r11
	andq	$7, %r11
	testq	%r10, %r10
	je	.Lp2_r4

	/* 8 elements per iteration, two independent vectors */
.Lp2_b8:
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rcx), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx)
	vmovupd	32(%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	32(%rcx), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%rcx)
	addq	$64, %rax
	addq	$64, %rcx
	decq	%r10
	jne	.Lp2_b8

	/* 4 elements (32 bytes) */
.Lp2_r4:
	testb	$4, %r11b
	je	.Lp2_r2
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rcx), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx)
	addq	$32, %rax
	addq	$32, %rcx

	/* 2 elements (16 bytes); xmm0 carries two copies of tmp[i] */
.Lp2_r2:
	testb	$2, %r11b
	je	.Lp2_r1
	vmovupd	(%rax), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm1
	vmovupd	(%rcx), %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vmovupd	%xmm1, (%rcx)
	addq	$16, %rax
	addq	$16, %rcx

	/* 1 element (8 bytes) */
.Lp2_r1:
	testb	$1, %r11b
	je	.Lp2_next
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rcx), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx)
	addq	$8, %rax
	addq	$8, %rcx

.Lp2_next:
	decq	%rsi
	jne	.Lp2_row

	/* ---------------- epilogue ---------------- */
.Ldone:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
