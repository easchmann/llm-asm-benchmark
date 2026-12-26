/*
 * spmv  --  CSR sparse matrix / dense vector product
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x,
 *           double *y);
 *
 * CSR layout: rowptr has nrows+1 entries; the nonzeros of row i are the
 * positions rowptr[i] .. rowptr[i+1]-1 of col[] and val[].  The computed
 * value is
 *
 *     y[i] = sum_{k = rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * SysV AMD64 ABI: arguments 1..6 (%rdi nrows, %rsi ncols, %rdx rowptr,
 * %rcx col, %r8 val, %r9 x); the seventh one, y, arrives on the stack.
 * Leaf function: no calls, no external references, PIC safe.
 *
 * Register map after the prologue:
 *   %rdi  nrows                 (outer loop bound, unchanged)
 *   %rsi  i   - current row index (ncols is no longer needed)
 *   %rdx  rowptr, %rcx col, %r8 val, %r9 x   (bases, unchanged)
 *   %rbx  y                     (saved callee-saved register)
 *   %rax  k   - current position in col[]/val[] (index, 8-byte scaled)
 *   %r10  number of entries still left in the current row
 *   %r11  scratch: col[k]
 *   %xmm6 running row sum
 *
 * Deviations from the scratch plan (deliberate):
 *   - The AVX2 vgatherqpd step has been dropped.  The additions must be
 *     performed strictly left to right (a serial dependence chain of one
 *     add per nonzero) in order to reproduce the C loop bit for bit, so
 *     a gather cannot raise the throughput; a 4-way unrolled scalar loop
 *     keeps every load/multiply off the critical path and is the simplest
 *     and fastest form under that serial dependence.
 *   - All memory accesses use unaligned moves and 64-bit indices, so the
 *     column indices produced by `col` are used exactly as C would use
 *     them (col[] holds `long`), including columns beyond 2^31.
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	pushq	%rbx			/* save the only callee-saved register used */
	movq	16(%rsp), %rbx		/* y: 7'th argument (stack), after the push */

	testq	%rdi, %rdi
	jle	.Ldone			/* nrows >= 1 by the spec, but be safe */
	xorl	%esi, %esi		/* i = 0 */

	.p2align 4
.Lrow:
	movq	(%rdx,%rsi,8), %rax	/* k = rowptr[i]            */
	movq	8(%rdx,%rsi,8), %r10	/* r10 = rowptr[i+1] - k    */
	subq	%rax, %r10
	vxorpd	%xmm6, %xmm6, %xmm6	/* sum = +0.0  (empty row -> y[i] = 0.0) */

.Lbulk:					/* four nonzeros per iteration, >= 4 must be left */
	cmpq	$4, %r10
	jb	.Ltail

	movq	(%rcx,%rax,8), %r11	/* col[k]      */
	vmovsd	(%r9,%r11,8), %xmm0	/* x[col[k]]   */
	vmulsd	(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm6, %xmm6

	movq	8(%rcx,%rax,8), %r11	/* col[k+1]    */
	vmovsd	(%r9,%r11,8), %xmm0
	vmulsd	8(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm6, %xmm6

	movq	16(%rcx,%rax,8), %r11	/* col[k+2]    */
	vmovsd	(%r9,%r11,8), %xmm0
	vmulsd	16(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm6, %xmm6

	movq	24(%rcx,%rax,8), %r11	/* col[k+3]    */
	vmovsd	(%r9,%r11,8), %xmm0
	vmulsd	24(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm6, %xmm6	/* adds are in k order, exactly as in C */

	addq	$4, %rax
	subq	$4, %r10
	jmp	.Lbulk

.Ltail:					/* 0 .. 3 remaining entries */
	testq	%r10, %r10
	je	.Lstore
.Ltail_loop:
	movq	(%rcx,%rax,8), %r11	/* col[k]    */
	vmovsd	(%r9,%r11,8), %xmm0	/* x[col[k]] */
	vmulsd	(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm6, %xmm6
	incq	%rax
	decq	%r10
	jne	.Ltail_loop

.Lstore:
	vmovsd	%xmm6, (%rbx,%rsi,8)	/* y[i] = sum */
	incq	%rsi
	cmpq	%rdi, %rsi
	jb	.Lrow			/* exactly nrows iterations */

.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
