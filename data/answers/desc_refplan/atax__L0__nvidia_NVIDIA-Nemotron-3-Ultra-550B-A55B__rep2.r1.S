/*
 * atax: y = A^T * (A * x)
 * A is m x n row-major, x and y are length n, tmp is length m scratch.
 * System V AMD64 ABI: args in rdi, rsi, rdx, rcx, r8, r9.
 */
	.file	"atax.S"
	.text
	.globl	atax
	.type	atax, @function
atax:
	/* ------------------------------------------------------------
	 * Register map (caller-saved only, no stack frame)
	 *   %rdi = m           (row counter, counts down)
	 *   %rsi = n           (original column count)
	 *   %rdx = A           (advances by 8*n bytes per row)
	 *   %rcx = x           (constant)
	 *   %r8  = y           (constant)
	 *   %r9  = tmp         (advances by 8 bytes per row)
	 *   %r10 = j           (inner loop index, element count)
	 *   %r11 = n4          (n & -4, end of vector part)
	 *   %rax = row_stride  (8*n bytes)
	 *   %ymm0 = dot accumulator (4 partial sums)
	 *   %ymm1, %ymm2, %ymm5 = temporaries for loads
	 *   %ymm3 = broadcast tmp[i]
	 *   %ymm4 = temporary for y load/store
	 * ------------------------------------------------------------ */

	/* n4 = n & -4 */
	movq	%rsi, %r11
	andq	$-4, %r11

	/* row_stride = 8 * n */
	movq	%rsi, %rax
	shlq	$3, %rax			/* rax = 8*n */

	/* --------------------------------------------------------
	 * 1. Clear y[0..n-1] to 0.0
	 * -------------------------------------------------------- */
	vxorpd	%ymm0, %ymm0, %ymm0		/* ymm0 = 0 */
	xorq	%r10, %r10			/* j = 0 */

clear_y_vec:
	cmpq	%r11, %r10
	jge	clear_y_scalar
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	clear_y_vec

clear_y_scalar:
	cmpq	%rsi, %r10
	jge	clear_y_done
	vxorpd	%xmm1, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r10,8)
	incq	%r10
	jmp	clear_y_scalar

clear_y_done:
	/* --------------------------------------------------------
	 * 2. Main loop over rows i = 0 .. m-1
	 * -------------------------------------------------------- */
	testq	%rdi, %rdi
	jz	done			/* m == 0 (but spec says m>=1) */

row_loop:
	/* ---- 2a. Dot product: tmp[i] = sum_j A[i][j] * x[j] ---- */
	vxorpd	%ymm0, %ymm0, %ymm0		/* clear 4 partial sums */
	xorq	%r10, %r10			/* j = 0 */

dot_vec:
	cmpq	%r11, %r10
	jge	dot_scalar
	vmovupd	(%rdx,%r10,8), %ymm1	/* load 4 elements of A row */
	vmovupd	(%rcx,%r10,8), %ymm2	/* load 4 elements of x */
	vmulpd	%ymm1, %ymm2, %ymm1	/* multiply */
	vaddpd	%ymm0, %ymm1, %ymm0	/* accumulate */
	addq	$4, %r10
	jmp	dot_vec

dot_scalar:
	/* Reduce 4 partial sums in ymm0 to a scalar in xmm0 */
	vextractf128 $1, %ymm0, %xmm1	/* upper 128 bits */
	vaddpd	%xmm0, %xmm1, %xmm0	/* add upper to lower */
	vhaddpd	%xmm0, %xmm0, %xmm0	/* horizontal add: xmm0[0] += xmm0[1] */

	/* Scalar remainder for j = n4 .. n-1 */
dot_scalar_loop:
	cmpq	%rsi, %r10
	jge	dot_store
	vmovsd	(%rdx,%r10,8), %xmm1	/* A[i][j] */
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1	/* * x[j] */
	vaddsd	%xmm0, %xmm1, %xmm0	/* accumulate */
	incq	%r10
	jmp	dot_scalar_loop

dot_store:
	vmovsd	%xmm0, (%r9)		/* tmp[i] = dot product */

	/* ---- 2b. Update y: y[j] += A[i][j] * tmp[i] ---- */
	/* Broadcast tmp[i] to all 4 lanes of ymm3 */
	vbroadcastsd (%r9), %ymm3

	/* Vector part */
	xorq	%r10, %r10			/* j = 0 */
update_y_vec:
	cmpq	%r11, %r10
	jge	update_y_scalar
	vmovupd	(%r8,%r10,8), %ymm4	/* load y[j..j+3] */
	vmovupd	(%rdx,%r10,8), %ymm5	/* load A[i][j..j+3] */
	vmulpd	%ymm5, %ymm3, %ymm5	/* A * tmp[i] */
	vaddpd	%ymm4, %ymm5, %ymm4	/* y += ... */
	vmovupd	%ymm4, (%r8,%r10,8)	/* store back */
	addq	$4, %r10
	jmp	update_y_vec

	/* Scalar part */
update_y_scalar:
	cmpq	%rsi, %r10
	jge	update_y_done
	vmovsd	(%r8,%r10,8), %xmm4	/* y[j] */
	vmovsd	(%rdx,%r10,8), %xmm5	/* A[i][j] */
	vmulsd	%xmm5, %xmm3, %xmm5	/* * tmp[i] (xmm3 = low 64 of ymm3) */
	vaddsd	%xmm4, %xmm5, %xmm4
	vmovsd	%xmm4, (%r8,%r10,8)
	incq	%r10
	jmp	update_y_scalar

update_y_done:
	/* ---- Advance to next row ---- */
	addq	%rax, %rdx			/* A += 8*n */
	addq	$8, %r9				/* tmp += 8 */
	decq	%rdi
	jnz	row_loop

done:
	vzeroupper
	ret

	.size	atax, .-atax
