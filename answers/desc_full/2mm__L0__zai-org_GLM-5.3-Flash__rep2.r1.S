/* mm2(long ni, long nj, long nk, long nl,
 *     double alpha, double beta,
 *     double *tmp, const double *A, const double *B,
 *     const double *C, double *D)
 *
 * System V AMD64:
 *   rdi=ni rsi=nj rdx=nk rcx=nl
 *   xmm0=alpha xmm1=beta
 *   r8=tmp r9=A
 *   16(%rbp)=B 24(%rbp)=C 32(%rbp)=D
 *
 * Phase 1: tmp[i][j] = sum_k alpha*A[i][k]*B[k][j]     (addend multiplied, correct)
 * Phase 2: D[i][j]   = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 *          The multiplication by tmp[i][k] applies to C (the term being
 *          added); D is only ever added to, never scaled by tmp.  (This
 *          was the bug before: D was being multiplied by tmp at every k,
 *          compounding the product instead of accumulating a sum.)
 *
 * Uses only AVX (VEX, 256-bit) - no AVX2/AVX-512, no calls.
 */

	.text
	.globl mm2
	.type  mm2, @function
	.p2align 4
mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$32, %rsp		/* scratch for alpha/beta broadcasts */

	mov	%rsi, %r12		/* r12 = nj */
	mov	%rdx, %r13		/* r13 = nk */
	mov	%rcx, %r14		/* r14 = nl */
	mov	%r8,  %r15		/* r15 = tmp base */
	mov	%rdi, %rbx		/* phase-1 i counter = ni */

	vmovsd	%xmm0, (%rsp)
	vmovsd	%xmm1, 8(%rsp)
	vbroadcastsd (%rsp), %ymm0	/* ymm0 = alpha broadcast */
	vbroadcastsd 8(%rsp), %ymm6	/* ymm6 = beta broadcast  */
	mov	%r8, %r10		/* r10 = tmp row start (running) */

/* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
.Li1:
	/* zero tmp row (nj doubles at r10) */
	mov	%r10, %rdi
	mov	%r12, %rcx
	vxorpd	%ymm5, %ymm5, %ymm5
.Lz1l:
	cmp	$4, %rcx
	jb	.Lz1t
	vmovupd	%ymm5, (%rdi)
	add	$32, %rdi
	sub	$4, %rcx
	jmp	.Lz1l
.Lz1t:
	test	%rcx, %rcx
	je	.Lci1
	vmovsd	%xmm5, (%rdi)
	add	$8, %rdi
	dec	%rcx
	jmp	.Lz1t

.Lci1:
	mov	16(%rbp), %r8		/* r8 = running B reader (walks whole B) */
	mov	%r9, %rax		/* rax = A[i][k] reader */
	mov	%r13, %rdx		/* k counter = nk */
.Lk1l:
	vbroadcastsd (%rax), %ymm2	/* ymm2 = A[i][k] in all lanes */
	vmulpd	%ymm0, %ymm2, %ymm2	/* ymm2 = alpha * A[i][k] */
	mov	%r10, %rcx		/* rcx = running tmp[i][j] */
	mov	%r12, %rdi		/* j counter = nj */
.Lj1:
	cmp	$4, %rdi
	jb	.Lj1t
	/* tmp[j..j+3] += (alpha*A) * B[k][j..j+3] */
	vmulpd	(%r8), %ymm2, %ymm3
	vaddpd	(%rcx), %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx)
	add	$32, %r8
	add	$32, %rcx
	sub	$4, %rdi
	jmp	.Lj1
.Lj1t:
	test	%rdi, %rdi
	je	.Lk1n
	vmulsd	(%r8), %xmm2, %xmm3
	vaddsd	(%rcx), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx)
	add	$8, %r8
	add	$8, %rcx
	dec	%rdi
	jmp	.Lj1t
.Lk1n:
	add	$8, %rax		/* next A element */
	dec	%rdx
	jnz	.Lk1l
	mov	%rax, %r9		/* A row += nk */
	lea	(%r10,%r12,8), %r10	/* tmp row += nj */
	dec	%rbx
	jnz	.Li1

	/* ---------------- Phase 2: D = beta*D + tmp * C ---------------- */
	mov	-48(%rbp), %rbx		/* i counter = ni */
	mov	%r15, %r10		/* r10 = tmp row start (running) */
	mov	32(%rbp), %r11		/* r11 = D row start (running) */
.Li2:
	/* D row *= beta */
	mov	%r11, %rcx
	mov	%r14, %rdi
.Lb2:
	cmp	$4, %rdi
	jb	.Lb2t
	vmulpd	(%rcx), %ymm6, %ymm3
	vmovupd	%ymm3, (%rcx)
	add	$32, %rcx
	sub	$4, %rdi
	jmp	.Lb2
.Lb2t:
	test	%rdi, %rdi
	je	.Lk2
	vmulsd	(%rcx), %xmm6, %xmm3
	vmovsd	%xmm3, (%rcx)
	add	$8, %rcx
	dec	%rdi
	jmp	.Lb2t

.Lk2:
	mov	%r10, %rax		/* rax = running tmp reader for row i */
	mov	24(%rbp), %r8		/* r8 = running C reader (walks whole C) */
	mov	%r12, %rdx		/* k counter = nj */
.Lk2l:
	vbroadcastsd (%rax), %ymm2	/* ymm2 = tmp[i][k] broadcast */
	mov	%r11, %rcx		/* rcx = D[i][j] reader */
	mov	%r14, %rdi		/* j counter = nl */
.Lj2:
	cmp	$4, %rdi
	jb	.Lj2t
	/* D[j..j+3] += tmp_k * C[k][j..j+3]  -- multiply C, add D */
	vmulpd	(%r8), %ymm2, %ymm3	/* tmp_k * C[k][j..j+3] */
	vaddpd	(%rcx), %ymm3, %ymm3	/* + D[j..j+3] */
	vmovupd	%ymm3, (%rcx)
	add	$32, %rcx
	add	$32, %r8
	sub	$4, %rdi
	jmp	.Lj2
.Lj2t:
	test	%rdi, %rdi
	je	.Lk2n
	vmulsd	(%r8), %xmm2, %xmm3	/* tmp_k * C[k][j] */
	vaddsd	(%rcx), %xmm3, %xmm3	/* + D[j] */
	vmovsd	%xmm3, (%rcx)
	add	$8, %rcx
	add	$8, %r8
	dec	%rdi
	jmp	.Lj2t
.Lk2n:
	add	$8, %rax		/* next tmp element */
	dec	%rdx
	jnz	.Lk2l
	lea	(%r11,%r14,8), %r11	/* D row += nl */
	lea	(%r10,%r12,8), %r10	/* tmp row += nj */
	dec	%rbx
	jnz	.Li2

	vzeroupper
	add	$32, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm2, .-mm2
