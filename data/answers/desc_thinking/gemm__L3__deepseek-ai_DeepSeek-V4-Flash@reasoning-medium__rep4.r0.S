/* gemm.S - x86-64 AT&T syntax, System V ABI, AVX2 */
	.text
	.globl	gemm

/* void gemm(long ni, long nj, long nk,
            double alpha, double beta,
            double *C, const double *A, const double *B) */
gemm:
	/* Save callee-saved registers */
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* Move arguments to callee-saved registers */
	movq	%rdi, %r12	/* ni */
	movq	%rsi, %r13	/* nj */
	movq	%rdx, %r14	/* nk */
	movq	%rcx, %r15	/* C */
	movq	%r8,  %rbx	/* A */
	movq	%r9,  %rbp	/* B */

	/* Save alpha, beta in XMM14, XMM15 */
	movsd	%xmm0, %xmm14	/* alpha */
	movsd	%xmm1, %xmm15	/* beta */

	/* i loop */
	xorq	%r10, %r10
.Li_loop:
	cmpq	%r12, %r10
	jge	.Ldone

	/* rdx = rowA = A + i * nk */
	movq	%r10, %rax
	imulq	%r14, %rax
	leaq	(%rbx,%rax,8), %rdx

	/* rcx = rowC = C + i * nj */
	movq	%r10, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %rcx

	/* j loop (vector part, 4 columns at a time) */
	xorq	%r11, %r11
.Lj_loop:
	/* if (j + 4 <= nj) */
	leaq	4(%r11), %rax
	cmpq	%r13, %rax
	jg	.Lj_tail

	/* rdi = &C[i][j] */
	leaq	(%rcx,%r11,8), %rdi

	/* ymm0 = beta * C[i][j:j+3] */
	vmovupd	(%rdi), %ymm0
	vbroadcastsd	%xmm15, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm0

	/* k loop */
	xorq	%rsi, %rsi
.Lk_loop_vec:
	cmpq	%r14, %rsi
	jge	.Lk_vec_done

	/* xmm2 = A[i][k] */
	vmovsd	(%rdx,%rsi,8), %xmm2

	/* xmm2 = alpha * A[i][k] */
	vmulsd	%xmm14, %xmm2, %xmm2

	/* broadcast to ymm3 */
	vbroadcastsd	%xmm2, %ymm3

	/* rax = &B[k][j] */
	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(%rbp,%rax,8), %rax
	addq	%r11, %rax
	leaq	(%rax,%rax,1), %rax	/* multiply by 8: use lea with scaled index? Actually we need *8 */
	/* Better: use lea with scale 8 */
	/* Let's recompute cleanly */
	/* reset rax */
	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(%rbp,%rax,8), %rax   /* &B[k][0] */
	addq	%r11, %rax
	leaq	(,%rax,8), %rax       /* &B[k][j] *8? wait we already have byte address */
	/* Oops, that's wrong. We need to add j*8 bytes. */
	/* Let's do: */
	/* rax = B + k*nj*8 + j*8 */
	/* We'll recompute correctly below. */

	/* Recompute properly: */
	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(%rbp,%rax,8), %rax	/* &B[k][0] */
	addq	%r11, %rax
	leaq	(%rax,%rax,0), %rax	/* just rax */
	leaq	(,%r11,8), %rax		/* to get j*8? This clobbers rax */
	/* I'll use a different approach: */
	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(%rbp,%rax,8), %rax
	leaq	(%rax,%r11,8), %rax	/* + j*8 */

	/* Load B[k][j:j+3] */
	vmovupd	(%rax), %ymm4

	/* ymm0 += ymm3 * ymm4 */
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm0

	incq	%rsi
	jmp	.Lk_loop_vec

.Lk_vec_done:
	/* Store result */
	vmovupd	%ymm0, (%rdi)

	addq	$4, %r11
	jmp	.Lj_loop

.Lj_tail:
	/* Handle remaining columns scalar */
	cmpq	%r13, %r11
	jge	.Lnext_i

.Ltail_loop:
	/* rdi = &C[i][j] */
	leaq	(%rcx,%r11,8), %rdi

	/* xmm0 = beta * C[i][j] */
	vmovsd	(%rdi), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0

	/* xmm3 = sum = 0 */
	vxorpd	%xmm3, %xmm3, %xmm3

	xorq	%rsi, %rsi
.Ltail_k:
	cmpq	%r14, %rsi
	jge	.Ltail_k_done

	/* xmm4 = alpha * A[i][k] */
	vmovsd	(%rdx,%rsi,8), %xmm4
	vmulsd	%xmm14, %xmm4, %xmm4

	/* rax = &B[k][j] */
	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(%rbp,%rax,8), %rax
	leaq	(%rax,%r11,8), %rax

	/* xmm5 = B[k][j] */
	vmovsd	(%rax), %xmm5

	/* xmm6 = xmm4 * xmm5 */
	vmulsd	%xmm4, %xmm5, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3

	incq	%rsi
	jmp	.Ltail_k

.Ltail_k_done:
	/* result = beta*C + sum */
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)

	incq	%r11
	cmpq	%r13, %r11
	jl	.Ltail_loop

.Lnext_i:
	incq	%r10
	jmp	.Li_loop

.Ldone:
	/* Restore callee-saved registers */
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
