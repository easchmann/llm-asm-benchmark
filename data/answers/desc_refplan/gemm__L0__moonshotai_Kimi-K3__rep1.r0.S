	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	/* rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
	   rcx = C, r8 = A, r9 = B */
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		/* rbx = nj rounded down to a multiple of 4 */
	vbroadcastsd %xmm1, %ymm5	/* ymm5 = beta in all four lanes */

.Lrow_loop:
	/* --- scale the current row of C by beta --- */
	xorl	%eax, %eax		/* j = 0 */
.Lscale_vec:
	cmpq	%rbx, %rax
	jae	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_scalar:
	cmpq	%rsi, %rax
	jae	.Lk_init
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar

	/* --- accumulate alpha * A[i][k] * B[k][j] over k --- */
.Lk_init:
	xorl	%r11d, %r11d		/* k = 0 */
	movq	%r9, %r10		/* r10 = &B[0][0] */
.Lk_loop:
	cmpq	%rdx, %r11
	jae	.Lrow_next
	vmovsd	(%r8,%r11,8), %xmm2	/* A[i][k] */
	vmulsd	%xmm0, %xmm2, %xmm2	/* s = alpha * A[i][k] */
	vbroadcastsd %xmm2, %ymm2	/* ymm2 = s in all four lanes */
	xorl	%eax, %eax		/* j = 0 */
.Lk_vec:
	cmpq	%rbx, %rax
	jae	.Lk_scalar
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3	/* s * B[k][j..j+3] */
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lk_vec
.Lk_scalar:
	cmpq	%rsi, %rax
	jae	.Lk_next
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3	/* s * B[k][j] */
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lk_scalar
.Lk_next:
	leaq	(%r10,%rsi,8), %r10	/* r10 -> row k+1 of B */
	incq	%r11
	jmp	.Lk_loop

.Lrow_next:
	leaq	(%rcx,%rsi,8), %rcx	/* rcx -> row i+1 of C */
	leaq	(%r8,%rdx,8), %r8	/* r8  -> row i+1 of A */
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
