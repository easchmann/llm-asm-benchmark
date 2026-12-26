/*
 * mm3: multiply three matrices in sequence.
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes:
 *   E = A * B   (ni x nk) * (nk x nj) -> ni x nj
 *   F = C * D   (nj x nm) * (nm x nl) -> nj x nl
 *   G = E * F   (ni x nj) * (nj x nl) -> ni x nl
 *
 * All matrices row-major. E and F may be used as scratch.
 * Uses AVX (256-bit) with separate multiply and add.
 */

	.section .text
	.globl mm3
	.type mm3, @function
	.align 16
mm3:
	/* Save callee-saved registers */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Stack offsets after 6 pushes (48 bytes):
	 *  56(%rsp) = A
	 *  64(%rsp) = B
	 *  72(%rsp) = F
	 *  80(%rsp) = C
	 *  88(%rsp) = D
	 *  96(%rsp) = G
	 *
	 * Registers on entry (System V):
	 *  rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	 */

	/* ============================================================
	 * Product 1: E = A * B
	 *   p = ni (rdi), r = nk (rdx), q = nj (rsi)
	 *   X = E (r9), Y = A (56(%rsp)), Z = B (64(%rsp))
	 * ============================================================ */
	movq	56(%rsp), %r14		/* Y_base = A */
	movq	64(%rsp), %r12		/* Z_base = B */
	movq	%r9, %r13			/* X_base = E */

	movq	%rsi, %r10
	andq	$-4, %r10			/* r10 = q_rounded = nj & -4 */
	movq	%rsi, %r11
	salq	$3, %r11			/* r11 = q*8 = nj*8 */

	xorq	%rbx, %rbx			/* i = 0 */
.Louter1:
	/* Zero row i of X (r13) */
	vxorps	%ymm0, %ymm0, %ymm0	/* ymm0 = 0 */
	xorq	%rax, %rax
	cmpq	%r10, %rax
	jge	.Lzero_vec_done1
.Lzero_vec1:
	vmovupd	%ymm0, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lzero_vec1
.Lzero_vec_done1:
.Lzero_scalar1:
	cmpq	%rsi, %rax
	jge	.Lzero_done1
	vmovsd	%xmm0, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lzero_scalar1
.Lzero_done1:

	/* Inner loop over k */
	movq	%r12, %r15		/* r15 = Z_base (start of Z rows) */
	xorq	%rbp, %rbp		/* k = 0 */
.Linner1:
	/* Broadcast Y[i][k] */
	vbroadcastsd	(%r14,%rbp,8), %ymm0	/* ymm0 = A[i][k], xmm0 holds scalar */

	/* Vector part */
	xorq	%rax, %rax
	cmpq	%r10, %rax
	jge	.Lvec_done1
.Lvec1:
	vmovupd	(%r15,%rax,8), %ymm1		/* Z[k][j:j+4] */
	vmovupd	(%r13,%rax,8), %ymm2		/* X[i][j:j+4] */
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lvec1
.Lvec_done1:

	/* Scalar tail */
.Lscalar1:
	cmpq	%rsi, %rax
	jge	.Lscalar_done1
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lscalar1
.Lscalar_done1:

	addq	%r11, %r15		/* advance Z row pointer by q*8 */
	incq	%rbp
	cmpq	%rdx, %rbp		/* r = nk */
	jl	.Linner1

	/* Advance to next row */
	addq	%r11, %r13		/* X_row += q*8 */
	lea	(%r14,%rdx,8), %r14	/* Y_row += r*8 (rdx = nk) */
	incq	%rbx
	cmpq	%rdi, %rbx		/* p = ni */
	jl	.Louter1


	/* ============================================================
	 * Product 2: F = C * D
	 *   p = nj (rsi), r = nm (r8), q = nl (rcx)
	 *   X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
	 * ============================================================ */
	movq	72(%rsp), %r13		/* X_base = F */
	movq	80(%rsp), %r14		/* Y_base = C */
	movq	88(%rsp), %r12		/* Z_base = D */

	movq	%rcx, %r10
	andq	$-4, %r10			/* r10 = q_rounded = nl & -4 */
	movq	%rcx, %r11
	salq	$3, %r11			/* r11 = q*8 = nl*8 */

	xorq	%rbx, %rbx			/* i = 0 */
.Louter2:
	/* Zero row i of X */
	vxorps	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
	cmpq	%r10, %rax
	jge	.Lzero_vec_done2
.Lzero_vec2:
	vmovupd	%ymm0, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lzero_vec2
.Lzero_vec_done2:
.Lzero_scalar2:
	cmpq	%rcx, %rax
	jge	.Lzero_done2
	vmovsd	%xmm0, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lzero_scalar2
.Lzero_done2:

	movq	%r12, %r15
	xorq	%rbp, %rbp
.Linner2:
	vbroadcastsd	(%r14,%rbp,8), %ymm0

	xorq	%rax, %rax
	cmpq	%r10, %rax
	jge	.Lvec_done2
.Lvec2:
	vmovupd	(%r15,%rax,8), %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lvec2
.Lvec_done2:

.Lscalar2:
	cmpq	%rcx, %rax
	jge	.Lscalar_done2
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lscalar2
.Lscalar_done2:

	addq	%r11, %r15
	incq	%rbp
	cmpq	%r8, %rbp		/* r = nm */
	jl	.Linner2

	addq	%r11, %r13
	lea	(%r14,%r8,8), %r14	/* Y_row += r*8 (r8 = nm) */
	incq	%rbx
	cmpq	%rsi, %rbx		/* p = nj */
	jl	.Louter2


	/* ============================================================
	 * Product 3: G = E * F
	 *   p = ni (rdi), r = nj (rsi), q = nl (rcx)
	 *   X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
	 * ============================================================ */
	movq	96(%rsp), %r13		/* X_base = G */
	movq	%r9, %r14			/* Y_base = E */
	movq	72(%rsp), %r12		/* Z_base = F */

	movq	%rcx, %r10
	andq	$-4, %r10			/* r10 = q_rounded = nl & -4 */
	movq	%rcx, %r11
	salq	$3, %r11			/* r11 = q*8 = nl*8 */

	xorq	%rbx, %rbx			/* i = 0 */
.Louter3:
	vxorps	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
	cmpq	%r10, %rax
	jge	.Lzero_vec_done3
.Lzero_vec3:
	vmovupd	%ymm0, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lzero_vec3
.Lzero_vec_done3:
.Lzero_scalar3:
	cmpq	%rcx, %rax
	jge	.Lzero_done3
	vmovsd	%xmm0, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lzero_scalar3
.Lzero_done3:

	movq	%r12, %r15
	xorq	%rbp, %rbp
.Linner3:
	vbroadcastsd	(%r14,%rbp,8), %ymm0

	xorq	%rax, %rax
	cmpq	%r10, %rax
	jge	.Lvec_done3
.Lvec3:
	vmovupd	(%r15,%rax,8), %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lvec3
.Lvec_done3:

.Lscalar3:
	cmpq	%rcx, %rax
	jge	.Lscalar_done3
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lscalar3
.Lscalar_done3:

	addq	%r11, %r15
	incq	%rbp
	cmpq	%rsi, %rbp		/* r = nj */
	jl	.Linner3

	addq	%r11, %r13
	lea	(%r14,%rsi,8), %r14	/* Y_row += r*8 (rsi = nj) */
	incq	%rbx
	cmpq	%rdi, %rbx		/* p = ni */
	jl	.Louter3


	/* Restore callee-saved registers and return */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret

	.size mm3, .-mm3
