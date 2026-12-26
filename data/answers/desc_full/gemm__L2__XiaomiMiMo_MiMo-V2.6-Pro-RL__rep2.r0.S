/* ------------------------------------------------------------------ *
 *  void gemm(long ni, long nj, long nk, double alpha, double beta,
 *            double *C, const double *A, const double *B)
 *
 *  C = alpha * A * B + beta * C
 *
 *  A : ni x nk,  B : nk x nj,  C : ni x nj,  all row-major,
 *  element (i,j) of a matrix with c columns is at index i*c + j.
 *  C is both input and output.  ni, nj, nk >= 1, no aliasing.
 *
 *  x86-64 GNU assembler, AT&T syntax, System V AMD64 ABI:
 *      rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *      rcx = C, r8 = A, r9 = B
 *
 *  Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512),
 *  no other function is called.
 * ------------------------------------------------------------------ */

	.file	"gemm.s"
	.text

/* ------------------------------------------------------------------ *
 *  dot1 :  %xmm2 = sum_{k=0..nk-1} A[i][k] * B[k][j]
 *  in  : %r8 -> A[i][0], %r9 -> B[0][j], %r13 = nj, %r14 = nk
 *  out : %xmm2
 *  clobbers : %rax %rdx %rdi %xmm2 %xmm3     (all others preserved)
 * ------------------------------------------------------------------ */
	.macro	dot1
	vxorpd	%xmm2, %xmm2, %xmm2
	movq	%r8, %rax		/* walking pointer into A row */
	movq	%r9, %rdx		/* walking pointer into B col */
	movq	%r14, %rdi		/* k counter */
.Ldot\@:
	movsd	(%rax), %xmm3
	mulsd	(%rdx), %xmm3
	addsd	%xmm3, %xmm2
	addq	$8, %rax
	leaq	(%rdx,%r13,8), %rdx	/* next row of B */
	decq	%rdi
	jnz	.Ldot\@
	.endm

/* ------------------------------------------------------------------ *
 *  kernel4x8 : 4 rows of A x 8 columns of B, full k-range
 *  C[i..i+3][j..j+7] = alpha * sum_k A[i..i+3][k]*B[k][j..j+7]
 *                         + beta * C[i..i+3][j..j+7]
 *
 *  in  : %r8  -> A[i  ][0]
 *        %r10 -> B[0][j]
 *        %rcx -> C[i][j]
 *        %r13 = nj, %r14 = nk
 *        alpha at 0(%rsp), beta at 8(%rsp)
 *  clobbers : %rax %rdx %r9 %r8 %r10 %r11 and every ymm register
 *  preserves: %rdi %rsi %rcx
 * ------------------------------------------------------------------ */
	.macro	kernel4x8
	/* pointers to the four A rows */
	leaq	(%r8,%r14,8), %rax	/* A[i+1][0] */
	leaq	(%rax,%r14,8), %rdx	/* A[i+2][0] */
	leaq	(%rdx,%r14,8), %r11	/* A[i+3][0] */
	movq	%r14, %r9		/* k counter */

	/* clear the eight accumulators */
	vxorpd	%ymm8,  %ymm8,  %ymm8
	vxorpd	%ymm9,  %ymm9,  %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vxorpd	%ymm12, %ymm12, %ymm12
	vxorpd	%ymm13, %ymm13, %ymm13
	vxorpd	%ymm14, %ymm14, %ymm14
	vxorpd	%ymm15, %ymm15, %ymm15

