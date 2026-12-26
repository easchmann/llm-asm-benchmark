/* gemm: C = beta*C + alpha*A*B
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * x86-64 System V, AT&T syntax, AVX/AVX2 (no FMA, no AVX-512).
 */

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm15		/* alpha in all lanes */
	vbroadcastsd	%xmm1, %ymm14		/* beta  in all lanes */

	movq	%rsi, %r12
	shlq	$3, %r12			/* r12 = nj*8 (row stride in bytes) */

	movq	%rdi, %r14			/* r14 = i counter */

.Li_loop:
	movq	%rcx, %r10			/* r10 = &C[i*nj]  (walks over j) */
	movq	%r9,  %r15			/* r15 = &B[0*nj + j] (walks over j) */
	movq	%rsi, %rax			/* rax = remaining j */

/* ---------------- 16 doubles (4 x ymm) at a time ---------------- */
.Lj16_check:
	cmpq	$16, %rax
	jl	.Lj4_check

	vmulpd	(%r10),   %ymm14, %ymm0
	vmulpd	32(%r10), %ymm14, %ymm1
	vmulpd	64(%r10), %ymm14, %ymm2
	vmulpd	96(%r10), %ymm14, %ymm3

	movq	%r8,  %rbx			/* &A[i*nk] */
	movq	%r15, %r11			/* &B[0*nj + j] */
	movq	%rdx, %r13			/* k counter */

.Lk16:
	vbroadcastsd	(%rbx), %ymm8
	vmulpd	%ymm15, %ymm8, %ymm8		/* alpha * A[i*nk+k] */

	vmulpd	(%r11),   %ymm8, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	32(%r11), %ymm8, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	64(%r11), %ymm8, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmulpd	96(%r11), %ymm8, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$8, %rbx
	addq	%r12, %r11
	decq	%r13
	jnz	.Lk16

	vmovupd	%ymm0, (%r10)
	vmovupd	%ymm1, 32(%r10)
	vmovupd	%ymm2, 64(%r10)
	vmovupd	%ymm3, 96(%r10)

	addq	$128, %r10
	addq	$128, %r15
	subq	$16, %rax
	jmp	.Lj16_check

/* ---------------- 4 doubles (1 x ymm) at a time ---------------- */
.Lj4_check:
	cmpq	$4, %rax
	jl	.Lj1_check

	vmulpd	(%r10), %ymm14, %ymm0

	movq	%r8,  %rbx
	movq	%r15, %r11
	movq	%rdx, %r13

.Lk4:
	vbroadcastsd	(%rbx), %ymm8
	vmulpd	%ymm15, %ymm8, %ymm8
	vmulpd	(%r11), %ymm8, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$8, %rbx
	addq	%r12, %r11
	decq	%r13
	jnz	.Lk4

	vmovupd	%ymm0, (%r10)

	addq	$32, %r10
	addq	$32, %r15
	subq	$4, %rax
	jmp	.Lj4_check

/* ---------------- scalar tail ---------------- */
.Lj1_check:
	testq	%rax, %rax
	jz	.Li_next

.Lj1:
	vmulsd	(%r10), %xmm14, %xmm0

	movq	%r8,  %rbx
	movq	%r15, %r11
	movq	%rdx, %r13

.Lk1:
	vmovsd	(%rbx), %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8
	vmulsd	(%r11), %xmm8, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	addq	$8, %rbx
	addq	%r12, %r11
	decq	%r13
	jnz	.Lk1

	vmovsd	%xmm0, (%r10)

	addq	$8, %r10
	addq	$8, %r15
	decq	%rax
	jnz	.Lj1

.Li_next:
	addq	%r12, %rcx			/* C += nj */
	leaq	(%r8,%rdx,8), %r8		/* A += nk */
	decq	%r14
	jnz	.Li_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
