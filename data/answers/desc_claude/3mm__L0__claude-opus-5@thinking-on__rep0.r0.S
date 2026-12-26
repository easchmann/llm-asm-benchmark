/* mm3: triple matrix multiplication, x86-64 / AVX(2), System V ABI
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *   E(ni x nj) = A(ni x nk) * B(nk x nj)
 *   F(nj x nl) = C(nj x nm) * D(nm x nl)
 *   G(ni x nl) = E(ni x nj) * F(nj x nl)
 *
 * All matrices are row-major. Only SSE2/AVX/AVX2 are used (no FMA, no AVX-512).
 */

	.text

/* ------------------------------------------------------------------ *
 * GEMM macro:  C[M x N] = A[M x K] * B[K x N]   (overwrite, no accum)
 *
 * On entry:
 *   %rdi = M, %rsi = K, %rdx = N
 *   %r8  = A base, %r9 = B base, %r10 = C base
 *
 * Clobbers all GPRs except %rbp/%rsp, and all xmm/ymm registers.
 *
 * Register usage inside:
 *   %rsi = K (k-loop trip count source)
 *   %r9  = B base
 *   %r14 = N*8   (row stride of B and C, in bytes)
 *   %r15 = K*8   (row stride of A, in bytes)
 *   %rdx = 3*K*8 (row 3 offset of A)
 *   %r11 = A row-block pointer       %r12 = C row-block pointer
 *   %r13 = rows remaining            %rdi = column bytes remaining
 *   %r10 = B column-tile pointer     %r8  = C column-tile pointer
 *   %rax = A element pointer         %rbx = B pointer    %rcx = k counter
 * ------------------------------------------------------------------ */
.macro GEMM id
	mov	%rdx, %r14
	shl	$3, %r14			/* N*8 */
	mov	%rsi, %r15
	shl	$3, %r15			/* K*8 */
	lea	(%r15,%r15,2), %rdx		/* 3*K*8 */
	mov	%rdi, %r13			/* rows remaining */
	mov	%r8,  %r11			/* A row pointer */
	mov	%r10, %r12			/* C row pointer */

/* ---------------- 4 rows at a time ---------------- */
.Lrb4\id:
	cmp	$4, %r13
	jl	.Lrb1\id

	mov	%r14, %rdi			/* bytes of columns left */
	mov	%r9,  %r10			/* B tile base */
	mov	%r12, %r8			/* C tile pointer */

.Ltile4\id:
	cmp	$64, %rdi			/* 8 doubles wide? */
	jl	.Lsc4\id

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7

	mov	%r11, %rax
	mov	%r10, %rbx
	mov	%rsi, %rcx
.Lk4\id:
	vmovupd	(%rbx), %ymm8
	vmovupd	32(%rbx), %ymm9

	vbroadcastsd	(%rax), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm12
	vmulpd	%ymm10, %ymm9, %ymm13
	vaddpd	%ymm12, %ymm0, %ymm0
	vaddpd	%ymm13, %ymm1, %ymm1

	vbroadcastsd	(%rax,%r15), %ymm11
	vmulpd	%ymm11, %ymm8, %ymm14
	vmulpd	%ymm11, %ymm9, %ymm15
	vaddpd	%ymm14, %ymm2, %ymm2
	vaddpd	%ymm15, %ymm3, %ymm3

	vbroadcastsd	(%rax,%r15,2), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm12
	vmulpd	%ymm10, %ymm9, %ymm13
	vaddpd	%ymm12, %ymm4, %ymm4
	vaddpd	%ymm13, %ymm5, %ymm5

	vbroadcastsd	(%rax,%rdx), %ymm11
	vmulpd	%ymm11, %ymm8, %ymm14
	vmulpd	%ymm11, %ymm9, %ymm15
	vaddpd	%ymm14, %ymm6, %ymm6
	vaddpd	%ymm15, %ymm7, %ymm7

	add	$8, %rax
	add	%r14, %rbx
	dec	%rcx
	jnz	.Lk4\id

	vmovupd	%ymm0, (%r8)
	vmovupd	%ymm1, 32(%r8)
	vmovupd	%ymm2, (%r8,%r14)
	vmovupd	%ymm3, 32(%r8,%r14)
	vmovupd	%ymm4, (%r8,%r14,2)
	vmovupd	%ymm5, 32(%r8,%r14,2)
	lea	(%r14,%r14,2), %rcx
	vmovupd	%ymm6, (%r8,%rcx)
	vmovupd	%ymm7, 32(%r8,%rcx)

	add	$64, %r8
	add	$64, %r10
	sub	$64, %rdi
	jmp	.Ltile4\id

/* leftover columns (< 8), four rows at a time, scalar */
.Lsc4\id:
	test	%rdi, %rdi
	jz	.Lrbend4\id
.Lcol4\id:
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	mov	%r11, %rax
	mov	%r10, %rbx
	mov	%rsi, %rcx
