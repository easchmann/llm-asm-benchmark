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
	 *   rdi = m           (row counter, counts down)
	 *   rsi = n           (original column count)
	 *   rdx = A           (advances by 8*n bytes per row)
	 *   rcx = x           (constant)
	 *   r8  = y           (constant)
	 *   r9  = tmp         (advances by 8 bytes per row)
	 *   r10 = j           (inner loop index, element count)
	 *   r11 = n4          (n & -4, end of vector part)
	 *   rax = row_stride  (8*n bytes)
	 *   ymm0 = dot accumulator (4 partial sums)
	 *   ymm1, ymm2, ymm5 = temporaries for loads
	 *   ymm3 = broadcast tmp[i]
	 *   ymm4 = temporary for y load/store
	 * ------------------------------------------------------------ */

	/* n4 = n & -4 */
	mov	r11, rsi
	and	r11, -4

	/* row_stride = 8 * n */
	mov	rax, rsi
	shl	rax, 3			/* rax = 8*n */

	/* --------------------------------------------------------
	 * 1. Clear y[0..n-1] to 0.0
	 * -------------------------------------------------------- */
	vxorpd	ymm0, ymm0, ymm0		/* ymm0 = 0 */
	xor	r10, r10			/* j = 0 */

clear_y_vec:
	cmp	r10, r11
	jge	clear_y_scalar
	vmovupd	[r8 + r10*8], ymm0
	add	r10, 4
	jmp	clear_y_vec

clear_y_scalar:
	cmp	r10, rsi
	jge	clear_y_done
	vxorpd	xmm1, xmm1, xmm1
	vmovsd	[r8 + r10*8], xmm1
	inc	r10
	jmp	clear_y_scalar

clear_y_done:
	/* --------------------------------------------------------
	 * 2. Main loop over rows i = 0 .. m-1
	 * -------------------------------------------------------- */
	test	rdi, rdi
	jz	done			/* m == 0 (but spec says m>=1) */

row_loop:
	/* ---- 2a. Dot product: tmp[i] = sum_j A[i][j] * x[j] ---- */
	vxorpd	ymm0, ymm0, ymm0		/* clear 4 partial sums */
	xor	r10, r10			/* j = 0 */

dot_vec:
	cmp	r10, r11
	jge	dot_scalar
	vmovupd	ymm1, [rdx + r10*8]	/* load 4 elements of A row */
	vmovupd	ymm2, [rcx + r10*8]	/* load 4 elements of x */
	vmulpd	ymm1, ymm1, ymm2		/* multiply */
	vaddpd	ymm0, ymm0, ymm1		/* accumulate */
	add	r10, 4
	jmp	dot_vec

dot_scalar:
	/* Reduce 4 partial sums in ymm0 to a scalar in xmm0 */
	vextractf128 xmm1, ymm0, 1	/* upper 128 bits */
	vaddpd	xmm0, xmm0, xmm1		/* add upper to lower */
	vhaddpd	xmm0, xmm0, xmm0		/* horizontal add: xmm0[0] += xmm0[1] */

	/* Scalar remainder for j = n4 .. n-1 */
dot_scalar_loop:
	cmp	r10, rsi
	jge	dot_store
	vmovsd	xmm1, [rdx + r10*8]	/* A[i][j] */
	vmulsd	xmm1, xmm1, [rcx + r10*8]	/* * x[j] */
	vaddsd	xmm0, xmm0, xmm1		/* accumulate */
	inc	r10
	jmp	dot_scalar_loop

dot_store:
	vmovsd	[r9], xmm0		/* tmp[i] = dot product */

	/* ---- 2b. Update y: y[j] += A[i][j] * tmp[i] ---- */
	/* Broadcast tmp[i] to all 4 lanes of ymm3 */
	vbroadcastsd ymm3, [r9]

	/* Vector part */
	xor	r10, r10			/* j = 0 */
update_y_vec:
	cmp	r10, r11
	jge	update_y_scalar
	vmovupd	ymm4, [r8 + r10*8]	/* load y[j..j+3] */
	vmovupd	ymm5, [rdx + r10*8]	/* load A[i][j..j+3] */
	vmulpd	ymm5, ymm5, ymm3		/* A * tmp[i] */
	vaddpd	ymm4, ymm4, ymm5		/* y += ... */
	vmovupd	[r8 + r10*8], ymm4	/* store back */
	add	r10, 4
	jmp	update_y_vec

	/* Scalar part */
update_y_scalar:
	cmp	r10, rsi
	jge	update_y_done
	vmovsd	xmm4, [r8 + r10*8]	/* y[j] */
	vmovsd	xmm5, [rdx + r10*8]	/* A[i][j] */
	vmulsd	xmm5, xmm5, xmm3		/* * tmp[i] (xmm3 = low 64 of ymm3) */
	vaddsd	xmm4, xmm4, xmm5
	vmovsd	[r8 + r10*8], xmm4
	inc	r10
	jmp	update_y_scalar

update_y_done:
	/* ---- Advance to next row ---- */
	add	rdx, rax			/* A += 8*n */
	add	r9, 8				/* tmp += 8 */
	dec	rdi
	jnz	row_loop

done:
	vzeroupper
	ret

	.size	atax, .-atax
