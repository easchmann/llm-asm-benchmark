	.text
	.p2align 4
	.globl	mm3
	.type	mm3, @function

/*
 * Compute OUT = LEFT * RIGHT.
 *
 * Register convention before invoking the macro:
 *   r12 = number of output rows
 *   r13 = shared inner dimension, at least 1
 *   r14 = number of output columns, at least 1
 *   r15 = LEFT pointer
 *   rdi = RIGHT pointer
 *   rbx = OUT pointer
 *   r10 = byte length of the four-column vectorized portion of a row
 *   r11 = byte length of a complete output row
 *
 * For each row, k=0 initializes the output.  Subsequent k values accumulate
 * into it.  Four columns are processed at a time, with a scalar remainder.
 */
	.macro	MM3_MATMUL
.Lmm3_row\@:
	mov	%rdi, %rdx		/* current RIGHT row */
	mov	%r13, %rsi		/* number of k values remaining */

	/* k = 0: initialize this output row. */
	vbroadcastsd	(%r15), %ymm0
	add	$8, %r15
	xor	%eax, %eax		/* byte offset within the rows */
	test	%r10, %r10
	jz	.Lmm3_init_tail\@

.Lmm3_init_vector\@:
	vmovupd	(%rdx,%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax)
	add	$32, %rax
	cmp	%r10, %rax
	jb	.Lmm3_init_vector\@

.Lmm3_init_tail\@:
	cmp	%r11, %rax
	jae	.Lmm3_init_done\@

.Lmm3_init_scalar\@:
	vmovsd	(%rdx,%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax)
	add	$8, %rax
	cmp	%r11, %rax
	jb	.Lmm3_init_scalar\@

.Lmm3_init_done\@:
	add	%r11, %rdx
	dec	%rsi
	jz	.Lmm3_row_done\@

	/* k = 1 ... inner_dimension-1: accumulate into the output row. */
.Lmm3_k_loop\@:
	vbroadcastsd	(%r15), %ymm0
	add	$8, %r15
	xor	%eax, %eax
	test	%r10, %r10
	jz	.Lmm3_accum_tail\@

.Lmm3_accum_vector\@:
	vmovupd	(%rdx,%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rbx,%rax), %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax)
	add	$32, %rax
	cmp	%r10, %rax
	jb	.Lmm3_accum_vector\@

.Lmm3_accum_tail\@:
	cmp	%r11, %rax
	jae	.Lmm3_accum_done\@

.Lmm3_accum_scalar\@:
	vmovsd	(%rdx,%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rbx,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax)
	add	$8, %rax
	cmp	%r11, %rax
	jb	.Lmm3_accum_scalar\@

.Lmm3_accum_done\@:
	add	%r11, %rdx
	dec	%rsi
	jnz	.Lmm3_k_loop\@

.Lmm3_row_done\@:
	add	%r11, %rbx		/* next output row */
	dec	%r12
	jnz	.Lmm3_row\@
	.endm

mm3:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$96, %rsp

	/* Save dimensions and pointer arguments in fixed stack slots. */
	mov	%rdi,   0(%rsp)		/* ni */
	mov	%rsi,   8(%rsp)		/* nj */
	mov	%rdx,  16(%rsp)		/* nk */
	mov	%rcx,  24(%rsp)		/* nl */
	mov	%r8,   32(%rsp)		/* nm */
	mov	%r9,   40(%rsp)		/* E */

	mov	16(%rbp), %rax
	mov	%rax,  48(%rsp)		/* A */
	mov	24(%rbp), %rax
	mov	%rax,  56(%rsp)		/* B */
	mov	32(%rbp), %rax
	mov	%rax,  64(%rsp)		/* F */
	mov	40(%rbp), %rax
	mov	%rax,  72(%rsp)		/* C */
	mov	48(%rbp), %rax
	mov	%rax,  80(%rsp)		/* D */
	mov	56(%rbp), %rax
	mov	%rax,  88(%rsp)		/* G */

	/* E[ni][nj] = A[ni][nk] * B[nk][nj]. */
	mov	 0(%rsp), %r12
	mov	16(%rsp), %r13
	mov	 8(%rsp), %r14
	mov	48(%rsp), %r15
	mov	56(%rsp), %rdi
	mov	40(%rsp), %rbx
	mov	%r14, %r11
	shl	$3, %r11
	mov	%r14, %r10
	and	$-4, %r10
	shl	$3, %r10
	MM3_MATMUL

	/* F[nj][nl] = C[nj][nm] * D[nm][nl]. */
	mov	 8(%rsp), %r12
	mov	32(%rsp), %r13
	mov	24(%rsp), %r14
	mov	72(%rsp), %r15
	mov	80(%rsp), %rdi
	mov	64(%rsp), %rbx
	mov	%r14, %r11
	shl	$3, %r11
	mov	%r14, %r10
	and	$-4, %r10
	shl	$3, %r10
	MM3_MATMUL

	/* G[ni][nl] = E[ni][nj] * F[nj][nl]. */
	mov	 0(%rsp), %r12
	mov	 8(%rsp), %r13
	mov	24(%rsp), %r14
	mov	40(%rsp), %r15
	mov	64(%rsp), %rdi
	mov	88(%rsp), %rbx
	mov	%r14, %r11
	shl	$3, %r11
	mov	%r14, %r10
	and	$-4, %r10
	shl	$3, %r10
	MM3_MATMUL

	vzeroupper
	add	$96, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
