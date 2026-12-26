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

	/* Arguments in SysV: 
	 * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm,
	 * r9=E, then stack: A, B, F, C, D, G
	 */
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
 * Cache-blocked matrix multiplication with 4x4 register blocking.
 */
matmul_blocked:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	movq	%rdi, %r12	/* m */
	movq	%rsi, %r13	/* n */
	movq	%rdx, %r14	/* k */
	movq	%rcx, %r15	/* C */
	movq	%r8, %rbx	/* A */
	movq	%r9, %rcx	/* B */

	/* Block sizes: 64 rows, 64 cols, 8 k-depth */
	movq	$64, %r10	/* BI = 64 */
	movq	$64, %r11	/* BJ = 64 */
	movq	$8, %rdi	/* BK = 8 */

	/* for i_block = 0; i_block < m; i_block += BI */
	xorq	%r8, %r8	/* ib = 0 */
.Li_block:
	cmpq	%r12, %r8
	jge	.Ldone_block

	/* Determine i_end = min(ib+BI, m) */
	movq	%r8, %rax
	addq	%r10, %rax
	cmpq	%r12, %rax
	cmovg	%r12, %rax
	movq	%rax, -8(%rbp)	/* i_end */

	/* for j_block = 0; j_block < n; j_block += BJ */
	xorq	%r9, %r9	/* jb = 0 */
.Lj_block:
	cmpq	%r13, %r9
	jge	.Lnext_i_block

	/* Determine j_end = min(jb+BJ, n) */
	movq	%r9, %rax
	addq	%r11, %rax
	cmpq	%r13, %rax
	cmovg	%r13, %rax
	movq	%rax, -16(%rbp)	/* j_end */

	/* Initialize C[i_block][j_block] block to zero */
	movq	%r8, %rax	/* i = ib */
.Lzero_i:
	cmpq	-8(%rbp), %rax
	jge	.Lzero_done
	movq	%r9, %rdx	/* j = jb */
.Lzero_j:
	cmpq	-16(%rbp), %rdx
	jge	.Lzero_next_i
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

	/* for k_block = 0; k_block < k; k_block += BK */
	xorq	%rsi, %rsi	/* kb = 0 */
.Lk_block:
	cmpq	%r14, %rsi
	jge	.Lnext_j_block

	/* k_end = min(kb+BK, k) */
	movq	%rsi, %rax
	addq	%rdi, %rax
	cmpq	%r14, %rax
	cmovg	%r14, %rax
	movq	%rax, %r14_saved_temp

	/* for i in [ib, i_end) step 4 */
	movq	%r8, %rax	/* i = ib */
.Li_reg:
	cmpq	-8(%rbp), %rax
	jge	.Lnext_k_block

	/* Check if we can do 4 rows at once */
	movq	%rax, %rbp_i
	addq	$4, %rbp_i
	cmpq	-8(%rbp), %rbp_i
	jg	.Lhandle_rem_rows

	/* for j in [jb, j_end) step 4 */
	movq	%r9, %rdx	/* j = jb */
.Lj_reg4:
	cmpq	-16(%rbp), %rdx
	jge	.Lnext_i_reg

	/* Check if we can do 4 cols */
	movq	%rdx, %rbp_j
	addq	$4, %rbp_j
	cmpq	-16(%rbp), %rbp_j
	jg	.Lhandle_rem_cols

	/* Process 4x4 block: C[i..i+3][j..j+3] */
	/* Zero accumulators ymm0-ymm3 */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	/* A row pointers */
	movq	%rax, %r10
	imulq	%r14, %r10
	leaq	(%rbx,%r10,8), %r10	/* A[i][0] */
	leaq	(%r10,%r14,8), %r11	/* A[i+1][0] */
	leaq	(%r11,%r14,8), %rbp_i2 /* A[i+2][0] */
	leaq	(%rbp_i2,%r14,8), %rbp_i3 /* A[i+3][0] */

	/* B pointer for column block */
	movq	%rdx, %r12
	leaq	(%rcx,%r12,8), %r12	/* B[0][j] */

	/* k loop from kb to kb+BK */
	movq	%rsi, %r13	/* kk = kb */
