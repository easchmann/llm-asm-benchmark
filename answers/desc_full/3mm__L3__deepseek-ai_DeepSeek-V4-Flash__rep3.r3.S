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

	/* Save arguments */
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

/* Helper: void matmul_blocked(long m, long n, long k, double *C, const double *A, const double *B) */
matmul_blocked:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	movq	%rdi, %r12	/* m */
	movq	%rsi, %r13	/* n */
	movq	%rdx, %r14	/* k */
	movq	%rcx, %r15	/* C */
	movq	%r8, %rbx	/* A */
	movq	%r9, %rcx	/* B */

	movq	$64, %r10	/* BI = 64 */
	movq	$64, %r11	/* BJ = 64 */
	movq	$8, %rdi	/* BK = 8 */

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
.Lj_reg4:
	cmpq	-16(%rbp), %rdx
	jge	.Lnext_i_reg

	/* 4x4 unrolled */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rax, %r10
	imulq	%r14, %r10
	leaq	(%rbx,%r10,8), %r10
	leaq	(%r10,%r14,8), %r11
	leaq	(%r11,%r14,8), %r12_tmp
	leaq	(%r12_tmp,%r14,8), %r13_tmp

	movq	%rdx, %r14_tmp
	leaq	(%rcx,%r14_tmp,8), %r14_tmp

	movq	%rsi, %r15_tmp
.Lk4:
	cmpq	-24(%rbp), %r15_tmp
	jge	.Lk4_done

	vmovupd	(%r10,%r15_tmp,8), %ymm4
	vmovupd	(%r11,%r15_tmp,8), %ymm5
	vmovupd	(%r12_tmp,%r15_tmp,8), %ymm6
	vmovupd	(%r13_tmp,%r15_tmp,8), %ymm7

	vmovupd	(%r14_tmp), %ymm8

	vbroadcastsd	(%r14_tmp), %ymm9
	vfmadd231pd	%ymm4, %ymm9, %ymm0
	vfmadd231pd	%ymm5, %ymm9, %ymm1
	vfmadd231pd	%ymm6, %ymm9, %ymm2
	vfmadd231pd	%ymm7, %ymm9, %ymm3

	vbroadcastsd	8(%r14_tmp), %ymm9
	vfmadd231pd	%ymm4, %ymm9, %ymm0
	vfmadd231pd	%ymm5, %ymm9, %ymm1
	vfmadd231pd	%ymm6, %ymm9, %ymm2
	vfmadd231pd	%ymm7, %ymm9, %ymm3

	vbroadcastsd	16(%r14_tmp), %ymm9
	vfmadd231pd	%ymm4, %ymm9, %ymm0
	vfmadd231pd	%ymm5, %ymm9, %ymm1
	vfmadd231pd	%ymm6, %ymm9, %ymm2
	vfmadd231pd	%ymm7, %ymm9, %ymm3

	vbroadcastsd	24(%r14_tmp), %ymm9
	vfmadd231pd	%ymm4, %ymm9, %ymm0
	vfmadd231pd	%ymm5, %ymm9, %ymm1
	vfmadd231pd	%ymm6, %ymm9, %ymm2
	vfmadd231pd	%ymm7, %ymm9, %ymm3

	/* advance B row pointer by k*4*8 */
	leaq	(%r14_tmp,%r14,8), %r14_tmp
	leaq	(%r14_tmp,%r14,8), %r14_tmp
	leaq	(%r14_tmp,%r14,8), %r14_tmp
	leaq	(%r14_tmp,%r14,8), %r14_tmp

	addq	$4, %r15_tmp
	jmp	.Lk4

.Lk4_done:
	movq	%rax, %r10
	imulq	%r13, %r10
	addq	%rdx, %r10
	leaq	(%r15,%r10,8), %r10
	vmovupd	%ymm0, (%r10)
	leaq	(%r10,%r13,8), %r10
	vmovupd	%ymm1, (%r10)
	leaq	(%r10,%r13,8), %r10
	vmovupd	%ymm2, (%r10)
	leaq	(%r10,%r13,8), %r10
	vmovupd	%ymm3, (%r10)

	addq	$4, %rdx
	jmp	.Lj_reg4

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
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .note.GNU-stack,"",@progbits
