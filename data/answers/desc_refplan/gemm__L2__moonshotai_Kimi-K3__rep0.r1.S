	.text
	.globl	gemm
	.type	gemm, @function

/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V: rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *           rcx = C, r8 = A, r9 = B
 *
 * rbx = nj & ~3 (bound of the 4-wide vector part over columns)
 * rcx = current row of C, advances by 8*nj
 * r8  = current row of A, advances by 8*nk
 * r10 = current row of B, advances by 8*nj per k
 * r11 = k, rax = j, rdi = rows remaining
 * ymm5 = beta broadcast
 * ymm2 = s = alpha*A[i][k] broadcast; its low lane xmm2 is s and is
 *        NEVER written inside the j loops, so the scalar tail uses xmm2
 *        (xmm4 cannot hold s: the vector loop uses ymm4 as scratch).
 * ymm3/ymm4 = temporaries
 */
gemm:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		/* rbx = nj & ~3 */
	vbroadcastsd %xmm1, %ymm5	/* ymm5 = beta in all 4 lanes */

.Lrow_loop:
	testq	%rdi, %rdi
	jle	.Ldone

	/* ---- scale current C row by beta ---- */
	xorq	%rax, %rax		/* j = 0 */
.Lscale_vec:
	cmpq	%rbx, %rax
	jge	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm3	/* C[i][j..j+3] */
	vmulpd	%ymm5, %ymm3, %ymm3	/* beta * C */
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_scalar:
	cmpq	%rsi, %rax
	jge	.Lk_init
	vmovsd	(%rcx,%rax,8), %xmm3	/* C[i][j] */
	vmulsd	%xmm1, %xmm3, %xmm3	/* beta * C */
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar

	/* ---- accumulate alpha * A[i][k] * B[k][j] over k ---- */
.Lk_init:
	movq	%r9, %r10		/* r10 = B (row 0) */
	xorq	%r11, %r11		/* k = 0 */
.Lk_loop:
	cmpq	%rdx, %r11
	jge	.Lrow_next

	vmovsd	(%r8,%r11,8), %xmm4	/* A[i][k] */
	vmulsd	%xmm0, %xmm4, %xmm4	/* s = alpha * A[i][k] */
	vbroadcastsd %xmm4, %ymm2	/* ymm2 = s broadcast; xmm2 = s */

	xorq	%rax, %rax		/* j = 0 */
.Lk_vec:
	cmpq	%rbx, %rax
	jge	.Lk_scalar
	vmovupd	(%r10,%rax,8), %ymm3	/* B[k][j..j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3	/* s * B */
	vmovupd	(%rcx,%rax,8), %ymm4	/* C[i][j..j+3] (clobbers xmm4!) */
	vaddpd	%ymm3, %ymm4, %ymm4	/* C += s * B */
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lk_vec
.Lk_scalar:
	cmpq	%rsi, %rax
	jge	.Lk_next
	vmovsd	(%r10,%rax,8), %xmm3	/* B[k][j] */
	vmulsd	%xmm2, %xmm3, %xmm3	/* s * B (xmm2 = low lane of ymm2) */
	vmovsd	(%rcx,%rax,8), %xmm4	/* C[i][j] */
	vaddsd	%xmm3, %xmm4, %xmm4	/* C += s * B */
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lk_scalar
.Lk_next:
	leaq	(%r10,%rsi,8), %r10	/* next row of B */
	incq	%r11
	jmp	.Lk_loop

.Lrow_next:
	leaq	(%rcx,%rsi,8), %rcx	/* next row of C */
	leaq	(%r8,%rdx,8), %r8	/* next row of A */
	decq	%rdi
	jmp	.Lrow_loop

.Ldone:
	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
