	.section	.text
	.globl	mm2
	.p2align	4
	.type	mm2, @function
mm2:
	/*
	 * void mm2(long ni, long nj, long nk, long nl,
	 *          double alpha, double beta,
	 *          double *tmp, const double *A, const double *B,
	 *          const double *C, double *D)
	 *
	 * System V AMD64:
	 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
	 *   r8  = tmp, r9 = A
	 *   xmm0 = alpha, xmm1 = beta
	 *   8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
	 */

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15			/* 48 bytes pushed so far */

	movq	56(%rsp), %r10		/* r10 = B */
	movq	64(%rsp), %r11		/* r11 = C */
	movq	72(%rsp), %r12		/* r12 = D */

	movq	%r9, %r14		/* r14 = row pointer of A   */
	movq	%r8, %r13		/* r13 = row pointer of tmp */
	movq	%rsi, %r9
	andq	$-4, %r9		/* r9 = nj & ~3 */

	xorl	%ebx, %ebx		/* i = 0 */

	/* ---------- phase 1:  tmp = alpha * A * B ---------- */

	.p2align	4
.Li1:
	/* zero row i of tmp (tmp has undefined contents) */
	xorl	%eax, %eax		/* j = 0 */
	vxorpd	%ymm4, %ymm4, %ymm4
	cmpq	%r9, %rax
	jae	.Lz_tail
.Lz_vec:
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.Lz_vec
.Lz_tail:
	cmpq	%rsi, %rax
	jae	.Lz_done
.Lz_stail:
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lz_stail
.Lz_done:

	/* k loop: tmp[i][j] += alpha * A[i][k] * B[k][j] */
	xorl	%ebp, %ebp		/* k = 0 */
	movq	%r10, %r15		/* r15 = row pointer of B */
.Lk1:
	cmpq	%rdx, %rbp
	jae	.Lk1_done

	vmovsd	(%r14,%rbp,8), %xmm2	/* a = A[i][k] */
	vmulsd	%xmm0, %xmm2, %xmm2	/* s = alpha * a */
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax		/* j = 0 */
	cmpq	%r9, %rax
	jae	.Lj1_tail
.Lj1_vec:
	vmovupd	(%r15,%rax,8), %ymm4	/* B[k][j..j+3] */
	vmovupd	(%r13,%rax,8), %ymm5	/* tmp[i][j..j+3] */
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.Lj1_vec
.Lj1_tail:
	cmpq	%rsi, %rax
	jae	.Lj1_done
.Lj1_stail:
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r13,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lj1_stail
.Lj1_done:

	incq	%rbp
	leaq	(%r15,%rsi,8), %r15	/* next row of B */
	jmp	.Lk1
.Lk1_done:

	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	/* next row of tmp */
	leaq	(%r14,%rdx,8), %r14	/* next row of A   */
	cmpq	%rdi, %rbx
	jb	.Li1

	/* ---------- phase 2:  D = beta * D + tmp * C ---------- */

	movq	%r8, %r13		/* r13 = row pointer of tmp */
	movq	%r12, %r14		/* r14 = row pointer of D   */
	movq	%rcx, %r9
	andq	$-4, %r9		/* r9 = nl & ~3 */

	vbroadcastsd	%xmm1, %ymm3	/* beta broadcast */
	xorl	%ebx, %ebx		/* i = 0 */

	.p2align	4
.Li2:
	/* scale D row by beta */
	xorl	%eax, %eax		/* l = 0 */
	cmpq	%r9, %rax
	jae	.Ls2_tail
.Ls2_vec:
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.Ls2_vec
.Ls2_tail:
	cmpq	%rcx, %rax
	jae	.Ls2_done
.Ls2_stail:
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jb	.Ls2_stail
.Ls2_done:

	/* j loop: D[i][l] += tmp[i][j] * C[j][l] */
	xorl	%ebp, %ebp		/* j = 0 */
	movq	%r11, %r15		/* r15 = row pointer of C */
.Lj2:
	cmpq	%rsi, %rbp
	jae	.Lj2_done

	vmovsd	(%r13,%rbp,8), %xmm2	/* t = tmp[i][j] */
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax		/* l = 0 */
	cmpq	%r9, %rax
	jae	.Ll2_tail
.Ll2_vec:
	vmovupd	(%r15,%rax,8), %ymm4	/* C[j][l..l+3] */
	vmovupd	(%r14,%rax,8), %ymm5	/* D[i][l..l+3] */
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.Ll2_vec
.Ll2_tail:
	cmpq	%rcx, %rax
	jae	.Ll2_done
.Ll2_stail:
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r14,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jb	.Ll2_stail
.Ll2_done:

	incq	%rbp
	leaq	(%r15,%rcx,8), %r15	/* next row of C */
	jmp	.Lj2
.Lj2_done:

	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	/* next row of tmp */
	leaq	(%r14,%rcx,8), %r14	/* next row of D   */
	cmpq	%rdi, %rbx
	jb	.Li2

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
