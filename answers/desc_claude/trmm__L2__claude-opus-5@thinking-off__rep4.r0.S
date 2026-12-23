/* trmm.S --- B = alpha * A^T * B
 *
 *   void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A : m x m, row major, unit lower triangular.  Only the strictly lower
 *     entries A(k,i) (k > i) are read; the diagonal is taken to be 1.0
 *     and every other entry is ignored.
 * B : m x n, row major, input and output.
 *
 * Because (A^T B)(i,j) = sum_k A(k,i) * B(k,j) and A(k,i) is used only
 * for k > i (plus the implicit 1 on the diagonal),
 *
 *      result(i,j) = alpha * ( B(i,j) + sum_{k=i+1}^{m-1} A(k,i)*B(k,j) )
 *
 * Row i of the result depends only on rows i..m-1 of the *original* B,
 * so sweeping i upward updates B in place: when row i is written, rows
 * i+1..m-1 still hold their original values.  The work per row is a
 * sequence of AXPY operations on whole rows of B followed by a scaling
 * of the row by alpha.  Rows of B are contiguous, so the innermost loop
 * is a clean unit-stride vector loop.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).  The
 * accumulation runs k = i+1, i+2, ... with separate multiplies and adds
 * and the alpha scaling is a separate pass, matching the rounding of a
 * straightforward scalar reference implementation.
 *
 * Register map inside the body:
 *   %r8  = m                 %r9  = n
 *   %rdx = A                 %rbx = &B[i][0]
 *   %r13 = n*8 (row bytes)   %r15 = m*8 (A row stride, bytes)
 *   %r10 = i                 %rdi = number of k values left
 *   %r14 = &A[k][i]          %r12 = &B[k][0]      %rcx = &B[k+1][0]
 *   %ymm15 = alpha broadcast
 *   %ymm13/%ymm14 = broadcast A(k,i) / A(k+1,i)
 *   scratch: %rax (byte index), %rsi (loop bound), %ymm0-%ymm7
 */

	.text

/* ------------------------------------------------------------------
 * KERN2:  row(%rbx) += c0(%ymm13)*row(%r12) + c1(%ymm14)*row(%rcx)
 *         length = %r13 bytes
 * Handling two source rows at a time halves the load/store traffic on
 * the destination row.
 * ------------------------------------------------------------------ */
	.macro	KERN2 sfx
	xor	%rax, %rax
	mov	%r13, %rsi
	sub	$128, %rsi		/* bound for the 16-double loop */
	js	.L\sfx\()_t4
.L\sfx\()_m16:
	vmovupd	(%rbx,%rax), %ymm0
	vmovupd	32(%rbx,%rax), %ymm1
	vmovupd	64(%rbx,%rax), %ymm2
	vmovupd	96(%rbx,%rax), %ymm3
	vmulpd	(%r12,%rax), %ymm13, %ymm4
	vmulpd	32(%r12,%rax), %ymm13, %ymm5
	vmulpd	64(%r12,%rax), %ymm13, %ymm6
	vmulpd	96(%r12,%rax), %ymm13, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	vmulpd	(%rcx,%rax), %ymm14, %ymm4
	vmulpd	32(%rcx,%rax), %ymm14, %ymm5
	vmulpd	64(%rcx,%rax), %ymm14, %ymm6
	vmulpd	96(%rcx,%rax), %ymm14, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	vmovupd	%ymm0, (%rbx,%rax)
	vmovupd	%ymm1, 32(%rbx,%rax)
	vmovupd	%ymm2, 64(%rbx,%rax)
	vmovupd	%ymm3, 96(%rbx,%rax)
	add	$128, %rax
	cmp	%rsi, %rax
	jle	.L\sfx\()_m16
.L\sfx\()_t4:
	mov	%r13, %rsi
	sub	$32, %rsi
	cmp	%rsi, %rax
	jg	.L\sfx\()_t1
.L\sfx\()_m4:
	vmovupd	(%rbx,%rax), %ymm0
	vmulpd	(%r12,%rax), %ymm13, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	(%rcx,%rax), %ymm14, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%rax)
	add	$32, %rax
	cmp	%rsi, %rax
	jle	.L\sfx\()_m4
.L\sfx\()_t1:
	cmp	%r13, %rax
	jge	.L\sfx\()_end
.L\sfx\()_m1:
	vmovsd	(%rbx,%rax), %xmm0
	vmulsd	(%r12,%rax), %xmm13, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmulsd	(%rcx,%rax), %xmm14, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rax)
	add	$8, %rax
	cmp	%r13, %rax
	jl	.L\sfx\()_m1
.L\sfx\()_end:
	.endm

/* ------------------------------------------------------------------
 * KERN1:  row(%rbx) += c0(%ymm13)*row(%r12),  length = %r13 bytes
 * ------------------------------------------------------------------ */
	.macro	KERN1 sfx
	xor	%rax, %rax
	mov	%r13, %rsi
	sub	$128, %rsi
	js	.L\sfx\()_t4
