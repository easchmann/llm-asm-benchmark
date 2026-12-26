/* gemm: C = alpha*A*B + beta*C
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 * rcx = C, r8 = A, r9 = B
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 *
 * Strategy (operation order matches the scalar reference exactly, no FMA,
 * so results are bit-identical):
 *   for i:
 *       C[i][*] *= beta
 *       for k (blocked by 4):
 *           C[i][*] += (alpha*A[i][k]) * B[k][*]
 */

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm14		/* alpha x4 */
	vbroadcastsd	%xmm1, %ymm15		/* beta  x4 */

	movq	%rsi, %r11
	shlq	$3, %r11			/* r11 = nj*8 = row stride in bytes */
	movq	%rsi, %rbx
	andq	$-4, %rbx			/* rbx = nj rounded down to mult. of 4 */

	/* ------------------------------------------------------------- */
	/* loop over rows i                                              */
	/* ------------------------------------------------------------- */
.Li_loop:
	/* ---- C[i][*] *= beta ---- */
	xorq	%rax, %rax
.Lsc_v:
	cmpq	%rbx, %rax
	jae	.Lsc_t
	vmulpd	(%rcx,%rax,8), %ymm15, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lsc_v
.Lsc_t:
	cmpq	%rsi, %rax
	jae	.Lsc_done
	vmulsd	(%rcx,%rax,8), %xmm15, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lsc_t
.Lsc_done:

	movq	%rdx, %r10			/* r10 = remaining k */
	movq	%r9,  %r12			/* r12 = &B[k][0]    */

	/* ---- main k loop, 4 k values at a time ---- */
.Lk4:
	cmpq	$4, %r10
	jb	.Lk1_check

	vbroadcastsd	0(%r8),  %ymm4
	vbroadcastsd	8(%r8),  %ymm5
	vbroadcastsd	16(%r8), %ymm6
	vbroadcastsd	24(%r8), %ymm7
	vmulpd	%ymm14, %ymm4, %ymm4		/* alpha*A[i][k+0] */
	vmulpd	%ymm14, %ymm5, %ymm5		/* alpha*A[i][k+1] */
	vmulpd	%ymm14, %ymm6, %ymm6		/* alpha*A[i][k+2] */
	vmulpd	%ymm14, %ymm7, %ymm7		/* alpha*A[i][k+3] */

	movq	%r12, %r13			/* B row k+0 */
	leaq	(%r13,%r11), %r14		/* B row k+1 */
	leaq	(%r14,%r11), %r15		/* B row k+2 */
	leaq	(%r15,%r11), %rbp		/* B row k+3 */

	xorq	%rax, %rax
.Lk4_j:
	cmpq	%rbx, %rax
	jae	.Lk4_jt
	vmovupd	(%rcx,%rax,8), %ymm0
	vmulpd	(%r13,%rax,8), %ymm4, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	(%r14,%rax,8), %ymm5, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	(%r15,%rax,8), %ymm6, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmulpd	(%rbp,%rax,8), %ymm7, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lk4_j

.Lk4_jt:
	cmpq	%rsi, %rax
	jae	.Lk4_next
	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	(%r13,%rax,8), %xmm4, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	(%r14,%rax,8), %xmm5, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	(%r15,%rax,8), %xmm6, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	(%rbp,%rax,8), %xmm7, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lk4_jt

.Lk4_next:
	addq	$32, %r8			/* advance 4 elements in A row */
	leaq	(%rbp,%r11), %r12		/* B row k+4 */
	subq	$4, %r10
	jmp	.Lk4

	/* ---- leftover k values, one at a time ---- */
.Lk1_check:
	testq	%r10, %r10
	jz	.Li_next
.Lk1:
	vbroadcastsd	(%r8), %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4		/* alpha*A[i][k] */

	xorq	%rax, %rax
.Lk1_j:
	cmpq	%rbx, %rax
	jae	.Lk1_jt
	vmovupd	(%rcx,%rax,8), %ymm0
	vmulpd	(%r12,%rax,8), %ymm4, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lk1_j
.Lk1_jt:
	cmpq	%rsi, %rax
	jae	.Lk1_next
	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	(%r12,%rax,8), %xmm4, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lk1_jt
.Lk1_next:
	addq	$8, %r8				/* next element of A row */
	addq	%r11, %r12			/* next row of B        */
	decq	%r10
	jnz	.Lk1

.Li_next:
	addq	%r11, %rcx			/* next row of C */
	decq	%rdi
	jnz	.Li_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
