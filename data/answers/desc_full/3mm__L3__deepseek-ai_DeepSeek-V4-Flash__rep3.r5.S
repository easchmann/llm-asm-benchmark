	.globl mm3
	.text

/* void mm3(
 *   long ni, long nj, long nk, long nl, long nm,
 *   double *E, const double *A, const double *B,
 *   double *F, const double *C, const double *D, double *G)
 *
 * Compute:
 *   E = A * B   (ni x nj)
 *   F = C * D   (nj x nl)
 *   G = E * F   (ni x nl)
 */

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$120, %rsp

	/* Save arguments to stack */
	movq	%rdi, -56(%rbp)	/* ni */
	movq	%rsi, -64(%rbp)	/* nj */
	movq	%rdx, -72(%rbp)	/* nk */
	movq	%rcx, -80(%rbp)	/* nl */
	movq	%r8, -88(%rbp)	/* nm */
	movq	%r9, -48(%rbp)	/* E */

	movq	16(%rbp), %rax	/* A */
	movq	%rax, -40(%rbp)
	movq	24(%rbp), %rax	/* B */
	movq	%rax, -32(%rbp)
	movq	32(%rbp), %rax	/* F */
	movq	%rax, -24(%rbp)
	movq	40(%rbp), %rax	/* C */
	movq	%rax, -16(%rbp)
	movq	48(%rbp), %rax	/* D */
	movq	%rax, -8(%rbp)
	movq	56(%rbp), %rax	/* G */
	movq	%rax, 0(%rbp)

	/* Step 1: E = A * B (ni x nj) */
	movq	-56(%rbp), %rdi	/* ni */
	movq	-64(%rbp), %rsi	/* nj */
	movq	-72(%rbp), %rdx	/* nk */
	movq	-48(%rbp), %rcx	/* E */
	movq	-40(%rbp), %r8	/* A */
	movq	-32(%rbp), %r9	/* B */
	call	matmul_blocked

	/* Step 2: F = C * D (nj x nl) */
	movq	-64(%rbp), %rdi	/* nj */
	movq	-80(%rbp), %rsi	/* nl */
	movq	-88(%rbp), %rdx	/* nm */
	movq	-24(%rbp), %rcx	/* F */
	movq	-16(%rbp), %r8	/* C */
	movq	-8(%rbp), %r9	/* D */
	call	matmul_blocked

	/* Step 3: G = E * F (ni x nl) */
	movq	-56(%rbp), %rdi	/* ni */
	movq	-80(%rbp), %rsi	/* nl */
	movq	-64(%rbp), %rdx	/* nj */
	movq	0(%rbp), %rcx	/* G */
	movq	-48(%rbp), %r8	/* E */
	movq	-24(%rbp), %r9	/* F */
	call	matmul_blocked

	addq	$120, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* Helper: void matmul_blocked(long m, long n, long k, double *C, const double *A, const double *B)
 * Computes C = A * B, all row-major.
 * Block size: 32x32x8 (ich/jch/kch) for cache friendliness; simple scalar inner loops.
 */
matmul_blocked:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$40, %rsp

	movq	%rdi, %r12	/* m */
	movq	%rsi, %r13	/* n */
	movq	%rdx, %r14	/* k */
	movq	%rcx, %r15	/* C */
	movq	%r8, %rbx	/* A */
	movq	%r9, %rcx	/* B */

	/* Block sizes */
	movq	$32, %r10	/* BI */
	movq	$32, %r11	/* BJ */
	movq	$8, %rdi	/* BK */

	/* i_block loop */
	xorq	%r8, %r8
.Li_block:
	cmpq	%r12, %r8
	jge	.Ldone_block

	movq	%r8, %rax
	addq	%r10, %rax
	cmpq	%r12, %rax
	cmovg	%r12, %rax
	movq	%rax, -8(%rbp)	/* i_end */

	/* j_block loop */
	xorq	%r9, %r9
.Lj_block:
	cmpq	%r13, %r9
	jge	.Lnext_i_block

	movq	%r9, %rax
	addq	%r11, %rax
	cmpq	%r13, %rax
	cmovg	%r13, %rax
	movq	%rax, -16(%rbp)	/* j_end */

	/* zero C block */
	movq	%r8, %rax
.Lzero_i:
	cmpq	-8(%rbp), %rax
	jge	.Lzero_done
	movq	%r9, %rdx
.Lzero_j:
	cmpq	-16(%rbp), %rdx
	jge	.Lzero_next_i
	/* C[i][j] = 0 */
	movq	%rax, %rsi
	imulq	%r13, %rsi
	addq	%rdx, %rsi
	leaq	(%r15,%rsi,8), %rsi
	movq	$0, (%rsi)
	incq	%rdx
	jmp	.Lzero_j