.Lkloop\@:
	vmovupd	(%r10), %ymm2		/* B[k][j+0 .. j+3] */
	vmovupd	32(%r10), %ymm3		/* B[k][j+4 .. j+7] */
	vbroadcastsd	(%r8), %ymm4	/* A[i  ][k] */
	vbroadcastsd	(%rax), %ymm5	/* A[i+1][k] */
	vbroadcastsd	(%rdx), %ymm6	/* A[i+2][k] */
	vbroadcastsd	(%r11), %ymm7	/* A[i+3][k] */

	vmulpd	%ymm2, %ymm4, %ymm0
	vmulpd	%ymm3, %ymm4, %ymm1
	vaddpd	%ymm0, %ymm8, %ymm8
	vaddpd	%ymm1, %ymm9, %ymm9

	vmulpd	%ymm2, %ymm5, %ymm0
	vmulpd	%ymm3, %ymm5, %ymm1
	vaddpd	%ymm0, %ymm10, %ymm10
	vaddpd	%ymm1, %ymm11, %ymm11

	vmulpd	%ymm2, %ymm6, %ymm0
	vmulpd	%ymm3, %ymm6, %ymm1
	vaddpd	%ymm0, %ymm12, %ymm12
	vaddpd	%ymm1, %ymm13, %ymm13

	vmulpd	%ymm2, %ymm7, %ymm0
	vmulpd	%ymm3, %ymm7, %ymm1
	vaddpd	%ymm0, %ymm14, %ymm14
	vaddpd	%ymm1, %ymm15, %ymm15

	addq	$8, %r8
	addq	$8, %rax
	addq	$8, %rdx
	addq	$8, %r11
	leaq	(%r10,%r13,8), %r10	/* next row of B */
	decq	%r9
	jnz	.Lkloop\@

	/* ---------- C = alpha*sum + beta*C ---------- */
	vbroadcastsd	(%rsp), %ymm2	/* alpha */
	vbroadcastsd	8(%rsp), %ymm3	/* beta  */
	leaq	(%rcx,%r13,8), %rax	/* C[i+1][j] */
	leaq	(%rax,%r13,8), %rdx	/* C[i+2][j] */
	leaq	(%rdx,%r13,8), %r11	/* C[i+3][j] */

	/* row i */
	vmovupd	(%rcx), %ymm4
	vmovupd	32(%rcx), %ymm5
	vmulpd	%ymm2, %ymm8, %ymm8
	vmulpd	%ymm2, %ymm9, %ymm9
	vmulpd	%ymm3, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm5, %ymm9, %ymm9
	vmovupd	%ymm8, (%rcx)
	vmovupd	%ymm9, 32(%rcx)

	/* row i+1 */
	vmovupd	(%rax), %ymm4
	vmovupd	32(%rax), %ymm5
	vmulpd	%ymm2, %ymm10, %ymm10
	vmulpd	%ymm2, %ymm11, %ymm11
	vmulpd	%ymm3, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm10, %ymm10
	vaddpd	%ymm5, %ymm11, %ymm11
	vmovupd	%ymm10, (%rax)
	vmovupd	%ymm11, 32(%rax)

	/* row i+2 */
	vmovupd	(%rdx), %ymm4
	vmovupd	32(%rdx), %ymm5
	vmulpd	%ymm2, %ymm12, %ymm12
	vmulpd	%ymm2, %ymm13, %ymm13
	vmulpd	%ymm3, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm12, %ymm12
	vaddpd	%ymm5, %ymm13, %ymm13
	vmovupd	%ymm12, (%rdx)
	vmovupd	%ymm13, 32(%rdx)

	/* row i+3 */
	vmovupd	(%r11), %ymm4
	vmovupd	32(%r11), %ymm5
	vmulpd	%ymm2, %ymm14, %ymm14
	vmulpd	%ymm2, %ymm15, %ymm15
	vmulpd	%ymm3, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm14, %ymm14
	vaddpd	%ymm5, %ymm15, %ymm15
	vmovupd	%ymm14, (%r11)
	vmovupd	%ymm15, 32(%r11)
	.endm

/* ================================================================== */
	.p2align 4
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$96, %rsp

	movsd	%xmm0, (%rsp)		/* alpha */
	movsd	%xmm1, 8(%rsp)		/* beta  */

	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* C  */
	movq	%r8,  %rbx		/* A  */
	movq	%r9,  %rbp		/* B  */

	movq	%r12, %rax
	andq	$-4, %rax
	movq	%rax, 16(%rsp)		/* ni4 = ni & ~3  (rows done above) */
	movq	%r13, %rax
	andq	$-8, %rax
	movq	%rax, 24(%rsp)		/* nj8 = nj & ~7  (cols done above) */

	/* ============ vectorised 4 x 8 part ============
	 * row blocks of 32, column blocks of 32 for cache reuse
	 * stack: 32 = pA, 40 = pC, 48 = pB,
	 *        56 = jj0, 64 = ii0, 72 = i, 80 = iend
	 * ================================================ */
	movq	$0, 56(%rsp)		/* jj0 = 0 */
.Ljblock:
	movq	56(%rsp), %rax
	cmpq	24(%rsp), %rax		/* jj0 < nj8 ? */
	jge	.Lvdone
	leaq	32(%rax), %rdi		/* jj0 + 32 */
	movq	24(%rsp), %r10
	cmpq	%r10, %rdi
	cmovg	%r10, %rdi		/* jend = min(jj0+32, nj8) */
	leaq	(%rbp,%rdi,8), %rdi	/* pB-end for this block */

	movq	$0, 64(%rsp)		/* ii0 = 0 */
