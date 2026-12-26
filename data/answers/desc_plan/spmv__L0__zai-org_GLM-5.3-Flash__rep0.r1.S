/* spmv -- CSR sparse matrix-vector product (y = A * x), AVX2, AT&T syntax.
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y)
 *
 * System V AMD64: rdi=nrows, rsi=ncols(unused), rdx=rowptr, rcx=col,
 *                 r8=val, r9=x, stack[8]=y
 *
 * Rows are processed one at a time.  The inner loop over the row's
 * nonzeros is vectorized 4 doubles per iteration using vgatherdpd on the
 * x elements (indices taken from the low 32 bits of the `long` column
 * indices, which is exact for any index that can address x).  A scalar
 * tail handles the last 0-3 nonzeros of each row.  The col/val cursors
 * and the global element counter k advance monotonically across rows
 * and are initialized from rowptr[0], so no per-row pointer reset is
 * needed.
 *
 * IMPORTANT AVX2 GATHER DETAIL: unlike AVX-512, the AVX2 vgather*
 * instructions ZERO the mask register after execution.  The all-ones
 * mask must therefore be rebuilt before every gather; building it once
 * outside the loop would leave ymm2 untouched (garbage) from the second
 * vector iteration on.
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	push	%rbx
	mov	%rdx, %r10			/* r10 = rowptr base            */
	mov	16(%rsp), %rbx			/* rbx = y (7th arg, now +16)   */
	xor	%rsi, %rsi			/* rsi = row index i = 0        */
	mov	(%r10), %rax			/* rax = k = rowptr[0]          */
	lea	(%rcx,%rax,8), %rcx		/* rcx = &col[k]                */
	lea	(%r8,%rax,8), %r8		/* r8  = &val[k]                */

.Lrow_loop:
	test	%rdi, %rdi
	jz	.Ldone

	/* r11 = rowptr[i+1] (rax == rowptr[i] already, from previous row) */
	mov	8(%r10,%rsi,8), %r11
	vxorpd	%xmm0, %xmm0, %xmm0		/* vector accumulator  = 0      */
	vxorpd	%xmm5, %xmm5, %xmm5		/* scalar tail accumulator = 0  */

	/* ---- vector loop: 4 nonzeros per iteration ---- */
.Lvec:
	mov	%r11, %rdx
	sub	%rax, %rdx			/* remaining = row_end - k      */
	cmp	$4, %rdx
	jb	.Ltail

	/* pack the four 32-bit column indices  col[k..k+3]  into xmm3:
	 *   xmm3 = [col_k  | col_k1]  (qwords)      after movdqu
	 *   vpshufd $0x88: dwords [0,2,0,2] -> low dwords into qword0
	 *   unpcklqdq with second pair -> [k, k1, k2, k3] as dword lanes
	 * (upper dwords of well-formed indices are zero, so the low dword
	 *  of each long already holds the index; vgatherdpd sign-extends it,
	 *  which is correct for indices < 2^31.) */
	vmovdqu	(%rcx), %xmm3
	vmovdqu	16(%rcx), %xmm4
	vpshufd	$0x88, %xmm3, %xmm3
	vpshufd	$0x88, %xmm4, %xmm4
	vpunpcklqdq %xmm4, %xmm3, %xmm3

	/* rebuild the all-ones gather mask (vgatherdpd zeroes it after use) */
	vpcmpeqq %ymm1, %ymm1, %ymm1

	/* gather x[i0..i3] = x[col[k..k+3]] */
	vgatherdpd %ymm2, (%r9,%xmm3,8), %ymm1

	/* acc += val[k..k+3] * x[...] */
	vmovupd	(%r8), %ymm6
	vmulpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	add	$32, %rcx
	add	$32, %r8
	add	$4, %rax
	jmp	.Lvec

	/* ---- scalar tail: 0..3 remaining nonzeros ---- */
.Ltail:
	cmp	%r11, %rax
	je	.Lstore
	mov	(%rcx), %rdx			/* col[k]                       */
	vmovsd	(%r8), %xmm7			/* val[k]                       */
	vmulsd	(%r9,%rdx,8), %xmm7, %xmm7	/* val[k] * x[col[k]]           */
	vaddsd	%xmm7, %xmm5, %xmm5
	add	$8, %rcx
	add	$8, %r8
	inc	%rax
	jmp	.Ltail

	/* ---- store y[i] = horizontal sum of acc + tail sum ---- */
.Lstore:
	vextractf128 $1, %ymm0, %xmm6		/* xmm6 = [p2, p3]              */
	vaddpd	%xmm0, %xmm6, %xmm6		/* xmm6 = [p0+p2, p1+p3]        */
	vhaddpd	%xmm6, %xmm6, %xmm6		/* xmm6 low = full vector sum   */
	vaddsd	%xmm6, %xmm5, %xmm5		/* add scalar-tail sum          */
	vmovsd	%xmm5, (%rbx,%rsi,8)		/* y[i] = row sum               */

	inc	%rsi
	dec	%rdi
	jmp	.Lrow_loop

.Ldone:
	pop	%rbx
	ret
	.size	spmv, .-spmv