.Lzero_next_i:
	incq	%rax
	jmp	.Lzero_i
.Lzero_done:

	/* k_block loop */
	xorq	%rsi, %rsi
.Lk_block:
	cmpq	%r14, %rsi
	jge	.Lnext_j_block

	movq	%rsi, %rax
	addq	%rdi, %rax
	cmpq	%r14, %rax
	cmovg	%r14, %rax
	movq	%rax, -24(%rbp)	/* k_end */

	/* i loop */
	movq	%r8, %rax
.Li_reg:
	cmpq	-8(%rbp), %rax
	jge	.Lnext_k_block

	/* j loop */
	movq	%r9, %rdx
.Lj_reg:
	cmpq	-16(%rbp), %rdx
	jge	.Lnext_i_reg

	/* compute dot product for C[i][j] over k-block */
	movq	%rsi, %rcx	/* k index */
	movq	%rax, %r10
	imulq	%r14, %r10	/* i*k */
	movq	%rdx, %r11
	imulq	%r14, %r11	/* j*k */
	leaq	(%rbx,%r10,8), %r10	/* A row i */
	leaq	(%rcx,%r11,8), %r11	/* B col j (but row-major, need stride n) */
	/* Better: B is nk x nj, element (p,j) at p*nj + j */
	/* We need to access B[p][j] for p in k-block. So base B + p*nj + j */
	/* We'll recompute properly */

	/* A row i base: (rbx + i*k*8) */
	/* B column j base: (rcx + p*nj*8 + j*8) — but p varies */
	movq	%rsi, %r10	/* k start */
	leaq	(%rbx,%rax,8), %r10	/* will fix later */
	/* Actually simpler: just do scalar multiply with index calculation */
	movq	%rax, %r10
	imulq	%r14, %r10	/* i*k */
	leaq	(%rbx,%r10,8), %r11	/* A row i */
	movq	%rdx, %r10
	movq	%r13, %rcx
	imulq	%rcx, %r10	/* j*nj */
	movq	%rsi, %rcx	/* p = k_start */
	leaq	(%rcx,%r10,8), %r12	/* B + p*nj + j (but p in rcx, need multiply by nj) */
	/* Fix: B base + (p*nj + j)*8 */
	movq	%rsi, %rcx
	imulq	%r13, %rcx
	addq	%rdx, %rcx
	leaq	(%rcx,%rcx,0), %rcx	/* dummy */
	/* redo cleanly */
	movq	%rsi, %rcx	/* p */
	imulq	%r13, %rcx	/* p*nj */
	addq	%rdx, %rcx	/* p*nj + j */
	leaq	(%r9,%rcx,8), %r13	/* r9 is B base */
	leaq	(%r9,%rcx,8), %r13	/* B + (p*nj+j)*8 */

	/* now loop over k-block */
	movq	%rsi, %rcx	/* p = k_start */
	pxor	%xmm0, %xmm0	/* sum = 0 */
.Lk_inner:
	cmpq	-24(%rbp), %rcx
	jge	.Lk_inner_done
	movq	%rcx, %r10
	movq	%rax, %r11
	imulq	%r14, %r11
	addq	%rcx, %r11
	leaq	(%rbx,%r11,8), %r11	/* A[i][p] */
	movq	%rcx, %r10
	imulq	%r13, %r10
	addq	%rdx, %r10
	leaq	(%r9,%r10,8), %r10	/* B[p][j] */
	movsd	(%r11), %xmm1
	mulsd	(%r10), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Lk_inner
.Lk_inner_done:
	/* store to C[i][j] */
	movq	%rax, %r10
	imulq	%r13, %r10
	addq	%rdx, %r10
	leaq	(%r15,%r10,8), %r10
	movsd	%xmm0, (%r10)

	addq	$1, %rdx
	jmp	.Lj_reg
.Lnext_i_reg:
	addq	$1, %rax
	jmp	.Li_reg
.Lnext_k_block:
	movq	%rsi, %rax
	addq	%rdi, %rax
	movq	%rax, %rsi
	jmp	.Lk_block
.Lnext_j_block:
	movq	%r9, %rax
	addq	%r11, %rax
	movq	%rax, %r9
	jmp	.Lj_block
.Lnext_i_block:
	movq	%r8, %rax
	addq	%r10, %rax
	movq	%rax, %r8
	jmp	.Li_block
.Ldone_block:
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .note.GNU-stack,"",@progbits