.Liblock:
	movq	64(%rsp), %rax
	cmpq	16(%rsp), %rax		/* ii0 < ni4 ? */
	jge	.Ljblock_next
	leaq	32(%rax), %r10		/* ii0 + 32 */
	movq	16(%rsp), %r11
	cmpq	%r11, %r10
	cmovg	%r11, %r10		/* iend = min(ii0+32, ni4) */
	movq	%r10, 80(%rsp)
	movq	%rax, 72(%rsp)		/* i = ii0 */

.Lrow:
	movq	72(%rsp), %rax
	cmpq	80(%rsp), %rax		/* i < iend ? */
	jge	.Liblock_next

	imulq	%r14, %rax		/* i * nk */
	leaq	(%rbx,%rax,8), %r11
	movq	%r11, 32(%rsp)		/* pA = A + i*nk*8 */

	movq	72(%rsp), %rax
	imulq	%r13, %rax		/* i * nj */
	addq	56(%rsp), %rax		/* + jj0 */
	leaq	(%r15,%rax,8), %r11
	movq	%r11, 40(%rsp)		/* pC = C + (i*nj + jj0)*8 */

	movq	56(%rsp), %rax
	leaq	(%rbp,%rax,8), %r11
	movq	%r11, 48(%rsp)		/* pB = B + jj0*8 */

.Ljtile:
	movq	48(%rsp), %r10
	cmpq	%rdi, %r10		/* pB < pB-end ? */
	jge	.Lrow_next
	movq	32(%rsp), %r8
	movq	40(%rsp), %rcx
	kernel4x8
	addq	$64, 48(%rsp)		/* next 8 columns */
	addq	$64, 40(%rsp)
	jmp	.Ljtile

.Lrow_next:
	addq	$4, 72(%rsp)		/* next 4 rows */
	jmp	.Lrow

.Liblock_next:
	addq	$32, 64(%rsp)		/* next row block */
	jmp	.Liblock

.Ljblock_next:
	addq	$32, 56(%rsp)		/* next column block */
	jmp	.Ljblock

.Lvdone:
	vzeroupper

	/* ============ right edge : columns [nj8, nj), rows [0, ni4) ============ */
	movq	24(%rsp), %r11		/* j = nj8 */
.Ledga_j:
	cmpq	%r13, %r11		/* j < nj ? */
	jge	.Ledga_end
	leaq	(%rbp,%r11,8), %r9	/* B[0][j] */
	leaq	(%r15,%r11,8), %rcx	/* C[0][j] */
	movq	%rbx, %r8		/* A[0][0] */
	movq	16(%rsp), %r10		/* number of rows = ni4 */
.Ledga_i:
	testq	%r10, %r10
	jle	.Ledga_jnext
	dot1				/* sum -> %xmm2 */
	movsd	(%rcx), %xmm4
	movsd	(%rsp), %xmm5		/* alpha */
	movsd	8(%rsp), %xmm6		/* beta  */
	mulsd	%xmm5, %xmm2
	mulsd	%xmm6, %xmm4
	addsd	%xmm4, %xmm2
	movsd	%xmm2, (%rcx)

	movq	%r14, %rax
	shlq	$3, %rax		/* A row stride in bytes */
	addq	%rax, %r8
	movq	%r13, %rax
	shlq	$3, %rax		/* C row stride in bytes */
	addq	%rax, %rcx
	decq	%r10
	jmp	.Ledga_i
.Ledga_jnext:
	incq	%r11
	jmp	.Ledga_j
.Ledga_end:

	/* ============ bottom edge : rows [ni4, ni), all columns ============ */
	movq	16(%rsp), %r11		/* i = ni4 */
.Ledgb_i:
	cmpq	%r12, %r11		/* i < ni ? */
	jge	.Ledgb_end
	movq	%r11, %rax
	imulq	%r14, %rax
	leaq	(%rbx,%rax,8), %r8	/* A[i][0] */
	movq	%r11, %rsi
	imulq	%r13, %rsi
	leaq	(%r15,%rsi,8), %rsi	/* C[i][0] */
	movq	$0, %r10		/* j = 0 */
.Ledgb_j:
	cmpq	%r13, %r10		/* j < nj ? */
	jge	.Ledgb_inext
	leaq	(%rbp,%r10,8), %r9	/* B[0][j] */
	dot1				/* sum -> %xmm2 */
	movsd	(%rsi,%r10,8), %xmm4
	movsd	(%rsp), %xmm5		/* alpha */
	movsd	8(%rsp), %xmm6		/* beta  */
	mulsd	%xmm5, %xmm2
	mulsd	%xmm6, %xmm4
	addsd	%xmm4, %xmm2
	movsd	%xmm2, (%rsi,%r10,8)
	incq	%r10
	jmp	.Ledgb_j
.Ledgb_inext:
	incq	%r11
	jmp	.Ledgb_i
.Ledgb_end:

	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
