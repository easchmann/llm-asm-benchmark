/*
 * spmv: y = A*x for CSR sparse matrix
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 args:
 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8  = val,  r9  = x,     y (7th arg) at 8(%rsp) on entry.
 *
 * Register use:
 *   rdi = nrows (invariant)        rdx = rowptr base (invariant)
 *   rcx = col base (invariant)     r8  = val base (invariant)
 *   r9  = x base  (invariant)      r10 = y base
 *   r11 = i (row index)            rax = k (nonzero index)
 *   rsi = per-row end (end-4 for vector loop, end for scalar loop)
 *   rbx = scratch: col[k] in the scalar remainder loop
 *   ymm0  = 4-lane accumulator, reduced to xmm0 per row
 *   ymm1  = val[k..k+3]
 *   ymm2  = col[k..k+3] = gather indices
 *   ymm3  = gather mask (all ones, rematerialized each vector iteration)
 *   ymm4  = gathered x[col[k..k+3]], then product
 *   xmm1/xmm2 = reduction / scalar temporaries
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	mov	8(%rsp), %r10		/* r10 = y (before push shifts the slot) */
	push	%rbx			/* only callee-saved reg we use */
	xor	%r11d, %r11d		/* i = 0 */

.Lrow:
	cmp	%rdi, %r11		/* while i < nrows */
	jge	.Ldone
	mov	(%rdx,%r11,8), %rax	/* rax = k = rowptr[i]        */
	mov	8(%rdx,%r11,8), %rsi	/* rsi = end = rowptr[i+1]    */
	lea	-4(%rsi), %rsi		/* rsi = end-4 (vector limit) */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator = 0.0 per row  */

	/* Vector loop: 4 nonzeros per iteration, while k <= end-4.
	   Never reads col/val past end; skipped entirely for short rows. */
.Lvec:
	cmp	%rsi, %rax
	jg	.Lvecdone
	vpcmpeqd %ymm3, %ymm3, %ymm3	/* mask = all ones (gather zeroes it) */
	vmovdqu	(%rcx,%rax,8), %ymm2	/* col[k..k+3] (4 longs)   */
	vmovupd	(%r8,%rax,8), %ymm1	/* val[k..k+3] (4 doubles) */
	vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4	/* x[col[k]] per lane */
	vmulpd	%ymm1, %ymm4, %ymm4	/* val * x[col]            */
	vaddpd	%ymm4, %ymm0, %ymm0	/* accumulate lanes        */
	add	$4, %rax
	jmp	.Lvec

.Lvecdone:
	add	$4, %rsi		/* restore true end */
	/* Horizontal sum of ymm0 into xmm0 (zero accumulator -> +0.0,
	   so empty rows are handled correctly). */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* (a0+a2, a1+a3) */
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* full sum of vector part */

	/* Scalar remainder loop: 0..3 trailing nonzeros (also handles
	   rows shorter than 4 entirely), while k < end. */
.Lsca:
	cmp	%rsi, %rax
	jge	.Lrowend
	vmovsd	(%r8,%rax,8), %xmm2	/* xmm2 = val[k]      */
	mov	(%rcx,%rax,8), %rbx	/* rbx  = col[k]      */
	vmulsd	(%r9,%rbx,8), %xmm2, %xmm2	/* val[k]*x[col[k]] */
	vaddsd	%xmm2, %xmm0, %xmm0
	inc	%rax
	jmp	.Lsca

.Lrowend:
	vmovsd	%xmm0, (%r10,%r11,8)	/* y[i] = sum */
	inc	%r11
	jmp	.Lrow

.Ldone:
	vzeroupper
	pop	%rbx
	ret
	.size	spmv, .-spmv
