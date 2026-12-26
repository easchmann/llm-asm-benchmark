/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * L is row-major n x n and only the lower triangle (j <= i) exists; the
 * entries above the diagonal are never read.  x and y hold n doubles, y is
 * output only and the three arrays never overlap.  n >= 1.
 *
 * Implementation
 * --------------
 * Row i of L is contiguous, so the natural formulation is row-wise:
 * y[i] is the dot product of L's row i with x[0..i].  The row is walked
 * left to right, j = 0 .. i, exactly as in the reference loop.
 *
 * Inner loop layout (row length len = i+1):
 *   - 4-wide part: vcnt = len >> 2 iterations over packed doubles.
 *     Two unaligned 256-bit loads and one vmulpd produce the products
 *     p0..p3 of L[i][4k..4k+3] * x[4k..4k+3].
 *     Those four products are added into the accumulator one at a time,
 *     in index order, instead of being horizontally reduced.  This is the
 *     exact-order variant described in the plan (section K): it documents
 *     the result as bit-identical to the C expression
 *         y[i] += L[i*n+j] * x[j]
 *     including its left-to-right accumulation order, while still using
 *     AVX2 packed multiply and packed loads to keep the loop compact.
 *   - scalar tail: tcnt = len & 3 iterations of mulsd/addsd.
 * Together the two parts cover exactly j = 0 .. i, so no entry of the
 * strict upper triangle is ever touched.
 *
 * Register map (System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y)
 *   rdi  n, then inner counters (vcnt / tcnt)
 *   rsi  base of the current row of L           (= L + i*8n)
 *   rdx  x                                      (constant)
 *   rcx  current output element &y[i]
 *   r8   row length i+1
 *   r9   8*n  (row stride of L in bytes)
 *   r10  moving pointer into the current row of L
 *   rax  moving pointer into x
 *   r11  y + 8*n  (exclusive end of y)          (constant)
 *   xmm7 accumulator for y[i]
 *
 * Leaf function: no stack usage, no callee-saved registers touched, no calls.
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	leaq	(,%rdi,8), %r9		/* r9  = 8*n : row stride of L in bytes */
	leaq	(%rcx,%r9), %r11	/* r11 = y + 8*n : one past y[n-1] */
	movl	$1, %r8d		/* r8  = row length i+1 = 1 */

.Lrow:
	cmpq	%r11, %rcx		/* rcx == y + 8n  =>  all rows done */
	je	.Ldone

	movq	%rsi, %r10		/* r10 = &L[i][0] */
	movq	%rdx, %rax		/* rax = x */
	vxorpd	%xmm7, %xmm7, %xmm7	/* acc = 0.0  (same as y[i] = 0.0) */

	movq	%r8, %rdi
	shrq	$2, %rdi		/* rdi = vcnt = (i+1) >> 2 */
	je	.Ltail			/* rows with len < 4: vector part empty */

/*
 * Vector part: 4 columns per iteration, j = 4k .. 4k+3, in increasing k
 * and in increasing column order inside a chunk.  Only columns j <= i are
 * read, because 4*vcnt <= i+1.  Loads are unaligned (no alignment is
 * guaranteed for L, x or the rows of L).
 */
.Lvec:
	vmovupd	(%r10), %ymm1		/* a0 a1 a2 a3 = L[i][4k..4k+3] */
	vmovupd	(%rax), %ymm2		/* b0 b1 b2 b3 =  x[4k..4k+3]  */
	vmulpd	%ymm2, %ymm1, %ymm3	/* p0 p1 p2 p3                  */
	vextractf128 $1, %ymm3, %xmm4	/* xmm4 = p2 p3                 */
	vaddsd	%xmm3, %xmm7, %xmm7	/* acc += p0                    */
	vpermilpd $1, %xmm3, %xmm5	/* xmm5 = p1                    */
	vaddsd	%xmm5, %xmm7, %xmm7	/* acc += p1                    */
	vaddsd	%xmm4, %xmm7, %xmm7	/* acc += p2                    */
	vpermilpd $1, %xmm4, %xmm5	/* xmm5 = p3                    */
	vaddsd	%xmm5, %xmm7, %xmm7	/* acc += p3                    */
	addq	$32, %r10
	addq	$32, %rax
	decq	%rdi
	jnz	.Lvec

/*
 * Scalar tail: the remaining len & 3 columns, again in index order.
 */
.Ltail:
	movq	%r8, %rdi
	andq	$3, %rdi		/* rdi = (i+1) & 3 */
	je	.Lstore

.Lsca:
	vmovsd	(%r10), %xmm0		/* L[i][j] */
	vmovsd	(%rax), %xmm1		/*   x[j]  */
	vmulsd	%xmm1, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm7, %xmm7
	addq	$8, %r10
	addq	$8, %rax
	decq	%rdi
	jnz	.Lsca

.Lstore:
	vmovsd	%xmm7, (%rcx)		/* y[i] = acc */
	addq	%r9, %rsi		/* next row of L: L + (i+1)*8n */
	addq	$8, %rcx		/* next element of y */
	incq	%r8			/* next row length: i+2 */
	jmp	.Lrow

.Ldone:
	vzeroupper			/* avoid SSE<->AVX transition penalties */
	ret
	.size	trmv, .-trmv

	.section .note.GNU-stack,"",@progbits