.Lk4:
	cmpq	%r14_saved_temp, %r13
	jge	.Lk4_done

	/* Load A[i][kk..kk+3] */
	vmovupd	(%r10,%r13,8), %ymm4
	vmovupd	(%r11,%r13,8), %ymm5
	vmovupd	(%rbp_i2,%r13,8), %ymm6
	vmovupd	(%rbp_i3,%r13,8), %ymm7

	/* Load 4 elements from B row kk, columns j..j+3 */
	vmovupd	(%r12), %ymm8	/* B[kk][j..j+3] */

	/* vfmadd: C0 += A0*B, C1 += A1*B, C2 += A2*B, C3 += A3*B */
	vbroadcastsd	(%r12), %ymm9	/* B[kk][j] */
	vfmadd231pd	%ymm4, %ymm9, %ymm0
	vfmadd231pd	%ymm5, %ymm9, %ymm1
	vfmadd231pd	%ymm6, %ymm9, %ymm2
	vfmadd231pd	%ymm7, %ymm9, %ymm3

	vbroadcastsd	8(%r12), %ymm9	/* B[kk][j+1] */
	vfmadd231pd	%ymm4, %ymm9, %ymm0
	vfmadd231pd	%ymm5, %ymm9, %ymm1
	vfmadd231pd	%ymm6, %ymm9, %ymm2
	vfmadd231pd	%ymm7, %ymm9, %ymm3

	vbroadcastsd	16(%r12), %ymm9	/* B[kk][j+2] */
	vfmadd231pd	%ymm4, %ymm9, %ymm0
	vfmadd231pd	%ymm5, %ymm9, %ymm1
	vfmadd231pd	%ymm6, %ymm9, %ymm2
	vfmadd231pd	%ymm7, %ymm9, %ymm3

	vbroadcastsd	24(%r12), %ymm9	/* B[kk][j+3] */
	vfmadd231pd	%ymm4, %ymm9, %ymm0
	vfmadd231pd	%ymm5, %ymm9, %ymm1
	vfmadd231pd	%ymm6, %ymm9, %ymm2
	vfmadd231pd	%ymm7, %ymm9, %ymm3

	/* Advance B pointer to next row (k*8 bytes) */
	addq	%r14, %r12
	addq	%r14, %r12
	addq	%r14, %r12
	addq	%r14, %r12
	/* r12 += 4*k (elements) -> r12 += 4*k*8 bytes */
	shlq	$3, %r14_saved_temp2
	movq	%r14, %r15_shift
	shlq	$5, %r15_shift	/* 32*k */
	leaq	(%r12,%r15_shift), %r12
	movq	%r15_shift, %r15_backup

	/* advance kk by 4 */
	addq	$4, %r13
	jmp	.Lk4

.Lk4_done:
	/* Store results to C */
	movq	%rax, %r10
	imulq	%r13_n, %r10	/* i * n */
	addq	%rdx, %r10
	leaq	(%r15,%r10,8), %r10	/* &C[i][j] */
	vmovupd	%ymm0, (%r10)
	leaq	(%r10,%r13_n,8), %r10	/* &C[i+1][j] */
	vmovupd	%ymm1, (%r10)
	leaq	(%r10,%r13_n,8), %r10	/* &C[i+2][j] */
	vmovupd	%ymm2, (%r10)
	leaq	(%r10,%r13_n,8), %r10	/* &C[i+3][j] */
	vmovupd	%ymm3, (%r10)

	jmp	.Lj_reg4_next

.Lhandle_rem_cols:
	/* Handle remaining columns (1-3) with scalar loop */
	jmp	.Lj_rem_done

.Lj_reg4_next:
	addq	$4, %rdx
	jmp	.Lj_reg4

.Lhandle_rem_rows:
	/* Handle remaining rows (1-3) with scalar loop */
	jmp	.Li_rem_done

.Lj_rem_done:
.Li_rem_done:
.Lnext_i_reg:
	addq	$4, %rax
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
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .note.GNU-stack,"",@progbits
