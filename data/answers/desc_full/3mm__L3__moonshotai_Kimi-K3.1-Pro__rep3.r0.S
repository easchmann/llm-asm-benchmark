	.text

	/*
	 * Compute OUT = LEFT * RIGHT.
	 *
	 * Macro arguments:
	 *   M, N, K       Registers holding the matrix dimensions.
	 *   OUT           Stack slot containing the M-by-N output pointer.
	 *   LEFT          Stack slot containing the M-by-K left pointer.
	 *   RIGHT         Stack slot containing the K-by-N right pointer.
	 *
	 * The j loop is vectorized four doubles at a time.  The main vector
	 * loop is unrolled to handle sixteen doubles per iteration.
	 */
	.macro MM3_GEMM M, N, K, OUT, LEFT, RIGHT

	/* Row size in bytes. */
	mov	\N, %rdx
	shl	$3, %rdx

	/* Clear the complete output matrix. */
	mov	\OUT, %rdi
	mov	\M, %rax
	imul	%rdx, %rax
	vxorpd	%ymm0, %ymm0, %ymm0

.Lmm3_zero_check\@:
	cmp	$32, %rax
	jb	.Lmm3_zero_tail\@
	vmovdqu	%ymm0, (%rdi)
	add	$32, %rdi
	sub	$32, %rax
	jmp	.Lmm3_zero_check\@

.Lmm3_zero_tail\@:
	test	%rax, %rax
	jz	.Lmm3_zero_done\@
.Lmm3_zero_tail_loop\@:
	movl	$0, (%rdi)
	movl	$0, 4(%rdi)
	add	$8, %rdi
	sub	$8, %rax
	jnz	.Lmm3_zero_tail_loop\@

.Lmm3_zero_done\@:
	/* r8  = current output row
	 * r9  = current left-hand row
	 * rdi = one byte past the output matrix
	 */
	mov	\OUT, %r8
	mov	\LEFT, %r9
	mov	\M, %rdi
	imul	%rdx, %rdi
	mov	\OUT, %rsi
	add	%rsi, %rdi

.Lmm3_row_loop\@:
	/* r10 walks through the current left-hand row.
	 * r11 starts at the first right-hand matrix row.
	 */
	mov	%r9, %r10
	mov	\RIGHT, %r11
	mov	\K, %rax

.Lmm3_k_loop\@:
	/* Broadcast LEFT[i,k], then update the complete output row. */
	vbroadcastsd	(%r10), %ymm3
	xor	%ecx, %ecx

.Lmm3_vec4_check\@:
	lea	128(%rcx), %rsi
	cmp	%rdx, %rsi
	ja	.Lmm3_vec1_check\@

	vmovupd	0(%r8,%rcx), %ymm0
	vmulpd	0(%r11,%rcx), %ymm3, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r8,%rcx)

	vmovupd	32(%r8,%rcx), %ymm0
	vmulpd	32(%r11,%rcx), %ymm3, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, 32(%r8,%rcx)

	vmovupd	64(%r8,%rcx), %ymm0
	vmulpd	64(%r11,%rcx), %ymm3, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, 64(%r8,%rcx)

	vmovupd	96(%r8,%rcx), %ymm0
	vmulpd	96(%r11,%rcx), %ymm3, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, 96(%r8,%rcx)

	add	$128, %rcx
	jmp	.Lmm3_vec4_check\@

.Lmm3_vec1_check\@:
	lea	32(%rcx), %rsi
	cmp	%rdx, %rsi
	ja	.Lmm3_scalar_check\@
	vmovupd	(%r8,%rcx), %ymm0
	vmulpd	(%r11,%rcx), %ymm3, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rcx)
	add	$32, %rcx
	jmp	.Lmm3_vec1_check\@

.Lmm3_scalar_check\@:
	cmp	%rdx, %rcx
	jae	.Lmm3_k_next\@
.Lmm3_scalar_loop\@:
	vmovsd	(%r8,%rcx), %xmm0
	vmovsd	(%r11,%rcx), %xmm1
	vmulsd	(%r10), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rcx)
	add	$8, %rcx
	cmp	%rdx, %rcx
	jb	.Lmm3_scalar_loop\@

.Lmm3_k_next\@:
	add	$8, %r10
	add	%rdx, %r11
	dec	%rax
	jnz	.Lmm3_k_loop\@

	/* r10 already points at the next left-hand row. */
	add	%rdx, %r8
	mov	%r10, %r9
	cmp	%rdi, %r8
	jb	.Lmm3_row_loop\@

	.endm

	.globl	mm3
	.type	mm3, @function
mm3:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$56, %rsp

	/* Preserve all dimensions in callee-saved registers. */
	mov	%rdi, %r12		/* ni */
	mov	%rsi, %r13		/* nj */
	mov	%rdx, %r14		/* nk */
	mov	%rcx, %r15		/* nl */
	mov	%r8, %rbx		/* nm */

	/* Preserve matrix pointers in local stack slots. */
	mov	%r9, -48(%rbp)		/* E */
	mov	16(%rbp), %rax
	mov	%rax, -56(%rbp)		/* A */
	mov	24(%rbp), %rax
	mov	%rax, -64(%rbp)		/* B */
	mov	32(%rbp), %rax
	mov	%rax, -72(%rbp)		/* F */
	mov	40(%rbp), %rax
	mov	%rax, -80(%rbp)		/* C */
	mov	48(%rbp), %rax
	mov	%rax, -88(%rbp)		/* D */
	mov	56(%rbp), %rax
	mov	%rax, -96(%rbp)		/* G */

	/* E[ni,nj] = A[ni,nk] * B[nk,nj]. */
	MM3_GEMM %r12, %r13, %r14, -48(%rbp), -56(%rbp), -64(%rbp)

	/* F[nj,nl] = C[nj,nm] * D[nm,nl]. */
	MM3_GEMM %r13, %r15, %rbx, -72(%rbp), -80(%rbp), -88(%rbp)

	/* G[ni,nl] = E[ni,nj] * F[nj,nl]. */
	MM3_GEMM %r12, %r15, %r13, -96(%rbp), -48(%rbp), -72(%rbp)

	vzeroupper
	add	$56, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