.L\sfx\()_m16:
	vmovupd	(%rbx,%rax), %ymm0
	vmovupd	32(%rbx,%rax), %ymm1
	vmovupd	64(%rbx,%rax), %ymm2
	vmovupd	96(%rbx,%rax), %ymm3
	vmulpd	(%r12,%rax), %ymm13, %ymm4
	vmulpd	32(%r12,%rax), %ymm13, %ymm5
	vmulpd	64(%r12,%rax), %ymm13, %ymm6
	vmulpd	96(%r12,%rax), %ymm13, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	vmovupd	%ymm0, (%rbx,%rax)
	vmovupd	%ymm1, 32(%rbx,%rax)
	vmovupd	%ymm2, 64(%rbx,%rax)
	vmovupd	%ymm3, 96(%rbx,%rax)
	add	$128, %rax
	cmp	%rsi, %rax
	jle	.L\sfx\()_m16
.L\sfx\()_t4:
	mov	%r13, %rsi
	sub	$32, %rsi
	cmp	%rsi, %rax
	jg	.L\sfx\()_t1
.L\sfx\()_m4:
	vmovupd	(%rbx,%rax), %ymm0
	vmulpd	(%r12,%rax), %ymm13, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%rax)
	add	$32, %rax
	cmp	%rsi, %rax
	jle	.L\sfx\()_m4
.L\sfx\()_t1:
	cmp	%r13, %rax
	jge	.L\sfx\()_end
.L\sfx\()_m1:
	vmovsd	(%rbx,%rax), %xmm0
	vmulsd	(%r12,%rax), %xmm13, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rax)
	add	$8, %rax
	cmp	%r13, %rax
	jl	.L\sfx\()_m1
.L\sfx\()_end:
	.endm

/* ------------------------------------------------------------------
 * SCALE:  row(%rbx) *= alpha(%ymm15),  length = %r13 bytes
 * ------------------------------------------------------------------ */
	.macro	SCALE sfx
	xor	%rax, %rax
	mov	%r13, %rsi
	sub	$128, %rsi
	js	.L\sfx\()_t4
.L\sfx\()_m16:
	vmulpd	(%rbx,%rax), %ymm15, %ymm0
	vmulpd	32(%rbx,%rax), %ymm15, %ymm1
	vmulpd	64(%rbx,%rax), %ymm15, %ymm2
	vmulpd	96(%rbx,%rax), %ymm15, %ymm3
	vmovupd	%ymm0, (%rbx,%rax)
	vmovupd	%ymm1, 32(%rbx,%rax)
	vmovupd	%ymm2, 64(%rbx,%rax)
	vmovupd	%ymm3, 96(%rbx,%rax)
	add	$128, %rax
	cmp	%rsi, %rax
	jle	.L\sfx\()_m16
.L\sfx\()_t4:
	mov	%r13, %rsi
	sub	$32, %rsi
	cmp	%rsi, %rax
	jg	.L\sfx\()_t1
.L\sfx\()_m4:
	vmulpd	(%rbx,%rax), %ymm15, %ymm0
	vmovupd	%ymm0, (%rbx,%rax)
	add	$32, %rax
	cmp	%rsi, %rax
	jle	.L\sfx\()_m4
.L\sfx\()_t1:
	cmp	%r13, %rax
	jge	.L\sfx\()_end
.L\sfx\()_m1:
	vmulsd	(%rbx,%rax), %xmm15, %xmm0
	vmovsd	%xmm0, (%rbx,%rax)
	add	$8, %rax
	cmp	%r13, %rax
	jl	.L\sfx\()_m1
.L\sfx\()_end:
	.endm

/* ================================================================== */

	.globl	trmm
	.type	trmm, @function
trmm:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r8		/* m */
	mov	%rsi, %r9		/* n */
	vbroadcastsd %xmm0, %ymm15	/* alpha, broadcast */

	mov	%r9, %r13
	shl	$3, %r13		/* n*8 : bytes per B row */
	mov	%r8, %r15
	shl	$3, %r15		/* m*8 : bytes per A row */

	mov	%rcx, %rbx		/* &B[0][0] */
	xor	%r10, %r10		/* i = 0 */

/* ---------------- loop over rows i of B ---------------- */
.Louter:
	mov	%r8, %rdi
	sub	%r10, %rdi
	dec	%rdi			/* cnt = m-1-i  (number of k's) */
	jle	.Lscale			/* last row: only the alpha scaling */

	/* %r14 = &A[(i+1)*m + i] */
	lea	1(%r10), %rax
	imul	%r8, %rax
	add	%r10, %rax
	shl	$3, %rax
	lea	(%rdx,%rax), %r14
	lea	(%rbx,%r13), %r12	/* &B[i+1][0] */

	cmp	$2, %rdi
	jl	.Lk1

/* two k values per iteration */
.Lk2:
	lea	(%r12,%r13), %rcx	/* &B[k+1][0] */
	vbroadcastsd (%r14), %ymm13	/* A(k,i)   */
	vbroadcastsd (%r14,%r15), %ymm14 /* A(k+1,i) */
	KERN2	a2
	lea	(%r14,%r15,2), %r14
	lea	(%r12,%r13,2), %r12
	sub	$2, %rdi
	cmp	$2, %rdi
	jge	.Lk2
	test	%rdi, %rdi
	jz	.Lscale

/* odd remaining k */
.Lk1:
	vbroadcastsd (%r14), %ymm13
	KERN1	a1

/* scale finished row by alpha */
.Lscale:
	SCALE	s

	add	%r13, %rbx		/* next row of B */
	inc	%r10
	cmp	%r8, %r10
	jl	.Louter

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