.Lkc4\id:
	vmovsd	(%rbx), %xmm4
	vmovsd	(%rax), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	(%rax,%r15), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1
	vmovsd	(%rax,%r15,2), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	(%rax,%rdx), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	add	$8, %rax
	add	%r14, %rbx
	dec	%rcx
	jnz	.Lkc4\id

	vmovsd	%xmm0, (%r8)
	vmovsd	%xmm1, (%r8,%r14)
	vmovsd	%xmm2, (%r8,%r14,2)
	lea	(%r14,%r14,2), %rcx
	vmovsd	%xmm3, (%r8,%rcx)

	add	$8, %r8
	add	$8, %r10
	sub	$8, %rdi
	jnz	.Lcol4\id

.Lrbend4\id:
	lea	(%r11,%r15,4), %r11		/* A += 4 rows */
	lea	(%r12,%r14,4), %r12		/* C += 4 rows */
	sub	$4, %r13
	jmp	.Lrb4\id

/* ---------------- remaining rows, one at a time ---------------- */
.Lrb1\id:
	test	%r13, %r13
	jz	.Ldone\id

	mov	%r14, %rdi
	mov	%r9,  %r10
	mov	%r12, %r8

.Ltile1\id:
	cmp	$64, %rdi
	jl	.Lsc1\id

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	mov	%r11, %rax
	mov	%r10, %rbx
	mov	%rsi, %rcx
.Lk1\id:
	vbroadcastsd	(%rax), %ymm10
	vmovupd	(%rbx), %ymm8
	vmovupd	32(%rbx), %ymm9
	vmulpd	%ymm10, %ymm8, %ymm12
	vmulpd	%ymm10, %ymm9, %ymm13
	vaddpd	%ymm12, %ymm0, %ymm0
	vaddpd	%ymm13, %ymm1, %ymm1
	add	$8, %rax
	add	%r14, %rbx
	dec	%rcx
	jnz	.Lk1\id

	vmovupd	%ymm0, (%r8)
	vmovupd	%ymm1, 32(%r8)
	add	$64, %r8
	add	$64, %r10
	sub	$64, %rdi
	jmp	.Ltile1\id

.Lsc1\id:
	test	%rdi, %rdi
	jz	.Lrbend1\id
.Lcol1\id:
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	%r11, %rax
	mov	%r10, %rbx
	mov	%rsi, %rcx
.Lkc1\id:
	vmovsd	(%rbx), %xmm4
	vmulsd	(%rax), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	add	$8, %rax
	add	%r14, %rbx
	dec	%rcx
	jnz	.Lkc1\id

	vmovsd	%xmm0, (%r8)
	add	$8, %r8
	add	$8, %r10
	sub	$8, %rdi
	jnz	.Lcol1\id

.Lrbend1\id:
	add	%r15, %r11
	add	%r14, %r12
	dec	%r13
	jnz	.Lrb1\id

.Ldone\id:
.endm

/* ------------------------------------------------------------------ */
	.globl	mm3
	.type	mm3, @function
	.align	16
mm3:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$120, %rsp

	/* spill all arguments into the frame */
	mov	%rdi, -48(%rbp)			/* ni */
	mov	%rsi, -56(%rbp)			/* nj */
	mov	%rdx, -64(%rbp)			/* nk */
	mov	%rcx, -72(%rbp)			/* nl */
	mov	%r8,  -80(%rbp)			/* nm */
	mov	%r9,  -88(%rbp)			/* E  */
	mov	16(%rbp), %rax
	mov	%rax, -96(%rbp)			/* A  */
	mov	24(%rbp), %rax
	mov	%rax, -104(%rbp)		/* B  */
	mov	32(%rbp), %rax
	mov	%rax, -112(%rbp)		/* F  */
	mov	40(%rbp), %rax
	mov	%rax, -120(%rbp)		/* C  */
	mov	48(%rbp), %rax
	mov	%rax, -128(%rbp)		/* D  */
	mov	56(%rbp), %rax
	mov	%rax, -136(%rbp)		/* G  */

	/* E = A * B    (M=ni, K=nk, N=nj) */
	mov	-48(%rbp),  %rdi
	mov	-64(%rbp),  %rsi
	mov	-56(%rbp),  %rdx
	mov	-96(%rbp),  %r8
	mov	-104(%rbp), %r9
	mov	-88(%rbp),  %r10
	GEMM	1

	/* F = C * D    (M=nj, K=nm, N=nl) */
	mov	-56(%rbp),  %rdi
	mov	-80(%rbp),  %rsi
	mov	-72(%rbp),  %rdx
	mov	-120(%rbp), %r8
	mov	-128(%rbp), %r9
	mov	-112(%rbp), %r10
	GEMM	2

	/* G = E * F    (M=ni, K=nj, N=nl) */
	mov	-48(%rbp),  %rdi
	mov	-56(%rbp),  %rsi
	mov	-72(%rbp),  %rdx
	mov	-88(%rbp),  %r8
	mov	-112(%rbp), %r9
	mov	-136(%rbp), %r10
	GEMM	3

	vzeroupper
	lea	-40(%rbp), %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
