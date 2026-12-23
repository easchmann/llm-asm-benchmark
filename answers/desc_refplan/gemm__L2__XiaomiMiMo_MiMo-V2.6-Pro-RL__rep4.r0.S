/*
 * C = alpha * A * B + beta * C
 *
 * A : ni x nk,  B : nk x nj,  C : ni x nj,  all row-major
 *
 * System V AMD64 ABI:
 *   ni = rdi, nj = rsi, nk = rdx, alpha = xmm0, beta = xmm1,
 *   C = rcx, A = r8, B = r9
 */

	.text
	.globl	gemm
	.p2align	4
gemm:
	pushq	%rbx			/* callee-saved */

	/* rbx = end of the vector part of a row: nj & ~3 */
	movq	%rsi, %rbx
	andq	$-4, %rbx

	/* ymm5 = beta in all four lanes (xmm1 is left untouched) */
	vbroadcastsd	%xmm1, %ymm5

	/* ---------------- loop over rows i ---------------- */
.Lrow:

	/* ---- C row *= beta ---- */
	xorl	%eax, %eax		/* j = 0 */
.Lscale_vec:
	cmpq	%rbx, %rax
	jge	.Lscale_vec_done
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec

.Lscale_vec_done:
	movq	%rbx, %rax		/* j = nj & ~3 */
.Lscale_sca:
	cmpq	%rsi, %rax
	jge	.Lk_init
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_sca

	/* ---- accumulate over k ---- */
.Lk_init:
	xorl	%r11d, %r11d		/* k = 0 */
	movq	%r9, %r10		/* r10 = &B[0][0] */
.Lk:
	cmpq	%rdx, %r11
	jge	.Lrow_next

	/* s = alpha * A[i][k]  -> broadcast to ymm2 */
	vmovsd	(%r8,%r11,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax		/* j = 0 */
.Lacc_vec:
	cmpq	%rbx, %rax
	jge	.Lacc_vec_done
	vmovupd	(%r10,%rax,8), %ymm3	/* B[k][j..j+3] */
	vmulpd	%ymm2, %ymm3, %ymm4	/* s * B[k][j..j+3] */
	vmovupd	(%rcx,%rax,8), %ymm3	/* C[i][j..j+3] */
	vaddpd	%ymm3, %ymm4, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lacc_vec

.Lacc_vec_done:
	movq	%rbx, %rax		/* j = nj & ~3 */
.Lacc_sca:
	cmpq	%rsi, %rax
	jge	.Lacc_done
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm4
	vmovsd	(%rcx,%rax,8), %xmm3
	vaddsd	%xmm3, %xmm4, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lacc_sca

.Lacc_done:
	leaq	(%r10,%rsi,8), %r10	/* next row of B */
	incq	%r11			/* k++ */
	jmp	.Lk

	/* ---- next row of C and A ---- */
.Lrow_next:
	leaq	(%rcx,%rsi,8), %rcx	/* C row += nj doubles */
	leaq	(%r8,%rdx,8), %r8	/* A row += nk doubles */
	decq	%rdi			/* ni--  (ni >= 1) */
	jnz	.Lrow

	vzeroupper
	popq	%rbx
	ret

	.section	.note.GNU-stack,"",@progbits
