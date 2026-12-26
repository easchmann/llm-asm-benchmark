/*
 * trmm.S -- x86-64 GNU assembler (AT&T syntax), System V ABI, Linux.
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A: m x m unit lower triangular, row-major (diagonal is implicitly 1;
 *    only entries A[k][i] with k > i are ever read).  B: m x n, row-major,
 *    overwritten in place with:
 *
 *        for i = 0 .. m-1, for j = 0 .. n-1:
 *            B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j] )
 *
 * Rows are processed in increasing order, exactly as specified.  Row i only
 * reads B rows below row i, which have not been written yet.
 *
 * The column dimension is handled 16 columns at a time (4 accumulators),
 * then 4 columns at a time, then 1 column at a time, so every n works.
 * Only AVX (and integer) instructions are used: no AVX2, FMA or AVX-512.
 */

	.text
	.p2align 5
	.globl	trmm
	.type	trmm, @function

/*
 * Entry state (System V): rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B.
 * Internal register map:
 *   r10 = m                 rbx = A base
 *   r11 = n                 r13 = B row pointer for row i (stride 8n)
 *   rdi = 8*m (A row bytes) r14 = address of A[i+1][i]
 *   rsi = 8*n (B row bytes) rbp = j, current column offset in doubles
 *   r8  = row index i       ymm15 = alpha broadcast to all 4 lanes
 *   r9  = k count = m-1-i
 *   scratch: rax = A column walker, rdx = B row walker, rcx = k counter
 *   accumulators: ymm1..ymm4 (16-wide chunk), ymm1 (4-wide), xmm1 (scalar)
 */
trmm:
	push	%rbx
	push	%rbp
	push	%r13
	push	%r14

	mov	%rdi, %r10			/* r10 = m */
	mov	%rsi, %r11			/* r11 = n */
	mov	%rdx, %rbx			/* rbx = A */
	mov	%rcx, %r13			/* r13 = B row 0 */
	shl	$3, %rdi			/* rdi = 8*m */
	shl	$3, %rsi			/* rsi = 8*n */

	/* ymm15 = alpha in every lane (plain AVX broadcast sequence) */
	vunpcklpd %xmm0, %xmm0, %xmm0
	vperm2f128 $0x00, %ymm0, %ymm0, %ymm15

	xor	%r8d, %r8d			/* i = 0 */
	lea	(%rbx,%rdi), %r14		/* r14 = &A[1][0] = &A[i+1][i] */

.Lrow_loop:
	cmp	%r10, %r8			/* i < m ? */
	jge	.Ldone
	mov	%r10, %r9			/* k count = m - 1 - i */
	sub	%r8, %r9
	dec	%r9
	xor	%ebp, %ebp			/* j = 0 */

.Lcol16:
	mov	%r11, %rax
	sub	%rbp, %rax			/* remaining columns = n - j */
	cmp	$16, %rax
	jl	.Lcol4

	/* ---- 16-column chunk: four independent 4-column accumulators ---- */
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	test	%r9, %r9			/* k count may be 0 (last row) */
	jz	.Lst16
	lea	(%r13,%rsi), %rdx		/* rdx = B row i+1 ... */
	lea	(%rdx,%rbp,8), %rdx		/* ... at column offset j */
	mov	%r9, %rcx			/* k counter */
	mov	%r14, %rax			/* rax = &A[i+1][i] */
.Lk16:
	vbroadcastsd (%rax), %ymm5		/* a = A[k][i] */
	vmulpd	  (%rdx), %ymm5, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	 32(%rdx), %ymm5, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmulpd	 64(%rdx), %ymm5, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	vmulpd	 96(%rdx), %ymm5, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	add	%rdi, %rax			/* next A row: +8*m */
	add	%rsi, %rdx			/* next B row: +8*n */
	dec	%rcx
	jne	.Lk16
.Lst16:
	/* B[i][j..j+15] = alpha * (B[i][j..j+15] + acc) */
	vmovupd  (%r13,%rbp,8), %ymm6
	vaddpd	%ymm1, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6
	vmovupd	%ymm6,  (%r13,%rbp,8)

	vmovupd 32(%r13,%rbp,8), %ymm6
	vaddpd	%ymm2, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6
	vmovupd	%ymm6, 32(%r13,%rbp,8)

	vmovupd 64(%r13,%rbp,8), %ymm6
	vaddpd	%ymm3, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6
	vmovupd	%ymm6, 64(%r13,%rbp,8)

	vmovupd 96(%r13,%rbp,8), %ymm6
	vaddpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6
	vmovupd	%ymm6, 96(%r13,%rbp,8)

	add	$16, %rbp
	jmp	.Lcol16

.Lcol4:
	mov	%r11, %rax
	sub	%rbp, %rax
	cmp	$4, %rax
	jl	.Ltail

	/* ---- 4-column chunk ---- */
	vxorpd	%ymm1, %ymm1, %ymm1
	test	%r9, %r9
	jz	.Lst4
	lea	(%r13,%rsi), %rdx
	lea	(%rdx,%rbp,8), %rdx
	mov	%r9, %rcx
	mov	%r14, %rax
.Lk4:
	vbroadcastsd (%rax), %ymm5
	vmulpd	  (%rdx), %ymm5, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	add	%rdi, %rax
	add	%rsi, %rdx
	dec	%rcx
	jne	.Lk4
.Lst4:
	vmovupd  (%r13,%rbp,8), %ymm6
	vaddpd	%ymm1, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6
	vmovupd	%ymm6,  (%r13,%rbp,8)

	add	$4, %rbp
	jmp	.Lcol4

.Ltail:
	cmp	%r11, %rbp			/* j < n ? */
	jge	.Lnextrow

	/* ---- one column ---- */
	vxorpd	%xmm1, %xmm1, %xmm1
	test	%r9, %r9
	jz	.Lst1
	lea	(%r13,%rsi), %rdx
	lea	(%rdx,%rbp,8), %rdx
	mov	%r9, %rcx
	mov	%r14, %rax
.Lk1:
	vmovsd	(%rax), %xmm5			/* A[k][i] */
	vmulsd	 (%rdx), %xmm5, %xmm5		/* A[k][i] * B[k][j] */
	vaddsd	%xmm5, %xmm1, %xmm1
	add	%rdi, %rax			/* next A row: +8*m */
	add	%rsi, %rdx			/* next B row: +8*n */
	dec	%rcx
	jne	.Lk1
.Lst1:
	vmovsd	(%r13,%rbp,8), %xmm6
	vaddsd	%xmm1, %xmm6, %xmm6
	vmulsd	%xmm15, %xmm6, %xmm6
	vmovsd	%xmm6,  (%r13,%rbp,8)

	inc	%rbp
	jmp	.Ltail

.Lnextrow:
	add	%rsi, %r13			/* B row pointer := next row */
	add	%rdi, %r14			/* &A[i+1][i] -> &A[i+2][i+1] */
	add	$8, %r14
	inc	%r8
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	pop	%r14
	pop	%r13
	pop	%rbp
	pop	%rbx
	ret

	.size	trmm, .-trmm
	.section .note.GNU-stack,"",@progbits
